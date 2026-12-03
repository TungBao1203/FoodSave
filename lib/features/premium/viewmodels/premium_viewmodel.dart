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

  bool _isLoadingStatus = false;
  bool get isLoadingStatus => _isLoadingStatus;

  bool _isProcessing = false;
  bool get isProcessing => _isProcessing;

  PremiumSubscriptionInfo _subscription = const PremiumSubscriptionInfo();
  PremiumSubscriptionInfo get subscription => _subscription;

  bool get isUpgraded => _subscription.isPremium;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  bool get isSignedIn => _paymentService.isSignedIn;

  Future<void> loadSubscriptionStatus() async {
    _isLoadingStatus = true;
    notifyListeners();
    try {
      _subscription = await _paymentService.loadSubscriptionInfo();
    } finally {
      _isLoadingStatus = false;
      notifyListeners();
    }
  }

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

  String get ctaButtonText {
    final prefix = _subscription.isPremium ? 'Gia hạn thêm' : 'Thanh toán VietQR';
    return _selectedPlan == SubscriptionPlan.yearly
        ? '$prefix • ${PaymentConfig.formatVnd(PaymentConfig.yearlyPriceVnd)}/năm'
        : '$prefix • ${PaymentConfig.formatVnd(PaymentConfig.monthlyPriceVnd)}/tháng';
  }

  String get pricingSubtext {
    if (_subscription.isPremium) {
      return 'Thời hạn gói mới sẽ được cộng dồn trực tiếp vào ngày hết hạn hiện tại';
    }
    return _selectedPlan == SubscriptionPlan.yearly
        ? '348.000đ/năm • Quét mã VietQR kích hoạt tự động sau 1–3 giây'
        : '59.000đ/tháng • Quét mã VietQR kích hoạt tự động sau 1–3 giây';
  }
}
