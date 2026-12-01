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
