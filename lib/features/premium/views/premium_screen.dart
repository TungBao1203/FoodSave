import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/payment_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/firestore_payment_service.dart';
import '../../../shared/widgets/app_leaf_logo.dart';
import '../viewmodels/premium_viewmodel.dart';
import '../widgets/vietqr_payment_sheet.dart';

/// Màn hình 10: FoodSave Premium (Thiết kế tối giản chuẩn NoWaste Pro)
/// - Chưa mua: Logo FoodSave Premium -> 2 thẻ gói đặt ngang -> Nút thanh toán -> 4 quyền lợi thật
/// - Đã mua: Thẻ đang hoạt động (gói hiện tại + hạn sử dụng) -> Chọn gói gia hạn -> Nút gia hạn -> 4 quyền lợi thật
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});

  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  late final PremiumViewModel _viewModel;
  StreamSubscription<User?>? _authSub;
  String? _lastAuthUid;

  @override
  void initState() {
    super.initState();
    _viewModel = PremiumViewModel();
    try {
      _lastAuthUid = FirebaseAuth.instance.currentUser?.uid;
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
        final nextUid = user?.uid;
        if (nextUid != _lastAuthUid && mounted) {
          _lastAuthUid = nextUid;
          _viewModel.loadSubscriptionStatus();
        }
      });
    } catch (_) {}
    _viewModel.loadSubscriptionStatus();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _handleUpgrade() async {
    if (!_viewModel.isSignedIn) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Cần đăng nhập tài khoản'),
          content: const Text(
            'Vui lòng đăng nhập tài khoản FoodSave (không phải chế độ demo) để tạo mã thanh toán VietQR và lưu gói Premium vào tài khoản của bạn.',
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Đã hiểu'),
            ),
          ],
        ),
      );
      return;
    }

    final order = await _viewModel.createPaymentOrder();
    if (!mounted) return;

    if (order == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _viewModel.errorMessage ?? 'Không thể tạo đơn thanh toán lúc này.',
          ),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final paid = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (ctx) => VietQrPaymentSheet(
        order: order,
        statusStream: _viewModel.watchOrderStatus(order.orderCode),
        onCancelOrder: () => _viewModel.cancelOrder(order.orderCode),
      ),
    );

    if (paid == true && mounted) {
      await _viewModel.loadSubscriptionStatus();
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          icon: const Icon(
            Icons.check_circle_rounded,
            color: AppColors.accentGreen,
            size: 52,
          ),
          title: const Text(
            'Thanh toán thành công!',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Text(
            'Giao dịch VietQR (${order.orderCode}) đã được xác nhận! Chúc mừng bạn đã kích hoạt thành công ${order.planLabel}.',
            textAlign: TextAlign.center,
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Bắt đầu trải nghiệm'),
              ),
            ),
          ],
        ),
      );
    }
  }

  String _formatDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString();
    return '$d/$m/$y';
  }

  // Header thương hiệu tối giản kiểu NoWaste (khi chưa đăng ký Premium)
  Widget _buildBrandHeader() {
    return Column(
      children: [
        const SizedBox(height: 2),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const AppLeafLogo(size: 40),
            const SizedBox(width: 10),
            const Text(
              'FoodSave',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: AppColors.textPrimary,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.primaryContainer),
              ),
              child: const Text(
                'PREMIUM',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                  letterSpacing: 0.7,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Mở khóa trọn vẹn trải nghiệm cho cả gia đình',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  // Thẻ trạng thái thành viên đang kích hoạt Premium (hiển thị gói & hạn sử dụng)
  Widget _buildActivePremiumCard(PremiumSubscriptionInfo info) {
    final expiryText = info.expiryDate != null
        ? _formatDate(info.expiryDate!)
        : 'Đang hoạt động';
    final remaining = info.remainingDays;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF1F6E43),
            Color(0xFF2D8A56),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.2),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: Color(0xFFFFD54F),
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'FoodSave Premium',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFFA7F3D0),
                      size: 13,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'ĐANG HOẠT ĐỘNG',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gói hiện tại',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        info.planTitle,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 1,
                  height: 28,
                  color: Colors.white.withValues(alpha: 0.25),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hạn sử dụng',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        remaining != null
                            ? '$expiryText (Còn $remaining ngày)'
                            : expiryText,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (info.isFamilyOwner) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.groups_rounded,
                    color: Color(0xFFA7F3D0),
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Suất Premium đã dùng: ${info.usedSeats}/${info.seats} suất (cấp hoặc thu hồi cho thành viên tại tab Gia đình)',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Thanh chọn loại gói: Cá nhân (1 người) | Gia đình (nhiều suất)
  Widget _buildTierSwitcher() {
    final isPersonal = !_viewModel.isFamilyTier;
    final isFamily = _viewModel.isFamilyTier;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _viewModel.selectTier(SubscriptionTier.personal),
              borderRadius: BorderRadius.circular(10),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: isPersonal ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: isPersonal
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 17,
                      color: isPersonal
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Cá nhân',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: isPersonal
                            ? AppColors.primary
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: () => _viewModel.selectTier(SubscriptionTier.family),
              borderRadius: BorderRadius.circular(10),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: isFamily ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: isFamily
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.groups_rounded,
                      size: 17,
                      color: isFamily
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Gia đình',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: isFamily
                            ? AppColors.primary
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Bộ chọn số suất thành viên cho Gói Gia đình (- / + từ 2 đến 10 suất)
  Widget _buildFamilySeatSelector() {
    final seats = _viewModel.familySeats;
    final canDec = seats > PaymentConfig.minFamilySeats;
    final canInc = seats < PaymentConfig.maxFamilySeats;
    final perMember = (_viewModel.selectedAmountVnd / seats).round();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primaryContainer, width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.group_add_rounded,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Số suất Premium: $seats người',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Bạn + ${seats - 1} thành viên • ~${PaymentConfig.formatVnd(perMember)}/người',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              _SeatStepButton(
                icon: Icons.remove_rounded,
                enabled: canDec,
                onTap: _viewModel.decrementFamilySeats,
              ),
              SizedBox(
                width: 34,
                child: Text(
                  '$seats',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
              _SeatStepButton(
                icon: Icons.add_rounded,
                enabled: canInc,
                onTap: _viewModel.incrementFamilySeats,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 2 thẻ chọn gói đặt ngang kiểu NoWaste Pro (Theo năm | Theo tháng)
  Widget _buildSideBySidePlans() {
    final isYearly = _viewModel.selectedPlan == SubscriptionPlan.yearly;
    final isMonthly = _viewModel.selectedPlan == SubscriptionPlan.monthly;
    final yearlyText = PaymentConfig.formatVnd(_viewModel.yearlyPriceVnd);
    final monthlyText = PaymentConfig.formatVnd(_viewModel.monthlyPriceVnd);

    return Row(
      children: [
        Expanded(
          child: _buildPlanTile(
            title: 'Theo năm',
            price: yearlyText,
            subtitle: _viewModel.isFamilyTier
                ? '${_viewModel.familySeats} suất • Tiết kiệm 50%'
                : '1 người • Tiết kiệm 50%',
            badge: 'Phổ biến',
            isSelected: isYearly,
            onTap: () => _viewModel.selectPlan(SubscriptionPlan.yearly),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildPlanTile(
            title: 'Theo tháng',
            price: monthlyText,
            subtitle: _viewModel.isFamilyTier
                ? '${_viewModel.familySeats} suất • Linh hoạt'
                : '1 người • Linh hoạt',
            isSelected: isMonthly,
            onTap: () => _viewModel.selectPlan(SubscriptionPlan.monthly),
          ),
        ),
      ],
    );
  }

  Widget _buildPlanTile({
    required String title,
    required String price,
    required String subtitle,
    String? badge,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFF3F9F5) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.borderLight,
            width: isSelected ? 2 : 1.2,
          ),
        ),
        child: Column(
          children: [
            if (badge != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              )
            else
              const SizedBox(height: 22),
            Text(
              title,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.bold,
                color: isSelected ? AppColors.primary : AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              price,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Danh sách 4 quyền lợi THẬT 100% khớp đúng mô hình Cá nhân & Gia đình theo suất
  Widget _buildRealFeaturesList() {
    return const Column(
      children: [
        _PremiumFeatureRow(
          icon: Icons.auto_awesome_rounded,
          title: 'Đầu bếp AI Gemini không giới hạn',
          description:
              'Sáng tạo công thức từ thực phẩm sẵn có không giới hạn lượt mỗi ngày (bản miễn phí 3 lượt/ngày).',
        ),
        SizedBox(height: 18),
        _PremiumFeatureRow(
          icon: Icons.add_home_work_outlined,
          title: 'Tạo nhiều nhóm gia đình',
          description:
              'Tạo và quản lý riêng nhiều không gian tủ lạnh khác nhau như Nhà mình, Bếp nhà ngoại, Phòng trọ...',
        ),
        SizedBox(height: 18),
        _PremiumFeatureRow(
          icon: Icons.card_membership_rounded,
          title: 'Cấp suất Premium cho người thân (Gói Gia đình)',
          description:
              'Chủ động chọn số suất theo nhu cầu (2–10 người) và bật/tắt cấp quyền ngay cho thành viên trong nhóm với chi phí tiết kiệm.',
        ),
        SizedBox(height: 18),
        _PremiumFeatureRow(
          icon: Icons.groups_rounded,
          title: 'Mời thành viên vào nhóm hoàn toàn miễn phí',
          description:
              'Cả đại gia đình đều có thể tham gia xem và quản lý tủ lạnh dùng chung không giới hạn số lượng người.',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _viewModel,
      builder: (context, _) {
        final sub = _viewModel.subscription;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: _viewModel.isLoadingStatus
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                )
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _viewModel.loadSubscriptionStatus,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Header: Thẻ đang hoạt động (nếu đã mua) HOẶC Logo FoodSave PREMIUM
                        if (sub.isPremium) ...[
                          _buildActivePremiumCard(sub),
                          const SizedBox(height: 18),
                          Text(
                            sub.isGrantedSeat
                                ? 'Nâng cấp gói riêng cho tài khoản của bạn'
                                : 'Gia hạn hoặc nâng cấp thêm suất',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ] else ...[
                          _buildBrandHeader(),
                          const SizedBox(height: 18),
                          const Divider(height: 1),
                          const SizedBox(height: 18),
                        ],

                        // 2. Chọn loại gói: Cá nhân | Gia đình
                        _buildTierSwitcher(),
                        if (_viewModel.isFamilyTier) ...[
                          const SizedBox(height: 12),
                          _buildFamilySeatSelector(),
                        ],
                        const SizedBox(height: 14),

                        // 3. Hai thẻ chọn kỳ hạn đặt ngang (Theo năm | Theo tháng)
                        _buildSideBySidePlans(),
                        const SizedBox(height: 16),

                        // 3. Nút Thanh toán / Gia hạn ngay bên dưới 2 gói
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed:
                                _viewModel.isProcessing ? null : _handleUpgrade,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: _viewModel.isProcessing
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2.2,
                                    ),
                                  )
                                : Text(
                                    _viewModel.ctaButtonText,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Center(
                          child: Text(
                            _viewModel.pricingSubtext,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        const Divider(height: 1),
                        const SizedBox(height: 20),

                        // 4. Danh sách 4 quyền lợi thật (kiểu NoWaste Pro)
                        const Center(
                          child: Text(
                            'Quyền lợi trong FoodSave Premium',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        _buildRealFeaturesList(),
                        const SizedBox(height: 28),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _PremiumFeatureRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;

  const _PremiumFeatureRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: AppColors.primary, size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SeatStepButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _SeatStepButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: enabled ? AppColors.primaryLight : AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: enabled ? AppColors.primaryContainer : AppColors.borderLight,
          ),
        ),
        child: Icon(
          icon,
          size: 18,
          color: enabled ? AppColors.primary : AppColors.textMuted,
        ),
      ),
    );
  }
}
