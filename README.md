# 🥑 FoodSave - Ứng Dụng Quản Lý Thực Phẩm & Chống Lãng Phí

FoodSave là ứng dụng di động thông minh hỗ trợ các gia đình quản lý thực phẩm trong tủ lạnh, theo dõi hạn sử dụng, gợi ý món ăn tối ưu bằng Trí tuệ nhân tạo (Google Gemini AI), và kết nối các thành viên trong gia đình cùng chung tay giảm thiểu lãng phí thực phẩm.

---

## 👥 Phân Công Nhiệm Vụ Dự Án

* **Thành viên 1**: Màn hình 01 - 03 (Chào mừng, Đăng ký/Đăng nhập, Trang chủ Home)
* **Thành viên 2**: Màn hình 04 - 06 (Danh sách thực phẩm tủ lạnh, Thêm thực phẩm, Quét AI Scan nhận diện)
* **Thành viên 3 (Hoài Vũ)**: Màn hình 07 - 10 (AI Gợi ý món ăn, Chi tiết công thức nấu ăn, Quản lý nhóm gia đình, FoodSave Premium)

---

## 📱 Chi Tiết 4 Màn Hình Phụ Trách (Thành viên 3)

### 1. Màn hình 07: AI Gợi Ý Món Ăn Thông Minh (`/suggestions`)
* **Tích hợp Google Gemini AI (LLM)**: Tự động phân tích các nguyên liệu sắp hết hạn trong tủ lạnh để đề xuất thực đơn tối ưu chống lãng phí.
* **AI Chef Studio tương tác**: Cho phép người dùng chọn nguyên liệu sẵn có, chọn thể loại món (Canh, Mặn, Chay, Món ngọt, Eat Clean...) để AI sáng tạo công thức riêng biệt.
* **Bộ lọc thông minh**: Lọc món theo danh mục, tính toán số nguyên liệu cần mua thêm (thiếu bao nhiêu món).

### 2. Màn hình 08: Chi Tiết Công Thức Nấu Ăn (`/recipe-detail`)
* **Định lượng thông minh**: Tự động co giãn số lượng nguyên liệu theo số khẩu phần ăn (1 người, 2 người, 4 người...).
* **Bộ hẹn giờ nấu ăn tuần hoàn (Cooking Timer)**: Con lăn chọn thời gian mượt mà, đếm ngược trực quan kèm chuông báo âm thanh ting ting khi hoàn thành.
* **Checklist tương tác**: Đánh dấu nguyên liệu đã chuẩn bị và các bước nấu ăn đã xong.
* **Xác nhận nấu xong**: Nút *"Đã nấu xong"* tổng kết chính xác số lượng thực phẩm cận hạn đã được giải cứu và cộng điểm thưởng gia đình.

### 3. Màn hình 09: Quản Lý Nhóm Gia Đình (`/family`)
* **Kiến trúc Master - Detail chuẩn NoWaste**:
  * *Chế độ Danh sách (Locations)*: Xem danh sách nhóm, nút hành động nhanh *"Tham gia nhóm"* và *"Mời thành viên"*, thẻ nhóm tóm tắt thành viên và thực phẩm chung.
  * *Chế độ Chi tiết*: Xem mã nhóm 6 ký tự (có nút ẩn/hiện, sao chép), danh sách thành viên với trạng thái và vai trò.
* **Mời thành viên đa kênh**:
  * **Invite Code 6 ký tự** (`U4RGDP`): Hiển thị to rõ, sao chép nhanh và hỗ trợ quét mã QR.
  * **Mời qua Gmail (`gmail.com`)**: Hộp thoại gửi lời mời trực tiếp đến tài khoản Google của người thân.
* **Phân quyền chặt chẽ**:
  * **Chủ hộ**: Có quyền đổi tên nhóm và **Xóa nhóm vĩnh viễn** qua nút thùng rác đỏ trên AppBar.
  * **Thành viên**: Nhấn nút thùng rác đỏ để **Rời khỏi nhóm**.
* **Menu Cài đặt (Settings Sheet)**:
  * *Thông tin cá nhân*: Đổi biệt danh, xem/sao chép email, đổi email (yêu cầu mật khẩu), đổi mật khẩu, xóa tài khoản.
  * *Đăng ký Food Save Premium*: Mở nhanh quyền lợi thành viên cao cấp.
  * *Rời nhóm*: Hộp thoại cho phép chọn rời nhóm cụ thể khi tham gia nhiều nhóm (hỗ trợ cả Chủ hộ rời nhóm mình tạo mà không xóa nhóm của người thân).

### 4. Màn hình 10: FoodSave Premium (`/premium`)
* **Bộ chọn gói cước**: Gói tháng (59.000đ/tháng) và gói năm (348.000đ/năm - tiết kiệm 50%).
* **Bảng so sánh quyền lợi**: Trực quan giữa bản Miễn phí và bản Premium (không giới hạn thành viên, AI Chef không giới hạn, đồng bộ đa thiết bị).
* **Cam kết an toàn**: Bảo mật thanh toán, hủy gia hạn bất kỳ lúc nào, hỗ trợ ưu tiên 24/7.

---

## 🏛️ Kiến Trúc Phần Mềm (Software Architecture)

Dự án tuân thủ nghiêm ngặt mô hình kiến trúc **MVVM (Model - View - ViewModel)** kết hợp **Repository Pattern**:

```
View (Giao diện Flutter)
       │
       ▼ (gọi action / lắng nghe notifyListeners)
ViewModel (ChangeNotifier)
       │
       ▼ (gọi phương thức nghiệp vụ)
Repository (Interface & Implementation)
       │
       ▼
Data Source (Remote Gemini API / Firestore / In-Memory Mock)
```

---

## 🏗️ Cấu Trúc Thư Mục Dự Án

```
lib/
│
├── main.dart                                    # Điểm khởi chạy ứng dụng
│
├── core/
│   ├── theme/
│   │   ├── app_colors.dart                      # Bảng màu chuẩn thiết kế FoodSave
│   │   └── app_theme.dart                       # Cấu hình ThemeData Material 3
│   ├── constants/
│   │   └── app_constants.dart                   # Hằng số ứng dụng
│   ├── routes/
│   │   └── app_routes.dart                      # Định tuyến điều hướng cả 4 màn hình
│   ├── services/
│   │   ├── gemini_service.dart                  # Tích hợp Google Gemini 2.5 Flash & dynamic fallback
│   │   └── audio_alarm_service.dart             # Dịch vụ chuông báo Ting Ting Ting đa nền tảng
│   └── utils/
│       └── ingredient_scaler.dart               # Tiện ích co giãn định lượng nguyên liệu chính xác
│
├── data/
│   ├── models/
│   │   ├── food_model.dart                      # Model thực phẩm tủ lạnh
│   │   ├── recipe_model.dart                    # Model công thức & nguyên liệu
│   │   └── family_member_model.dart             # Model nhóm và thành viên gia đình
│   │
│   └── repositories/
│       ├── recipe_repository.dart               # Cung cấp, gợi ý, lưu & bookmark công thức
│       └── family_repository.dart               # Quản lý thành viên, định mức & tủ lạnh dùng chung
│
├── features/
│   ├── suggestions/                             # Màn hình 07: AI gợi ý món ăn
│   │   ├── views/suggestions_screen.dart
│   │   ├── viewmodels/suggestions_viewmodel.dart
│   │   └── widgets/
│   │       ├── ai_chef_modal.dart               # Studio tương tác tạo món thông minh
│   │       ├── ai_priority_banner.dart
│   │       ├── filter_chips_bar.dart
│   │       ├── featured_recipe_card.dart
│   │       └── recipe_tile_card.dart
│   │
│   ├── recipe_detail/                           # Màn hình 08: Chi tiết công thức
│   │   ├── views/recipe_detail_screen.dart
│   │   ├── viewmodels/recipe_detail_viewmodel.dart
│   │   └── widgets/
│   │       ├── cooking_timer_modal.dart         # Đồng hồ hẹn giờ con lăn tuần hoàn & chuông báo
│   │       ├── recipe_stats_row.dart            # Dòng thông số tương tác & co giãn khẩu phần
│   │       ├── ingredient_item_widget.dart
│   │       └── cooking_step_widget.dart
│   │
│   ├── family/                                  # Màn hình 09: Quản lý gia đình
│   │   ├── views/family_screen.dart
│   │   ├── viewmodels/family_viewmodel.dart
│   │   └── widgets/
│   │       ├── family_settings_sheet.dart       # BottomSheet Cài đặt chuẩn
│   │       └── ...
│   │
│   └── premium/                                 # Màn hình 10: FoodSave Premium
│       ├── views/premium_screen.dart
│       ├── viewmodels/premium_viewmodel.dart
│       └── widgets/
│           ├── plan_selector_widget.dart
│           └── feature_comparison_table.dart
│
└── shared/
    └── widgets/
        ├── app_bottom_nav_bar.dart              # Thanh điều hướng mẫu
        └── app_leaf_logo.dart                   # Logo lá xanh FoodSave
```

---

## 🚀 Hướng Dẫn Cài Đặt & Chạy Ứng Dụng

### Yêu cầu môi trường
* Flutter SDK: `>=3.0.0`
* Dart SDK: `>=3.0.0`

### Các bước khởi chạy
1. Clone repository và chuyển sang nhánh `Hoai-Vu`:
   ```bash
   git clone https://github.com/TungBao1203/FoodSave.git
   cd FoodSave
   git checkout Hoai-Vu
   ```
2. Cài đặt các gói phụ thuộc (Dependencies):
   ```bash
   flutter pub get
   ```
3. Chạy kiểm tra tĩnh (Static Analysis):
   ```bash
   dart analyze lib/features/suggestions lib/features/recipe_detail lib/features/family lib/features/premium lib/data lib/core/services
   ```
4. Chạy kiểm thử tự động (Unit / Widget Tests):
   ```bash
   flutter test
   ```
5. Chạy ứng dụng trên máy ảo hoặc thiết bị thật:
   ```bash
   flutter run
   ```
