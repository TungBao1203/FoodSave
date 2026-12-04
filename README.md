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
│   │   └── gemini_service.dart                  # Tích hợp Google Gemini 2.5 Flash, tìm ảnh động Unsplash/Pexels & fallback
│   ├── theme/
│   │   ├── app_colors.dart                      # Bảng màu giao diện Màn 07–10
│   │   └── app_theme.dart                       # Cấu hình ThemeData Màn 07–10
│   └── utils/
│       ├── date_utils.dart                      # Tiện ích xử lý ngày/hạn sử dụng
│       └── ingredient_scaler.dart               # Tiện ích co giãn định lượng nguyên liệu theo khẩu phần
│
├── data/
│   ├── models/
│   │   ├── food_model.dart                      # Model thực phẩm (đồng bộ Firestore & gợi ý AI)
│   │   ├── food_condition_check.dart            # Model lịch sử kiểm tra tình trạng thực phẩm
│   │   ├── food_condition_result.dart           # Model kết quả AI so sánh tình trạng thực phẩm
│   │   ├── scan_result_model.dart               # Model kết quả quét nhận diện thực phẩm
│   │   ├── recipe_model.dart                    # Model công thức & nguyên liệu
│   │   └── family_member_model.dart             # Model nhóm, thành viên & lời mời gia đình
│   └── repositories/
│       ├── food_repository.dart                 # Interface IFoodRepository cho tủ lạnh
│       ├── firestore_food_repository.dart       # Đồng bộ thực phẩm lên families/{familyId}/foods & tự khởi tạo familyId
│       ├── food_condition_repository.dart       # Interface lưu lịch sử kiểm tra tình trạng thực phẩm
│       ├── firestore_food_condition_repository.dart # Lưu checks lịch sử kiểm tra lên Firestore
│       ├── ai_repository.dart                   # Interface nhận diện ảnh thực phẩm AI
│       ├── http_ai_repository.dart              # Kết nối Cloudflare Worker AI nhận diện thực phẩm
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
│   ├── home/                                    # Màn hình 03: Trang chủ (nhóm đang chọn, avatar & gợi ý món động)
│   │   └── presentation/home_screen.dart
│   │
│   ├── fridge/                                  # Màn hình 04: Tủ lạnh & lịch sử kiểm tra thực phẩm
│   │   ├── data/food_shared_adapter.dart        # Chuyển đổi giữa FoodModel và FoodItem dùng chung
│   │   ├── presentation/fridge_screen.dart      # Cổng vào Tủ lạnh & Quét thực phẩm
│   │   ├── viewmodels/food_viewmodel.dart
│   │   └── views/
│   │       ├── fridge_screen.dart
│   │       ├── food_form_screen.dart
│   │       ├── food_condition_detail_screen.dart
│   │       └── food_condition_history_screen.dart
│   │
│   ├── add_food/                                # Màn hình 05: Thêm thực phẩm
│   │   └── presentation/
│   │       ├── add_food_screen.dart
│   │       └── manual_add_food_screen.dart
│   │
│   ├── scanner/                                 # Màn hình 06: Quét ảnh AI & kiểm tra độ tươi thực phẩm
│   │   ├── services/
│   │   │   ├── food_condition_ai_service.dart
│   │   │   ├── food_image_disk_store.dart
│   │   │   ├── food_image_memory_store.dart
│   │   │   ├── image_picker_service.dart
│   │   │   └── scan_food_save_service.dart
│   │   ├── viewmodels/ai_recognition_viewmodel.dart
│   │   └── views/
│   │       ├── scanner_screen.dart
│   │       ├── ai_result_screen.dart
│   │       └── food_condition_screen.dart
│   │
│   ├── suggestions/                             # Màn hình 07: AI gợi ý món ăn (đồng bộ tủ lạnh thật)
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
│   │   ├── services/food_availability.dart      # Đối chiếu nguyên liệu công thức với tủ lạnh thực tế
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
    │   ├── food_repository.dart                 # Nguồn dữ liệu tủ lạnh dùng chung (Provider)
    │   └── food_firestore_sync.dart             # Đồng bộ realtime tủ lạnh gia đình theo users/{uid}.familyId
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

backend/                                         # Hạ tầng bảo mật & AI Proxy
├── foodsave-rules/
│   ├── firestore.rules                          # Firestore Security Rules đầy đủ cho toàn bộ 3 phân hệ
│   └── test/food_rules.test.js                  # 12 bài kiểm thử Firestore Rules tự động
└── foodsave-ai/
    ├── src/index.js                             # Cloudflare Worker nhận diện & đánh giá tình trạng thực phẩm
    └── test/worker.test.js                      # Unit test Worker

payment_server/                                  # Backend Node.js (deploy trên Render)
├── index.js                                     # Webhook SePay VietQR, OTP đổi email, ảnh động Unsplash & AI /recognize, /compare
├── package.json                                 # Khai báo phụ thuộc (express, firebase-admin, dotenv)
├── .env.example                                 # Mẫu biến môi trường (không chứa khóa bí mật)
└── README.md                                    # Hướng dẫn cấu hình & triển khai server
```
