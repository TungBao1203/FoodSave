import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/router/routes.dart';
import '../../../data/models/food_model.dart' hide ExpiryStatus;
import '../../../data/models/recipe_model.dart';
import '../../../data/repositories/firestore_recipe_service.dart';
import '../../../shared/data/food_repository.dart';
import '../../../shared/models/food_item.dart';
import '../../../shared/widgets/app_leaf_logo.dart';
import '../viewmodels/suggestions_viewmodel.dart';
import '../widgets/ai_priority_banner.dart';
import '../widgets/ai_chef_modal.dart';
import '../widgets/filter_chips_bar.dart';
import '../widgets/featured_recipe_card.dart';
import '../widgets/recipe_tile_card.dart';

class SuggestionsScreen extends StatefulWidget {
  const SuggestionsScreen({super.key});

  @override
  State<SuggestionsScreen> createState() => _SuggestionsScreenState();
}

class _SuggestionsScreenState extends State<SuggestionsScreen> {
  late final SuggestionsViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = SuggestionsViewModel(
      foodRepository: context.read<FoodRepository>(),
    );
    _viewModel.loadData();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  // Lấy danh sách thực phẩm thực tế từ Tủ lạnh chung (FoodRepository) của nhóm
  Future<List<FoodModel>> _loadSharedFridgeFoods() async {
    try {
      final sharedRepo = context.read<FoodRepository>();
      final items = sharedRepo.items;
      if (items.isNotEmpty) {
        return items
            .map(
              (item) => FoodModel(
                id: item.id,
                name: item.name,
                quantity: item.quantity,
                unit: item.unit,
                daysUntilExpiry: item.daysLeft,
                category: item.category.label,
                isExpiringSoon: item.status != ExpiryStatus.fresh,
              ),
            )
            .toList();
      }
    } catch (_) {
      // Fallback nếu màn hình chạy độc lập ngoài MultiProvider
    }
    return await _viewModel.getFridgeFoods();
  }

  // Mở AI Chef Studio (kiểm tra hạn mức 3 lượt/ngày cho Free, không giới hạn cho Premium)
  void _handleGenerateAiRecipe() async {
    final quota = await FirestoreRecipeService().checkAiQuota();
    if (!mounted) return;

    if (!quota.canUseAi) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Đã hết lượt AI hôm nay',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5),
                ),
              ),
            ],
          ),
          content: const Text(
            'Tài khoản miễn phí có tối đa 3 lượt sáng tạo món cùng Đầu bếp AI mỗi ngày.\n\nNâng cấp FoodSave Premium để dùng Đầu bếp AI Gemini không giới hạn cho cả gia đình!',
            style: TextStyle(
              fontSize: 13.5,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Để mai', style: TextStyle(color: AppColors.textMuted)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                context.push(Routes.premium);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Nâng cấp Premium'),
            ),
          ],
        ),
      );
      return;
    }

    final fridgeFoods = await _loadSharedFridgeFoods();
    if (!mounted) return;

    final aiRecipe = await showModalBottomSheet<RecipeModel?>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => AiChefModal(
        fridgeFoods: fridgeFoods,
        onGenerate: (selectedFoods, preference) async {
          final generated = await _viewModel.generateAiRecipe(
            selectedFoods: selectedFoods,
            preference: preference,
          );
          if (generated != null && !quota.isPremium) {
            await FirestoreRecipeService().consumeAiQuota();
          }
          return generated;
        },
      ),
    );

    if (aiRecipe != null && mounted) {
      await context.push(
        Routes.recipe(aiRecipe.id),
        extra: aiRecipe, // Truyền trực tiếp món AI vừa tạo sang Màn hình 08
      );
      if (mounted) {
        _viewModel.refreshSuggestions();
      }
    }
  }

  void _showBookmarkedRecipesSheet(BuildContext context) async {
    final bookmarks = await _viewModel.getBookmarkedRecipes();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.65,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Công thức đã lưu',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (bookmarks.isEmpty)
                const Expanded(
                  child: Center(
                    child: Text(
                      'Bạn chưa lưu công thức nào.\nHãy bấm vào biểu tượng bookmark ở góc trên để lưu nhé!',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textSecondary, height: 1.4),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    itemCount: bookmarks.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = bookmarks[index];
                      return RecipeTileCard(
                        recipe: item,
                        onTap: () async {
                          Navigator.pop(ctx);
                          await context.push(
                            Routes.recipe(item.id),
                            extra: item,
                          );
                          if (mounted) {
                            _viewModel.refreshSuggestions();
                          }
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _viewModel,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            leading: const Padding(
              padding: EdgeInsets.only(left: 16),
              child: Center(child: AppLeafLogo(size: 36)),
            ),
            title: const Text('Gợi ý món ăn'),
            actions: [
              IconButton(
                onPressed: () => _showBookmarkedRecipesSheet(context),
                icon: const Icon(Icons.bookmark_border_rounded, size: 24),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: _viewModel.isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                )
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _viewModel.refreshSuggestions,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. BỘ LỌC NGANG: Nằm ngay đầu tiên sau Header & Bookmark
                        FilterChipsBar(
                          filters: _viewModel.filters,
                          selectedFilter: _viewModel.selectedFilter,
                          onSelected: _viewModel.selectFilter,
                        ),
                        const SizedBox(height: 14),

                        // Thông báo nhắc khi tủ lạnh gia đình hiện đang trống (0 nguyên liệu)
                        if (_viewModel.fridgeItemCount == 0) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFFDE68A)),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.kitchen_outlined,
                                  color: Color(0xFFD97706),
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text(
                                    'Tủ lạnh gia đình hiện đang trống. Thêm thực phẩm để gợi ý món khớp nguyên liệu có sẵn!',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF92400E),
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () => context.push(Routes.addFood),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    backgroundColor: const Color(0xFFFEF3C7),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  child: const Text(
                                    '+ Thêm',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFB45309),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // 2. THẺ MÓN NỔI BẬT: Nằm ngay sau bộ lọc, rất hút mắt
                        if (_viewModel.featuredRecipe != null)
                          FeaturedRecipeCard(
                            recipe: _viewModel.featuredRecipe!,
                            activeFilter: _viewModel.selectedFilter,
                            onTap: () {
                              context.push(
                                Routes.recipe(_viewModel.featuredRecipe!.id),
                              );
                            },
                          ),
                        const SizedBox(height: 14),

                        // 3. THANH AI TINH GỌN: Thanh hành động nhỏ gọn, hiện đại
                        AiPriorityBanner(
                          isGenerating: _viewModel.isAiGenerating,
                          onGenerateAiTap: _handleGenerateAiRecipe,
                        ),
                        const SizedBox(height: 20),

                        // 4. MỤC THÊM LỰA CHỌN PHÙ HỢP: Danh sách 5 món + Nút Làm mới
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Thêm lựa chọn phù hợp',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            InkWell(
                              onTap: _viewModel.refreshSuggestions,
                              borderRadius: BorderRadius.circular(8),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.refresh_rounded,
                                      size: 16,
                                      color: AppColors.primary,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'Làm mới',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // Danh sách 5 món
                        if (_viewModel.suggestedRecipes.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(24),
                            alignment: Alignment.center,
                            child: const Text(
                              'Không tìm thấy món phù hợp với tiêu chí hiện tại.\nHãy thử chọn tab khác hoặc bấm Làm mới!',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _viewModel.suggestedRecipes.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final recipe = _viewModel.suggestedRecipes[index];
                              return RecipeTileCard(
                                recipe: recipe,
                                onTap: () {
                                  context.push(Routes.recipe(recipe.id));
                                },
                              );
                            },
                          ),
                        const SizedBox(height: 30),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}
