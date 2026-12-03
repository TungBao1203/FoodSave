import 'package:flutter/foundation.dart';

import '../../../core/constants/payment_config.dart';
import '../../../data/repositories/firestore_payment_service.dart';

enum SubscriptionPlan { monthly, yearly }

class PremiumViewModel extends ChangeNotifier {
  final FirestorePaymentService _paymentService;

  PremiumViewModel({FirestorePaymentService? paymentService})
      : _paymentService = paymentService ?? FirestorePaymentService();

  SubscriptionPlan _selectedPlan = SubscriptionPlan.yearly;
  SubscriptionPlan get selectedPlan => _selectedPlan;

  bool _isProcessing = false;
  bool get isProcessing => _isProcessing;

  bool _isUpgraded = false;
  bool get isUpgraded => _isUpgraded;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  bool get isSignedIn => _paymentService.isSignedIn;

  void selectPlan(SubscriptionPlan plan) {
    _selectedPlan = plan;
    notifyListeners();
  }

  String get selectedPlanKey =>
      _selectedPlan == SubscriptionPlan.yearly ? 'yearly' : 'monthly';

  String get selectedPlanLabel => _selectedPlan == SubscriptionPlan.yearly
      ? 'FoodSave Premium (1 năm)'
      : 'FoodSave Premium (1 tháng)';

  int get selectedAmountVnd => _selectedPlan == SubscriptionPlan.yearly
      ? PaymentConfig.yearlyPriceVnd
      : PaymentConfig.monthlyPriceVnd;

  /// Tạo đơn thanh toán VietQR thật (status: PENDING) trên Cloud Firestore.
  Future<PaymentOrderModel?> createPaymentOrder() async {
    _isProcessing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      return await _paymentService.createOrder(
        plan: selectedPlanKey,
        planLabel: selectedPlanLabel,
        amount: selectedAmountVnd,
      );
    } catch (e) {
      final msg = e.toString();
      _errorMessage =
          msg.startsWith('Exception: ') ? msg.substring(11) : msg;
      return null;
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  Stream<String> watchOrderStatus(String orderCode) =>
      _paymentService.watchOrderStatus(orderCode);

  Future<void> cancelOrder(String orderCode) =>
      _paymentService.cancelOrder(orderCode);

  void markUpgraded() {
    _isUpgraded = true;
    notifyListeners();
  }

  String get ctaButtonText {
    return _selectedPlan == SubscriptionPlan.yearly
        ? 'Thanh toán VietQR • ${PaymentConfig.formatVnd(PaymentConfig.yearlyPriceVnd)}/năm'
        : 'Thanh toán VietQR • ${PaymentConfig.formatVnd(PaymentConfig.monthlyPriceVnd)}/tháng';
  }

  String get pricingSubtext {
    return _selectedPlan == SubscriptionPlan.yearly
        ? '348.000đ/năm • Quét mã VietQR kích hoạt tự động sau 1–3 giây'
        : '59.000đ/tháng • Quét mã VietQR kích hoạt tự động sau 1–3 giây';
  }
}
