import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/payment_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/firestore_payment_service.dart';

/// BottomSheet hiển thị mã VietQR động thật (SePay + TPBank) và tự động lắng nghe
/// trạng thái thanh toán realtime từ Cloud Firestore (`payment_transactions/{orderCode}`).
///
/// Trả về `true` khi giao dịch được xác nhận `PAID`, ngược lại trả về `false`.
class VietQrPaymentSheet extends StatefulWidget {
  final PaymentOrderModel order;
  final Stream<String> statusStream;
  final Future<void> Function() onCancelOrder;

  const VietQrPaymentSheet({
    super.key,
    required this.order,
    required this.statusStream,
    required this.onCancelOrder,
  });

  @override
  State<VietQrPaymentSheet> createState() => _VietQrPaymentSheetState();
}

class _VietQrPaymentSheetState extends State<VietQrPaymentSheet> {
  StreamSubscription<String>? _statusSub;
  Timer? _countdownTimer;
  int _remainingSeconds = 15 * 60; // 15 phút
  bool _isPaid = false;

  @override
  void initState() {
    super.initState();
    _startCountdown();
    _listenOrderStatus();
  }

  void _startCountdown() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        _handleCancelAndClose();
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  void _listenOrderStatus() {
    _statusSub = widget.statusStream.listen((status) {
      if (!mounted || _isPaid) return;
      if (status.toUpperCase() == 'PAID') {
        _isPaid = true;
        _countdownTimer?.cancel();
        _statusSub?.cancel();
        Navigator.of(context).pop(true);
      }
    });
  }

  Future<void> _handleCancelAndClose() async {
    if (!_isPaid) {
      await widget.onCancelOrder();
    }
    if (mounted) {
      Navigator.of(context).pop(false);
    }
  }

  @override
  void dispose() {
    _statusSub?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  String get _formattedCountdown {
    final m = (_remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (_remainingSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _copy(String value, String label) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã sao chép $label: $value'),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final formattedAmount = PaymentConfig.formatVnd(order.amount);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleCancelAndClose();
        }
      },
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Thanh kéo trên cùng
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppColors.borderLight,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.qr_code_scanner_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Thanh toán VietQR',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          '${order.planLabel} • $formattedAmount',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _handleCancelAndClose,
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Trạng thái đang lắng nghe realtime + đếm ngược
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F9F5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primaryContainer),
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Đang chờ xác nhận chuyển khoản tự động...',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.primaryContainer),
                      ),
                      child: Text(
                        _formattedCountdown,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Khung ảnh mã VietQR động chuẩn SePay
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.borderLight, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        order.qrUrl,
                        width: 230,
                        height: 230,
                        fit: BoxFit.contain,
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return const SizedBox(
                            width: 230,
                            height: 230,
                            child: Center(
                              child: CircularProgressIndicator(
                                color: AppColors.primary,
                              ),
                            ),
                          );
                        },
                        errorBuilder: (_, __, ___) => const SizedBox(
                          width: 230,
                          height: 230,
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.wifi_off_rounded,
                                    size: 40, color: AppColors.textMuted),
                                SizedBox(height: 8),
                                Text(
                                  'Không tải được ảnh QR.\nBạn vẫn có thể chuyển khoản thủ công bên dưới.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Mở app Ngân hàng bất kỳ và quét mã VietQR trên',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Thông tin chuyển khoản thủ công kèm nút sao chép nhanh
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.borderLight),
                ),
                child: Column(
                  children: [
                    _buildInfoRow(
                      label: 'Ngân hàng',
                      value: PaymentConfig.bankDisplayName,
                    ),
                    const Divider(height: 16),
                    _buildInfoRow(
                      label: 'Số tài khoản',
                      value: PaymentConfig.accountNumber,
                      onCopy: () => _copy(PaymentConfig.accountNumber, 'số tài khoản'),
                    ),
                    const Divider(height: 16),
                    _buildInfoRow(
                      label: 'Chủ tài khoản',
                      value: PaymentConfig.accountName,
                    ),
                    const Divider(height: 16),
                    _buildInfoRow(
                      label: 'Số tiền',
                      value: formattedAmount,
                      valueColor: AppColors.primary,
                      onCopy: () => _copy('${order.amount}', 'số tiền'),
                    ),
                    const Divider(height: 16),
                    _buildInfoRow(
                      label: 'Nội dung CK',
                      value: order.orderCode,
                      valueColor: AppColors.primary,
                      isHighlighted: true,
                      onCopy: () => _copy(order.orderCode, 'nội dung chuyển khoản'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Lưu ý quan trọng
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 16, color: Color(0xFFD97706)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Giữ nguyên đúng số tiền và nội dung chuyển khoản. Sau khi chuyển xong, giữ nguyên màn hình 1–3 giây để hệ thống tự kích hoạt Premium.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF92400E),
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Nút hủy thanh toán
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _handleCancelAndClose,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textSecondary,
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('Hủy giao dịch'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required String label,
    required String value,
    Color? valueColor,
    bool isHighlighted = false,
    VoidCallback? onCopy,
  }) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: isHighlighted ? 14.5 : 13,
              fontWeight: FontWeight.bold,
              letterSpacing: isHighlighted ? 0.8 : 0,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ),
        if (onCopy != null) ...[
          const SizedBox(width: 6),
          InkWell(
            onTap: onCopy,
            borderRadius: BorderRadius.circular(6),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(
                Icons.copy_rounded,
                size: 16,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
