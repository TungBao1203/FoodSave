## 🏗️ Cấu Trúc Thư Mục Dự Án

```
lib/
│
├── main.dart                                    # Điểm khởi chạy ứng dụng & khởi tạo Firebase
├── app.dart                                     # Cấu hình FoodSaveApp, MultiProvider & GoRouter
├── firebase_options.dart                        # Cấu hình Firebase (foodsave-58919) cho Android & iOS
│
├── core/
│   ├── app_colors.dart                          # Bảng màu chung toàn ứng dụng
│   ├── app_theme.dart                           # ThemeData chung toàn ứng dụng
│   ├── constants/
│   │   ├── app_constants.dart                   # Hằng số ứng dụng
│   │   └── payment_config.dart                  # Cấu hình TPBank, SePay VietQR, giá theo suất & URL Render
│   ├── router/
│   │   ├── app_router.dart                      # Định tuyến GoRouter & bảo vệ phiên đăng nhập
│   │   └── routes.dart                          # Danh sách đường dẫn toàn ứng dụng
│   ├── routes/
│   │   └── app_routes.dart                      # Định tuyến cũ (tham chiếu)
│   ├── services/
│   │   └── gemini_service.dart                  # Tích hợp Google Gemini 2.5 Flash & dynamic fallback
│   ├── theme/
│   │   ├── app_colors.dart                      # Bảng màu giao diện Màn 07–10
│   │   └── app_theme.dart                       # Cấu hình ThemeData Màn 07–10
│   └── utils/
│       ├── date_utils.dart                      # Tiện ích xử lý ngày/hạn sử dụng
│       └── ingredient_scaler.dart               # Tiện ích co giãn định lượng nguyên liệu theo khẩu phần
│
├── data/
│   ├── models/
│   │   ├── food_model.dart                      # Model thực phẩm cho AI gợi ý
│   │   ├── recipe_model.dart                    # Model công thức & nguyên liệu
│   │   └── family_member_model.dart             # Model nhóm, thành viên & lời mời gia đình
│   └── repositories/
│       ├── recipe_repository.dart               # Cung cấp, gợi ý, lưu & bookmark công thức
│       ├── firestore_recipe_service.dart        # Lưu bookmark, lịch sử nấu & điểm thưởng lên Firestore
│       ├── firestore_payment_service.dart       # Tạo đơn thanh toán VietQR & lắng nghe trạng thái realtime
│       ├── family_repository.dart               # Interface IFamilyRepository & fallback chế độ demo
│       └── firestore_family_repository.dart     # Kết nối Cloud Firestore thật (users, families, invitations)
│
├── features/
│   ├── welcome/                                 # Màn hình 01: Chào mừng
│   │   └── presentation/welcome_screen.dart
│   │
│   ├── auth/                                    # Màn hình 02: Đăng ký / Đăng nhập (Email & OTP)
│   │   ├── data/auth_service.dart               # Dịch vụ FirebaseAuth dùng chung toàn app
│   │   └── presentation/
│   │       ├── auth_layout.dart
│   │       ├── login_screen.dart
│   │       └── phone_screen.dart
│   │
│   ├── home/                                    # Màn hình 03: Trang chủ
│   │   └── presentation/home_screen.dart
│   │
│   ├── fridge/                                  # Màn hình 04: Tủ lạnh
│   │   └── presentation/fridge_screen.dart
│   │
│   ├── add_food/                                # Màn hình 05: Thêm thực phẩm
│   │   └── presentation/
│   │       ├── add_food_screen.dart
│   │       └── manual_add_food_screen.dart
│   │
│   ├── suggestions/                             # Màn hình 07: AI gợi ý món ăn
│   │   ├── views/suggestions_screen.dart
│   │   ├── viewmodels/suggestions_viewmodel.dart
│   │   └── widgets/
│   │       ├── ai_chef_modal.dart               # Studio tương tác tạo món AI từ tủ lạnh chung
│   │       ├── ai_priority_banner.dart
│   │       ├── filter_chips_bar.dart
│   │       ├── featured_recipe_card.dart
│   │       └── recipe_tile_card.dart
│   │
│   ├── recipe_detail/                           # Màn hình 08: Chi tiết công thức
│   │   ├── views/recipe_detail_screen.dart
│   │   ├── viewmodels/recipe_detail_viewmodel.dart
│   │   └── widgets/
│   │       ├── recipe_stats_row.dart            # Thời gian nấu & co giãn khẩu phần ăn
│   │       ├── ingredient_item_widget.dart
│   │       └── cooking_step_widget.dart
│   │
│   ├── family/                                  # Màn hình 09: Quản lý gia đình (Cloud Firestore)
│   │   ├── views/family_screen.dart             # Nhóm, biểu tượng, khu vực lưu trữ, thành tích, cấp suất & chuyển Chủ hộ
│   │   ├── viewmodels/family_viewmodel.dart
│   │   └── widgets/
│   │       └── family_settings_sheet.dart       # Thông tin cá nhân (OTP đổi email), lịch sử giao dịch & đăng xuất
│   │
│   └── premium/                                 # Màn hình 10: FoodSave Premium (Cá nhân & Gia đình theo suất)
│       ├── views/premium_screen.dart
│       ├── viewmodels/premium_viewmodel.dart
│       └── widgets/
│           └── vietqr_payment_sheet.dart        # Thanh toán VietQR động (SePay + TPBank) realtime
│
└── shared/
    ├── data/
    │   └── food_repository.dart                 # Nguồn dữ liệu tủ lạnh dùng chung (Provider)
    ├── models/
    │   └── food_item.dart                       # Model thực phẩm tủ lạnh dùng chung
    └── widgets/
        ├── main_shell.dart                      # Khung 4 tab chính & NavigationBar
        ├── placeholder_screen.dart              # Màn tạm cho tính năng đang phát triển
        ├── app_leaf_logo.dart                   # Logo lá xanh FoodSave
        ├── app_bottom_nav_bar.dart
        ├── app_buttons.dart
        ├── app_card.dart
        ├── app_logo.dart
        ├── app_top_bar.dart
        ├── expiry_badge.dart
        ├── feature_chip.dart
        ├── food_item_card.dart
        ├── page_dots.dart
        └── section_header.dart

payment_server/                                  # Backend Node.js (deploy trên Render)
├── index.js                                     # Webhook SePay VietQR tự kích hoạt Premium & API OTP đổi email
├── package.json                                 # Khai báo phụ thuộc (express, firebase-admin, dotenv)
├── .env.example                                 # Mẫu biến môi trường (không chứa khóa bí mật)
└── README.md                                    # Hướng dẫn cấu hình & triển khai server
```
