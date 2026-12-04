import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/food_model.dart';
import 'firestore_family_repository.dart';
import 'food_repository.dart';

/// Lưu thực phẩm theo gia đình đang hoạt động.
///
/// Firestore:
/// users/{uid}.familyId
/// families/{familyId}.memberIds
/// families/{familyId}/foods/{foodId}
class FirestoreFoodRepository implements IFoodRepository {
  FirestoreFoodRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  /// Xác định đúng gia đình hiện tại của người đăng nhập.
  /// Nếu tài khoản mới chưa có `familyId`, tự động khởi tạo nhóm mặc định "Nhà mình".
  Future<String> getActiveFamilyId() async {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('Vui lòng đăng nhập để sử dụng tủ lạnh.');
    }

    var userDoc = await _db.collection('users').doc(user.uid).get();
    var familyId = userDoc.data()?['familyId'];

    if (familyId is! String || familyId.trim().isEmpty) {
      await FirestoreFamilyRepository().getFamilyGroup();
      userDoc = await _db.collection('users').doc(user.uid).get();
      familyId = userDoc.data()?['familyId'];
    }

    if (familyId is! String || familyId.trim().isEmpty) {
      throw StateError(
        'Tài khoản chưa có gia đình đang hoạt động.',
      );
    }

    var familyDoc = await _db.collection('families').doc(familyId).get();
    final initialMembers = familyDoc.data()?['memberIds'];
    final isValidMember = familyDoc.exists &&
        initialMembers is List &&
        initialMembers.contains(user.uid);

    if (!isValidMember) {
      await FirestoreFamilyRepository().getFamilyGroup();
      userDoc = await _db.collection('users').doc(user.uid).get();
      familyId = userDoc.data()?['familyId'];
      if (familyId is String && familyId.trim().isNotEmpty) {
        familyDoc = await _db.collection('families').doc(familyId).get();
      }
    }

    if (familyId is! String || familyId.trim().isEmpty) {
      throw StateError(
        'Tài khoản chưa có gia đình đang hoạt động.',
      );
    }

    if (!familyDoc.exists) {
      throw StateError('Gia đình không còn tồn tại.');
    }

    final members = familyDoc.data()?['memberIds'];

    if (members is! List || !members.contains(user.uid)) {
      throw StateError(
        'Tài khoản không thuộc gia đình đang chọn.',
      );
    }

    return familyId;
  }

  Future<CollectionReference<Map<String, dynamic>>> _foods() async {
    final familyId = await getActiveFamilyId();

    return _db.collection('families').doc(familyId).collection('foods');
  }

  FoodModel _decode(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();

    if (data == null) {
      throw StateError('Dữ liệu thực phẩm không tồn tại.');
    }

    return FoodModel.fromJson({
      ...data,
      'id': document.id,
    });
  }

  Map<String, dynamic> _encode(FoodModel food) {
    final data = food.toJson();

    // ID nằm ở khóa document, không cho dữ liệu ghi đè ID.
    data.remove('id');

    return data;
  }

  void _validate(FoodModel food) {
    if (food.id.trim().isEmpty) {
      throw ArgumentError('ID thực phẩm không được để trống.');
    }

    if (food.id.contains('/')) {
      throw ArgumentError('ID thực phẩm không hợp lệ.');
    }

    if (food.name.trim().isEmpty) {
      throw ArgumentError('Tên thực phẩm không được để trống.');
    }

    if (!food.quantity.isFinite || food.quantity <= 0) {
      throw ArgumentError('Số lượng phải lớn hơn 0.');
    }

    if (food.unit.trim().isEmpty) {
      throw ArgumentError('Đơn vị thực phẩm không được để trống.');
    }
  }

  @override
  Future<List<FoodModel>> getFoods() async {
    final collection = await _foods();
    final snapshot = await collection.get();

    final foods = snapshot.docs.map(_decode).toList();

    foods.sort(
      (a, b) => a.remainingDays.compareTo(b.remainingDays),
    );

    return foods;
  }

  @override
  Future<FoodModel?> getFoodById(String id) async {
    final collection = await _foods();
    final document = await collection.doc(id).get();

    if (!document.exists) return null;

    return _decode(document);
  }

  @override
  Future<void> addFood(FoodModel food) async {
    _validate(food);

    final collection = await _foods();
    final document = collection.doc(food.id);

    await _db.runTransaction((transaction) async {
      final existing = await transaction.get(document);

      if (existing.exists) {
        throw StateError(
          'Thực phẩm với ID ${food.id} đã tồn tại.',
        );
      }

      transaction.set(document, {
        ..._encode(food),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<void> updateFood(FoodModel food) async {
    _validate(food);

    final collection = await _foods();

    await collection.doc(food.id).update({
      ..._encode(food),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deleteFood(String id) async {
    if (id.trim().isEmpty) {
      throw ArgumentError('ID thực phẩm không hợp lệ.');
    }

    final collection = await _foods();
    await collection.doc(id).delete();
  }
}
