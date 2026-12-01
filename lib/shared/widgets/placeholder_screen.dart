import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/app_colors.dart';
import '../../core/router/routes.dart';
import 'app_buttons.dart';

/// Màn tạm cho các tính năng của thành viên khác.
/// Khi làm xong màn thật, chỉ cần thay nội dung file màn đó, không đụng router.
class PlaceholderScreen extends StatelessWidget {
  final String title;
  final String owner;
  final bool showHomeButton;
  const PlaceholderScreen({
    super.key,
    required this.title,
    required this.owner,
    this.showHomeButton = true,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.construction_rounded,
                    size: 48, color: AppColors.primary),
                const SizedBox(height: 14),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Đang phát triển · $owner',
                  style: const TextStyle(color: AppColors.textMuted),
                ),
                if (showHomeButton) ...[
                  const SizedBox(height: 22),
                  PrimaryButton(
                    label: 'Vào trang chủ',
                    onPressed: () => context.go(Routes.home),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
