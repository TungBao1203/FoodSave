import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

class RecipeStatsRow extends StatelessWidget {
  final int cookTimeMinutes;
  final String? difficulty;
  final int servings;
  final VoidCallback? onTimerTap;
  final VoidCallback? onDecreaseServings;
  final VoidCallback? onIncreaseServings;

  const RecipeStatsRow({
    super.key,
    required this.cookTimeMinutes,
    this.difficulty,
    required this.servings,
    this.onTimerTap,
    this.onDecreaseServings,
    this.onIncreaseServings,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Badge 1: Thời gian nấu (Bấm vào để mở bộ đếm giờ con lăn)
        InkWell(
          onTap: onTimerTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.access_time_rounded,
                  size: 16,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  '$cookTimeMinutes phút',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (onTimerTap != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      color: AppColors.primaryLight,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.timer_outlined,
                      size: 13,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        const SizedBox(width: 10),

        // Badge 2: Khẩu phần ăn tương tác (Nút bấm to rõ, cực kỳ dễ bấm)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderLight),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Nút Trừ
              if (onDecreaseServings != null)
                InkWell(
                  onTap: servings > 1 ? onDecreaseServings : null,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: servings > 1 ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: servings > 1
                          ? Border.all(color: AppColors.borderLight)
                          : null,
                    ),
                    child: Center(
                      child: Icon(
                        Icons.remove_rounded,
                        size: 18,
                        color: servings > 1
                            ? AppColors.primary
                            : AppColors.textSecondary.withValues(alpha: 0.3),
                      ),
                    ),
                  ),
                ),

              const SizedBox(width: 6),
              const Icon(
                Icons.people_outline_rounded,
                size: 16,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                '$servings người',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 6),

              // Nút Cộng
              if (onIncreaseServings != null)
                InkWell(
                  onTap: servings < 12 ? onIncreaseServings : null,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: servings < 12 ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: servings < 12
                          ? Border.all(color: AppColors.borderLight)
                          : null,
                    ),
                    child: Center(
                      child: Icon(
                        Icons.add_rounded,
                        size: 18,
                        color: servings < 12
                            ? AppColors.primary
                            : AppColors.textSecondary.withValues(alpha: 0.3),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
