require('dotenv').config();
const fs = require('fs');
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
app.use(express.json());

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

    // 7. Tính ngày hết hạn gói Premium (cộng dồn nếu đang còn hạn Premium)
    const durationDays = order.plan === 'yearly' ? 365 : 30;
    let baseTimeMs = Date.now();
    if (order.userId) {
      const existingUserSnap = await db.collection('users').doc(order.userId).get();
      const existingExpiry = existingUserSnap.data()?.premiumExpiryDate;
      if (existingExpiry && typeof existingExpiry.toMillis === 'function') {
        const existingMs = existingExpiry.toMillis();
        if (existingMs > baseTimeMs) {
          baseTimeMs = existingMs;
        }
      }
    }
    const expiryDate = new Date(baseTimeMs + durationDays * 24 * 60 * 60 * 1000);

    // 8. Cập nhật đồng thời (atomic batch) cho đơn hàng + User + Nhóm gia đình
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
          premiumPlan: order.plan || 'monthly',
          premiumExpiryDate: admin.firestore.Timestamp.fromDate(expiryDate),
          premiumUpdatedAt: admin.firestore.FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
    }

    if (order.familyId) {
      const familyRef = db.collection('families').doc(order.familyId);
      const familySnap = await familyRef.get();
      if (familySnap.exists) {
        batch.update(familyRef, {
          isPremium: true,
          maxMembers: 999,
          premiumUpdatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
    }

    await batch.commit();
    console.log(
      `[Webhook] Đã kích hoạt FoodSave Premium thành công cho đơn ${orderCode} (User: ${order.userId})`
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

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`FoodSave SePay Webhook Server đang chạy tại port ${PORT}`);
});
