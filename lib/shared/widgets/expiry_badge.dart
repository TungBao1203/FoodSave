import 'package:flutter/material.dart';
import '../../core/app_colors.dart';
import '../models/food_item.dart';

/// Nhãn hạn dùng, màu theo trạng thái (xanh / vàng / đỏ).
class ExpiryBadge extends StatelessWidget {
  final FoodItem item;
  const ExpiryBadge({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (item.status) {
      ExpiryStatus.expired => (AppColors.danger, AppColors.dangerSoft),
      ExpiryStatus.expiringSoon => (AppColors.warning, AppColors.warningSoft),
      ExpiryStatus.fresh => (AppColors.primary, AppColors.primarySoft),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        item.daysLeftLabel,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}
