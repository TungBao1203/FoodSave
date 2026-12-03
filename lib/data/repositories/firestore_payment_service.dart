import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/constants/payment_config.dart';
import 'firestore_family_repository.dart';

class PaymentOrderModel {
  final String orderCode;
  final String userId;
  final String familyId;
  final String tier; // 'personal' | 'family'
  final int seats; // 1 for personal, 2..10 for family
  final String plan; // 'monthly' | 'yearly'
  final String planLabel;
  final int amount;
  final String qrUrl;
  final String status; // 'PENDING' | 'PAID' | 'CANCELLED'
  final DateTime createdAt;
  final DateTime? paidAt;
  final String? referenceCode;

  const PaymentOrderModel({
    required this.orderCode,
    required this.userId,
    required this.familyId,
    this.tier = 'personal',
    this.seats = 1,
    required this.plan,
    required this.planLabel,
    required this.amount,
    required this.qrUrl,
    this.status = 'PENDING',
    required this.createdAt,
    this.paidAt,
    this.referenceCode,
  });
}

class PremiumSubscriptionInfo {
  final bool isPremium;
  final bool isGrantedSeat;
  final String? grantedByName;
  final String tier; // 'personal' | 'family'
  final String plan; // 'monthly' | 'yearly' | ''
  final int seats; // 1 = cá nhân, 2..10 = gia đình
  final List<String> sharedPremiumUids;
  final DateTime? expiryDate;
  final List<PaymentOrderModel> paidTransactions;

  const PremiumSubscriptionInfo({
    this.isPremium = false,
    this.isGrantedSeat = false,
    this.grantedByName,
    this.tier = 'personal',
    this.plan = '',
    this.seats = 1,
    this.sharedPremiumUids = const [],
    this.expiryDate,
    this.paidTransactions = const [],
  });

  /// Đang sở hữu gói Premium Gia đình (có quyền cấp suất cho người thân)
  bool get isFamilyOwner => isPremium && !isGrantedSeat && seats > 1;

  /// Số suất đã sử dụng (bao gồm bản thân người mua + các thành viên đang được cấp)
  int get usedSeats =>
      isFamilyOwner ? (1 + sharedPremiumUids.length) : (isPremium ? 1 : 0);

  /// Số suất trống còn có thể cấp cho thành viên khác
  int get remainingShareSlots => isFamilyOwner
      ? (seats - 1 - sharedPremiumUids.length).clamp(0, seats)
      : 0;

  String get planTitle {
    if (isGrantedSeat) {
      return grantedByName != null && grantedByName!.isNotEmpty
          ? 'Suất Gia đình (từ $grantedByName)'
          : 'Suất Premium Gia đình';
    }
    final period = plan == 'yearly'
        ? '1 năm'
        : plan == 'monthly'
            ? '1 tháng'
            : '';
    if (tier == 'family' || seats > 1) {
      return period.isNotEmpty
          ? 'Gói Gia đình ($seats suất • $period)'
          : 'Gói Gia đình ($seats suất)';
    }
    if (plan == 'yearly') return 'Gói Cá nhân (1 năm)';
    if (plan == 'monthly') return 'Gói Cá nhân (1 tháng)';
    return 'FoodSave Premium';
  }

  int? get remainingDays {
    if (expiryDate == null) return null;
    final diff = expiryDate!.difference(DateTime.now()).inDays;
    return diff < 0 ? 0 : diff + 1;
  }
}

/// Quản lý đơn hàng thanh toán VietQR & cấp/thu hồi suất Premium Gia đình trên Cloud Firestore.
class FirestorePaymentService {
  static final FirestorePaymentService _instance =
      FirestorePaymentService._internal();
  factory FirestorePaymentService() => _instance;
  FirestorePaymentService._internal();

  User? get _currentUser {
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  bool get isSignedIn => _currentUser != null;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _txCol =>
      _db.collection('payment_transactions');
  CollectionReference<Map<String, dynamic>> get _usersCol =>
      _db.collection('users');

  String _generateOrderCode() {
    final rng = Random.secure();
    final digits = List.generate(6, (_) => rng.nextInt(10)).join();
    return '${PaymentConfig.orderPrefix}$digits';
  }

  bool _isSelfPaidActive(Map<String, dynamic>? data) {
    if (data == null) return false;
    final flag = (data['isPremium'] as bool?) ?? false;
    if (!flag) return false;
    final expiryTs = data['premiumExpiryDate'];
    if (expiryTs is Timestamp && expiryTs.toDate().isBefore(DateTime.now())) {
      return false;
    }
    return true;
  }

  /// Kiểm tra 1 tài khoản [uid] có đang có quyền Premium hợp lệ hay không
  /// (tự mua Cá nhân/Gia đình còn hạn HOẶC đang giữ suất Gia đình hợp lệ từ chủ hộ khác).
  Future<bool> isUserEffectivelyPremium(String uid) async {
    try {
      final snap = await _usersCol.doc(uid).get();
      final data = snap.data();
      if (_isSelfPaidActive(data)) return true;

      final granterUid = data?['grantedPremiumByUid'] as String?;
      if (granterUid == null || granterUid.isEmpty || granterUid == uid) {
        return false;
      }

      final granterSnap = await _usersCol.doc(granterUid).get();
      final granterData = granterSnap.data();
      if (!_isSelfPaidActive(granterData)) return false;

      final granterSeats = (granterData?['premiumSeats'] as num?)?.toInt() ?? 1;
      if (granterSeats <= 1) return false;

      final shared =
          List<String>.from(granterData?['sharedPremiumUids'] ?? const []);
      return shared.contains(uid);
    } catch (_) {
      return false;
    }
  }

  /// Tạo đơn thanh toán VietQR thật với trạng thái `PENDING` trên Firestore.
  Future<PaymentOrderModel> createOrder({
    required String tier,
    required int seats,
    required String plan,
    required String planLabel,
    required int amount,
  }) async {
    final user = _currentUser;
    if (user == null) {
      throw Exception(
        'Vui lòng đăng nhập tài khoản FoodSave trước khi nâng cấp Premium.',
      );
    }

    final familyGroup = await FirestoreFamilyRepository().getFamilyGroup();
    final orderCode = _generateOrderCode();
    final qrUrl = PaymentConfig.buildSepayQrUrl(
      amount: amount,
      orderCode: orderCode,
    );

    final normalizedTier = tier == 'family' ? 'family' : 'personal';
    final normalizedSeats = normalizedTier == 'family'
        ? seats.clamp(
            PaymentConfig.minFamilySeats,
            PaymentConfig.maxFamilySeats,
          )
        : 1;

    await _txCol.doc(orderCode).set({
      'orderCode': orderCode,
      'userId': user.uid,
      'userEmail': user.email ?? '',
      'familyId': familyGroup.id,
      'familyName': familyGroup.name,
      'tier': normalizedTier,
      'seats': normalizedSeats,
      'plan': plan,
      'planLabel': planLabel,
      'amount': amount,
      'bank': PaymentConfig.bankCode,
      'accountNumber': PaymentConfig.accountNumber,
      'accountName': PaymentConfig.accountName,
      'qrUrl': qrUrl,
      'status': 'PENDING',
      'createdAt': FieldValue.serverTimestamp(),
    });

    return PaymentOrderModel(
      orderCode: orderCode,
      userId: user.uid,
      familyId: familyGroup.id,
      tier: normalizedTier,
      seats: normalizedSeats,
      plan: plan,
      planLabel: planLabel,
      amount: amount,
      qrUrl: qrUrl,
      status: 'PENDING',
      createdAt: DateTime.now(),
    );
  }

  /// Lắng nghe trạng thái thanh toán theo thời gian thực từ Firestore.
  Stream<String> watchOrderStatus(String orderCode) {
    return _txCol.doc(orderCode).snapshots().map((snap) {
      if (!snap.exists) return 'PENDING';
      return (snap.data()?['status'] as String?) ?? 'PENDING';
    });
  }

  /// Hủy đơn đang chờ nếu người dùng đóng màn hình trước khi chuyển khoản.
  Future<void> cancelOrder(String orderCode) async {
    try {
      final doc = await _txCol.doc(orderCode).get();
      if (doc.exists && doc.data()?['status'] == 'PENDING') {
        await doc.reference.update({
          'status': 'CANCELLED',
          'cancelledAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (_) {}
  }

  /// Đọc trạng thái gói Premium hiện tại (Cá nhân, Gia đình theo suất, hoặc Suất được cấp).
  Future<PremiumSubscriptionInfo> loadSubscriptionInfo() async {
    final user = _currentUser;
    if (user == null) {
      return const PremiumSubscriptionInfo();
    }

    var isPremium = false;
    var isGrantedSeat = false;
    String? grantedByName;
    var tier = 'personal';
    var plan = '';
    var seats = 1;
    var sharedUids = <String>[];
    DateTime? expiryDate;

    try {
      final userSnap = await _usersCol.doc(user.uid).get();
      final userData = userSnap.data() ?? {};

      final selfActive = _isSelfPaidActive(userData);
      if (selfActive) {
        isPremium = true;
        plan = (userData['premiumPlan'] as String?) ?? '';
        seats = (userData['premiumSeats'] as num?)?.toInt() ?? 1;
        tier = (userData['premiumTier'] as String?) ??
            (seats > 1 ? 'family' : 'personal');
        sharedUids =
            List<String>.from(userData['sharedPremiumUids'] ?? const []);
        final expiryTs = userData['premiumExpiryDate'];
        expiryDate = expiryTs is Timestamp ? expiryTs.toDate() : null;
      } else {
        // Kiểm tra có đang giữ suất Premium Gia đình hợp lệ từ người thân không
        final granterUid = userData['grantedPremiumByUid'] as String?;
        if (granterUid != null &&
            granterUid.isNotEmpty &&
            granterUid != user.uid) {
          final granterSnap = await _usersCol.doc(granterUid).get();
          final granterData = granterSnap.data();
          if (_isSelfPaidActive(granterData)) {
            final granterSeats =
                (granterData?['premiumSeats'] as num?)?.toInt() ?? 1;
            final granterShared = List<String>.from(
              granterData?['sharedPremiumUids'] ?? const [],
            );
            if (granterSeats > 1 && granterShared.contains(user.uid)) {
              isPremium = true;
              isGrantedSeat = true;
              grantedByName = (granterData?['displayName'] as String?)?.trim();
              tier = 'family';
              plan = (granterData?['premiumPlan'] as String?) ?? '';
              seats = 1;
              final expiryTs = granterData?['premiumExpiryDate'];
              expiryDate = expiryTs is Timestamp ? expiryTs.toDate() : null;
            }
          }
        }
      }
    } catch (_) {}

    // Tải lịch sử giao dịch đã thanh toán tách riêng để không bao giờ ghi đè mất trạng thái isPremium
    final paidList = <PaymentOrderModel>[];
    try {
      final txSnap = await _txCol.where('userId', isEqualTo: user.uid).get();
      for (final doc in txSnap.docs) {
        final d = doc.data();
        final status = (d['status'] as String?) ?? 'PENDING';
        if (status.toUpperCase() != 'PAID') continue;

        final createdTs = d['createdAt'];
        final paidTs = d['paidAt'];
        final createdAt =
            createdTs is Timestamp ? createdTs.toDate() : DateTime.now();
        final paidAt = paidTs is Timestamp ? paidTs.toDate() : createdAt;
        final txPlan = (d['plan'] as String?) ?? 'monthly';
        final txTier = (d['tier'] as String?) ?? 'personal';
        final txSeats = (d['seats'] as num?)?.toInt() ?? 1;

        paidList.add(
          PaymentOrderModel(
            orderCode: (d['orderCode'] as String?) ?? doc.id,
            userId: user.uid,
            familyId: (d['familyId'] as String?) ?? '',
            tier: txTier,
            seats: txSeats,
            plan: txPlan,
            planLabel: (d['planLabel'] as String?) ??
                (txPlan == 'yearly'
                    ? 'FoodSave Premium (1 năm)'
                    : 'FoodSave Premium (1 tháng)'),
            amount: (d['paidAmount'] as num?)?.toInt() ??
                (d['amount'] as num?)?.toInt() ??
                0,
            qrUrl: (d['qrUrl'] as String?) ?? '',
            status: 'PAID',
            createdAt: createdAt,
            paidAt: paidAt,
            referenceCode: d['referenceCode'] as String?,
          ),
        );
      }

      paidList.sort((a, b) {
        final da = a.paidAt ?? a.createdAt;
        final db = b.paidAt ?? b.createdAt;
        return db.compareTo(da);
      });
    } catch (_) {}

    return PremiumSubscriptionInfo(
      isPremium: isPremium,
      isGrantedSeat: isGrantedSeat,
      grantedByName: grantedByName,
      tier: tier,
      plan: plan,
      seats: seats,
      sharedPremiumUids: sharedUids,
      expiryDate: expiryDate,
      paidTransactions: paidList,
    );
  }

  /// Chủ sở hữu gói Premium Gia đình cấp 1 suất cho [recipientUid] trong [familyId].
  Future<void> grantPremiumSeat({
    required String recipientUid,
    required String familyId,
  }) async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('Vui lòng đăng nhập để quản lý suất Premium.');
    }
    if (recipientUid == user.uid) {
      throw Exception('Bạn đã tự có sẵn suất Premium của chính mình.');
    }

    final ownerSnap = await _usersCol.doc(user.uid).get();
    final ownerData = ownerSnap.data();
    if (!_isSelfPaidActive(ownerData)) {
      throw Exception('Gói Premium của bạn chưa kích hoạt hoặc đã hết hạn.');
    }

    final totalSeats = (ownerData?['premiumSeats'] as num?)?.toInt() ?? 1;
    if (totalSeats <= 1) {
      throw Exception(
        'Gói Cá nhân chỉ dành cho 1 người. Hãy nâng lên Gói Gia đình để chia sẻ suất cho người thân.',
      );
    }

    final sharedUids =
        List<String>.from(ownerData?['sharedPremiumUids'] ?? const []);
    if (sharedUids.contains(recipientUid)) return;

    final maxShareable = totalSeats - 1;
    if (sharedUids.length >= maxShareable) {
      throw Exception(
        'Bạn đã dùng hết $totalSeats/$totalSeats suất Premium. Hãy thu hồi bớt hoặc nâng thêm suất ở màn FoodSave Premium.',
      );
    }

    // Kiểm tra người nhận có tự mua gói Premium riêng chưa
    final recipientSnap = await _usersCol.doc(recipientUid).get();
    final recipientData = recipientSnap.data();
    if (_isSelfPaidActive(recipientData)) {
      throw Exception('Thành viên này đã tự có gói Premium riêng rồi.');
    }

    final existingGranter = recipientData?['grantedPremiumByUid'] as String?;
    if (existingGranter != null &&
        existingGranter.isNotEmpty &&
        existingGranter != user.uid) {
      final isStillValid = await isUserEffectivelyPremium(recipientUid);
      if (isStillValid) {
        throw Exception(
          'Thành viên này đang được cấp suất Premium từ một thành viên khác.',
        );
      }
    }

    final batch = _db.batch();
    batch.set(
      _usersCol.doc(user.uid),
      {
        'sharedPremiumUids': FieldValue.arrayUnion([recipientUid]),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    batch.set(
      _usersCol.doc(recipientUid),
      {
        'grantedPremiumByUid': user.uid,
        'grantedPremiumFamilyId': familyId,
        if (ownerData?['premiumExpiryDate'] != null)
          'grantedPremiumExpiryDate': ownerData!['premiumExpiryDate'],
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  /// Thu hồi suất Premium đã cấp cho [recipientUid], trả lại suất trống cho chủ gói.
  Future<void> revokePremiumSeat({required String recipientUid}) async {
    final user = _currentUser;
    if (user == null) {
      throw Exception('Vui lòng đăng nhập để quản lý suất Premium.');
    }

    final batch = _db.batch();
    batch.set(
      _usersCol.doc(user.uid),
      {
        'sharedPremiumUids': FieldValue.arrayRemove([recipientUid]),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    batch.set(
      _usersCol.doc(recipientUid),
      {
        'grantedPremiumByUid': FieldValue.delete(),
        'grantedPremiumFamilyId': FieldValue.delete(),
        'grantedPremiumExpiryDate': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  /// Tự động thu hồi suất khi thành viên rời nhóm hoặc bị xóa khỏi [familyId]:
  /// - Nếu [memberUid] đang nhận suất tại nhóm này -> trả lại suất cho người cấp.
  /// - Nếu [memberUid] là chủ gói Family đã cấp suất cho người khác trong nhóm này -> thu hồi các suất đó.
  Future<void> cleanupSeatsOnMemberLeave({
    required String memberUid,
    required String familyId,
  }) async {
    try {
      final memberSnap = await _usersCol.doc(memberUid).get();
      final data = memberSnap.data();
      if (data == null) return;

      final batch = _db.batch();
      var hasWrites = false;

      // 1. Thành viên rời nhóm là người ĐƯỢC CẤP suất trong nhóm này
      final granterUid = data['grantedPremiumByUid'] as String?;
      final grantedFam = data['grantedPremiumFamilyId'] as String?;
      if (granterUid != null &&
          granterUid.isNotEmpty &&
          grantedFam == familyId) {
        batch.set(
          _usersCol.doc(granterUid),
          {
            'sharedPremiumUids': FieldValue.arrayRemove([memberUid]),
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        batch.set(
          _usersCol.doc(memberUid),
          {
            'grantedPremiumByUid': FieldValue.delete(),
            'grantedPremiumFamilyId': FieldValue.delete(),
            'grantedPremiumExpiryDate': FieldValue.delete(),
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        hasWrites = true;
      }

      // 2. Thành viên rời nhóm là NGƯỜI CẤP suất cho các thành viên khác trong nhóm này
      final sharedUids =
          List<String>.from(data['sharedPremiumUids'] ?? const []);
      if (sharedUids.isNotEmpty) {
        final toRevoke = <String>[];
        for (final recUid in sharedUids) {
          final recSnap = await _usersCol.doc(recUid).get();
          if (recSnap.data()?['grantedPremiumFamilyId'] == familyId) {
            toRevoke.add(recUid);
          }
        }
        if (toRevoke.isNotEmpty) {
          batch.set(
            _usersCol.doc(memberUid),
            {
              'sharedPremiumUids': FieldValue.arrayRemove(toRevoke),
              'updatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
          for (final recUid in toRevoke) {
            batch.set(
              _usersCol.doc(recUid),
              {
                'grantedPremiumByUid': FieldValue.delete(),
                'grantedPremiumFamilyId': FieldValue.delete(),
                'grantedPremiumExpiryDate': FieldValue.delete(),
                'updatedAt': FieldValue.serverTimestamp(),
              },
              SetOptions(merge: true),
            );
          }
          hasWrites = true;
        }
      }

      if (hasWrites) {
        await batch.commit();
      }
    } catch (_) {}
  }

  /// Thu hồi toàn bộ suất Premium gắn với [familyId] khi nhóm bị giải tán.
  Future<void> cleanupSeatsOnGroupDelete({
    required String familyId,
    required List<String> memberIds,
  }) async {
    for (final uid in memberIds) {
      await cleanupSeatsOnMemberLeave(memberUid: uid, familyId: familyId);
    }
  }

  /// Tải toàn bộ lịch sử giao dịch VietQR của người dùng hiện tại (cho mục Lịch sử giao dịch trong Cài đặt).
  Future<List<PaymentOrderModel>> loadAllTransactions() async {
    final user = _currentUser;
    if (user == null) return const [];

    try {
      final txSnap = await _txCol.where('userId', isEqualTo: user.uid).get();
      final list = <PaymentOrderModel>[];

      for (final doc in txSnap.docs) {
        final d = doc.data();
        final status = ((d['status'] as String?) ?? 'PENDING').toUpperCase();
        final createdTs = d['createdAt'];
        final paidTs = d['paidAt'];
        final createdAt =
            createdTs is Timestamp ? createdTs.toDate() : DateTime.now();
        final paidAt = paidTs is Timestamp ? paidTs.toDate() : null;
        final txPlan = (d['plan'] as String?) ?? 'monthly';
        final txTier = (d['tier'] as String?) ?? 'personal';
        final txSeats = (d['seats'] as num?)?.toInt() ?? 1;

        list.add(
          PaymentOrderModel(
            orderCode: (d['orderCode'] as String?) ?? doc.id,
            userId: user.uid,
            familyId: (d['familyId'] as String?) ?? '',
            tier: txTier,
            seats: txSeats,
            plan: txPlan,
            planLabel: (d['planLabel'] as String?) ??
                (txPlan == 'yearly'
                    ? 'FoodSave Premium (1 năm)'
                    : 'FoodSave Premium (1 tháng)'),
            amount: (d['paidAmount'] as num?)?.toInt() ??
                (d['amount'] as num?)?.toInt() ??
                0,
            qrUrl: (d['qrUrl'] as String?) ?? '',
            status: status,
            createdAt: createdAt,
            paidAt: paidAt,
            referenceCode: d['referenceCode'] as String?,
          ),
        );
      }

      list.sort((a, b) {
        final da = a.paidAt ?? a.createdAt;
        final db = b.paidAt ?? b.createdAt;
        return db.compareTo(da);
      });
      return list;
    } catch (_) {
      return const [];
    }
  }
}
