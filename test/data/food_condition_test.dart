import 'package:flutter_test/flutter_test.dart';

import 'package:foodsave/data/models/food_condition_check.dart';
import 'package:foodsave/data/repositories/food_condition_repository.dart';

void main() {
  final date = DateTime(2026, 12, 3, 10, 30);

  FoodConditionCheck makeCheck({
    String id = 'check_1',
    String foodId = 'food_1',
    DateTime? checkedAt,
  }) {
    return FoodConditionCheck(
      id: id,
      foodId: foodId,
      checkedAt: checkedAt ?? date,
      resultSummary: 'Chưa có kết luận AI',
      visibleChanges: const ['Màu sắc thay đổi'],
    );
  }

  group('FoodConditionCheck', () {
    test('Chuyển sang JSON và đọc lại', () {
      final original = makeCheck();

      final restored = FoodConditionCheck.fromJson(
        original.toJson(),
      );

      expect(restored.id, original.id);
      expect(restored.foodId, original.foodId);
      expect(restored.checkedAt, original.checkedAt);
      expect(restored.resultSummary, original.resultSummary);
      expect(restored.visibleChanges, original.visibleChanges);
    });

    test('Không bắt buộc có ảnh', () {
      final check = makeCheck();

      expect(check.beforeImageUrl, isNull);
      expect(check.afterImageUrl, isNull);
    });
  });

  group('FoodConditionRepository', () {
    late FoodConditionRepository repository;

    setUp(() {
      repository = FoodConditionRepository();
    });

    test('Lưu và lấy lịch sử theo foodId', () async {
      await repository.addCheck(makeCheck());

      final history = await repository.getChecksByFoodId('food_1');

      expect(history, hasLength(1));
      expect(history.first.id, 'check_1');
    });

    test('Không lấy lịch sử của thực phẩm khác', () async {
      await repository.addCheck(makeCheck(foodId: 'food_1'));

      final history = await repository.getChecksByFoodId('food_2');

      expect(history, isEmpty);
    });

    test('Sắp xếp lần kiểm tra mới nhất lên trước', () async {
      await repository.addCheck(
        makeCheck(
          id: 'old',
          checkedAt: DateTime(2026, 12, 1),
        ),
      );

      await repository.addCheck(
        makeCheck(
          id: 'new',
          checkedAt: DateTime(2026, 12, 3),
        ),
      );

      final history = await repository.getChecksByFoodId('food_1');

      expect(history.map((e) => e.id).toList(), [
        'new',
        'old',
      ]);
    });

    test('Từ chối ID trùng', () async {
      await repository.addCheck(makeCheck());

      await expectLater(
        repository.addCheck(makeCheck()),
        throwsStateError,
      );
    });

    test('Xóa lịch sử theo foodId', () async {
      await repository.addCheck(makeCheck());
      await repository.deleteChecksByFoodId('food_1');

      expect(
        await repository.getChecksByFoodId('food_1'),
        isEmpty,
      );
    });
  });
}
