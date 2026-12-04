import 'package:flutter/foundation.dart';
import '../../../data/models/recipe_model.dart';
import '../../../data/repositories/firestore_recipe_service.dart';
import '../../../data/repositories/recipe_repository.dart';
import '../../../core/utils/ingredient_scaler.dart';

class RecipeDetailViewModel extends ChangeNotifier {
  final IRecipeRepository _recipeRepository;

  RecipeDetailViewModel({IRecipeRepository? recipeRepository})
      : _recipeRepository = recipeRepository ?? RecipeRepository();

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isCompletingCooking = false;
  bool get isCompletingCooking => _isCompletingCooking;

  RecipeModel? _recipe;
  RecipeModel? get recipe => _recipe;

  int _currentServings = 2;
  int get currentServings => _currentServings;

  final Set<int> _checkedIngredientIndices = {};
  Set<int> get checkedIngredientIndices => _checkedIngredientIndices;

  bool _hasUserToggledIngredient = false;

  Future<void> loadRecipe(String recipeId) async {
    _isLoading = true;
    _hasUserToggledIngredient = false;
    notifyListeners();

    _recipe = await _recipeRepository.getRecipeById(recipeId);

    _checkedIngredientIndices.clear();
    if (_recipe != null) {
      _currentServings = _recipe!.servings;
    }

    _isLoading = false;
    notifyListeners();
  }

  void setRecipe(RecipeModel recipe) {
    _recipe = recipe;
    _currentServings = recipe.servings;
    _hasUserToggledIngredient = false;
    _checkedIngredientIndices.clear();
    _recipeRepository.saveRecipe(recipe);
    _isLoading = false;
    notifyListeners();
  }

  /// Đồng bộ dấu tick mặc định theo đúng nguyên liệu ĐANG CÓ trong tủ lạnh thật
  /// (nếu người dùng chưa tự bấm tick/bỏ tick thủ công).
  Set<int> resolveCheckedIndices(RecipeModel matchedRecipe) {
    if (_hasUserToggledIngredient) {
      return _checkedIngredientIndices;
    }
    final autoChecked = <int>{};
    for (int i = 0; i < matchedRecipe.ingredients.length; i++) {
      if (matchedRecipe.ingredients[i].isAvailable) {
        autoChecked.add(i);
      }
    }
    return autoChecked;
  }

  /// Tăng khẩu phần ăn (tối đa 12 người)
  void increaseServings() {
    if (_currentServings < 12) {
      _currentServings++;
      notifyListeners();
    }
  }

  /// Giảm khẩu phần ăn (tối thiểu 1 người)
  void decreaseServings() {
    if (_currentServings > 1) {
      _currentServings--;
      notifyListeners();
    }
  }

  /// Đặt khẩu phần ăn trực tiếp
  void setServings(int servings) {
    if (servings >= 1 && servings <= 12 && servings != _currentServings) {
      _currentServings = servings;
      notifyListeners();
    }
  }

  /// Tính toán định lượng nguyên liệu chính xác theo khẩu phần hiện tại
  String getScaledAmount(String rawAmount) {
    final base = _recipe?.servings ?? 2;
    return IngredientScaler.scale(
      amount: rawAmount,
      baseServings: base,
      currentServings: _currentServings,
    );
  }

  void toggleIngredient(int index, {RecipeModel? matchedRecipe}) {
    if (!_hasUserToggledIngredient && matchedRecipe != null) {
      _checkedIngredientIndices
        ..clear()
        ..addAll(resolveCheckedIndices(matchedRecipe));
    }
    _hasUserToggledIngredient = true;
    if (_checkedIngredientIndices.contains(index)) {
      _checkedIngredientIndices.remove(index);
    } else {
      _checkedIngredientIndices.add(index);
    }
    notifyListeners();
  }

  Future<void> toggleBookmark() async {
    if (_recipe == null) return;
    final newStatus = !_recipe!.isBookmarked;
    _recipe = _recipe!.copyWith(isBookmarked: newStatus);
    notifyListeners();
    await _recipeRepository.toggleBookmark(_recipe!.id, _recipe);
  }

  /// Ghi nhận hoàn thành món ăn lên Cloud Firestore (lịch sử nấu + cộng điểm gia đình)
  Future<CookingCompletionResult?> completeCooking({
    RecipeModel? matchedRecipe,
  }) async {
    final target = matchedRecipe ?? _recipe;
    if (target == null || _isCompletingCooking) return null;
    _isCompletingCooking = true;
    notifyListeners();

    try {
      return await _recipeRepository.markRecipeCooked(
        target,
        servings: _currentServings,
      );
    } finally {
      _isCompletingCooking = false;
      notifyListeners();
    }
  }
}
