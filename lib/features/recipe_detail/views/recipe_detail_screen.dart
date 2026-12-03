import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../shared/data/food_repository.dart' as shared;
import '../services/food_availability.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/routes/app_routes.dart';
import '../../../data/models/recipe_model.dart';
import '../../../shared/widgets/app_bottom_nav_bar.dart';
import '../viewmodels/recipe_detail_viewmodel.dart';
import '../widgets/ingredient_item_widget.dart';
import '../widgets/cooking_step_widget.dart';
import '../widgets/recipe_stats_row.dart';
import '../widgets/cooking_timer_modal.dart';

class RecipeDetailScreen extends StatefulWidget {
  final String? recipeId;
  final RecipeModel? initialRecipe;

  const RecipeDetailScreen({
    super.key,
    this.recipeId,
    this.initialRecipe,
  });

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  late final RecipeDetailViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = RecipeDetailViewModel();
    if (widget.initialRecipe != null) {
      _viewModel.setRecipe(widget.initialRecipe!);
    } else if (widget.recipeId != null) {
      _viewModel.loadRecipe(widget.recipeId!);
    }
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  void _openCookingTimer(String title, int minutes) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => CookingTimerModal(
        recipeTitle: title,
        initialMinutes: minutes,
      ),
    );
  }

  // Hộp thoại chúc mừng hoàn thành món ăn & ghi nhận thành tích gia đình
  void _showCookingCompletedDialog(BuildContext context, RecipeModel recipe) {
    final expiringCount = recipe.expiringIngredientsCount;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        content: Column(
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
              child: const Center(
                child: Text('🎉', style: TextStyle(fontSize: 36)),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Nấu ăn hoàn tất!',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Bạn vừa nấu xong món "${recipe.title}" thơm ngon!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.borderLight),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.eco_rounded,
                          color: AppColors.primary, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Thực phẩm giải cứu:',
                          style: TextStyle(
                              fontSize: 13, color: AppColors.textSecondary),
                        ),
                      ),
                      Text(
                        expiringCount > 0
                            ? '$expiringCount nguyên liệu cận date'
                            : 'Món ăn tươi ngon',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(Icons.kitchen_rounded,
                          color: AppColors.primaryDark, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Tận dụng từ tủ lạnh:',
                          style: TextStyle(
                              fontSize: 13, color: AppColors.textSecondary),
                        ),
                      ),
                      Text(
                        '${recipe.availableIngredientsCount}/${recipe.totalIngredientsCount} vị',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Row(
                    children: [
                      Icon(Icons.groups_outlined,
                          color: AppColors.textPrimary, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Thành tích gia đình:',
                          style: TextStyle(
                              fontSize: 13, color: AppColors.textSecondary),
                        ),
                      ),
                      Text(
                        '+50 điểm',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.accentGreen,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Ở lại xem',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            child: const Text(
              'Về gợi ý món',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _viewModel,
      builder: (context, _) {
        final rawRecipe = _viewModel.recipe;
        final foods = context.watch<shared.FoodRepository>().items;
        final recipe =
            rawRecipe == null ? null : FoodAvailability.match(rawRecipe, foods);

        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              onPressed: () => Navigator.pop(context),
            ),
            actions: [
              IconButton(
                icon: Icon(
                  recipe?.isBookmarked == true
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: recipe?.isBookmarked == true
                      ? AppColors.primary
                      : AppColors.textPrimary,
                ),
                onPressed: () async {
                  await _viewModel.toggleBookmark();
                  if (context.mounted) {
                    final isSaved = _viewModel.recipe?.isBookmarked == true;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isSaved
                              ? 'Đã lưu công thức vào mục "Công thức đã lưu" ❤️'
                              : 'Đã bỏ lưu công thức',
                        ),
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  }
                },
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: _viewModel.isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                )
              : recipe == null
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Không tìm thấy công thức. '
                          'Vui lòng quay lại danh sách món ăn.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Recipe Hero Image (Sạch sẽ, không chữ/ngữ cảnh che ảnh)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: Image.network(
                              recipe.imageUrl,
                              height: 220,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Container(
                                height: 220,
                                color: AppColors.primaryContainer,
                                child: const Center(
                                  child: Icon(
                                    Icons.restaurant_menu_rounded,
                                    size: 54,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Recipe Title
                          Text(
                            recipe.title,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Recipe Description
                          Text(
                            recipe.description,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Stats Row (Thời gian nấu hẹn giờ & Khẩu phần ăn co giãn)
                          RecipeStatsRow(
                            cookTimeMinutes: recipe.cookTimeMinutes,
                            servings: _viewModel.currentServings,
                            onTimerTap: () => _openCookingTimer(
                              recipe.title,
                              recipe.cookTimeMinutes,
                            ),
                            onDecreaseServings: _viewModel.decreaseServings,
                            onIncreaseServings: _viewModel.increaseServings,
                          ),
                          const SizedBox(height: 20),

                          // Ingredients Card
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.borderLight,
                                width: 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        const Text(
                                          'Nguyên liệu',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        if (_viewModel.currentServings !=
                                            recipe.servings) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.primaryLight,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '${_viewModel.currentServings} người',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.primary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    Text(
                                      'Đang có ${recipe.availableIngredientsCount}/${recipe.totalIngredientsCount}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                const Row(
                                  children: [
                                    Icon(
                                      Icons.people_alt_outlined,
                                      size: 14,
                                      color: AppColors.textMuted,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'Nguồn: Tủ lạnh chung gia đình',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                const Divider(),
                                const SizedBox(height: 8),

                                // List of ingredients (co giãn chính xác theo số người)
                                ...List.generate(recipe.ingredients.length,
                                    (index) {
                                  final ingredient = recipe.ingredients[index];
                                  final isChecked = ingredient.isAvailable;
                                  final scaledIngredient = ingredient.copyWith(
                                    amount: _viewModel
                                        .getScaledAmount(ingredient.amount),
                                  );

                                  return IngredientItemWidget(
                                    ingredient: scaledIngredient,
                                    isChecked: isChecked,
                                    onTap: null,
                                  );
                                }),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Add to Weekly Meal Plan (Premium)
                          InkWell(
                            onTap: () {
                              Navigator.pushNamed(context, AppRoutes.premium);
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppColors.primaryContainer,
                                  width: 1,
                                ),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.calendar_today_outlined,
                                    size: 18,
                                    color: AppColors.primary,
                                  ),
                                  SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Thêm vào kế hoạch tuần • Premium',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 18,
                                    color: AppColors.primary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Steps section
                          Text(
                            '${recipe.steps.length} bước nấu',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 14),

                          // List of steps
                          ...List.generate(recipe.steps.length, (index) {
                            return CookingStepWidget(
                              stepNumber: index + 1,
                              description: recipe.steps[index],
                            );
                          }),
                          const SizedBox(height: 24),

                          // Nút Đã nấu xong (Gọn gàng, tinh tế, đồng bộ style với toàn app)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 20),
                            child: SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: ElevatedButton.icon(
                                onPressed: () => _showCookingCompletedDialog(
                                    context, recipe),
                                icon: const Icon(
                                  Icons.task_alt_rounded,
                                  color: Colors.white,
                                  size: 19,
                                ),
                                label: const Text(
                                  'Đã nấu xong',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
          bottomNavigationBar: AppBottomNavBar(
            currentIndex: 2, // Active on Món AI
            onTap: (index) {
              if (index == 2) {
                Navigator.pop(context);
              } else if (index == 3) {
                Navigator.pushReplacementNamed(context, AppRoutes.family);
              }
            },
          ),
        );
      },
    );
  }
}
