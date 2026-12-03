import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/food_model.dart';
import '../../../data/models/recipe_model.dart';

/// Hộp thoại tương tác tạo món ăn từ tủ lạnh
class AiChefModal extends StatefulWidget {
  final List<FoodModel> fridgeFoods;
  final Future<RecipeModel?> Function(
    List<FoodModel> selectedFoods,
    String preference,
  ) onGenerate;

  const AiChefModal({
    super.key,
    required this.fridgeFoods,
    required this.onGenerate,
  });

  @override
  State<AiChefModal> createState() => _AiChefModalState();
}

class _AiChefModalState extends State<AiChefModal> {
  late Set<String> _selectedFoodIds;
  String _selectedStyle = '🍖 Món mặn';
  bool _isLoading = false;
  String _loadingStep = 'Đang phân tích nguyên liệu...';

  final List<String> _styles = [
    '🍖 Món mặn',
    '🍲 Món canh',
    '🥗 Món chay',
    '🍰 Món ngọt',
    '⏱️ Nấu nhanh (< 15p)',
  ];

  @override
  void initState() {
    super.initState();
    // Mặc định để trống chưa chọn gì, để người dùng tự do chọn nguyên liệu mình muốn nấu
    _selectedFoodIds = <String>{};
  }

  void _selectAll() {
    setState(() {
      _selectedFoodIds = widget.fridgeFoods.map((f) => f.id).toSet();
    });
  }

  void _selectExpiringOnly() {
    setState(() {
      _selectedFoodIds = widget.fridgeFoods
          .where((f) => f.isExpiringSoon || f.daysUntilExpiry <= 2)
          .map((f) => f.id)
          .toSet();
    });
  }

  void _clearAll() {
    setState(() {
      _selectedFoodIds.clear();
    });
  }

  void _toggleFood(String id) {
    setState(() {
      if (_selectedFoodIds.contains(id)) {
        _selectedFoodIds.remove(id);
      } else {
        _selectedFoodIds.add(id);
      }
    });
  }

  void _handleStartCooking() async {
    final selectedFoods = widget.fridgeFoods
        .where((f) => _selectedFoodIds.contains(f.id))
        .toList();

    if (selectedFoods.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng chạm chọn ít nhất 1 nguyên liệu!'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _loadingStep = 'Đang gửi nguyên liệu sang Google Gemini...';
    });

    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted && _isLoading) {
        setState(
            () => _loadingStep = 'Đang cân bằng hương vị & các bước nấu...');
      }
    });

    final recipe = await widget.onGenerate(selectedFoods, _selectedStyle);

    if (mounted) {
      Navigator.pop(context, recipe);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        child: _isLoading ? _buildLoadingView() : _buildConfigView(),
      ),
    );
  }

  Widget _buildLoadingView() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.primaryContainer, width: 2),
            ),
            child: const Icon(
              Icons.restaurant_menu_rounded,
              color: AppColors.primary,
              size: 38,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Đang Sáng Tạo Món...',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _loadingStep,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          const SizedBox(
            width: 32,
            height: 32,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfigView() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Thanh gạt modal bar
          Center(
            child: Container(
              width: 44,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.restaurant_menu_rounded,
                  color: AppColors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tạo Món Từ Tủ Lạnh',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Chọn nguyên liệu bạn muốn ưu tiên nấu:',
                      style: TextStyle(
                          fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded,
                    color: AppColors.textSecondary),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 1. Tiêu đề
          const Text(
            '1. Nguyên liệu trong tủ lạnh:',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),

          // 3 Nút chọn nhanh to rõ, cực kỳ dễ bấm: Cận date • Tất cả • Bỏ chọn
          Row(
            children: [
              Expanded(
                child: _buildQuickFilterBtn(
                  label: 'Cận date',
                  icon: Icons.warning_amber_rounded,
                  iconColor: Colors.orange,
                  onTap: _selectExpiringOnly,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildQuickFilterBtn(
                  label: 'Tất cả',
                  icon: Icons.done_all_rounded,
                  iconColor: AppColors.primary,
                  onTap: _selectAll,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildQuickFilterBtn(
                  label: 'Bỏ chọn',
                  icon: Icons.refresh_rounded,
                  iconColor: AppColors.textSecondary,
                  onTap: _clearAll,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Danh sách nút nguyên liệu to, rõ ràng, cực kỳ nhạy và dễ bấm
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: widget.fridgeFoods.map((food) {
              final isSelected = _selectedFoodIds.contains(food.id);
              final isExpiring =
                  food.isExpiringSoon || food.daysUntilExpiry <= 2;

              return InkWell(
                onTap: () => _toggleFood(food.id),
                borderRadius: BorderRadius.circular(14),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primaryLight
                        : Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primary
                          : AppColors.borderLight,
                      width: isSelected ? 1.8 : 1,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.12),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isSelected)
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.check_circle_rounded,
                            size: 16,
                            color: AppColors.primary,
                          ),
                        )
                      else if (isExpiring)
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: Colors.orange,
                          ),
                        ),
                      Text(
                        '${food.name} (${food.daysUntilExpiry} ngày)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w500,
                          color: isSelected
                              ? AppColors.primary
                              : AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          // 2. Chọn phong cách món ăn
          const Text(
            '2. Phong cách món ăn bạn thích hôm nay:',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: _styles.map((style) {
              final isSelected = _selectedStyle == style;
              return InkWell(
                onTap: () {
                  setState(() => _selectedStyle = style);
                },
                borderRadius: BorderRadius.circular(14),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary : Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primary
                          : AppColors.borderLight,
                      width: isSelected ? 1.8 : 1,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.2),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    style,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),

          // Nút hành động chính: Bỏ icon AI, chỉ ghi chữ "Tạo món"
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _handleStartCooking,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'Tạo món',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Nút chọn nhanh to rõ dạng pill (chiều cao 40px, bấm siêu dễ)
  Widget _buildQuickFilterBtn({
    required String label,
    required IconData icon,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.borderLight),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
