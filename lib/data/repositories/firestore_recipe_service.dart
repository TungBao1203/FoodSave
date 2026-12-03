import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/recipe_model.dart';
import 'firestore_family_repository.dart';

/// Kết quả ghi nhận sau khi người dùng bấm "Đã nấu xong" ở Màn hình 08.
class CookingCompletionResult {
  final int pointsEarned;
  final int totalFamilyPoints;
  final int rescuedIngredientsCount;
  final bool savedToCloud;

  const CookingCompletionResult({
    required this.pointsEarned,
    required this.totalFamilyPoints,
    required this.rescuedIngredientsCount,
    required this.savedToCloud,
  });
}

/// Dịch vụ lưu trữ Cloud Firestore cho Màn hình 07 & 08:
/// - `users/{uid}/saved_recipes/{recipeId}`: Công thức đã bookmark (kể cả món Gemini AI tạo)
/// - `families/{familyId}/cooking_history/{docId}`: Lịch sử các món đã nấu
/// - `families/{familyId}`: Cộng dồn `points`, `totalCookedCount`, `totalRescuedIngredients`
///
/// Tự động bỏ qua an toàn khi ở chế độ Demo (chưa đăng nhập FirebaseAuth).
class FirestoreRecipeService {
  static final FirestoreRecipeService _instance =
      FirestoreRecipeService._internal();
  factory FirestoreRecipeService() => _instance;
  FirestoreRecipeService._internal();

  User? get _currentUser {
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  String? get currentUid => _currentUser?.uid;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  String _resolveUserName(User user) {
    final dn = user.displayName?.trim() ?? '';
    if (dn.isNotEmpty) return dn;
    final email = user.email?.trim() ?? '';
    if (email.contains('@')) return email.split('@').first;
    return 'Thành viên';
  }

  // ---------------- 1. BOOKMARK CÔNG THỨC THẬT ----------------

  Future<List<RecipeModel>> loadSavedRecipes() async {
    final user = _currentUser;
    if (user == null) return const [];

    try {
      final snap = await _db
          .collection('users')
          .doc(user.uid)
          .collection('saved_recipes')
          .get();

      final items = <MapEntry<DateTime, RecipeModel>>[];
      for (final doc in snap.docs) {
        final data = doc.data();
        final savedTs = data['savedAt'];
        final savedAt = savedTs is Timestamp ? savedTs.toDate() : DateTime(2000);
        final recipe = RecipeModel.fromJson({
          ...data,
          'id': (data['id'] as String?)?.isNotEmpty == true ? data['id'] : doc.id,
          'isBookmarked': true,
        });
        items.add(MapEntry(savedAt, recipe));
      }

      items.sort((a, b) => b.key.compareTo(a.key));
      return items.map((e) => e.value).toList();
    } catch (e) {
      debugPrint('FirestoreRecipeService.loadSavedRecipes error: $e');
      return const [];
    }
  }

  Future<void> saveBookmark(RecipeModel recipe) async {
    final user = _currentUser;
    if (user == null) return;

    try {
      final payload = recipe.copyWith(isBookmarked: true).toJson();
      payload['savedAt'] = FieldValue.serverTimestamp();

      await _db
          .collection('users')
          .doc(user.uid)
          .collection('saved_recipes')
          .doc(recipe.id)
          .set(payload, SetOptions(merge: true));
    } catch (e) {
      debugPrint('FirestoreRecipeService.saveBookmark error: $e');
    }
  }

  Future<void> removeBookmark(String recipeId) async {
    final user = _currentUser;
    if (user == null) return;

    try {
      await _db
          .collection('users')
          .doc(user.uid)
          .collection('saved_recipes')
          .doc(recipeId)
          .delete();
    } catch (e) {
      debugPrint('FirestoreRecipeService.removeBookmark error: $e');
    }
  }

  // ---------------- 2. LỊCH SỬ NẤU ĂN & ĐIỂM THƯỞNG GIA ĐÌNH ----------------

  Future<CookingCompletionResult> recordCookingCompleted(
    RecipeModel recipe, {
    required int servings,
  }) async {
    const pointsEarned = 50;
    final rescuedCount = recipe.expiringIngredientsCount;
    final user = _currentUser;

    if (user == null) {
      return CookingCompletionResult(
        pointsEarned: pointsEarned,
        totalFamilyPoints: pointsEarned,
        rescuedIngredientsCount: rescuedCount,
        savedToCloud: false,
      );
    }

    try {
      // Đảm bảo user đã có nhóm gia đình trên Firestore
      final familyGroup = await FirestoreFamilyRepository().getFamilyGroup();
      final familyRef = _db.collection('families').doc(familyGroup.id);
      final userRef = _db.collection('users').doc(user.uid);

      // 1. Lưu bản ghi vào sub-collection `families/{familyId}/cooking_history`
      await familyRef.collection('cooking_history').add({
        'recipeId': recipe.id,
        'recipeTitle': recipe.title,
        'servings': servings,
        'rescuedIngredientsCount': rescuedCount,
        'availableIngredientsCount': recipe.availableIngredientsCount,
        'totalIngredientsCount': recipe.totalIngredientsCount,
        'pointsEarned': pointsEarned,
        'cookedByUid': user.uid,
        'cookedByName': _resolveUserName(user),
        'cookedAt': FieldValue.serverTimestamp(),
      });

      // 2. Cộng dồn điểm thưởng & thống kê giải cứu cho cả nhóm gia đình
      await familyRef.set({
        'points': FieldValue.increment(pointsEarned),
        'totalCookedCount': FieldValue.increment(1),
        'totalRescuedIngredients': FieldValue.increment(rescuedCount),
        'lastCookedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // 3. Cộng dồn điểm thưởng cá nhân
      await userRef.set({
        'points': FieldValue.increment(pointsEarned),
        'cookedCount': FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // 4. Đọc lại tổng điểm mới nhất của gia đình để hiển thị trên hộp thoại chúc mừng
      final updatedFamSnap = await familyRef.get();
      final totalPoints =
          (updatedFamSnap.data()?['points'] as num?)?.toInt() ?? pointsEarned;

      return CookingCompletionResult(
        pointsEarned: pointsEarned,
        totalFamilyPoints: totalPoints,
        rescuedIngredientsCount: rescuedCount,
        savedToCloud: true,
      );
    } catch (e) {
      debugPrint('FirestoreRecipeService.recordCookingCompleted error: $e');
      return CookingCompletionResult(
        pointsEarned: pointsEarned,
        totalFamilyPoints: pointsEarned,
        rescuedIngredientsCount: rescuedCount,
        savedToCloud: false,
      );
    }
  }
}
