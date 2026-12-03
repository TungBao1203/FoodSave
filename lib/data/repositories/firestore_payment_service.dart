import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/constants/payment_config.dart';
import 'firestore_family_repository.dart';

class PaymentOrderModel {
  final String orderCode;
  final String userId;
  final String familyId;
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
  final String plan; // 'monthly' | 'yearly' | ''
  final DateTime? expiryDate;
  final List<PaymentOrderModel> paidTransactions;

  const PremiumSubscriptionInfo({
    this.isPremium = false,
    this.plan = '',
    this.expiryDate,
    this.paidTransactions = const [],
  });

  String get planTitle {
    if (plan == 'yearly') return 'Gói Năm (12 tháng)';
    if (plan == 'monthly') return 'Gói Tháng (30 ngày)';
    return 'FoodSave Premium';
  }

  int? get remainingDays {
    if (expiryDate == null) return null;
    final diff = expiryDate!.difference(DateTime.now()).inDays;
    return diff < 0 ? 0 : diff + 1;
  }
}

/// Quản lý đơn hàng thanh toán VietQR thật trên Cloud Firestore (`payment_transactions/{orderCode}`).
///
/// Luồng hoạt động thật 100%:
/// 1. App tạo đơn hàng `PENDING` trên Firestore -> mở mã VietQR động (SePay + TPBank).
/// 2. Người dùng quét mã chuyển tiền thật từ bất kỳ app ngân hàng nào.
/// 3. SePay nhận biến động số dư TPBank -> bắn Webhook về `payment_server`.
/// 4. `payment_server` kiểm tra số tiền & mã đơn -> cập nhật `status: PAID` + `isPremium: true`.
/// 5. [watchOrderStatus] lắng nghe Firestore realtime -> App tự mở khóa Premium sau 1–3 giây!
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

  String _generateOrderCode() {
    final rng = Random.secure();
    final digits = List.generate(6, (_) => rng.nextInt(10)).join();
    return '${PaymentConfig.orderPrefix}$digits';
  }

  /// Tạo đơn thanh toán VietQR thật với trạng thái `PENDING` trên Firestore.
  Future<PaymentOrderModel> createOrder({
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

    // Đảm bảo user đã có nhóm gia đình để kích hoạt Premium cho cả nhà
    final familyGroup = await FirestoreFamilyRepository().getFamilyGroup();
    final orderCode = _generateOrderCode();
    final qrUrl = PaymentConfig.buildSepayQrUrl(
      amount: amount,
      orderCode: orderCode,
    );

    await _txCol.doc(orderCode).set({
      'orderCode': orderCode,
      'userId': user.uid,
      'userEmail': user.email ?? '',
      'familyId': familyGroup.id,
      'familyName': familyGroup.name,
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

  /// Đọc trạng thái gói Premium hiện tại & lịch sử giao dịch VietQR đã thanh toán từ Firestore.
  Future<PremiumSubscriptionInfo> loadSubscriptionInfo() async {
    final user = _currentUser;
    if (user == null) {
      return const PremiumSubscriptionInfo();
    }

    try {
      final userSnap = await _db.collection('users').doc(user.uid).get();
      final userData = userSnap.data() ?? {};

      var isPremium = (userData['isPremium'] as bool?) ?? false;
      final plan = (userData['premiumPlan'] as String?) ?? '';
      final expiryTs = userData['premiumExpiryDate'];
      DateTime? expiryDate =
          expiryTs is Timestamp ? expiryTs.toDate() : null;

      // Kiểm tra nếu gói đã quá hạn sử dụng
      if (isPremium && expiryDate != null && expiryDate.isBefore(DateTime.now())) {
        isPremium = false;
      }

      // Nếu chưa có premium cá nhân, kiểm tra nhóm gia đình hiện tại có đang Premium không
      if (!isPremium) {
        final familyId = userData['familyId'] as String?;
        if (familyId != null && familyId.isNotEmpty) {
          final famSnap = await _db.collection('families').doc(familyId).get();
          if (famSnap.exists && (famSnap.data()?['isPremium'] as bool?) == true) {
            isPremium = true;
          }
        }
      }

      // Tải lịch sử giao dịch của user (dùng 1 điều kiện where để không cần Composite Index)
      final txSnap = await _txCol
          .where('userId', isEqualTo: user.uid)
          .get();

      final paidList = <PaymentOrderModel>[];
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

        paidList.add(
          PaymentOrderModel(
            orderCode: (d['orderCode'] as String?) ?? doc.id,
            userId: user.uid,
            familyId: (d['familyId'] as String?) ?? '',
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

      return PremiumSubscriptionInfo(
        isPremium: isPremium,
        plan: plan,
        expiryDate: expiryDate,
        paidTransactions: paidList,
      );
    } catch (_) {
      return const PremiumSubscriptionInfo();
    }
  }
}
