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

  Future<void> loadRecipe(String recipeId) async {
    _isLoading = true;
    notifyListeners();

    _recipe = await _recipeRepository.getRecipeById(recipeId);

    _checkedIngredientIndices.clear();
    if (_recipe != null) {
      _currentServings = _recipe!.servings;
      for (int i = 0; i < _recipe!.ingredients.length; i++) {
        if (_recipe!.ingredients[i].isAvailable) {
          _checkedIngredientIndices.add(i);
        }
      }
    }

    _isLoading = false;
    notifyListeners();
  }

  void setRecipe(RecipeModel recipe) {
    _recipe = recipe;
    _currentServings = recipe.servings;
    _checkedIngredientIndices.clear();
    for (int i = 0; i < recipe.ingredients.length; i++) {
      if (recipe.ingredients[i].isAvailable) {
        _checkedIngredientIndices.add(i);
      }
    }
    _recipeRepository.saveRecipe(recipe);
    _isLoading = false;
    notifyListeners();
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

  void toggleIngredient(int index) {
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
  Future<CookingCompletionResult?> completeCooking() async {
    if (_recipe == null || _isCompletingCooking) return null;
    _isCompletingCooking = true;
    notifyListeners();

    try {
      return await _recipeRepository.markRecipeCooked(
        _recipe!,
        servings: _currentServings,
      );
    } finally {
      _isCompletingCooking = false;
      notifyListeners();
    }
  }
}
