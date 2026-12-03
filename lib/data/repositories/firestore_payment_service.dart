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
  });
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
}
