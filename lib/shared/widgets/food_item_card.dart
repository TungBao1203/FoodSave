import 'package:flutter/material.dart';
import '../../core/app_colors.dart';
import '../models/food_item.dart';
import 'app_card.dart';
import 'expiry_badge.dart';

/// Thẻ một thực phẩm: icon nhóm, tên, số lượng, vị trí và hạn dùng.
class FoodItemCard extends StatelessWidget {
  final FoodItem item;
  final VoidCallback? onTap;
  const FoodItemCard({super.key, required this.item, this.onTap});

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (item.status) {
      ExpiryStatus.expired => (AppColors.danger, AppColors.dangerSoft),
      ExpiryStatus.expiringSoon => (AppColors.warning, AppColors.warningSoft),
      ExpiryStatus.fresh => (AppColors.primary, AppColors.primarySoft),
    };
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
            child: Icon(item.category.icon, color: fg, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.quantityLabel} · ${item.location.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ExpiryBadge(item: item),
        ],
      ),
    );
  }
}
