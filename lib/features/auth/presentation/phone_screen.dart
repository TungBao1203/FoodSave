import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/app_colors.dart';
import '../../../shared/widgets/app_buttons.dart';
import '../data/auth_service.dart';
import 'auth_layout.dart';

/// Đăng nhập bằng số điện thoại: nhập số -> nhận SMS -> nhập mã OTP.
class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key});

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  static const _resendSeconds = 60;

  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  String? _verificationId;
  int? _resendToken;
  String _phone = ''; // số đã chuẩn hoá
  bool _loading = false;
  String? _error;
  int _countdown = 0;
  Timer? _timer;

  bool get _otpStep => _verificationId != null;

  @override
  void dispose() {
    _timer?.cancel();
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _countdown = _resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _countdown--);
      if (_countdown <= 0) t.cancel();
    });
  }

  Future<void> _sendCode({bool resend = false}) async {
    final phone = AuthService.normalizePhone(_phoneCtrl.text);
    if (!AuthService.isValidPhone(phone)) {
      setState(() => _error = 'Số điện thoại không hợp lệ. Ví dụ: 0912 345 678');
      return;
    }
    final auth = context.read<AuthService>();
    setState(() {
      _loading = true;
      _error = null;
      _phone = phone;
    });
    try {
      await auth.verifyPhone(
        phone: phone,
        resendToken: resend ? _resendToken : null,
        onCodeSent: (id, token) {
          if (!mounted) return;
          setState(() {
            _verificationId = id;
            _resendToken = token;
            _loading = false;
            _otpCtrl.clear();
          });
          _startCountdown();
        },
        onError: (msg) {
          if (!mounted) return;
          setState(() {
            _error = msg;
            _loading = false;
          });
        },
        // Android tự đọc SMS: đã đăng nhập, router sẽ tự chuyển trang.
        onAutoVerified: () {
          if (mounted) setState(() => _loading = false);
        },
      );
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _confirm() async {
    final code = _otpCtrl.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Vui lòng nhập đủ 6 số của mã OTP.');
      return;
    }
    final auth = context.read<AuthService>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await auth.confirmSmsCode(_verificationId!, code);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _changeNumber() {
    _timer?.cancel();
    setState(() {
      _verificationId = null;
      _resendToken = null;
      _error = null;
      _countdown = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      title: _otpStep ? 'Nhập mã xác thực' : 'Nhập số điện thoại',
      subtitle: _otpStep
          ? 'Mã gồm 6 số đã được gửi qua SMS tới $_phone.'
          : 'FoodSave sẽ gửi mã OTP qua SMS để xác thực số của bạn.',
      children: _otpStep ? _otpChildren() : _phoneChildren(),
    );
  }

  List<Widget> _phoneChildren() => [
        TextField(
          controller: _phoneCtrl,
          keyboardType: TextInputType.phone,
          autofocus: true,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s]')),
          ],
          onSubmitted: (_) => _sendCode(),
          decoration: const InputDecoration(
            hintText: '0912 345 678',
            prefixIcon: Icon(Icons.smartphone_rounded),
            prefixText: '',
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Số Việt Nam bắt đầu bằng 0 sẽ tự đổi thành +84.',
          style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
        ),
        const SizedBox(height: 16),
        AuthError(_error),
        PrimaryButton(
          label: 'Gửi mã OTP',
          loading: _loading,
          onPressed: _sendCode,
        ),
      ];

  List<Widget> _otpChildren() => [
        TextField(
          controller: _otpCtrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          textAlign: TextAlign.center,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (v) {
            if (v.length == 6 && !_loading) _confirm();
          },
          style: const TextStyle(
            fontSize: 26,
            letterSpacing: 10,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
          decoration: const InputDecoration(counterText: '', hintText: '------'),
        ),
        const SizedBox(height: 16),
        AuthError(_error),
        PrimaryButton(
          label: 'Xác nhận',
          loading: _loading,
          onPressed: _confirm,
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(onPressed: _changeNumber, child: const Text('Đổi số')),
            TextButton(
              onPressed:
                  (_countdown > 0 || _loading) ? null : () => _sendCode(resend: true),
              child: Text(_countdown > 0
                  ? 'Gửi lại mã (${_countdown}s)'
                  : 'Gửi lại mã'),
            ),
          ],
        ),
      ];
}
