import 'dart:async';

import '../../data/repositories/firestore_family_repository.dart';
import '../../data/repositories/firestore_food_repository.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../features/fridge/data/food_shared_adapter.dart';
import '../../data/models/food_model.dart';
import 'food_repository.dart';

/// Chỉ đồng bộ đọc ở giai đoạn 2A.
/// Ghi Firestore sẽ được nối riêng ở giai đoạn 2B.
class FoodFirestoreSync {
  FoodFirestoreSync(this.repository) {
    repository.configureCloud(
      onAdd: (food) => _remote.addFood(FoodSharedAdapter.toLegacy(food)),
      onUpdate: (food) => _remote.updateFood(FoodSharedAdapter.toLegacy(food)),
      onDelete: (id) => _remote.deleteFood(id),
    );

    _authSubscription =
        FirebaseAuth.instance.authStateChanges().listen(_onAuthChanged);
  }

  final FoodRepository repository;
  final FirestoreFoodRepository _remote = FirestoreFoodRepository();
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _foodsSubscription;

  String? _familyId;
  int _generation = 0;
  bool _ensuredFamilyForSession = false;

  void _onAuthChanged(User? user) {
    final generation = ++_generation;

    _userSubscription?.cancel();
    _foodsSubscription?.cancel();
    _familyId = null;
    _ensuredFamilyForSession = false;

    if (user == null) {
      repository.replaceAll([]);
      return;
    }

    // Không giữ dữ liệu gia đình cũ khi đổi tài khoản.
    repository.replaceAll([]);

    _userSubscription =
        _db.collection('users').doc(user.uid).snapshots().listen(
      (snapshot) {
        if (generation != _generation) return;

        final familyId = snapshot.data()?['familyId'] as String?;

        if (familyId == _familyId) return;

        _familyId = familyId;
        _foodsSubscription?.cancel();
        repository.replaceAll([]);

        if (familyId == null || familyId.isEmpty) {
          if (!_ensuredFamilyForSession) {
            _ensuredFamilyForSession = true;
            unawaited(
              FirestoreFamilyRepository().getFamilyGroup().then<void>(
                (_) {},
                onError: (Object e) {
                  debugPrint('FoodSave: tự khởi tạo gia đình thất bại: $e');
                },
              ),
            );
          }
          return;
        }

        _foodsSubscription = _db
            .collection('families')
            .doc(familyId)
            .collection('foods')
            .snapshots()
            .listen(
          (result) {
            if (generation != _generation || familyId != _familyId) {
              return;
            }

            try {
              final foods = <FoodModel>[];

              for (final doc in result.docs) {
                foods.add(FoodModel.fromJson({
                  ...doc.data(),
                  'id': doc.id,
                }));
              }

              repository.replaceAll(
                foods.map(FoodSharedAdapter.toShared).toList(),
              );

              debugPrint(
                'FoodSave: đã đồng bộ ${foods.length} thực phẩm '
                'từ Firestore.',
              );
            } catch (error) {
              debugPrint('FoodSave: lỗi dữ liệu thực phẩm: $error');
            }
          },
          onError: (Object error) {
            debugPrint(
              'FoodSave: không đọc được foods. '
              'Kiểm tra Firestore Rules: $error',
            );
          },
        );
      },
      onError: (Object error) {
        debugPrint(
          'FoodSave: không đọc được hồ sơ người dùng: $error',
        );
      },
    );
  }

  void dispose() {
    ++_generation;
    _authSubscription?.cancel();
    _userSubscription?.cancel();
    _foodsSubscription?.cancel();
  }
}
