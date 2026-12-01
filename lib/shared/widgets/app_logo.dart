import 'package:flutter/material.dart';
import '../../core/app_colors.dart';

/// Logo FoodSave (ô vuông xanh + lá), có thể chỉnh kích thước.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(Icons.eco_rounded, color: Colors.white, size: size * 0.56),
    );
  }
}
