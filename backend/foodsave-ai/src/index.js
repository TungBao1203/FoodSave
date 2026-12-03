import { createRemoteJWKSet, jwtVerify } from 'jose';

const jwks = createRemoteJWKSet(
  new URL(
    'https://www.googleapis.com/service_accounts/v1/jwk/' +
    'securetoken@system.gserviceaccount.com'
  )
);

const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    },
  });

export async function verifyFirebaseToken(token, projectId) {
  if (!projectId) throw new Error('Missing Firebase project ID');

  const { payload } = await jwtVerify(token, jwks, {
    algorithms: ['RS256'],
    audience: projectId,
    issuer: `https://securetoken.google.com/${projectId}`,
  });

  if (
    typeof payload.sub !== 'string' ||
    payload.sub.length === 0
  ) {
    throw new Error('Invalid Firebase user');
  }

  return payload.sub;
}

function validateImage(body) {
  if (!body || typeof body !== 'object') {
    throw new Error('Dữ liệu yêu cầu không hợp lệ.');
  }

  if (
    !['image/jpeg', 'image/png', 'image/webp'].includes(
      body.mimeType
    )
  ) {
    throw new Error('Định dạng ảnh không được hỗ trợ.');
  }

  if (
    typeof body.imageBase64 !== 'string' ||
    body.imageBase64.length === 0 ||
    body.imageBase64.length > 14_000_000 ||
    !/^[A-Za-z0-9+/]*={0,2}$/.test(body.imageBase64) ||
    body.imageBase64.length % 4 !== 0
  ) {
    throw new Error('Dữ liệu ảnh Base64 không hợp lệ.');
  }

  const padding = body.imageBase64.endsWith('==')
    ? 2
    : body.imageBase64.endsWith('=')
      ? 1
      : 0;

  const decodedSize =
    (body.imageBase64.length / 4) * 3 - padding;

  if (decodedSize > 10 * 1024 * 1024) {
    throw new Error('Ảnh vượt quá 10 MB.');
  }

  return body;
}

function normalizeItems(data) {
  if (
    !data ||
    typeof data !== 'object' ||
    !Array.isArray(data.items) ||
    data.items.length > 20
  ) {
    throw new Error('AI trả về danh sách không hợp lệ.');
  }

  return data.items
    .filter(
      (item) =>
        item &&
        typeof item.name === 'string' &&
        item.name.trim().length > 0
    )
    .map((item) => ({
      name: item.name.trim().slice(0, 120),
      category:
        typeof item.category === 'string'
          ? item.category.trim().slice(0, 80)
          : 'Khác',
      quantity:
        typeof item.quantity === 'number' &&
        Number.isFinite(item.quantity) &&
        item.quantity > 0
          ? item.quantity
          : null,
      unit:
        typeof item.unit === 'string'
          ? item.unit.trim().slice(0, 30)
          : null,
      confidence:
        typeof item.confidence === 'number' &&
        item.confidence >= 0 &&
        item.confidence <= 1
          ? item.confidence
          : null,
      expiryDate: null,
    }));
}

async function callGemini(body, env, fetcher) {
  if (!env.GEMINI_API_KEY) {
    throw new Error('Gemini secret is missing');
  }

  const model = env.GEMINI_MODEL || 'gemini-2.5-flash';

  const url =
    'https://generativelanguage.googleapis.com/v1beta/models/' +
    encodeURIComponent(model) +
    ':generateContent';

  const prompt = `
Bạn là hệ thống hỗ trợ nhận diện thực phẩm FoodSave.

Phân tích hình ảnh và nhận diện các thực phẩm nhìn thấy rõ.

Trả về JSON object với trường "items" là danh sách,
mỗi phần tử gồm:
- name: tên thực phẩm tiếng Việt
- category: danh mục tiếng Việt
- quantity: số lượng nếu có thể xác định, ngược lại null
- unit: đơn vị nếu có thể xác định, ngược lại null
- confidence: độ tin cậy 0 đến 1, nếu không rõ thì null

Quy tắc:
- Không bịa ra thực phẩm không nhìn thấy.
- Không tự suy đoán hạn sử dụng.
- Không tự khẳng định thực phẩm an toàn để ăn.
- Nếu không nhận diện được, trả về {"items":[]}.
- Chỉ trả về JSON, tối đa 20 thực phẩm.
`;

  const response = await fetcher(url, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'x-goog-api-key': env.GEMINI_API_KEY,
    },
    body: JSON.stringify({
      contents: [
        {
          role: 'user',
          parts: [
            { text: prompt },
            {
              inline_data: {
                mime_type: body.mimeType,
                data: body.imageBase64,
              },
            },
          ],
        },
      ],
      generationConfig: {
        temperature: 0.1,
        responseMimeType: 'application/json',
      },
    }),
    signal: AbortSignal.timeout(30000),
  });

  if (!response.ok) {
    if (response.status === 429) {
      return {
        status: 429,
        error: 'Gemini đã vượt giới hạn sử dụng.',
      };
    }

    return {
      status: 502,
      error: 'Gemini không xử lý được yêu cầu.',
    };
  }

  const result = await response.json();
  const text = result?.candidates?.[0]?.content?.parts
    ?.map((part) => part.text || '')
    .join('');

  if (!text) {
    return {
      status: 502,
      error: 'Gemini không trả về nội dung phân tích.',
    };
  }

  let parsed;

  try {
    parsed = JSON.parse(text);
  } catch {
    return {
      status: 502,
      error: 'Gemini trả về JSON không hợp lệ.',
    };
  }

  try {
    return { status: 200, items: normalizeItems(parsed) };
  } catch {
    return {
      status: 502,
      error: 'Gemini trả về cấu trúc không hợp lệ.',
    };
  }
}


function validateCompare(body) {
  if (!body || typeof body !== 'object') {
    throw new Error('Missing compare images');
  }

  const before = validateImage({
    imageBase64: body.beforeImageBase64,
    mimeType: body.beforeMimeType,
  });

  const after = validateImage({
    imageBase64: body.afterImageBase64,
    mimeType: body.afterMimeType,
  });

  return { before, after };
}

async function callGeminiCompare(body, env, fetcher) {
  if (!env.GEMINI_API_KEY) {
    throw new Error('Gemini secret is missing');
  }

  const model = env.GEMINI_MODEL || 'gemini-2.5-flash';
  const url =
    'https://generativelanguage.googleapis.com/v1beta/models/' +
    encodeURIComponent(model) +
    ':generateContent';

  const response = await fetcher(url, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'x-goog-api-key': env.GEMINI_API_KEY,
    },
    body: JSON.stringify({
      contents: [{
        role: 'user',
        parts: [
          {
            text: `
Đây là hai ảnh của cùng một thực phẩm, chụp tại hai thời điểm.

Ảnh 1 là ảnh ban đầu. Ảnh 2 là ảnh hiện tại.

Hãy so sánh những đặc điểm NHÌN THẤY ĐƯỢC:
màu sắc, bề mặt, hình dạng, dấu hiệu mốc hoặc hư hỏng
có thể quan sát.

Chỉ trả về JSON object:
{
  "summary": "Nhận xét ngắn bằng tiếng Việt",
  "visibleChanges": ["Thay đổi quan sát được"]
}

Quy tắc:
- Không suy đoán mùi, vi khuẩn hoặc chất lượng bên trong.
- Không khẳng định thực phẩm an toàn để ăn.
- Nếu ảnh không đủ rõ, phải nói không thể đánh giá.
- Không bịa ra sự thay đổi không nhìn thấy.
- Tối đa 8 thay đổi.
`
          },
          {
            inline_data: {
              mime_type: body.before.mimeType,
              data: body.before.imageBase64
            }
          },
          {
            inline_data: {
              mime_type: body.after.mimeType,
              data: body.after.imageBase64
            }
          }
        ]
      }],
      generationConfig: {
        temperature: 0.1,
        responseMimeType: 'application/json',
      },
    }),
    signal: AbortSignal.timeout(30000),
  });

  if (response.status === 429) {
    return {
      status: 429,
      error: 'Đã vượt giới hạn Gemini.',
    };
  }

  if (!response.ok) {
    let googleError = {};
    try {
      const payload = await response.json();
      googleError = payload?.error || {};
    } catch (_) {}

    console.error('FoodSave Gemini compare failed', {
      httpStatus: response.status,
      googleCode: googleError.code ?? null,
      googleStatus: googleError.status ?? null,
      googleMessage: String(googleError.message ?? '').slice(0, 300),
    });

    return {
      status: 502,
      error: 'Không thể so sánh hai ảnh.',
    };
  }

  try {
    const data = await response.json();
    const content = data?.candidates?.[0]?.content?.parts
      ?.map(part => part.text || '')
      .join('');

    if (!content) throw new Error('Empty response');

    const parsed = JSON.parse(content);

    if (
      typeof parsed.summary !== 'string' ||
      !Array.isArray(parsed.visibleChanges)
    ) {
      throw new Error('Invalid comparison response');
    }

    return {
      status: 200,
      summary: parsed.summary.slice(0, 1000),
      visibleChanges: parsed.visibleChanges
        .filter(x => typeof x === 'string')
        .slice(0, 8)
        .map(x => x.slice(0, 250)),
      requiresHumanReview: true,
      warning:
        'Kết quả AI chỉ mang tính tham khảo. ' +
        'Không thể xác định an toàn thực phẩm chỉ từ ảnh.',
    };
  } catch (error) {
    console.error('FoodSave Gemini compare parse failed', {
      errorType: error?.name || 'UnknownError',
    });

    return {
      status: 502,
      error: 'Gemini trả về dữ liệu so sánh không hợp lệ.',
    };
  }
}

export function createWorker({
  verifyToken = verifyFirebaseToken,
  fetcher = fetch,
} = {}) {
  return {
    async fetch(request, env) {
      const url = new URL(request.url);

      if (request.method === 'GET' && url.pathname === '/health') {
        return json({ status: 'ok' });
      }

      if (
        request.method !== 'POST' ||
        !['/recognize', '/compare'].includes(url.pathname)
      ) {
        return json({ error: 'Not found' }, 404);
      }

      const auth = request.headers.get('authorization') || '';

      if (!auth.startsWith('Bearer ')) {
        return json({ error: 'Thiếu Firebase ID token.' }, 401);
      }

      const token = auth.slice(7).trim();

      try {
        await verifyToken(token, env.FIREBASE_PROJECT_ID);
      } catch {
        return json(
          { error: 'Firebase ID token không hợp lệ.' },
          401
        );
      }

      if (
        !request.headers
          .get('content-type')
          ?.toLowerCase()
          .startsWith('application/json')
      ) {
        return json({ error: 'Yêu cầu phải là JSON.' }, 415);
      }

      const contentLength = Number(
        request.headers.get('content-length') || 0
      );

      if (
        contentLength >
        (url.pathname === '/compare' ? 29_000_000 : 14_500_000)
      ) {
        return json({ error: 'Yêu cầu quá lớn.' }, 413);
      }

      let body;

      try {
        const incoming = await request.json();
        body = url.pathname === '/compare'
          ? validateCompare(incoming)
          : validateImage(incoming);
      } catch {
        return json({ error: 'Ảnh gửi lên không hợp lệ.' }, 400);
      }

      try {
        const result = url.pathname === '/compare'
          ? await callGeminiCompare(body, env, fetcher)
          : await callGemini(body, env, fetcher);

        if (result.status !== 200) {
          return json({ error: result.error }, result.status);
        }

        if (url.pathname === '/compare') {
          return json({
            summary: result.summary,
            visibleChanges: result.visibleChanges,
            requiresHumanReview: result.requiresHumanReview,
            warning: result.warning,
          });
        }

        return json({ items: result.items });
      } catch {
        return json(
          { error: 'Backend AI đang gặp sự cố.' },
          502
        );
      }
    },
  };
}

export default createWorker();
