import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Lỗi đăng nhập đã được dịch sang tiếng Việt, hiển thị thẳng cho người dùng.
class AuthException implements Exception {
  final String message;
  const AuthException(this.message);
  @override
  String toString() => message;
}

/// Bọc FirebaseAuth cho toàn app. Lấy bằng `context.watch<AuthService>()`.
///
/// Nếu Firebase chưa được cấu hình ([firebaseReady] = false) thì mọi hàm đăng
/// nhập báo lỗi rõ ràng, chỉ có thể dùng [continueAsGuest] để xem bản demo.
class AuthService extends ChangeNotifier {
  AuthService({required this.firebaseReady}) {
    if (firebaseReady) {
      _user = FirebaseAuth.instance.currentUser;
      // userChanges() báo cả khi đổi tên hiển thị, không chỉ đăng nhập/xuất.
      _sub = FirebaseAuth.instance.userChanges().listen((u) {
        _user = u;
        notifyListeners();
      });
    }
  }

  final bool firebaseReady;
  User? _user;
  bool _guest = false;
  StreamSubscription<User?>? _sub;

  User? get user => _user;
  bool get isGuest => _guest && _user == null;
  bool get isSignedIn => _user != null || _guest;

  /// Tên gọi ngắn gọn để chào: tên cuối trong họ tên, hoặc phần trước @ của email.
  String get displayName {
    final name = _user?.displayName?.trim() ?? '';
    if (name.isNotEmpty) return name.split(RegExp(r'\s+')).last;
    final email = _user?.email ?? '';
    if (email.contains('@')) return email.split('@').first;
    return 'bạn';
  }

  /// Email hoặc số điện thoại đang đăng nhập (để hiện trong menu).
  String get contact {
    if (_user == null) return 'Chế độ demo';
    final email = _user!.email;
    if (email != null && email.isNotEmpty) return email;
    return _user!.phoneNumber ?? '';
  }

  void continueAsGuest() {
    _guest = true;
    notifyListeners();
  }

  FirebaseAuth get _auth {
    if (!firebaseReady) {
      throw const AuthException(
          'Chưa cấu hình Firebase. Xem hướng dẫn trong FIREBASE_SETUP.md.');
    }
    return FirebaseAuth.instance;
  }

  // ---------------- Email / mật khẩu ----------------

  Future<void> signInWithEmail(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(
          email: email.trim(), password: password);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_message(e));
    }
  }

  Future<void> registerWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
          email: email.trim(), password: password);
      final n = name.trim();
      if (n.isNotEmpty) {
        await cred.user?.updateDisplayName(n);
        await cred.user?.reload();
        _user = _auth.currentUser;
        notifyListeners();
      }
    } on FirebaseAuthException catch (e) {
      throw AuthException(_message(e));
    }
  }

  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthException(_message(e));
    }
  }

  // ---------------- Số điện thoại (OTP) ----------------

  /// Chuẩn hoá số Việt Nam về dạng quốc tế: 0912345678 -> +84912345678.
  static String normalizePhone(String input) {
    var p = input.replaceAll(RegExp(r'[\s\-.()]'), '');
    if (p.startsWith('+')) return p;
    if (p.startsWith('0')) return '+84${p.substring(1)}';
    if (p.startsWith('84')) return '+$p';
    return '+84$p';
  }

  static bool isValidPhone(String normalized) =>
      RegExp(r'^\+\d{9,15}$').hasMatch(normalized);

  /// Gửi mã OTP. Kết quả trả về qua callback.
  /// - [onCodeSent]: đã gửi SMS, cần người dùng nhập mã.
  /// - [onAutoVerified]: Android tự đọc được SMS và đã đăng nhập xong.
  /// - [onError]: lỗi (đã là tiếng Việt).
  Future<void> verifyPhone({
    required String phone,
    int? resendToken,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(String message) onError,
    VoidCallback? onAutoVerified,
  }) async {
    final auth = _auth;
    try {
      await auth.verifyPhoneNumber(
        phoneNumber: phone,
        timeout: const Duration(seconds: 60),
        forceResendingToken: resendToken,
        verificationCompleted: (credential) async {
          try {
            await auth.signInWithCredential(credential);
            onAutoVerified?.call();
          } on FirebaseAuthException catch (e) {
            onError(_message(e));
          }
        },
        verificationFailed: (e) => onError(_message(e)),
        codeSent: onCodeSent,
        codeAutoRetrievalTimeout: (_) {},
      );
    } on FirebaseAuthException catch (e) {
      onError(_message(e));
    }
  }

  Future<void> confirmSmsCode(String verificationId, String code) async {
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: code.trim(),
      );
      await _auth.signInWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_message(e));
    }
  }

  // ---------------- Đăng xuất ----------------

  Future<void> signOut() async {
    _guest = false;
    if (firebaseReady) {
      await FirebaseAuth.instance.signOut();
    }
    notifyListeners();
  }

  // ---------------- Dịch lỗi ----------------

  static String _message(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'Email không hợp lệ.';
      case 'user-disabled':
        return 'Tài khoản này đã bị vô hiệu hóa.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email hoặc mật khẩu không đúng.';
      case 'email-already-in-use':
        return 'Email này đã được đăng ký. Hãy đăng nhập.';
      case 'weak-password':
        return 'Mật khẩu quá yếu, hãy dùng ít nhất 6 ký tự.';
      case 'too-many-requests':
        return 'Bạn thử quá nhiều lần. Vui lòng đợi một lúc rồi thử lại.';
      case 'network-request-failed':
        return 'Không có kết nối mạng. Kiểm tra Internet và thử lại.';
      case 'invalid-phone-number':
        return 'Số điện thoại không hợp lệ.';
      case 'invalid-verification-code':
        return 'Mã OTP không đúng.';
      case 'session-expired':
      case 'code-expired':
        return 'Mã OTP đã hết hạn. Hãy gửi lại mã mới.';
      case 'quota-exceeded':
        return 'Đã vượt giới hạn gửi SMS. Vui lòng thử lại sau.';
      case 'operation-not-allowed':
        return 'Phương thức đăng nhập này chưa được bật trong Firebase Console.';
      default:
        return 'Đăng nhập thất bại (${e.code}). Vui lòng thử lại.';
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
