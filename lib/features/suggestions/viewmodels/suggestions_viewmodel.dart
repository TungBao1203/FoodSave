import 'package:flutter/foundation.dart';
import '../../../core/constants/app_constants.dart';
import '../../../data/models/recipe_model.dart';
import '../../../data/models/food_model.dart';
import '../../../data/repositories/recipe_repository.dart';
import '../../../shared/data/food_repository.dart' as shared;
import '../../fridge/data/food_shared_adapter.dart';
import '../../recipe_detail/services/food_availability.dart';

class SuggestionsViewModel extends ChangeNotifier {
  final IRecipeRepository _recipeRepository;
  final shared.FoodRepository _foodRepository;

  SuggestionsViewModel({
    IRecipeRepository? recipeRepository,
    required shared.FoodRepository foodRepository,
  })  : _recipeRepository = recipeRepository ?? RecipeRepository(),
        _foodRepository = foodRepository {
    _foodRepository.addListener(_onFridgeChanged);
  }

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isAiGenerating = false;
  bool get isAiGenerating => _isAiGenerating;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  int get fridgeItemCount => _foodRepository.total;

  RecipeModel? _rawFeaturedRecipe;
  List<RecipeModel> _rawFilteredRecipes = [];

  RecipeModel? _featuredRecipe;
  RecipeModel? get featuredRecipe => _featuredRecipe;

  List<RecipeModel> _allFilteredRecipes = [];
  List<RecipeModel> _suggestedRecipes = [];
  List<RecipeModel> get suggestedRecipes => _suggestedRecipes;

  int _refreshIndex = 0;

  // Bộ lọc ngang thông minh
  String _selectedFilter = 'Tất cả';
  String get selectedFilter => _selectedFilter;

  final List<String> _filters = AppConstants.recipeFilterChips;
  List<String> get filters => _filters;

  void _onFridgeChanged() {
    if (_rawFeaturedRecipe == null && _rawFilteredRecipes.isEmpty) return;
    _applyFridgeAvailability();
    notifyListeners();
  }

  @override
  void dispose() {
    _foodRepository.removeListener(_onFridgeChanged);
    super.dispose();
  }

  /// Đối chiếu toàn bộ công thức với thực phẩm THẬT đang có trong tủ lạnh gia đình (Firestore).
  void _applyFridgeAvailability() {
    final liveFoods = _foodRepository.items;

    final pool = <RecipeModel>[];
    final seenIds = <String>{};

    if (_rawFeaturedRecipe != null) {
      pool.add(FoodAvailability.match(_rawFeaturedRecipe!, liveFoods));
      seenIds.add(_rawFeaturedRecipe!.id);
    }
    for (final r in _rawFilteredRecipes) {
      if (seenIds.add(r.id)) {
        pool.add(FoodAvailability.match(r, liveFoods));
      }
    }

    if (pool.isEmpty) {
      _featuredRecipe = null;
      _allFilteredRecipes = [];
      _suggestedRecipes = [];
      return;
    }

    // Nếu tủ lạnh có thực phẩm thật: ưu tiên đẩy các món khớp nhiều nguyên liệu nhất lên đầu
    if (liveFoods.isNotEmpty) {
      pool.sort((a, b) {
        final ratioA = a.totalIngredientsCount == 0
            ? 0.0
            : a.availableIngredientsCount / a.totalIngredientsCount;
        final ratioB = b.totalIngredientsCount == 0
            ? 0.0
            : b.availableIngredientsCount / b.totalIngredientsCount;
        final cmpRatio = ratioB.compareTo(ratioA);
        if (cmpRatio != 0) return cmpRatio;

        final cmpAvail =
            b.availableIngredientsCount.compareTo(a.availableIngredientsCount);
        if (cmpAvail != 0) return cmpAvail;

        return a.missingIngredientsCount.compareTo(b.missingIngredientsCount);
      });
    }

    _featuredRecipe = pool.first;
    _allFilteredRecipes = pool.skip(1).toList();
    if (_allFilteredRecipes.isNotEmpty) {
      _refreshIndex = _refreshIndex % _allFilteredRecipes.length;
    } else {
      _refreshIndex = 0;
    }
    _pickNextSuggestions();
  }

  Future<void> loadData({bool isFilterChange = false}) async {
    if (!isFilterChange) {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();
    }

    try {
      // 1. Tải món nổi bật theo chip đang chọn
      _rawFeaturedRecipe = await _recipeRepository.getFeaturedRecipe(
        activeFilter: _selectedFilter,
      );

      // 2. Tải danh sách gợi ý
      final recipes = await _recipeRepository.getSuggestedRecipes(
        activeFilter: _selectedFilter,
      );

      // Loại trừ món featured để không bị trùng
      _rawFilteredRecipes =
          recipes.where((r) => r.id != _rawFeaturedRecipe?.id).toList();

      _refreshIndex = 0;
      _applyFridgeAvailability();
    } catch (e) {
      _errorMessage = 'Không thể tải danh sách gợi ý: $e';
    } finally {
      if (!isFilterChange) {
        _isLoading = false;
      }
      notifyListeners();
    }
  }

  // Lấy 5 món tiếp theo trong kho mà không trùng món cũ
  void _pickNextSuggestions() {
    if (_allFilteredRecipes.isEmpty) {
      _suggestedRecipes = [];
      return;
    }

    if (_allFilteredRecipes.length <= 5) {
      _suggestedRecipes = List.from(_allFilteredRecipes);
      return;
    }

    // Nếu có nhiều hơn 5 món, lấy lượt tiếp theo theo vòng tròn (round-robin)
    List<RecipeModel> batch = [];
    for (int i = 0; i < 5; i++) {
      final index = (_refreshIndex + i) % _allFilteredRecipes.length;
      batch.add(_allFilteredRecipes[index]);
    }
    _suggestedRecipes = batch;
  }

  void selectFilter(String filter) {
    if (_selectedFilter == filter && filter != 'Tất cả') {
      _selectedFilter = 'Tất cả';
    } else {
      _selectedFilter = filter;
    }
    loadData(isFilterChange: true);
  }

  // Khi bấm "Làm mới": CHỈ thay đổi 5 món bên dưới, KHÔNG đổi món nổi bật và KHÔNG lặp lại món cũ
  Future<void> refreshSuggestions() async {
    if (_allFilteredRecipes.length > 5) {
      _refreshIndex = (_refreshIndex + 5) % _allFilteredRecipes.length;
      _pickNextSuggestions();
      notifyListeners();
    } else {
      // Nếu ít món thì xáo trộn thứ tự
      _allFilteredRecipes.shuffle();
      _suggestedRecipes = _allFilteredRecipes.take(5).toList();
      notifyListeners();
    }
  }

  // Lấy danh sách thực phẩm trong tủ lạnh phục vụ AI gợi ý
  Future<List<FoodModel>> getFridgeFoods() async {
    return _foodRepository.items.map(FoodSharedAdapter.toLegacy).toList();
  }

  // Gọi AI sáng tạo món mới dựa trên nguyên liệu và phong cách được chọn
  Future<RecipeModel?> generateAiRecipe({
    List<FoodModel>? selectedFoods,
    String? preference,
  }) async {
    _isAiGenerating = true;
    notifyListeners();

    try {
      final aiRecipe = await _recipeRepository.generateAiRecipe(
        fridgeFoods: selectedFoods,
        preference: preference,
      );
      return aiRecipe;
    } catch (e) {
      _errorMessage = 'Lỗi khi gọi AI: $e';
      return null;
    } finally {
      _isAiGenerating = false;
      notifyListeners();
    }
  }

  Future<void> toggleBookmark(String recipeId) async {
    await _recipeRepository.toggleBookmark(recipeId);
    if (_featuredRecipe?.id == recipeId) {
      _featuredRecipe = _featuredRecipe!.copyWith(
        isBookmarked: !_featuredRecipe!.isBookmarked,
      );
    }
    final index = _suggestedRecipes.indexWhere((r) => r.id == recipeId);
    if (index != -1) {
      final item = _suggestedRecipes[index];
      _suggestedRecipes[index] =
          item.copyWith(isBookmarked: !item.isBookmarked);
    }
    notifyListeners();
  }

  Future<List<RecipeModel>> getBookmarkedRecipes() async {
    return await _recipeRepository.getBookmarkedRecipes();
  }
}
