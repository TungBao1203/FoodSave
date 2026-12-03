import 'package:flutter/foundation.dart';
import '../models/food_item.dart';

/// Nguồn dữ liệu thực phẩm dùng chung (Home, Tủ lạnh, AI...).
///
/// Hiện lưu trong bộ nhớ (dữ liệu mẫu). Khi có backend/SQLite chỉ cần thay
/// phần bên trong, giữ nguyên các getter + [add]/[remove] để các màn không phải sửa.
/// Lấy ở màn hình bằng: `context.watch<FoodRepository>()`.
class FoodRepository extends ChangeNotifier {
  FoodRepository(List<FoodItem> initial) : _items = List.of(initial);

  /// Dữ liệu mẫu, hạn dùng tính theo ngày hôm nay.
  factory FoodRepository.seeded() {
    final now = DateTime.now();
    FoodItem item(String id, String name, FoodCategory c, double q, String u,
            int daysFromNow, StorageLocation loc, int addedDaysAgo) =>
        FoodItem(
          id: id,
          name: name,
          category: c,
          quantity: q,
          unit: u,
          expiryDate: now.add(Duration(days: daysFromNow)),
          location: loc,
          addedAt: now.subtract(Duration(days: addedDaysAgo)),
        );

    return FoodRepository([
      item('1', 'Sữa tươi', FoodCategory.dairy, 2, 'hộp', 1,
          StorageLocation.fridge, 3),
      item('2', 'Cá hồi', FoodCategory.seafood, 300, 'g', -1,
          StorageLocation.freezer, 6),
      item('3', 'Cà chua', FoodCategory.vegetable, 500, 'g', 3,
          StorageLocation.fridge, 2),
      item('4', 'Thịt ba rọi', FoodCategory.meat, 0.5, 'kg', 2,
          StorageLocation.freezer, 1),
      item('5', 'Xà lách', FoodCategory.vegetable, 1, 'bó', 2,
          StorageLocation.fridge, 0),
      item('6', 'Cam', FoodCategory.fruit, 4, 'quả', 6, StorageLocation.fridge,
          1),
      item('7', 'Sữa chua', FoodCategory.dairy, 4, 'hộp', 5,
          StorageLocation.fridge, 2),
      item('8', 'Trứng gà', FoodCategory.dairy, 10, 'quả', 10,
          StorageLocation.fridge, 4),
      item('9', 'Gạo ST25', FoodCategory.dry, 5, 'kg', 120,
          StorageLocation.pantry, 15),
    ]);
  }

  /// Cập nhật toàn bộ danh sách khi Firestore gửi thay đổi.
  void replaceAll(List<FoodItem> foods) {
    _items
      ..clear()
      ..addAll(foods);
    notifyListeners();
  }

  Future<void> Function(FoodItem)? _cloudAdd;
  Future<void> Function(FoodItem)? _cloudUpdate;
  Future<void> Function(String)? _cloudDelete;

  void configureCloud({
    required Future<void> Function(FoodItem) onAdd,
    required Future<void> Function(FoodItem) onUpdate,
    required Future<void> Function(String) onDelete,
  }) {
    _cloudAdd = onAdd;
    _cloudUpdate = onUpdate;
    _cloudDelete = onDelete;
  }

  /// Chỉ cập nhật local khi Firestore đã xác nhận ghi.
  Future<void> addCloud(FoodItem food) async {
    final action = _cloudAdd;
    if (action == null) {
      throw StateError('Chưa kết nối lưu trữ Firestore.');
    }

    await action(food);

    if (!_items.any((item) => item.id == food.id)) {
      add(food);
    }
  }

  Future<void> updateCloud(FoodItem food) async {
    final action = _cloudUpdate;
    if (action == null) {
      throw StateError('Chưa kết nối lưu trữ Firestore.');
    }

    await action(food);

    if (_items.any((item) => item.id == food.id)) {
      update(food);
    }
  }

  Future<void> removeCloud(String id) async {
    final action = _cloudDelete;
    if (action == null) {
      throw StateError('Chưa kết nối lưu trữ Firestore.');
    }

    await action(id);
    remove(id);
  }

  final List<FoodItem> _items;

  /// Tất cả thực phẩm, hạn dùng gần nhất lên trước.
  List<FoodItem> get items {
    final list = List.of(_items);
    list.sort((a, b) => a.expiryDate.compareTo(b.expiryDate));
    return List.unmodifiable(list);
  }

  int get total => _items.length;

  List<FoodItem> get expired =>
      items.where((e) => e.status == ExpiryStatus.expired).toList();

  List<FoodItem> get expiringSoon =>
      items.where((e) => e.status == ExpiryStatus.expiringSoon).toList();

  /// Quá hạn + sắp hết hạn: những món cần xử lý sớm.
  List<FoodItem> get needAttention =>
      items.where((e) => e.status != ExpiryStatus.fresh).toList();

  List<FoodItem> recentlyAdded({int limit = 3}) {
    final list = List.of(_items)
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    return list.take(limit).toList();
  }

  /// Id mới, không trùng với id hiện có.
  String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  void add(FoodItem item) {
    _items.add(item);
    notifyListeners();
  }

  void update(FoodItem item) {
    final index = _items.indexWhere((e) => e.id == item.id);
    if (index == -1) {
      throw StateError('Không tìm thấy thực phẩm.');
    }
    _items[index] = item;
    notifyListeners();
  }

  void remove(String id) {
    _items.removeWhere((e) => e.id == id);
    notifyListeners();
  }
}
