import 'package:flutter_test/flutter_test.dart';
import 'package:foodsave/shared/data/food_repository.dart';

void main() {
  test('FoodRepository khởi tạo dữ liệu mẫu', () {
    final repo = FoodRepository.seeded();

    expect(repo.total, greaterThan(0));
    expect(repo.items.length, repo.total);
  });

  test('FoodRepository xóa thực phẩm theo ID', () {
    final repo = FoodRepository.seeded();

    final initialCount = repo.total;
    final foodId = repo.items.first.id;

    repo.remove(foodId);

    expect(repo.total, initialCount - 1);
    expect(repo.items.any((food) => food.id == foodId), isFalse);
  });
}
