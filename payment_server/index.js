require('dotenv').config();
const fs = require('fs');
const crypto = require('crypto');
const dns = require('dns').promises;
const express = require('express');
const admin = require('firebase-admin');

// 1. Khởi tạo Firebase Admin SDK (đọc từ biến môi trường JSON hoặc file cục bộ)
function initFirebase() {
  if (admin.apps.length > 0) return admin.firestore();

  let serviceAccount = null;

  if (process.env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    serviceAccount = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT_JSON);
  } else if (process.env.FIREBASE_SERVICE_ACCOUNT_PATH) {
    const raw = fs.readFileSync(process.env.FIREBASE_SERVICE_ACCOUNT_PATH, 'utf8');
    serviceAccount = JSON.parse(raw);
  } else {
    throw new Error(
      'Thiếu FIREBASE_SERVICE_ACCOUNT_JSON hoặc FIREBASE_SERVICE_ACCOUNT_PATH.'
    );
  }

  admin.initializeApp({
    credential: admin.credential.cert(serviceAccount),
  });

  return admin.firestore();
}

const db = initFirebase();
const app = express();
app.use(express.json({ limit: '30mb' }));

// Health check cho Render / Uptime monitor
app.get('/health', (_req, res) => {
  res.status(200).json({
    ok: true,
    service: 'foodsave-sepay-webhook',
    timestamp: new Date().toISOString(),
  });
});

// Tách mã đơn FoodSave dạng FS + 6 chữ số (vd: FS482913) từ payload SePay
function extractOrderCode(payload) {
  const candidates = [payload.code, payload.content, payload.description];
  for (const text of candidates) {
    if (typeof text !== 'string') continue;
    const match = text.toUpperCase().match(/FS\d{6}/);
    if (match) return match[0];
  }
  return null;
}

// Endpoint nhận Webhook chính thức từ SePay (HTTP POST)
app.post('/sepay-webhook', async (req, res) => {
  try {
    // 1. Kiểm tra API Key bảo mật (header: Authorization: Apikey <KEY>)
    const expectedApiKey = process.env.SEPAY_WEBHOOK_API_KEY;
    if (expectedApiKey) {
      const authHeader = req.headers.authorization || '';
      const validHeader = `Apikey ${expectedApiKey}`;
      if (authHeader.trim() !== validHeader) {
        console.warn('[Webhook] Sai API Key từ IP:', req.ip);
        return res.status(401).json({ success: false, message: 'Unauthorized' });
      }
    }

    const payload = req.body || {};
    console.log('[Webhook] Nhận sự kiện SePay:', JSON.stringify(payload));

    // 2. Chỉ xử lý giao dịch tiền vào ("in")
    if (payload.transferType !== 'in') {
      return res.status(200).json({ success: true, ignored: 'not_incoming' });
    }

    // 3. Tách mã đơn hàng FSxxxxxx từ nội dung chuyển khoản
    const orderCode = extractOrderCode(payload);
    if (!orderCode) {
      return res.status(200).json({ success: true, ignored: 'no_order_code' });
    }

    // 4. Tìm đơn hàng trên Cloud Firestore
    const txRef = db.collection('payment_transactions').doc(orderCode);
    const txSnap = await txRef.get();
    if (!txSnap.exists) {
      console.log(`[Webhook] Không tìm thấy đơn hàng ${orderCode} trên Firestore.`);
      return res.status(200).json({ success: true, ignored: 'order_not_found' });
    }

    const order = txSnap.data();

    // 5. Chống xử lý trùng (Idempotency)
    if (order.status === 'PAID') {
      return res.status(200).json({ success: true, alreadyPaid: true });
    }

    // 6. Kiểm tra số tiền chuyển có đủ với giá gói không
    const paidAmount = Number(payload.transferAmount || 0);
    const expectedAmount = Number(order.amount || 0);
    if (paidAmount < expectedAmount) {
      console.warn(
        `[Webhook] Đơn ${orderCode} chuyển thiếu tiền: nhận ${paidAmount}, cần ${expectedAmount}`
      );
      await txRef.update({
        lastPaidAmount: paidAmount,
        note: `Chuyển thiếu tiền (${paidAmount}/${expectedAmount})`,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return res.status(200).json({ success: true, ignored: 'insufficient_amount' });
    }

    // 7. Tính ngày hết hạn gói Premium & số suất (cộng dồn nếu đang còn hạn Premium)
    const durationDays = order.plan === 'yearly' ? 365 : 30;
    const requestedTier = order.tier === 'family' ? 'family' : 'personal';
    const requestedSeats =
      requestedTier === 'family'
        ? Math.min(10, Math.max(2, Number(order.seats || 2)))
        : 1;

    let baseTimeMs = Date.now();
    let existingSharedUids = [];
    if (order.userId) {
      const existingUserSnap = await db.collection('users').doc(order.userId).get();
      const existingData = existingUserSnap.data() || {};
      const existingExpiry = existingData.premiumExpiryDate;
      if (existingExpiry && typeof existingExpiry.toMillis === 'function') {
        const existingMs = existingExpiry.toMillis();
        if (existingMs > baseTimeMs) {
          baseTimeMs = existingMs;
        }
      }
      if (Array.isArray(existingData.sharedPremiumUids)) {
        existingSharedUids = existingData.sharedPremiumUids.filter(
          (id) => typeof id === 'string' && id.length > 0
        );
      }
    }
    const expiryDate = new Date(baseTimeMs + durationDays * 24 * 60 * 60 * 1000);
    const expiryTimestamp = admin.firestore.Timestamp.fromDate(expiryDate);

    // Giữ tối đa (requestedSeats - 1) thành viên được cấp suất, thu hồi phần dư nếu hạ gói
    const maxShareCount = Math.max(0, requestedSeats - 1);
    const keptSharedUids = existingSharedUids.slice(0, maxShareCount);
    const revokedSharedUids = existingSharedUids.slice(maxShareCount);

    // 8. Cập nhật đồng thời (atomic batch) cho đơn hàng + User + Các suất đang chia sẻ
    const batch = db.batch();

    batch.update(txRef, {
      status: 'PAID',
      paidAmount,
      sepayTransactionId: payload.id ?? null,
      referenceCode: payload.referenceCode ?? null,
      gateway: payload.gateway ?? 'TPBank',
      transactionDate: payload.transactionDate ?? null,
      paidAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    if (order.userId) {
      const userRef = db.collection('users').doc(order.userId);
      batch.set(
        userRef,
        {
          isPremium: true,
          premiumTier: requestedTier,
          premiumPlan: order.plan || 'monthly',
          premiumSeats: requestedSeats,
          sharedPremiumUids: keptSharedUids,
          premiumExpiryDate: expiryTimestamp,
          premiumUpdatedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
        { merge: true }
      );

      // Gia hạn hạn sử dụng cho các thành viên đang giữ suất hợp lệ
      for (const recipientUid of keptSharedUids) {
        batch.set(
          db.collection('users').doc(recipientUid),
          {
            grantedPremiumByUid: order.userId,
            grantedPremiumExpiryDate: expiryTimestamp,
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
      }

      // Thu hồi suất vượt quá nếu người dùng hạ số suất xuống thấp hơn trước
      for (const revokedUid of revokedSharedUids) {
        batch.set(
          db.collection('users').doc(revokedUid),
          {
            grantedPremiumByUid: admin.firestore.FieldValue.delete(),
            grantedPremiumFamilyId: admin.firestore.FieldValue.delete(),
            grantedPremiumExpiryDate: admin.firestore.FieldValue.delete(),
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
      }
    }

    await batch.commit();
    console.log(
      `[Webhook] Đã kích hoạt FoodSave Premium (${requestedTier}, ${requestedSeats} suất) thành công cho đơn ${orderCode} (User: ${order.userId})`
    );

    return res.status(200).json({
      success: true,
      orderCode,
      upgraded: true,
    });
  } catch (err) {
    console.error('[Webhook] Lỗi xử lý:', err);
    return res.status(500).json({ success: false, error: 'Internal Server Error' });
  }
});

// ============================================================================
// ĐỔI EMAIL BẰNG MÃ OTP 6 SỐ GỬI VỀ GMAIL CŨ (GOOGLE APPS SCRIPT + FIREBASE ADMIN)
// ============================================================================

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
const OTP_TTL_MS = 5 * 60 * 1000; // 5 phút
const OTP_RESEND_COOLDOWN_MS = 45 * 1000; // 45 giây
const OTP_MAX_ATTEMPTS = 5;

function hashOtp(uid, otp) {
  return crypto
    .createHash('sha256')
    .update(`${uid}:${String(otp).trim()}`)
    .digest('hex');
}

async function verifyFirebaseBearer(req) {
  const authHeader = req.headers.authorization || '';
  if (!authHeader.startsWith('Bearer ')) {
    throw new Error('UNAUTHENTICATED');
  }
  const idToken = authHeader.slice('Bearer '.length).trim();
  if (!idToken) {
    throw new Error('UNAUTHENTICATED');
  }
  return admin.auth().verifyIdToken(idToken);
}

async function hasValidMailDomain(email) {
  const domain = email.split('@')[1]?.trim().toLowerCase();
  if (!domain) return false;
  try {
    const records = await dns.resolveMx(domain);
    return Array.isArray(records) && records.length > 0;
  } catch (_) {
    return false;
  }
}

async function sendOtpEmailViaAppsScript({ to, otp, newEmail }) {
  const scriptUrl = process.env.GOOGLE_APPS_SCRIPT_MAIL_URL;
  const secret = process.env.OTP_MAIL_SECRET || '';
  if (!scriptUrl) {
    throw new Error('MISSING_MAIL_SCRIPT_URL');
  }

  const subject = `[FoodSave] Mã xác nhận đổi email: ${otp}`;
  const html = `
    <div style="font-family: Arial, sans-serif; max-width: 480px; margin: 0 auto; padding: 24px; border: 1px solid #e5e7eb; border-radius: 16px;">
      <h2 style="color: #1F6E43; margin-top: 0;">FoodSave — Xác nhận đổi địa chỉ email</h2>
      <p style="color: #374151; font-size: 14px; line-height: 1.5;">
        Tài khoản FoodSave của bạn vừa yêu cầu đổi email đăng nhập sang:
        <strong>${newEmail}</strong>
      </p>
      <p style="color: #374151; font-size: 14px;">Nhập mã OTP 6 số dưới đây vào ứng dụng để hoàn tất:</p>
      <div style="background: #F0F9F4; border: 1px dashed #1F6E43; border-radius: 12px; padding: 16px; text-align: center; margin: 18px 0;">
        <span style="font-size: 32px; font-weight: bold; letter-spacing: 8px; color: #1F6E43;">${otp}</span>
      </div>
      <p style="color: #6B7280; font-size: 12px; line-height: 1.5;">
        Mã có hiệu lực trong <strong>5 phút</strong>. Nếu bạn không thực hiện yêu cầu này, hãy bỏ qua email và đổi mật khẩu tài khoản ngay.
      </p>
    </div>
  `;

  const response = await fetch(scriptUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    redirect: 'follow',
    body: JSON.stringify({ secret, to, subject, html }),
  });

  const text = await response.text();
  if (!response.ok) {
    throw new Error(`MAIL_HTTP_${response.status}: ${text.slice(0, 200)}`);
  }

  try {
    const parsed = JSON.parse(text);
    if (parsed && parsed.ok === false) {
      throw new Error(parsed.error || 'MAIL_REJECTED');
    }
  } catch (e) {
    if (e instanceof Error && e.message === 'MAIL_REJECTED') throw e;
    if (e instanceof Error && e.message === 'Unauthorized') throw e;
  }
}

// Bước 1: Kiểm tra email mới hợp lệ + DNS MX + chưa trùng Firebase -> Gửi OTP 6 số về Gmail CŨ
app.post('/email-change/request-otp', async (req, res) => {
  try {
    const decoded = await verifyFirebaseBearer(req);
    const uid = decoded.uid;

    const userRecord = await admin.auth().getUser(uid);
    const oldEmail = (userRecord.email || '').trim().toLowerCase();
    if (!oldEmail) {
      return res.status(400).json({
        success: false,
        message: 'Tài khoản hiện chưa liên kết email để nhận mã xác nhận.',
      });
    }

    const newEmail = String(req.body?.newEmail || '').trim().toLowerCase();
    if (!EMAIL_REGEX.test(newEmail)) {
      return res.status(400).json({
        success: false,
        message: 'Địa chỉ email mới không đúng định dạng.',
      });
    }

    if (newEmail === oldEmail) {
      return res.status(400).json({
        success: false,
        message: 'Email mới không được trùng với email hiện tại.',
      });
    }

    // Kiểm tra tên miền email có tồn tại bản ghi nhận thư (DNS MX) không
    const domainExists = await hasValidMailDomain(newEmail);
    if (!domainExists) {
      return res.status(400).json({
        success: false,
        message: 'Tên miền email không tồn tại hoặc không thể nhận thư. Vui lòng kiểm tra lại.',
      });
    }

    // Kiểm tra email mới đã được đăng ký cho tài khoản FoodSave khác chưa
    try {
      const existing = await admin.auth().getUserByEmail(newEmail);
      if (existing && existing.uid !== uid) {
        return res.status(409).json({
          success: false,
          message: 'Địa chỉ email này đã được sử dụng cho một tài khoản FoodSave khác.',
        });
      }
    } catch (lookupErr) {
      if (lookupErr?.code !== 'auth/user-not-found') {
        throw lookupErr;
      }
    }

    // Chống spam gửi liên tục trong 45 giây
    const otpRef = db.collection('email_change_otps').doc(uid);
    const prevSnap = await otpRef.get();
    if (prevSnap.exists) {
      const lastSentMs = Number(prevSnap.data()?.sentAtMs || 0);
      const elapsed = Date.now() - lastSentMs;
      if (elapsed < OTP_RESEND_COOLDOWN_MS) {
        const waitSec = Math.ceil((OTP_RESEND_COOLDOWN_MS - elapsed) / 1000);
        return res.status(429).json({
          success: false,
          message: `Vui lòng đợi ${waitSec} giây trước khi gửi lại mã OTP.`,
        });
      }
    }

    const otp = String(crypto.randomInt(100000, 1000000));
    const nowMs = Date.now();

    await sendOtpEmailViaAppsScript({
      to: oldEmail,
      otp,
      newEmail,
    });

    await otpRef.set({
      uid,
      oldEmail,
      newEmail,
      otpHash: hashOtp(uid, otp),
      attempts: 0,
      sentAtMs: nowMs,
      expiresAtMs: nowMs + OTP_TTL_MS,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    console.log(`[EmailOTP] Đã gửi OTP tới ${oldEmail} cho yêu cầu đổi sang ${newEmail}`);
    return res.status(200).json({
      success: true,
      sentTo: oldEmail,
      expiresInSeconds: 300,
    });
  } catch (err) {
    if (err?.message === 'UNAUTHENTICATED') {
      return res.status(401).json({
        success: false,
        message: 'Phiên đăng nhập không hợp lệ. Vui lòng đăng nhập lại.',
      });
    }
    if (err?.message === 'MISSING_MAIL_SCRIPT_URL') {
      return res.status(503).json({
        success: false,
        message: 'Máy chủ chưa cấu hình GOOGLE_APPS_SCRIPT_MAIL_URL để gửi mã OTP.',
      });
    }
    console.error('[EmailOTP] Lỗi gửi OTP:', err);
    return res.status(500).json({
      success: false,
      message: 'Không thể gửi mã OTP lúc này. Vui lòng thử lại sau.',
    });
  }
});

// Bước 2: Xác thực OTP 6 số -> Đổi email ngay lập tức trên Firebase Auth & Firestore
app.post('/email-change/verify-otp', async (req, res) => {
  try {
    const decoded = await verifyFirebaseBearer(req);
    const uid = decoded.uid;
    const otpInput = String(req.body?.otp || '').trim();

    if (!/^\d{6}$/.test(otpInput)) {
      return res.status(400).json({
        success: false,
        message: 'Mã OTP phải gồm đúng 6 chữ số.',
      });
    }

    const otpRef = db.collection('email_change_otps').doc(uid);
    const otpSnap = await otpRef.get();
    if (!otpSnap.exists) {
      return res.status(400).json({
        success: false,
        message: 'Không tìm thấy yêu cầu đổi email. Vui lòng gửi lại mã OTP.',
      });
    }

    const record = otpSnap.data() || {};
    if (Date.now() > Number(record.expiresAtMs || 0)) {
      await otpRef.delete();
      return res.status(400).json({
        success: false,
        message: 'Mã OTP đã hết hạn (5 phút). Vui lòng gửi lại mã mới.',
      });
    }

    const attempts = Number(record.attempts || 0);
    if (attempts >= OTP_MAX_ATTEMPTS) {
      await otpRef.delete();
      return res.status(400).json({
        success: false,
        message: 'Bạn đã nhập sai quá 5 lần. Vui lòng yêu cầu mã OTP mới.',
      });
    }

    if (hashOtp(uid, otpInput) !== record.otpHash) {
      const nextAttempts = attempts + 1;
      await otpRef.update({ attempts: nextAttempts });
      const remaining = OTP_MAX_ATTEMPTS - nextAttempts;
      return res.status(400).json({
        success: false,
        message:
          remaining > 0
            ? `Mã OTP không đúng (còn ${remaining} lần thử).`
            : 'Bạn đã nhập sai quá số lần cho phép. Vui lòng gửi lại mã mới.',
      });
    }

    const newEmail = String(record.newEmail || '').trim().toLowerCase();
    if (!EMAIL_REGEX.test(newEmail)) {
      return res.status(400).json({
        success: false,
        message: 'Email mới không hợp lệ.',
      });
    }

    // Đổi email ngay lập tức trên Firebase Authentication bằng Admin SDK
    await admin.auth().updateUser(uid, {
      email: newEmail,
      emailVerified: true,
    });

    // Đồng bộ email mới ngay lập tức trên Firestore users/{uid} và các nhóm gia đình
    try {
      const batch = db.batch();
      batch.set(
        db.collection('users').doc(uid),
        {
          email: newEmail,
          pendingEmail: admin.firestore.FieldValue.delete(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
        { merge: true }
      );

      const myGroups = await db
        .collection('families')
        .where('memberIds', 'array-contains', uid)
        .get();
      for (const famDoc of myGroups.docs) {
        batch.set(
          famDoc.ref.collection('members').doc(uid),
          { email: newEmail },
          { merge: true }
        );
      }

      batch.delete(otpRef);
      await batch.commit();
    } catch (syncErr) {
      console.error('[EmailOTP] Đã đổi Auth thành công nhưng đồng bộ Firestore gặp lỗi:', syncErr);
      try {
        await otpRef.delete();
      } catch (_) {}
    }

    console.log(`[EmailOTP] Đã đổi email ngay lập tức cho ${uid} -> ${newEmail}`);
    return res.status(200).json({
      success: true,
      newEmail,
    });
  } catch (err) {
    if (err?.message === 'UNAUTHENTICATED') {
      return res.status(401).json({
        success: false,
        message: 'Phiên đăng nhập không hợp lệ. Vui lòng đăng nhập lại.',
      });
    }
    if (err?.code === 'auth/email-already-exists') {
      return res.status(409).json({
        success: false,
        message: 'Địa chỉ email này đã được sử dụng cho tài khoản khác.',
      });
    }
    console.error('[EmailOTP] Lỗi xác thực OTP:', err);
    return res.status(500).json({
      success: false,
      message: 'Không thể hoàn tất đổi email lúc này. Vui lòng thử lại.',
    });
  }
});

// ============================================================================
// TÌM ẢNH MÓN ĂN ĐỘNG QUA UNSPLASH / PEXELS API (Cho Món AI Gemini - Màn 07 & 08)
// ============================================================================
const recipeImageCache = new Map();
const IMAGE_CACHE_TTL_MS = 30 * 60 * 1000; // 30 phút

function getCachedPhotos(cacheKey) {
  const entry = recipeImageCache.get(cacheKey);
  if (!entry) return null;
  if (Date.now() > entry.expiresAt) {
    recipeImageCache.delete(cacheKey);
    return null;
  }
  return entry.photos;
}

function setCachedPhotos(cacheKey, photos) {
  if (recipeImageCache.size >= 200) {
    const oldestKey = recipeImageCache.keys().next().value;
    if (oldestKey) recipeImageCache.delete(oldestKey);
  }
  recipeImageCache.set(cacheKey, {
    photos,
    expiresAt: Date.now() + IMAGE_CACHE_TTL_MS,
  });
}

async function searchUnsplashPhotos(query, accessKey) {
  const searchUrl =
    'https://api.unsplash.com/search/photos' +
    `?query=${encodeURIComponent(query)}` +
    '&per_page=8&orientation=landscape&content_filter=high';

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 5000);
  try {
    const apiRes = await fetch(searchUrl, {
      headers: {
        Authorization: `Client-ID ${accessKey}`,
        'Accept-Version': 'v1',
      },
      signal: controller.signal,
    });

    if (!apiRes.ok) {
      console.warn(`[RecipeImage] Unsplash trả HTTP ${apiRes.status} cho "${query}"`);
      return [];
    }

    const data = await apiRes.json();
    return (Array.isArray(data.results) ? data.results : [])
      .map((p) => ({
        url: p?.urls?.regular || p?.urls?.small || '',
        photographer: p?.user?.name || '',
        source: 'unsplash',
      }))
      .filter((p) => p.url);
  } finally {
    clearTimeout(timer);
  }
}

async function searchPexelsPhotos(query, pexelsKey) {
  const searchUrl =
    'https://api.pexels.com/v1/search' +
    `?query=${encodeURIComponent(query)}` +
    '&per_page=8&orientation=landscape';

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 5000);
  try {
    const apiRes = await fetch(searchUrl, {
      headers: { Authorization: pexelsKey },
      signal: controller.signal,
    });

    if (!apiRes.ok) {
      console.warn(`[RecipeImage] Pexels trả HTTP ${apiRes.status} cho "${query}"`);
      return [];
    }

    const data = await apiRes.json();
    return (Array.isArray(data.photos) ? data.photos : [])
      .map((p) => ({
        url: p?.src?.large || p?.src?.medium || '',
        photographer: p?.photographer || '',
        source: 'pexels',
      }))
      .filter((p) => p.url);
  } finally {
    clearTimeout(timer);
  }
}

app.get('/api/recipe-image', async (req, res) => {
  try {
    const unsplashKey = (process.env.UNSPLASH_ACCESS_KEY || '').trim();
    const pexelsKey = (process.env.PEXELS_API_KEY || '').trim();
    if (!unsplashKey && !pexelsKey) {
      return res.status(200).json({
        ok: false,
        reason: 'not_configured',
        imageUrl: null,
      });
    }

    const rawQuery = String(req.query.q || '').trim().slice(0, 100);
    if (!rawQuery) {
      return res.status(400).json({
        ok: false,
        message: 'Thiếu tham số truy vấn q.',
      });
    }

    const excludeSet = new Set(
      String(req.query.exclude || '')
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean)
    );

    const normalizedQuery = rawQuery.toLowerCase();
    let photos = getCachedPhotos(normalizedQuery);

    if (!photos) {
      if (unsplashKey) {
        photos = await searchUnsplashPhotos(rawQuery, unsplashKey);
      }
      if ((!photos || photos.length === 0) && pexelsKey) {
        photos = await searchPexelsPhotos(rawQuery, pexelsKey);
      }
      if (photos && photos.length > 0) {
        setCachedPhotos(normalizedQuery, photos);
      }
    }

    if (!photos || photos.length === 0) {
      return res.status(200).json({
        ok: false,
        reason: 'no_results',
        imageUrl: null,
      });
    }

    // Ưu tiên chọn ảnh chưa dùng gần đây để tránh trùng lặp giữa các món AI
    const freshPhotos = photos.filter((p) => !excludeSet.has(p.url));
    const pool = freshPhotos.length > 0 ? freshPhotos : photos;
    const picked = pool[Math.floor(Math.random() * Math.min(pool.length, 5))];

    return res.status(200).json({
      ok: true,
      imageUrl: picked.url,
      source: picked.source || 'unsplash',
      photographer: picked.photographer,
    });
  } catch (err) {
    console.warn('[RecipeImage] Lỗi tìm ảnh động:', err?.message || err);
    return res.status(200).json({
      ok: false,
      reason: 'fetch_error',
      imageUrl: null,
    });
  }
});

// ============================================================================
// AI NHẬN DIỆN & SO SÁNH TÌNH TRẠNG THỰC PHẨM (Màn 06 - Thành viên 2)
// Đặt trên Render (US/Singapore) để không bị Google Gemini chặn khu vực như Edge HKG
// ============================================================================
const SUPPORTED_AI_MIMES = new Set(['image/jpeg', 'image/png', 'image/webp']);
const MAX_AI_IMAGE_BYTES = 10 * 1024 * 1024; // 10 MB

function validateAiImage(imageBase64, mimeType) {
  if (!SUPPORTED_AI_MIMES.has(mimeType)) {
    throw new Error('Định dạng ảnh không được hỗ trợ.');
  }
  if (
    typeof imageBase64 !== 'string' ||
    imageBase64.length === 0 ||
    imageBase64.length > 14_000_000 ||
    !/^[A-Za-z0-9+/]*={0,2}$/.test(imageBase64) ||
    imageBase64.length % 4 !== 0
  ) {
    throw new Error('Dữ liệu ảnh Base64 không hợp lệ.');
  }
  const padding = imageBase64.endsWith('==')
    ? 2
    : imageBase64.endsWith('=')
      ? 1
      : 0;
  const decodedSize = (imageBase64.length / 4) * 3 - padding;
  if (decodedSize > MAX_AI_IMAGE_BYTES) {
    throw new Error('Ảnh vượt quá 10 MB.');
  }
  return { imageBase64, mimeType };
}

function parseJsonFromGeminiText(rawText) {
  const cleaned = String(rawText || '')
    .trim()
    .replace(/^```(?:json)?\s*/i, '')
    .replace(/\s*```$/i, '')
    .trim();
  try {
    return JSON.parse(cleaned);
  } catch (_) {
    const start = cleaned.indexOf('{');
    const end = cleaned.lastIndexOf('}');
    if (start !== -1 && end > start) {
      return JSON.parse(cleaned.slice(start, end + 1));
    }
    throw new Error('Không tìm thấy JSON hợp lệ trong phản hồi AI.');
  }
}

function normalizeRecognizedItems(data) {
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

async function callGeminiVisionParts(parts, apiKey, responseSchema = null) {
  const preferredModel = (process.env.GEMINI_MODEL || 'gemini-3.5-flash-lite').trim();
  const models = Array.from(
    new Set([
      preferredModel,
      'gemini-3.5-flash-lite',
      'gemini-3.8-flash',
      'gemini-3.6-flash',
      'gemini-3-flash-preview',
    ])
  );

  const errors = [];

  for (const model of models) {
    const url =
      'https://generativelanguage.googleapis.com/v1beta/models/' +
      encodeURIComponent(model) +
      ':generateContent';

    const generationConfig = {
      responseMimeType: 'application/json',
      ...(responseSchema ? { responseSchema } : {}),
    };

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 35000);
    try {
      const response = await fetch(url, {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'x-goog-api-key': apiKey,
        },
        body: JSON.stringify({
          contents: [{ role: 'user', parts }],
          generationConfig,
        }),
        signal: controller.signal,
      });

      if (response.status === 429) {
        return { ok: false, status: 429, error: 'Gemini đã vượt giới hạn sử dụng.' };
      }

      if (!response.ok) {
        let errMessage = `HTTP ${response.status}`;
        try {
          const errJson = await response.json();
          const gErr = errJson?.error;
          if (gErr) {
            errMessage = `${gErr.code || response.status} ${gErr.status || ''}: ${String(gErr.message || '').slice(0, 180)}`.trim();
          }
        } catch (_) {}
        console.error(`[FoodAI] Model ${model} lỗi:`, errMessage);
        errors.push(`[${model}] ${errMessage}`);
        continue;
      }

      const data = await response.json();
      const rawParts = data?.candidates?.[0]?.content?.parts || [];
      const answerParts = rawParts.filter(
        (p) => !p.thought && typeof p.text === 'string' && p.text.trim().length > 0
      );
      const text = (answerParts.length > 0 ? answerParts : rawParts)
        .map((part) => (typeof part.text === 'string' ? part.text : ''))
        .join('')
        .trim();

      if (!text) {
        console.warn(`[FoodAI] Model ${model} trả về nội dung rỗng.`);
        errors.push(`[${model}] Empty candidates`);
        continue;
      }

      return { ok: true, status: 200, text, model };
    } catch (err) {
      const msg = err?.message || String(err);
      console.error(`[FoodAI] Model ${model} exception:`, msg);
      errors.push(`[${model}] ${msg}`);
    } finally {
      clearTimeout(timer);
    }
  }

  return {
    ok: false,
    status: 502,
    error: errors.length > 0
      ? `Gemini lỗi (${errors.slice(0, 2).join(' | ')})`
      : 'Backend AI đang gặp sự cố.',
  };
}

// Endpoint chẩn đoán nhanh danh sách model Gemini khả dụng với GEMINI_API_KEY (không lộ key)
app.get('/api/ai-diag', async (_req, res) => {
  const geminiKey = (process.env.GEMINI_API_KEY || '').trim();
  if (!geminiKey) {
    return res.status(200).json({ ok: false, reason: 'missing_GEMINI_API_KEY' });
  }
  try {
    const r = await fetch(
      'https://generativelanguage.googleapis.com/v1beta/models?pageSize=40',
      { headers: { 'x-goog-api-key': geminiKey } }
    );
    const body = await r.json();
    if (!r.ok) {
      return res.status(200).json({
        ok: false,
        httpStatus: r.status,
        googleError: body?.error?.message || 'Unknown error',
        googleStatus: body?.error?.status || null,
      });
    }
    const models = (Array.isArray(body.models) ? body.models : [])
      .map((m) => String(m?.name || '').replace(/^models\//, ''))
      .filter((name) => name.includes('flash'));
    return res.status(200).json({
      ok: true,
      httpStatus: r.status,
      keyPrefix: geminiKey.slice(0, 4),
      flashModels: models,
    });
  } catch (err) {
    return res.status(200).json({ ok: false, error: err?.message || String(err) });
  }
});

app.post('/recognize', async (req, res) => {
  try {
    await verifyFirebaseBearer(req);
  } catch (_) {
    return res.status(401).json({ error: 'Firebase ID token không hợp lệ.' });
  }

  const geminiKey = (process.env.GEMINI_API_KEY || '').trim();
  if (!geminiKey) {
    console.error('[FoodAI] Thiếu biến môi trường GEMINI_API_KEY trên Render.');
    return res.status(502).json({
      error: 'Server chưa cấu hình GEMINI_API_KEY.',
    });
  }

  let validated;
  try {
    validated = validateAiImage(req.body?.imageBase64, req.body?.mimeType);
  } catch (err) {
    return res.status(400).json({ error: err?.message || 'Ảnh gửi lên không hợp lệ.' });
  }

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

  const recognizeSchema = {
    type: 'OBJECT',
    properties: {
      items: {
        type: 'ARRAY',
        items: {
          type: 'OBJECT',
          properties: {
            name: { type: 'STRING' },
            category: { type: 'STRING' },
            quantity: { type: 'NUMBER', nullable: true },
            unit: { type: 'STRING', nullable: true },
            confidence: { type: 'NUMBER', nullable: true },
          },
          required: ['name', 'category'],
        },
      },
    },
    required: ['items'],
  };

  const result = await callGeminiVisionParts(
    [
      { text: prompt },
      {
        inline_data: {
          mime_type: validated.mimeType,
          data: validated.imageBase64,
        },
      },
    ],
    geminiKey,
    recognizeSchema
  );

  if (!result.ok) {
    return res.status(result.status).json({ error: result.error });
  }

  try {
    const parsed = parseJsonFromGeminiText(result.text);
    const items = normalizeRecognizedItems(parsed);
    return res.status(200).json({ items });
  } catch (err) {
    console.error('[FoodAI] Lỗi parse JSON /recognize:', err?.message || err);
    return res.status(502).json({ error: 'Gemini trả về cấu trúc không hợp lệ.' });
  }
});

app.post('/compare', async (req, res) => {
  try {
    await verifyFirebaseBearer(req);
  } catch (_) {
    return res.status(401).json({ error: 'Firebase ID token không hợp lệ.' });
  }

  const geminiKey = (process.env.GEMINI_API_KEY || '').trim();
  if (!geminiKey) {
    console.error('[FoodAI] Thiếu biến môi trường GEMINI_API_KEY trên Render.');
    return res.status(502).json({
      error: 'Server chưa cấu hình GEMINI_API_KEY.',
    });
  }

  let before;
  let after;
  try {
    before = validateAiImage(
      req.body?.beforeImageBase64,
      req.body?.beforeMimeType
    );
    after = validateAiImage(
      req.body?.afterImageBase64,
      req.body?.afterMimeType
    );
  } catch (err) {
    return res.status(400).json({ error: err?.message || 'Hai ảnh gửi lên không hợp lệ.' });
  }

  const prompt = `
Bạn là trợ lý AI FoodSave, hỗ trợ đánh giá
tình trạng thực phẩm, bảo quản và giảm lãng phí.

Ảnh 1: Tình trạng ban đầu.
Ảnh 2: Tình trạng hiện tại.

NHIỆM VỤ:
- Xác định loại thực phẩm.
- Đánh giá sự thay đổi chất lượng cảm quan.
- Quan sát màu sắc, bề mặt, dấu hiệu hư hỏng.
- Khuyến nghị sử dụng và bảo quản phù hợp.

PHÂN LOẠI TÌNH TRẠNG:
1. Chưa thấy dấu hiệu xuống cấp rõ rệt.
2. Có dấu hiệu giảm chất lượng cảm quan.
3. Có dấu hiệu hư hỏng đáng lo ngại.
4. Không đủ dữ liệu để đánh giá.

KHUYẾN NGHỊ SỬ DỤNG:
- Chưa thấy hư hỏng: ưu tiên sử dụng sớm
  nếu hạn dùng và điều kiện bảo quản phù hợp.
- Có dấu hiệu xuống cấp hoặc chưa rõ:
  kiểm tra thực tế trước khi sử dụng.
- Có dấu hiệu hư hỏng rõ rệt:
  không khuyến nghị sử dụng, nên loại bỏ.
- Không đủ dữ liệu: chưa thể khuyến nghị
  sử dụng, cần kiểm tra thêm.

QUY TẮC:
- Tập trung vào tình trạng thực phẩm.
- Bỏ qua bàn tay, phông nền và bố cục.
- Không mặc định hai ảnh là cùng mẫu vật.
- Nếu khác loại thực phẩm hoặc khó đối chiếu,
  phải nêu rõ giới hạn đánh giá.
- Không suy đoán mùi, vi khuẩn hoặc độ mềm.
- Không tự dự đoán hạn sử dụng.
- Không đưa ra phần trăm độ tươi.
- Không khẳng định thực phẩm an toàn để ăn.
- Không đề nghị nếm thử thực phẩm nghi hỏng.
- Không bịa đặt hoặc lặp lại nhận xét.
- Khuyến nghị phù hợp từng loại thực phẩm.

ĐỊNH DẠNG:
Chỉ trả về JSON hợp lệ:

{
  "summary": "Tên thực phẩm và đánh giá tình trạng.",
  "visibleChanges": [
    "Màu sắc: Nhận xét ngắn.",
    "Bề mặt: Nhận xét ngắn.",
    "Sử dụng: Khuyến nghị cụ thể.",
    "Bảo quản: Hướng xử lý phù hợp."
  ]
}

YÊU CẦU BẮT BUỘC:
- summary tối đa 25 từ.
- Mỗi nhận xét tối đa 20 từ.
- Luôn có khuyến nghị sử dụng và bảo quản.
- Thêm giới hạn đánh giá nếu cần.
- Tổng nội dung tối đa 120 từ.
- Nếu thực phẩm nghi hỏng, không khuyến nghị
  bảo quản để tiếp tục sử dụng.
- Tiếng Việt tự nhiên, ngắn gọn, dễ hiểu.
- Không Markdown hoặc ký hiệu trang trí.
`;

  const compareSchema = {
    type: 'OBJECT',
    properties: {
      summary: { type: 'STRING' },
      visibleChanges: {
        type: 'ARRAY',
        items: { type: 'STRING' },
      },
    },
    required: ['summary', 'visibleChanges'],
  };

  const result = await callGeminiVisionParts(
    [
      { text: prompt },
      {
        inline_data: {
          mime_type: before.mimeType,
          data: before.imageBase64,
        },
      },
      {
        inline_data: {
          mime_type: after.mimeType,
          data: after.imageBase64,
        },
      },
    ],
    geminiKey,
    compareSchema
  );

  if (!result.ok) {
    return res.status(result.status).json({ error: result.error });
  }

  try {
    const parsed = parseJsonFromGeminiText(result.text);
    if (
      typeof parsed.summary !== 'string' ||
      !Array.isArray(parsed.visibleChanges)
    ) {
      throw new Error('Invalid comparison response');
    }

    return res.status(200).json({
      summary: parsed.summary.slice(0, 1000),
      visibleChanges: parsed.visibleChanges
        .filter((x) => typeof x === 'string')
        .slice(0, 8)
        .map((x) => x.slice(0, 250)),
      requiresHumanReview: true,
      warning:
        'Kết quả AI chỉ mang tính tham khảo. ' +
        'Không thể xác định an toàn thực phẩm chỉ từ ảnh.',
    });
  } catch (err) {
    console.error('[FoodAI] Lỗi parse JSON /compare:', err?.message || err);
    return res.status(502).json({
      error: 'Gemini trả về dữ liệu so sánh không hợp lệ.',
    });
  }
});

// ============================================================================
// AI CHEF GỢI Ý MÓN ĂN THẬT QUA GOOGLE GEMINI (Màn 07 & 08 - Thành viên 3)
// Chạy qua Render server để bảo mật GEMINI_API_KEY & không bị lỗi khu vực
// ============================================================================
app.post('/api/generate-recipe', async (req, res) => {
  const geminiKey = (process.env.GEMINI_API_KEY || '').trim();
  if (!geminiKey) {
    console.error('[RecipeAI] Thiếu biến môi trường GEMINI_API_KEY trên Render.');
    return res.status(502).json({
      ok: false,
      error: 'Server chưa cấu hình GEMINI_API_KEY.',
    });
  }

  const rawFoods = Array.isArray(req.body?.foods) ? req.body.foods : [];
  const preference = String(req.body?.preference || '').trim().slice(0, 120);
  const excludeUrls = Array.isArray(req.body?.excludeImageUrls)
    ? req.body.excludeImageUrls.map((u) => String(u).trim()).filter(Boolean)
    : [];

  if (rawFoods.length === 0) {
    return res.status(400).json({
      ok: false,
      error: 'Cần chọn ít nhất 1 nguyên liệu từ tủ lạnh.',
    });
  }

  const availableIngredients = rawFoods
    .slice(0, 20)
    .map((f) => {
      const name = String(f?.name || '').trim().slice(0, 80);
      const qty = f?.quantity ?? 1;
      const unit = String(f?.unit || '').trim().slice(0, 20);
      const expiring = f?.isExpiringSoon ? ' (⚠️ CẬN DATE - CẦN ƯU TIÊN NẤU)' : '';
      return `- ${name}: ${qty} ${unit}${expiring}`;
    })
    .join('\n');

  const styleText = preference
    ? `Phong cách món ăn mong muốn: ${preference}.`
    : 'Phong cách món ăn: Đậm đà, thơm ngon, chuẩn cơm nhà Việt Nam.';

  const prompt = `
Bạn là chuyên gia ẩm thực và đầu bếp Việt Nam tài năng của ứng dụng FoodSave - Ứng dụng quản lý thực phẩm và gợi ý món ăn chống lãng phí.
Dưới đây là danh sách thực phẩm người dùng ĐÃ TỰ TAY CHỌN từ tủ lạnh:
${availableIngredients}

${styleText}

RÀNG BUỘC BẮT BUỘC (QUAN TRỌNG NHẤT):
1. Món ăn tạo ra BẮT BUỘC PHẢI DÙNG CÁC NGUYÊN LIỆU ĐÃ CHỌN Ở TRÊN LÀM NGUYÊN LIỆU CHÍNH. Tuyệt đối không được bỏ sót nguyên liệu đã chọn hay tạo ra món ăn không cần đến nguyên liệu đó!
2. Phối hợp linh hoạt và thông minh giữa nguyên liệu đã chọn và phong cách mong muốn:
   - Nếu nguyên liệu là trái cây (ví dụ Táo, Chuối, Xoài, Cam...) hãy tạo món phù hợp thật sự với trái cây đó (vd: Táo áp chảo mật ong quế, Salad táo sữa chua, Bánh táo...) chứ tuyệt đối không bịa sang bí đỏ hay thịt cá không liên quan.
   - Nếu món ăn cần thêm gia vị hoặc nguyên liệu phụ chưa có trong danh sách đã chọn, đánh dấu "isAvailable": false cho nguyên liệu đó.

YÊU CẦU ĐỊNH DẠNG: Chỉ trả về ĐÚNG JSON thuần theo cấu trúc sau:
{
  "title": "Tên món ăn tiếng Việt hấp dẫn",
  "imageQuery": "Short English dish name 2-5 words for Unsplash photo search (e.g. caramelized cinnamon apples, tomato egg stir fry)",
  "description": "Mô tả ngắn gọn 2 câu về hương vị món ăn và lý do tận dụng nguyên liệu trong tủ.",
  "cookTimeMinutes": 20,
  "difficulty": "Dễ",
  "servings": 2,
  "priorityTag": "✨ Sinh bởi AI Gemini",
  "tags": ["Tất cả", "Nấu nhanh", "Ưu tiên nấu trước"],
  "ingredients": [
    {
      "name": "Tên nguyên liệu",
      "amount": "định lượng cụ thể",
      "isAvailable": true,
      "isExpiringSoon": true
    }
  ],
  "steps": [
    "Bước 1: ...",
    "Bước 2: ...",
    "Bước 3: ..."
  ]
}
`;

  const recipeSchema = {
    type: 'OBJECT',
    properties: {
      title: { type: 'STRING' },
      imageQuery: { type: 'STRING' },
      description: { type: 'STRING' },
      cookTimeMinutes: { type: 'INTEGER' },
      difficulty: { type: 'STRING' },
      servings: { type: 'INTEGER' },
      priorityTag: { type: 'STRING' },
      tags: { type: 'ARRAY', items: { type: 'STRING' } },
      ingredients: {
        type: 'ARRAY',
        items: {
          type: 'OBJECT',
          properties: {
            name: { type: 'STRING' },
            amount: { type: 'STRING' },
            isAvailable: { type: 'BOOLEAN' },
            isExpiringSoon: { type: 'BOOLEAN' },
          },
          required: ['name', 'amount', 'isAvailable', 'isExpiringSoon'],
        },
      },
      steps: { type: 'ARRAY', items: { type: 'STRING' } },
    },
    required: ['title', 'imageQuery', 'description', 'ingredients', 'steps'],
  };

  const result = await callGeminiVisionParts(
    [{ text: prompt }],
    geminiKey,
    recipeSchema
  );
  if (!result.ok) {
    return res.status(result.status).json({
      ok: false,
      error: result.error,
    });
  }

  try {
    const parsed = parseJsonFromGeminiText(result.text);
    const title = String(parsed?.title || '').trim();
    if (!title) {
      throw new Error('Thiếu tên món ăn từ Gemini.');
    }

    // Tự tìm ảnh thật trên Unsplash ngay tại server để giảm thêm 1 lượt gọi mạng từ điện thoại
    let imageUrl = '';
    const imageQuery = String(parsed?.imageQuery || '').trim().slice(0, 100);
    const unsplashKey = (process.env.UNSPLASH_ACCESS_KEY || '').trim();
    const pexelsKey = (process.env.PEXELS_API_KEY || '').trim();
    if (imageQuery && (unsplashKey || pexelsKey)) {
      try {
        const excludeSet = new Set(excludeUrls);
        const normalizedQuery = imageQuery.toLowerCase();
        let photos = getCachedPhotos(normalizedQuery);
        if (!photos) {
          if (unsplashKey) {
            photos = await searchUnsplashPhotos(imageQuery, unsplashKey);
          }
          if ((!photos || photos.length === 0) && pexelsKey) {
            photos = await searchPexelsPhotos(imageQuery, pexelsKey);
          }
          if (photos && photos.length > 0) {
            setCachedPhotos(normalizedQuery, photos);
          }
        }
        if (photos && photos.length > 0) {
          const fresh = photos.filter((p) => !excludeSet.has(p.url));
          const pool = fresh.length > 0 ? fresh : photos;
          const picked = pool[Math.floor(Math.random() * Math.min(pool.length, 5))];
          imageUrl = picked.url;
        }
      } catch (imgErr) {
        console.warn('[RecipeAI] Bỏ qua lỗi tìm ảnh động:', imgErr?.message || imgErr);
      }
    }

    const ingredients = (Array.isArray(parsed.ingredients) ? parsed.ingredients : [])
      .filter((item) => item && typeof item.name === 'string' && item.name.trim())
      .map((item) => ({
        name: item.name.trim().slice(0, 120),
        amount: String(item.amount || 'vừa đủ').trim().slice(0, 60),
        isAvailable: item.isAvailable !== false,
        isExpiringSoon: item.isExpiringSoon === true,
      }));

    const steps = (Array.isArray(parsed.steps) ? parsed.steps : [])
      .map((s) => String(s || '').trim())
      .filter(Boolean);

    const tags = (Array.isArray(parsed.tags) ? parsed.tags : ['Tất cả', 'Nấu nhanh'])
      .map((t) => String(t || '').trim())
      .filter(Boolean);

    return res.status(200).json({
      ok: true,
      source: 'gemini-live',
      recipe: {
        title,
        imageQuery,
        imageUrl,
        description: String(
          parsed.description || 'Món ăn thơm ngon do AI Gemini sáng tạo từ tủ lạnh.'
        ).trim(),
        cookTimeMinutes: Number(parsed.cookTimeMinutes) || 20,
        difficulty: String(parsed.difficulty || 'Dễ').trim(),
        servings: Number(parsed.servings) || 2,
        priorityTag: String(parsed.priorityTag || '✨ Sinh bởi AI Gemini').trim(),
        tags,
        ingredients,
        steps,
      },
    });
  } catch (err) {
    console.error('[RecipeAI] Lỗi parse JSON từ Gemini:', err?.message || err);
    return res.status(502).json({
      ok: false,
      error: 'Gemini trả về dữ liệu công thức không hợp lệ.',
    });
  }
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`FoodSave SePay Webhook Server đang chạy tại port ${PORT}`);
});
