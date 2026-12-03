import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/food_condition_check.dart';
import 'food_condition_repository.dart';
import 'firestore_food_repository.dart';

/// Lịch sử kiểm tra của từng thực phẩm trong gia đình.
/// Không lưu ảnh nhị phân hoặc đường dẫn ảnh local lên Firestore.
class FirestoreFoodConditionRepository implements IFoodConditionRepository {
  FirestoreFoodConditionRepository({
    FirebaseFirestore? firestore,
    FirestoreFoodRepository? foodRepository,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _foods = foodRepository ?? FirestoreFoodRepository();

  final FirebaseFirestore _db;
  final FirestoreFoodRepository _foods;

  Future<CollectionReference<Map<String, dynamic>>> _checks(
    String foodId,
  ) async {
    if (foodId.trim().isEmpty || foodId.contains('/')) {
      throw ArgumentError('Mã thực phẩm không hợp lệ.');
    }

    final familyId = await _foods.getActiveFamilyId();

    return _db
        .collection('families')
        .doc(familyId)
        .collection('foods')
        .doc(foodId)
        .collection('checks');
  }

  @override
  Future<void> addCheck(FoodConditionCheck check) async {
    if (check.id.trim().isEmpty ||
        check.id.contains('/') ||
        check.foodId.trim().isEmpty) {
      throw ArgumentError('Thông tin lần kiểm tra không hợp lệ.');
    }

    final collection = await _checks(check.foodId);
    final document = collection.doc(check.id);

    // Không ghi đè một lần kiểm tra đã tồn tại.
    await _db.runTransaction((transaction) async {
      final existing = await transaction.get(document);

      if (existing.exists) {
        throw StateError('Lần kiểm tra đã tồn tại.');
      }

      final data = check.toJson()
        ..remove('id')
        ..remove('beforeImageUrl')
        ..remove('afterImageUrl');

      transaction.set(document, {
        ...data,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<List<FoodConditionCheck>> getChecksByFoodId(
    String foodId,
  ) async {
    final collection = await _checks(foodId);
    final snapshot = await collection.get();

    final checks = snapshot.docs.map((document) {
      return FoodConditionCheck.fromJson({
        ...document.data(),
        'id': document.id,
        'foodId': foodId,
      });
    }).toList();

    checks.sort((a, b) => b.checkedAt.compareTo(a.checkedAt));

    return List.unmodifiable(checks);
  }

  @override
  Future<void> deleteChecksByFoodId(String foodId) async {
    final collection = await _checks(foodId);

    // Chia nhỏ để tránh vượt giới hạn ghi của batch.
    while (true) {
      final snapshot = await collection.limit(200).get();

      if (snapshot.docs.isEmpty) return;

      final batch = _db.batch();

      for (final document in snapshot.docs) {
        batch.delete(document.reference);
      }

      await batch.commit();
    }
  }
}
