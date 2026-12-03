import '../../../data/models/recipe_model.dart';
import '../../../shared/models/food_item.dart';

class FoodAvailability {
  static String normalize(String value) {
    var s = value.toLowerCase().trim();

    const accented = [
      'àáạảãâầấậẩẫăằắặẳẵ',
      'èéẹẻẽêềếệểễ',
      'ìíịỉĩ',
      'òóọỏõôồốộổỗơờớợởỡ',
      'ùúụủũưừứựửữ',
      'ỳýỵỷỹ',
      'đ',
    ];
    const plain = ['a', 'e', 'i', 'o', 'u', 'y', 'd'];

    for (var i = 0; i < accented.length; i++) {
      for (final c in accented[i].split('')) {
        s = s.replaceAll(c, plain[i]);
      }
    }

    return s
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static RecipeModel match(
    RecipeModel recipe,
    List<FoodItem> foods,
  ) {
    return recipe.copyWith(
      ingredients: recipe.ingredients.map((ingredient) {
        final wanted = normalize(ingredient.name);

        final available = foods.any((food) {
          if (food.daysLeft < 0 || food.quantity <= 0) {
            return false;
          }

          final name = normalize(food.name);
          if (name.isEmpty || wanted.isEmpty) return false;

          return name == wanted ||
              name.startsWith('$wanted ') ||
              wanted.startsWith('$name ');
        });

        return ingredient.copyWith(isAvailable: available);
      }).toList(),
    );
  }
}
