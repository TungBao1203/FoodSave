import 'package:flutter/foundation.dart';

import '../../../core/constants/payment_config.dart';
import '../../../data/repositories/firestore_payment_service.dart';

enum SubscriptionPlan { monthly, yearly }

enum SubscriptionTier { personal, family }

class PremiumViewModel extends ChangeNotifier {
  final FirestorePaymentService _paymentService;

  PremiumViewModel({FirestorePaymentService? paymentService})
      : _paymentService = paymentService ?? FirestorePaymentService();

  SubscriptionTier _selectedTier = SubscriptionTier.personal;
  SubscriptionTier get selectedTier => _selectedTier;

  int _familySeats = PaymentConfig.defaultFamilySeats;
  int get familySeats => _familySeats;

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
      if (_subscription.isFamilyOwner) {
        _selectedTier = SubscriptionTier.family;
        _familySeats = _subscription.seats.clamp(
          PaymentConfig.minFamilySeats,
          PaymentConfig.maxFamilySeats,
        );
      }
    } finally {
      _isLoadingStatus = false;
      notifyListeners();
    }
  }

  void selectTier(SubscriptionTier tier) {
    _selectedTier = tier;
    notifyListeners();
  }

  void incrementFamilySeats() {
    if (_familySeats < PaymentConfig.maxFamilySeats) {
      _familySeats++;
      notifyListeners();
    }
  }

  void decrementFamilySeats() {
    if (_familySeats > PaymentConfig.minFamilySeats) {
      _familySeats--;
      notifyListeners();
    }
  }

  void selectPlan(SubscriptionPlan plan) {
    _selectedPlan = plan;
    notifyListeners();
  }

  bool get isFamilyTier => _selectedTier == SubscriptionTier.family;

  String get selectedTierKey => isFamilyTier ? 'family' : 'personal';

  int get selectedSeats => isFamilyTier ? _familySeats : 1;

  String get selectedPlanKey =>
      _selectedPlan == SubscriptionPlan.yearly ? 'yearly' : 'monthly';

  int get yearlyPriceVnd => PaymentConfig.calculatePriceVnd(
        isYearly: true,
        isFamily: isFamilyTier,
        seats: _familySeats,
      );

  int get monthlyPriceVnd => PaymentConfig.calculatePriceVnd(
        isYearly: false,
        isFamily: isFamilyTier,
        seats: _familySeats,
      );

  int get selectedAmountVnd =>
      _selectedPlan == SubscriptionPlan.yearly ? yearlyPriceVnd : monthlyPriceVnd;

  String get selectedPlanLabel {
    final period = _selectedPlan == SubscriptionPlan.yearly ? '1 năm' : '1 tháng';
    if (isFamilyTier) {
      return 'FoodSave Premium Gia đình ($_familySeats suất • $period)';
    }
    return 'FoodSave Premium Cá nhân ($period)';
  }

  /// Tạo đơn thanh toán VietQR thật (status: PENDING) trên Cloud Firestore.
  Future<PaymentOrderModel?> createPaymentOrder() async {
    _isProcessing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      return await _paymentService.createOrder(
        tier: selectedTierKey,
        seats: selectedSeats,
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
    final prefix = (_subscription.isPremium && !_subscription.isGrantedSeat)
        ? 'Gia hạn / Đổi gói'
        : 'Thanh toán VietQR';
    final period = _selectedPlan == SubscriptionPlan.yearly ? '/năm' : '/tháng';
    return '$prefix • ${PaymentConfig.formatVnd(selectedAmountVnd)}$period';
  }

  String get pricingSubtext {
    if (isFamilyTier) {
      return 'Gồm bạn + ${_familySeats - 1} thành viên bạn chọn cấp quyền trong nhóm • Kích hoạt tự động sau 1–3 giây';
    }
    if (_subscription.isPremium && !_subscription.isGrantedSeat) {
      return 'Thời hạn gói mới sẽ được cộng dồn trực tiếp vào ngày hết hạn hiện tại';
    }
    return 'Áp dụng riêng cho tài khoản của bạn • Quét mã VietQR kích hoạt tự động sau 1–3 giây';
  }
}
