import 'package:flutter_test/flutter_test.dart';
import 'package:foodsave/core/services/gemini_service.dart';
import 'package:foodsave/data/models/food_model.dart';

void main() {
  FoodModel makeFood(String name, {String category = 'Khác'}) {
    final now = DateTime.now();
    return FoodModel(
      id: 'f_${name.hashCode}',
      name: name,
      category: category,
      quantity: 2,
      unit: 'quả',
      daysUntilExpiry: 2,
      isExpiringSoon: true,
      expiryDate: now.add(const Duration(days: 2)),
      addedDate: now,
    );
  }

  group('BUG-AI-001: GeminiService.getSmartFallbackRecipe bám sát nguyên liệu đã chọn', () {
    test('Chọn Táo + Món ngọt trả về công thức dùng Táo (không trả về Chè bí đỏ)', () {
      final apple = makeFood('Táo', category: 'Trái cây');
      final recipe = GeminiService.getSmartFallbackRecipe(
        [apple],
        preference: '🍰 Món ngọt',
      );

      expect(recipe.title.toLowerCase(), contains('táo'));
      expect(recipe.title.toLowerCase(), isNot(contains('bí đỏ')));
      expect(
        recipe.ingredients.any((i) => i.name.toLowerCase().contains('táo') && i.isAvailable),
        isTrue,
      );
    });

    test('Chọn Táo + Món mặn/Mặc định vẫn trả về món dùng Táo (không trả về Canh bí đỏ)', () {
      final apple = makeFood('Táo', category: 'Trái cây');
      final recipe = GeminiService.getSmartFallbackRecipe(
        [apple],
        preference: '🍖 Món mặn',
      );

      expect(recipe.title.toLowerCase(), contains('táo'));
      expect(recipe.title.toLowerCase(), isNot(contains('bí đỏ')));
      expect(
        recipe.ingredients.any((i) => i.name.toLowerCase().contains('táo') && i.isAvailable),
        isTrue,
      );
    });

    test('Chọn Táo + Món canh trả về công thức dùng Táo', () {
      final apple = makeFood('Táo', category: 'Trái cây');
      final recipe = GeminiService.getSmartFallbackRecipe(
        [apple],
        preference: '🍲 Món canh',
      );

      expect(recipe.title.toLowerCase(), contains('táo'));
      expect(recipe.title.toLowerCase(), isNot(contains('bí đỏ')));
    });

    test('Chọn Thịt heo + Món mặn trả về món dùng đúng Thịt heo', () {
      final pork = makeFood('Thịt heo', category: 'Thịt');
      final recipe = GeminiService.getSmartFallbackRecipe(
        [pork],
        preference: '🍖 Món mặn',
      );

      expect(recipe.title.toLowerCase(), contains('thịt heo'));
      expect(
        recipe.ingredients.any((i) => i.name.toLowerCase().contains('thịt heo') && i.isAvailable),
        isTrue,
      );
    });

    test('Chọn Bí đỏ + Món ngọt vẫn trả về Chè bí đỏ', () {
      final pumpkin = makeFood('Bí đỏ', category: 'Rau củ');
      final recipe = GeminiService.getSmartFallbackRecipe(
        [pumpkin],
        preference: '🍰 Món ngọt',
      );

      expect(recipe.title.toLowerCase(), contains('bí đỏ'));
    });
  });
}
