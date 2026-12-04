import test from 'node:test';
import assert from 'node:assert/strict';

import { createWorker } from '../src/handler.js';

const env = {
  FIREBASE_PROJECT_ID: 'foodsave-58919',
  GEMINI_MODEL: 'gemini-2.5-flash',
  GEMINI_API_KEY: 'test-key',
};

const imageBase64 = Buffer.from([1, 2, 3]).toString('base64');

const request = (
  path = '/recognize',
  {
    token = 'valid-token',
    image = imageBase64,
    mimeType = 'image/jpeg',
  } = {}
) =>
  new Request(`https://example.workers.dev${path}`, {
    method: 'POST',
    headers: {
      authorization: `Bearer ${token}`,
      'content-type': 'application/json',
    },
    body: JSON.stringify({
      imageBase64: image,
      mimeType,
      source: 'gallery',
    }),
  });

const fakeGemini = async () =>
  new Response(
    JSON.stringify({
      candidates: [
        {
          content: {
            parts: [
              {
                text: JSON.stringify({
                  items: [
                    {
                      name: 'Cà chua',
                      category: 'Rau củ',
                      quantity: 3,
                      unit: 'quả',
                      confidence: 0.93,
                    },
                  ],
                }),
              },
            ],
          },
        },
      ],
    }),
    { status: 200 }
  );

function worker({
  verifyToken = async (token) => {
    if (token !== 'valid-token') throw new Error('Invalid');
    return 'test-uid';
  },
  fetcher = fakeGemini,
} = {}) {
  return createWorker({ verifyToken, fetcher });
}

test('Health endpoint hoạt động', async () => {
  const response = await worker().fetch(
    new Request('https://example.workers.dev/health'),
    env
  );

  assert.equal(response.status, 200);
});

test('Thiếu Firebase token bị từ chối', async () => {
  const response = await worker().fetch(
    new Request('https://example.workers.dev/recognize', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: '{}',
    }),
    env
  );

  assert.equal(response.status, 401);
});

test('Token không hợp lệ bị từ chối', async () => {
  const response = await worker().fetch(
    request('/recognize', { token: 'invalid' }),
    env
  );

  assert.equal(response.status, 401);
});

test('Nhận diện thực phẩm thành công', async () => {
  const response = await worker().fetch(
    request(),
    env
  );

  const result = await response.json();

  assert.equal(response.status, 200);
  assert.equal(result.items.length, 1);
  assert.equal(result.items[0].name, 'Cà chua');
  assert.equal(result.items[0].quantity, 3);
  assert.equal(result.items[0].expiryDate, null);
});

test('Từ chối định dạng ảnh không hỗ trợ', async () => {
  const response = await worker().fetch(
    request('/recognize', { mimeType: 'image/gif' }),
    env
  );

  assert.equal(response.status, 400);
});

test('Từ chối Base64 sai', async () => {
  const response = await worker().fetch(
    request('/recognize', { image: 'not-valid-***' }),
    env
  );

  assert.equal(response.status, 400);
});

test('Xử lý lỗi hạn mức Gemini 429', async () => {
  const response = await worker({
    fetcher: async () => new Response('{}', { status: 429 }),
  }).fetch(request(), env);

  assert.equal(response.status, 429);
});

test('Từ chối JSON Gemini sai cấu trúc', async () => {
  const response = await worker({
    fetcher: async () =>
      new Response(
        JSON.stringify({
          candidates: [
            {
              content: {
                parts: [{ text: '{"invalid":true}' }],
              },
            },
          ],
        }),
        { status: 200 }
      ),
  }).fetch(request(), env);

  assert.equal(response.status, 502);
});

test('Không gửi API key về Flutter', async () => {
  const response = await worker().fetch(request(), env);
  const body = await response.text();

  assert.equal(body.includes('test-key'), false);
});

test('So sánh hai ảnh thành công', async () => {
  const mockComparison = async () =>
    new Response(
      JSON.stringify({
        candidates: [{
          content: {
            parts: [{
              text: JSON.stringify({
                summary: 'Bề mặt có thay đổi màu sắc.',
                visibleChanges: ['Có vùng sẫm màu hơn'],
              }),
            }],
          },
        }],
      }),
      { status: 200 }
    );

  const response = await worker({
    fetcher: mockComparison,
  }).fetch(
    new Request('https://example.workers.dev/compare', {
      method: 'POST',
      headers: {
        authorization: 'Bearer valid-token',
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        beforeImageBase64: imageBase64,
        beforeMimeType: 'image/jpeg',
        afterImageBase64: imageBase64,
        afterMimeType: 'image/jpeg',
      }),
    }),
    env
  );

  const result = await response.json();

  assert.equal(response.status, 200);
  assert.equal(result.requiresHumanReview, true);
  assert.equal(result.visibleChanges.length, 1);
});

test('So sánh thiếu ảnh bị từ chối', async () => {
  const response = await worker().fetch(
    new Request('https://example.workers.dev/compare', {
      method: 'POST',
      headers: {
        authorization: 'Bearer valid-token',
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        beforeImageBase64: imageBase64,
        beforeMimeType: 'image/jpeg',
      }),
    }),
    env
  );

  assert.equal(response.status, 400);
});
