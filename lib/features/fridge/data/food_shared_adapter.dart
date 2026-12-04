import '../../../data/models/food_model.dart' as legacy;
import '../../../data/repositories/food_repository.dart' as legacy_repo;
import '../../../shared/data/food_repository.dart' as shared;
import '../../../shared/models/food_item.dart' as item;

class FoodSharedAdapter implements legacy_repo.IFoodRepository {
  final shared.FoodRepository source;

  FoodSharedAdapter(this.source);

  static legacy.FoodModel toLegacy(item.FoodItem food) {
    return legacy.FoodModel(
      id: food.id,
      name: food.name,
      quantity: food.quantity,
      unit: food.unit,
      category: food.category.label,
      daysUntilExpiry: food.daysLeft,
      expiryDate: food.expiryDate,
      addedDate: food.addedAt,
      notes: food.note,
      storageLocation: legacy.StorageLocation.values.firstWhere(
        (e) => e.name == food.location.name,
        orElse: () => legacy.StorageLocation.fridge,
      ),
    );
  }

  static item.FoodItem toShared(legacy.FoodModel food) {
    final category = item.FoodCategory.values.firstWhere(
      (e) => e.label.toLowerCase() == food.category.toLowerCase(),
      orElse: () => item.FoodCategory.other,
    );

    final location = item.StorageLocation.values.firstWhere(
      (e) => e.name == food.storageLocation.name,
      orElse: () => item.StorageLocation.fridge,
    );

    return item.FoodItem(
      id: food.id,
      name: food.name,
      category: category,
      quantity: food.quantity,
      unit: food.unit,
      expiryDate: food.expiryDate ??
          DateTime.now().add(Duration(days: food.daysUntilExpiry)),
      addedAt: food.addedDate ?? DateTime.now(),
      location: location,
      note: food.notes ?? '',
    );
  }

  @override
  Future<List<legacy.FoodModel>> getFoods() async {
    return source.items.map(toLegacy).toList();
  }

  @override
  Future<legacy.FoodModel?> getFoodById(String id) async {
    for (final food in source.items) {
      if (food.id == id) return toLegacy(food);
    }
    return null;
  }

  @override
  Future<void> addFood(legacy.FoodModel food) async {
    if (source.items.any((e) => e.id == food.id)) {
      throw StateError('ID thực phẩm đã tồn tại.');
    }
    await source.addCloud(toShared(food));
  }

  @override
  Future<void> updateFood(legacy.FoodModel food) async {
    await source.updateCloud(toShared(food));
  }

  @override
  Future<void> deleteFood(String id) async {
    if (!source.items.any((e) => e.id == id)) {
      throw StateError('Không tìm thấy thực phẩm.');
    }
    await source.removeCloud(id);
  }
}
