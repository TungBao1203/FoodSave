# 🚀 Hướng Dẫn Deploy Backend Webhook SePay Miễn Phí (3 Phút)

Server này nhận Webhook báo có từ **SePay (TPBank)** và tự động kích hoạt **FoodSave Premium** (`isPremium: true`) trên **Cloud Firestore (`foodsave-58919`)**.

---

## Bước 1: Lấy khóa Firebase Service Account
1. Vào Firebase Console (`foodsave-58919`) → biểu tượng bánh răng **Project Settings** → tab **Service accounts**.
2. Bấm **Generate new private key** → tải về file `.json`.
3. Mở file `.json` bằng Notepad, copy toàn bộ nội dung (tuyệt đối **không commit** file này lên GitHub!).

---

## Bước 2: Deploy miễn phí lên Render.com (Không cần thẻ tín dụng)
1. Vào [render.com](https://render.com) → đăng nhập bằng GitHub.
2. Bấm **New +** → **Web Service** → chọn repo `FoodSave` (nhánh `Hoai-Vu`).
3. Điền cấu hình:
   - **Root Directory**: `payment_server`
   - **Runtime**: `Node`
   - **Build Command**: `npm install`
   - **Start Command**: `npm start`
   - **Instance Type**: `Free`
4. Vào mục **Environment Variables**, thêm các biến môi trường:
   - `SEPAY_WEBHOOK_API_KEY` = tự đặt 1 chuỗi bí mật (vd: `foodsave_secret_2026`)
   - `FIREBASE_SERVICE_ACCOUNT_JSON` = dán toàn bộ nội dung file JSON ở Bước 1.
   - `UNSPLASH_ACCESS_KEY` = Access Key miễn phí từ [unsplash.com/developers](https://unsplash.com/developers) để endpoint `GET /api/recipe-image` tìm ảnh món ăn động cho món AI Gemini (có cache 30 phút, fallback về ảnh sẵn nếu bỏ trống).
   - `GEMINI_API_KEY` = Khóa Google Gemini API từ [aistudio.google.com/apikey](https://aistudio.google.com/apikey) cho 2 endpoint `POST /recognize` & `POST /compare` (quét & so sánh thực phẩm AI — đặt trên Render Mỹ/Singapore không bị chặn khu vực).
   - `EMAIL_WEBHOOK_URL` & `EMAIL_WEBHOOK_SECRET` *(nếu bật OTP đổi email qua Google Apps Script)*.
5. Bấm **Deploy Web Service**. Chờ ~1 phút để nhận URL dạng:
   `https://foodsave-payment-xxxx.onrender.com`
6. Mở trình duyệt vào `https://foodsave-payment-xxxx.onrender.com/health` thấy `{"ok":true}` là thành công!

---

## Bước 3: Gắn Webhook URL vào SePay (`my.sepay.vn`)
1. Vào [my.sepay.vn](https://my.sepay.vn) → menu trái chọn **Tích hợp Webhooks** → bấm **Thêm webhook**.
2. Điền thông tin:
   - **Tên webhook**: `FoodSave Premium`
   - **Sự kiện**: `Có tiền vào`
   - **Tài khoản ngân hàng**: `TPBank - 56898386888`
   - **URL webhook**: `https://foodsave-payment-xxxx.onrender.com/sepay-webhook`
   - **Kiểu chứng thực**: `API Key`
   - **API Key**: dán đúng chuỗi `SEPAY_WEBHOOK_API_KEY` bạn đặt ở Bước 2
   - **Content-Type**: `application/json`
3. Bấm **Lưu** là xong! Từ giờ mỗi khi khách quét mã VietQR trên Màn hình 10, tiền vào TPBank là Firestore tự động bật `isPremium: true` sau 1–3 giây.
