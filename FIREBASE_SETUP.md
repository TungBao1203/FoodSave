# Cấu hình Firebase Authentication cho FoodSave

Code đăng nhập đã xong (email/mật khẩu + OTP số điện thoại). Cần làm các bước dưới
để kết nối với project Firebase của nhóm. **Chưa làm các bước này thì app vẫn chạy,
nhưng chỉ vào được bản demo.**

## 1. Tạo project và bật phương thức đăng nhập
1. Vào https://console.firebase.google.com → **Add project**.
2. **Build → Authentication → Get started → Sign-in method**, bật:
   - **Email/Password**
   - **Phone**
3. Phone → **Phone numbers for testing**: thêm số test (vd `+84 912 345 678` – mã `123456`)
   để thử mà không tốn SMS thật (SMS thật có hạn mức theo gói của Firebase).

## 2. Kết nối app với project (FlutterFire CLI)
```bash
npm install -g firebase-tools
firebase login
dart pub global activate flutterfire_cli
flutterfire configure --platforms=android,ios
```
Lệnh này **ghi đè `lib/firebase_options.dart`** bằng cấu hình thật và tạo
`google-services.json` (Android) / `GoogleService-Info.plist` (iOS).
Cả nhóm dùng chung một project: người tạo project thêm các bạn vào Firebase Console
(Project settings → Users and permissions), mỗi người tự chạy lệnh trên.

## 3. Android
- `android/app/build.gradle(.kts)`: đặt `minSdk = 23` (firebase_auth yêu cầu).
- **Đăng nhập số điện thoại cần SHA-1 và SHA-256**:
  ```bash
  cd android && ./gradlew signingReport
  ```
  Copy SHA-1/SHA-256 của `debug` vào Firebase Console → Project settings → Your apps →
  Android → **Add fingerprint**. Mỗi máy dev có debug key riêng, nên mỗi người thêm của mình.
- Nếu `flutterfire configure` chưa tự thêm plugin Google Services thì làm theo hướng dẫn
  trên console Firebase (Add Firebase to your Android app).

## 4. Chạy
```bash
flutter pub get
flutter run
```
Đăng nhập xong app tự vào Trang chủ; mở lại app vẫn giữ đăng nhập.
Đăng xuất: bấm logo góc trái Trang chủ → **Đăng xuất**.

## Lưu ý
- Không cần giấu `firebase_options.dart`/`google-services.json` (không phải bí mật),
  nhưng hãy cấu hình **Authorized domains** và giới hạn API key trong Google Cloud nếu phát hành.
