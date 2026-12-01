import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/app_colors.dart';
import '../../../core/router/routes.dart';
import '../../../shared/widgets/app_card.dart';

/// Màn hình 03: Thêm thực phẩm dưới 5 giây (chọn cách nhập).
class AddFoodScreen extends StatelessWidget {
  const AddFoodScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final methods = <_Method>[
      _Method(
        icon: Icons.receipt_long_rounded,
        title: 'OCR quét hóa đơn',
        desc: 'Chụp hóa đơn siêu thị, AI đọc tên món, số lượng và gợi ý hạn dùng.',
        time: '~5 giây',
        badge: 'Nhanh nhất',
        // Thành viên 3 có thể đọc state.uri.queryParameters['mode'] để mở đúng chế độ.
        onTap: () => context.push('${Routes.aiScan}?mode=receipt'),
      ),
      _Method(
        icon: Icons.qr_code_scanner_rounded,
        title: 'Quét mã vạch',
        desc: 'Phù hợp với sản phẩm đóng gói, tự điền tên và hạn dùng.',
        time: '~3 giây',
        onTap: () => context.push('${Routes.aiScan}?mode=barcode'),
      ),
      _Method(
        icon: Icons.photo_camera_rounded,
        title: 'Chụp ảnh thực phẩm',
        desc: 'Chụp rau, thịt, trái cây, nhận diện bằng AI Image Recognition.',
        time: '~4 giây',
        onTap: () => context.push('${Routes.aiScan}?mode=photo'),
      ),
      _Method(
        icon: Icons.edit_note_rounded,
        title: 'Nhập tay nhanh',
        desc: 'Nhập tên, số lượng; hạn dùng được hỗ trợ bởi Smart Default Expiry.',
        time: '~5 giây',
        onTap: () => context.push(Routes.addFoodManual),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thêm thực phẩm'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(Routes.home),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          children: [
            const Text(
              'Thêm thực phẩm dưới 5 giây',
              style: TextStyle(
                fontSize: 24,
                height: 1.2,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Chọn cách nhập phù hợp, FoodSave sẽ tự điền hạn dùng để cả nhà '
              'không cần chỉnh tay.',
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 18),
            for (final m in methods) ...[
              _MethodCard(method: m),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 6),
            const AppCard(
              color: AppColors.warningSoft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 18, color: AppColors.warning),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'AI chỉ gợi ý – bạn luôn có thể kiểm tra và chỉnh lại '
                      'trước khi lưu vào tủ cho gia đình.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Method {
  final IconData icon;
  final String title;
  final String desc;
  final String time;
  final String? badge;
  final VoidCallback onTap;
  const _Method({
    required this.icon,
    required this.title,
    required this.desc,
    required this.time,
    required this.onTap,
    this.badge,
  });
}

class _MethodCard extends StatelessWidget {
  final _Method method;
  const _MethodCard({required this.method});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: method.onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(method.icon, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      method.title,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                    if (method.badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          method.badge!,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  method.desc,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              method.time,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
