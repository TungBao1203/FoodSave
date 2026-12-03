import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/payment_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/firestore_family_repository.dart';
import '../../../data/repositories/firestore_payment_service.dart';

enum _SettingsStep { menu, personalInfo, transactionHistory }

/// BottomSheet Cài đặt chuẩn phân cấp (Drill-down Navigation):
/// - Bước 1: Menu chính gồm 4 mục tinh gọn:
///   1. Thông tin cá nhân
///   2. Đăng ký Food Save Premium
///   3. Lịch sử giao dịch
///   4. Rời nhóm
/// - Bước 2: Tương tác trực tiếp và đồng bộ thời gian thực:
///   + Thông tin cá nhân: Đúng cấu trúc NoWaste (Biệt danh, Lưu, Email hiện tại, Đổi email, Đổi mật khẩu, Xóa tài khoản)
///   + Đồng bộ dữ liệu ra màn hình chính ngay lập tức
class FamilySettingsSheet extends StatefulWidget {
  final String currentGroupName;
  final String currentUserName;
  final String? currentUserEmail;
  final bool isPremium;
  final ValueChanged<String> onUpdateUserName;
  final VoidCallback onNavigateToPremium;
  final VoidCallback onLeaveGroup;

  const FamilySettingsSheet({
    super.key,
    required this.currentGroupName,
    required this.currentUserName,
    this.currentUserEmail,
    this.isPremium = false,
    required this.onUpdateUserName,
    required this.onNavigateToPremium,
    required this.onLeaveGroup,
  });

  @override
  State<FamilySettingsSheet> createState() => _FamilySettingsSheetState();
}

class _FamilySettingsSheetState extends State<FamilySettingsSheet>
    with WidgetsBindingObserver {
  _SettingsStep _currentStep = _SettingsStep.menu;

  // Dữ liệu Cá nhân người dùng
  late String _userName;
  late final TextEditingController _nicknameController;
  late String _userEmail;
  bool _isSyncingEmail = false;

  // Dữ liệu Lịch sử giao dịch VietQR thật từ Firestore
  bool _isLoadingTransactions = false;
  List<PaymentOrderModel> _transactions = const [];

  Future<void> _openTransactionHistory() async {
    setState(() {
      _currentStep = _SettingsStep.transactionHistory;
      _isLoadingTransactions = true;
    });
    final list = await FirestorePaymentService().loadAllTransactions();
    if (!mounted) return;
    setState(() {
      _transactions = list;
      _isLoadingTransactions = false;
    });
  }

  User? get _firebaseUser {
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _userName = widget.currentUserName;
    _nicknameController = TextEditingController(text: _userName);
    final fbEmail = _firebaseUser?.email?.trim();
    final passedEmail = widget.currentUserEmail?.trim();
    if (fbEmail != null && fbEmail.isNotEmpty) {
      _userEmail = fbEmail;
    } else if (passedEmail != null && passedEmail.isNotEmpty) {
      _userEmail = passedEmail;
    } else {
      _userEmail = 'Chế độ demo (chưa liên kết email)';
    }
    _syncLatestEmailFromFirebase();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Khi người dùng vừa bấm link xác minh bên Gmail rồi quay lại app -> tự động làm mới email
    if (state == AppLifecycleState.resumed) {
      _syncLatestEmailFromFirebase();
    }
  }

  Future<void> _syncLatestEmailFromFirebase({bool showFeedback = false}) async {
    final user = _firebaseUser;
    if (user == null || _isSyncingEmail) return;

    if (mounted) {
      setState(() => _isSyncingEmail = true);
    }

    try {
      await user.reload();
      final refreshed = FirebaseAuth.instance.currentUser;
      final freshEmail = refreshed?.email?.trim() ?? '';

      if (freshEmail.isNotEmpty) {
        final changed = freshEmail.toLowerCase() != _userEmail.toLowerCase();
        if (mounted) {
          setState(() => _userEmail = freshEmail);
        }

        // Đồng bộ email mới lên Firestore users/{uid} và các nhóm gia đình đang tham gia
        final normalized = freshEmail.toLowerCase();
        final db = FirebaseFirestore.instance;
        await db.collection('users').doc(user.uid).set({
          'email': normalized,
          'pendingEmail': FieldValue.delete(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        final myGroups = await db
            .collection('families')
            .where('memberIds', arrayContains: user.uid)
            .get();
        for (final doc in myGroups.docs) {
          await doc.reference.collection('members').doc(user.uid).set({
            'email': normalized,
          }, SetOptions(merge: true));
        }

        if (mounted && (changed || showFeedback)) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                changed
                    ? 'Đã cập nhật email mới thành công: $freshEmail'
                    : 'Email hiện tại đã được đồng bộ: $freshEmail',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } on FirebaseAuthException catch (e) {
      // Sau khi bấm link đổi email trong Gmail, Firebase đôi khi thu hồi token cũ vì bảo mật
      if (e.code == 'user-token-expired' || e.code == 'invalid-user-token') {
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Email đã được đổi thành công! Vì lý do bảo mật của Firebase, vui lòng đăng nhập lại bằng email mới.',
              ),
              duration: Duration(seconds: 4),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        await FirebaseAuth.instance.signOut();
      }
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() => _isSyncingEmail = false);
      }
    }
  }

  String _mapAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'wrong-password':
      case 'invalid-credential':
        return 'Mật khẩu hiện tại không đúng.';
      case 'invalid-email':
        return 'Địa chỉ email không hợp lệ.';
      case 'email-already-in-use':
        return 'Email này đã được sử dụng cho tài khoản khác.';
      case 'weak-password':
        return 'Mật khẩu mới quá yếu (cần ít nhất 6 ký tự).';
      case 'requires-recent-login':
        return 'Phiên đăng nhập đã cũ. Vui lòng đăng xuất và đăng nhập lại trước khi thực hiện.';
      case 'too-many-requests':
        return 'Thử quá nhiều lần. Vui lòng đợi ít phút rồi thử lại.';
      default:
        return 'Thao tác thất bại (${e.code}). Vui lòng thử lại.';
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nicknameController.dispose();
    super.dispose();
  }

  /// Gọi API JSON trên server Render kèm Firebase ID Token (không cần package ngoài).
  Future<({int statusCode, Map<String, dynamic> body})> _postEmailOtpApi({
    required String path,
    required String idToken,
    required Map<String, dynamic> payload,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 25);
    try {
      final uri = Uri.parse('${PaymentConfig.backendBaseUrl}$path');
      final request = await client.postUrl(uri);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $idToken');
      request.add(utf8.encode(jsonEncode(payload)));

      final response = await request.close().timeout(const Duration(seconds: 30));
      final raw = await response.transform(utf8.decoder).join();
      Map<String, dynamic> parsed = {};
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          parsed = decoded;
        }
      } catch (_) {}
      return (statusCode: response.statusCode, body: parsed);
    } finally {
      client.close(force: true);
    }
  }

  // 1. BottomSheet Đổi email 2 bước (Mật khẩu + OTP 6 số gửi về Gmail cũ -> Đổi liền lập tức)
  void _showChangeEmailDialog() {
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final otpCtrl = TextEditingController();
    bool obscurePassword = true;
    bool isSubmitting = false;
    bool isOtpStep = false;
    String sentToEmail = _userEmail;
    String pendingNewEmail = '';
    String verifiedPassword = '';
    String? errorMessage;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> requestOtp({bool isResend = false}) async {
            final newEmail =
                isResend ? pendingNewEmail : emailCtrl.text.trim().toLowerCase();
            final password =
                isResend ? verifiedPassword : passCtrl.text.trim();

            if (newEmail.isEmpty || !newEmail.contains('@')) {
              setSheetState(() =>
                  errorMessage = 'Vui lòng nhập địa chỉ email mới hợp lệ.');
              return;
            }
            if (password.isEmpty) {
              setSheetState(() => errorMessage =
                  'Vui lòng nhập mật khẩu hiện tại để xác nhận.');
              return;
            }

            final user = _firebaseUser;
            if (user == null || user.email == null || user.email!.isEmpty) {
              // Chế độ demo
              setState(() => _userEmail = newEmail);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Đã cập nhật email thành: $newEmail'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
              return;
            }

            setSheetState(() {
              isSubmitting = true;
              errorMessage = null;
            });

            try {
              // 1. Xác thực lại mật khẩu hiện tại với FirebaseAuth
              final cred = EmailAuthProvider.credential(
                email: user.email!,
                password: password,
              );
              await user.reauthenticateWithCredential(cred);
              final idToken = await user.getIdToken(true);
              if (idToken == null || idToken.isEmpty) {
                throw Exception('Không thể lấy phiên xác thực Firebase.');
              }

              // 2. Gọi server Render kiểm tra tên miền MX + trùng tài khoản & gửi OTP 6 số về Gmail cũ
              final res = await _postEmailOtpApi(
                path: '/email-change/request-otp',
                idToken: idToken,
                payload: {'newEmail': newEmail},
              );

              if (res.statusCode == 200 && res.body['success'] == true) {
                setSheetState(() {
                  isSubmitting = false;
                  isOtpStep = true;
                  pendingNewEmail = newEmail;
                  verifiedPassword = password;
                  sentToEmail =
                      (res.body['sentTo'] as String?) ?? user.email ?? _userEmail;
                  errorMessage = null;
                });
                if (isResend && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Đã gửi lại mã OTP mới tới $sentToEmail'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              } else {
                setSheetState(() {
                  isSubmitting = false;
                  errorMessage = (res.body['message'] as String?) ??
                      'Không thể gửi mã OTP (lỗi ${res.statusCode}).';
                });
              }
            } on FirebaseAuthException catch (e) {
              setSheetState(() {
                isSubmitting = false;
                errorMessage = _mapAuthError(e);
              });
            } on SocketException {
              setSheetState(() {
                isSubmitting = false;
                errorMessage =
                    'Không thể kết nối máy chủ OTP. Kiểm tra mạng Internet và thử lại.';
              });
            } catch (e) {
              setSheetState(() {
                isSubmitting = false;
                errorMessage = 'Không thể gửi mã OTP: $e';
              });
            }
          }

          Future<void> verifyOtpAndApply() async {
            final otp = otpCtrl.text.trim();
            if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
              setSheetState(
                  () => errorMessage = 'Vui lòng nhập đủ 6 chữ số OTP.');
              return;
            }

            final user = _firebaseUser;
            if (user == null) return;

            setSheetState(() {
              isSubmitting = true;
              errorMessage = null;
            });

            try {
              final idToken = await user.getIdToken(true);
              if (idToken == null || idToken.isEmpty) {
                throw Exception('Không thể lấy phiên xác thực Firebase.');
              }

              final res = await _postEmailOtpApi(
                path: '/email-change/verify-otp',
                idToken: idToken,
                payload: {'otp': otp},
              );

              if (res.statusCode == 200 && res.body['success'] == true) {
                final updatedEmail =
                    (res.body['newEmail'] as String?) ?? pendingNewEmail;

                // Đăng nhập lại âm thầm bằng email mới + mật khẩu đã xác thực để làm mới token ngay lập tức (không bị out ra màn Login)
                try {
                  await FirebaseAuth.instance.signInWithEmailAndPassword(
                    email: updatedEmail,
                    password: verifiedPassword,
                  );
                } catch (_) {
                  try {
                    await user.reload();
                  } catch (_) {}
                }

                if (mounted) {
                  setState(() => _userEmail = updatedEmail);
                }
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Đã đổi email thành công ngay lập tức sang: $updatedEmail',
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              } else {
                setSheetState(() {
                  isSubmitting = false;
                  errorMessage = (res.body['message'] as String?) ??
                      'Xác thực OTP thất bại (lỗi ${res.statusCode}).';
                });
              }
            } on SocketException {
              setSheetState(() {
                isSubmitting = false;
                errorMessage =
                    'Không thể kết nối máy chủ xác thực OTP. Vui lòng thử lại.';
              });
            } catch (e) {
              setSheetState(() {
                isSubmitting = false;
                errorMessage = 'Không thể xác thực OTP: $e';
              });
            }
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 12,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          isOtpStep
                              ? Icons.mark_email_read_outlined
                              : Icons.email_outlined,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          isOtpStep ? 'Nhập mã OTP xác nhận' : 'Đổi địa chỉ email',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  if (!isOtpStep) ...[
                    Text(
                      'Mã xác nhận OTP 6 số sẽ được gửi về email hiện tại ($_userEmail). Sau khi nhập đúng OTP, email mới sẽ cập nhật ngay lập tức.',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      enabled: !isSubmitting,
                      onChanged: (_) {
                        if (errorMessage != null) {
                          setSheetState(() => errorMessage = null);
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'Địa chỉ email mới',
                        hintText: 'vidu@gmail.com',
                        prefixIcon: Icon(Icons.email_outlined),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(14)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: passCtrl,
                      obscureText: obscurePassword,
                      enabled: !isSubmitting,
                      onChanged: (_) {
                        if (errorMessage != null) {
                          setSheetState(() => errorMessage = null);
                        }
                      },
                      decoration: InputDecoration(
                        labelText: 'Mật khẩu hiện tại để xác nhận',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () {
                            setSheetState(() {
                              obscurePassword = !obscurePassword;
                            });
                          },
                        ),
                        border: const OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(14)),
                        ),
                      ),
                    ),
                  ] else ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.primaryContainer),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Đã gửi mã OTP 6 số tới: $sentToEmail',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Email mới sẽ đổi thành: $pendingNewEmail (hiệu lực 5 phút)',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: otpCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      autofocus: true,
                      enabled: !isSubmitting,
                      textAlign: TextAlign.center,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 10,
                        color: AppColors.textPrimary,
                      ),
                      onChanged: (_) {
                        if (errorMessage != null) {
                          setSheetState(() => errorMessage = null);
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'Mã OTP 6 số',
                        hintText: '••••••',
                        counterText: '',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(14)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: isSubmitting
                              ? null
                              : () {
                                  setSheetState(() {
                                    isOtpStep = false;
                                    otpCtrl.clear();
                                    errorMessage = null;
                                  });
                                },
                          child: const Text(
                            '← Đổi email khác',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        ),
                        TextButton(
                          onPressed: isSubmitting
                              ? null
                              : () => requestOtp(isResend: true),
                          child: const Text(
                            'Gửi lại mã OTP',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  if (errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.danger.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.danger.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Text(
                        errorMessage!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.danger,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: isSubmitting
                          ? null
                          : (isOtpStep ? verifyOtpAndApply : () => requestOtp()),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              isOtpStep
                                  ? 'Xác nhận & Đổi email ngay'
                                  : 'Gửi mã OTP về email hiện tại',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // 2. BottomSheet Đổi mật khẩu toàn chiều ngang, có nút ẩn/hiện & báo lỗi ngay tại chỗ
  void _showChangePasswordDialog() {
    final oldPassCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();
    bool obscureOld = true;
    bool obscureNew = true;
    bool obscureConfirm = true;
    bool isSubmitting = false;
    String? errorMessage;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.lock_reset_rounded,
                        color: AppColors.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Đổi mật khẩu',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Mật khẩu mới tối thiểu 6 ký tự và có hiệu lực ngay lập tức sau khi lưu.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: oldPassCtrl,
                  obscureText: obscureOld,
                  enabled: !isSubmitting,
                  onChanged: (_) {
                    if (errorMessage != null) {
                      setSheetState(() => errorMessage = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu hiện tại',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureOld
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                      onPressed: () =>
                          setSheetState(() => obscureOld = !obscureOld),
                    ),
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: newPassCtrl,
                  obscureText: obscureNew,
                  enabled: !isSubmitting,
                  onChanged: (_) {
                    if (errorMessage != null) {
                      setSheetState(() => errorMessage = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu mới',
                    prefixIcon: const Icon(Icons.key_rounded),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureNew
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                      onPressed: () =>
                          setSheetState(() => obscureNew = !obscureNew),
                    ),
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: confirmPassCtrl,
                  obscureText: obscureConfirm,
                  enabled: !isSubmitting,
                  onChanged: (_) {
                    if (errorMessage != null) {
                      setSheetState(() => errorMessage = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Nhập lại mật khẩu mới',
                    prefixIcon: const Icon(Icons.key_rounded),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureConfirm
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                      onPressed: () =>
                          setSheetState(() => obscureConfirm = !obscureConfirm),
                    ),
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                  ),
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      errorMessage!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.danger,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: isSubmitting
                        ? null
                        : () async {
                            final oldPass = oldPassCtrl.text.trim();
                            final newPass = newPassCtrl.text.trim();
                            final confirmPass = confirmPassCtrl.text.trim();

                            if (oldPass.isEmpty) {
                              setSheetState(() => errorMessage =
                                  'Vui lòng nhập mật khẩu hiện tại.');
                              return;
                            }
                            if (newPass.length < 6) {
                              setSheetState(() => errorMessage =
                                  'Mật khẩu mới phải có ít nhất 6 ký tự.');
                              return;
                            }
                            if (newPass == oldPass) {
                              setSheetState(() => errorMessage =
                                  'Mật khẩu mới không được trùng với mật khẩu hiện tại.');
                              return;
                            }
                            if (newPass != confirmPass) {
                              setSheetState(() => errorMessage =
                                  'Mật khẩu nhập lại chưa khớp.');
                              return;
                            }

                            final user = _firebaseUser;
                            if (user != null &&
                                user.email != null &&
                                user.email!.isNotEmpty) {
                              setSheetState(() {
                                isSubmitting = true;
                                errorMessage = null;
                              });
                              try {
                                final cred = EmailAuthProvider.credential(
                                  email: user.email!,
                                  password: oldPass,
                                );
                                await user.reauthenticateWithCredential(cred);
                                await user.updatePassword(newPass);

                                if (!ctx.mounted) return;
                                Navigator.pop(ctx);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Đã đổi mật khẩu thành công! Mật khẩu mới đã có hiệu lực ngay.',
                                      ),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              } on FirebaseAuthException catch (e) {
                                setSheetState(() {
                                  isSubmitting = false;
                                  errorMessage = _mapAuthError(e);
                                });
                              } catch (e) {
                                setSheetState(() {
                                  isSubmitting = false;
                                  errorMessage = 'Không thể đổi mật khẩu: $e';
                                });
                              }
                              return;
                            }

                            // Chế độ demo
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Đã cập nhật mật khẩu mới thành công!'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Lưu mật khẩu mới',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 3. Hộp thoại Xóa tài khoản (Kết nối FirebaseAuth + Firestore thật)
  void _showDeleteAccountDialog() {
    final user = _firebaseUser;
    final needsPassword = user != null && (user.email?.isNotEmpty ?? false);
    final passCtrl = TextEditingController();
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: AppColors.danger),
              SizedBox(width: 8),
              Text('Xóa tài khoản?', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.bold, fontSize: 17)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Bạn có chắc chắn muốn xóa tài khoản này khỏi FoodSave? Mọi dữ liệu cá nhân và liên kết tủ lạnh gia đình sẽ bị xóa vĩnh viễn.',
                style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
              ),
              if (needsPassword) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  enabled: !isSubmitting,
                  decoration: const InputDecoration(
                    labelText: 'Nhập mật khẩu để xác nhận xóa',
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
              child: const Text('Hủy', style: TextStyle(color: AppColors.textMuted)),
            ),
            ElevatedButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      if (user != null) {
                        if (needsPassword && passCtrl.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Vui lòng nhập mật khẩu để xác nhận xóa tài khoản!'),
                              backgroundColor: AppColors.danger,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                          return;
                        }
                        setDialogState(() => isSubmitting = true);
                        try {
                          if (needsPassword) {
                            final cred = EmailAuthProvider.credential(
                              email: user.email!,
                              password: passCtrl.text.trim(),
                            );
                            await user.reauthenticateWithCredential(cred);
                          }

                          final db = FirebaseFirestore.instance;
                          final familyRepo = FirestoreFamilyRepository();
                          final paymentService = FirestorePaymentService();

                          // 1. Tự động rút khỏi tất cả nhóm gia đình (chuyển Chủ hộ nếu còn thành viên + thu hồi suất Premium)
                          final myGroups = await db
                              .collection('families')
                              .where('memberIds', arrayContains: user.uid)
                              .get();
                          for (final famDoc in myGroups.docs) {
                            await familyRepo.leaveGroup(groupId: famDoc.id);
                          }

                          // 2. Thu hồi mọi suất Premium còn lại mà tài khoản này từng cấp (nếu có)
                          final userSnap =
                              await db.collection('users').doc(user.uid).get();
                          final sharedUids = List<String>.from(
                            userSnap.data()?['sharedPremiumUids'] ?? const [],
                          );
                          for (final recUid in sharedUids) {
                            await paymentService.revokePremiumSeat(
                              recipientUid: recUid,
                            );
                          }

                          // 3. Xóa hồ sơ Firestore và tài khoản FirebaseAuth
                          await db.collection('users').doc(user.uid).delete();
                          await user.delete();

                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          if (mounted) {
                            Navigator.pop(context);
                          }
                        } on FirebaseAuthException catch (e) {
                          setDialogState(() => isSubmitting = false);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(_mapAuthError(e)),
                                backgroundColor: AppColors.danger,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        } catch (e) {
                          setDialogState(() => isSubmitting = false);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Không thể xóa tài khoản: $e'),
                                backgroundColor: AppColors.danger,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        }
                        return;
                      }

                      // Chế độ demo
                      Navigator.pop(ctx);
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Đã gửi yêu cầu xóa tài khoản thành công!'),
                          backgroundColor: AppColors.danger,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Xác nhận xóa'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thanh gạt modal bar phía trên
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppColors.borderLight,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header động tùy theo bước hiện tại
            _buildHeader(),
            const SizedBox(height: 12),

            // Nội dung theo bước: Menu chính HOẶC trang Thông tin cá nhân
            if (_currentStep == _SettingsStep.menu)
              _buildMainMenu()
            else if (_currentStep == _SettingsStep.personalInfo)
              _buildPersonalInfoView()
            else
              _buildTransactionHistoryView(),

            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // Header (Có nút Back khi đang ở trang con)
  Widget _buildHeader() {
    final isSubPage = _currentStep != _SettingsStep.menu;
    final title = switch (_currentStep) {
      _SettingsStep.menu => 'Cài đặt',
      _SettingsStep.personalInfo => 'Thông tin cá nhân',
      _SettingsStep.transactionHistory => 'Lịch sử giao dịch',
    };

    return Row(
      children: [
        if (isSubPage) ...[
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () {
              setState(() {
                _currentStep = _SettingsStep.menu;
              });
            },
          ),
          const SizedBox(width: 10),
        ],
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        const Spacer(),
        IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }

  // ==========================================
  // BƯỚC 1: MENU CHÍNH VỚI 4 MỤC TINH GỌN
  // ==========================================
  Widget _buildMainMenu() {
    return Column(
      children: [
        // Mục 1: Thông tin cá nhân
        _buildMenuTile(
          icon: Icons.person_outline_rounded,
          iconBgColor: AppColors.primaryLight,
          iconColor: AppColors.primary,
          title: 'Thông tin cá nhân',
          onTap: () {
            setState(() {
              _currentStep = _SettingsStep.personalInfo;
            });
            _syncLatestEmailFromFirebase();
          },
        ),
        const Divider(height: 1),

        // Mục 2: Đăng ký Food Save Premium
        _buildMenuTile(
          icon: Icons.workspace_premium_rounded,
          iconBgColor: const Color(0xFFFEF3C7),
          iconColor: const Color(0xFFD97706),
          title: 'Đăng ký Food Save Premium',
          onTap: () {
            Navigator.pop(context); // đóng sheet
            widget.onNavigateToPremium(); // chuyển sang màn hình Premium
          },
        ),
        const Divider(height: 1),

        // Mục 3: Lịch sử giao dịch VietQR
        _buildMenuTile(
          icon: Icons.receipt_long_rounded,
          iconBgColor: AppColors.primaryLight,
          iconColor: AppColors.primary,
          title: 'Lịch sử giao dịch',
          onTap: _openTransactionHistory,
        ),
        const Divider(height: 1),

        // Mục 4: Rời nhóm (Chọn nhóm muốn rời)
        _buildMenuTile(
          icon: Icons.logout_rounded,
          iconBgColor: AppColors.surfaceVariant,
          iconColor: AppColors.textSecondary,
          title: 'Rời nhóm',
          onTap: () {
            Navigator.pop(context); // đóng sheet
            widget.onLeaveGroup(); // mở hộp thoại chọn nhóm để rời
          },
        ),
      ],
    );
  }

  Widget _buildMenuTile({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String title,
    Color? titleColor,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: iconBgColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: iconColor, size: 22),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: titleColor ?? AppColors.textPrimary,
        ),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: AppColors.textMuted,
        size: 22,
      ),
      onTap: onTap,
    );
  }

  // ==========================================
  // BƯỚC 2A: CHI TIẾT THÔNG TIN CÁ NHÂN (CHUẨN THEO THỨ TỰ ẢNH YÊU CẦU)
  // ==========================================
  Widget _buildPersonalInfoView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),

        // 1. Ô nhập Biệt danh của bạn (nhãn tách trên để không bị cắt chữ)
        const Text(
          'Biệt danh của bạn',
          style: TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _nicknameController,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
          decoration: InputDecoration(
            hintText: 'Nhập biệt danh hiển thị',
            prefixIcon: const Icon(
              Icons.edit_outlined,
              size: 20,
              color: AppColors.textSecondary,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
            ),
            filled: true,
            fillColor: AppColors.surfaceVariant,
          ),
        ),
        const SizedBox(height: 12),

        // 2. Nút Lưu (Save)
        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton(
            onPressed: () {
              final newName = _nicknameController.text.trim();
              if (newName.isNotEmpty) {
                setState(() => _userName = newName);
                widget.onUpdateUserName(newName);
                FocusScope.of(context).unfocus();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Đã lưu biệt danh thành công!'),
                    duration: Duration(seconds: 1),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              'Lưu',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(height: 22),

        // 3. Email hiện tại (Current email)
        const Text(
          'Email hiện tại',
          style: TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderLight),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _userEmail,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (_firebaseUser != null)
                InkWell(
                  onTap: _isSyncingEmail
                      ? null
                      : () => _syncLatestEmailFromFirebase(showFeedback: true),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: _isSyncingEmail
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primary,
                            ),
                          )
                        : const Icon(
                            Icons.refresh_rounded,
                            size: 19,
                            color: AppColors.primary,
                          ),
                  ),
                ),
              const SizedBox(width: 4),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: _userEmail));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Đã sao chép email vào khay nhớ tạm!'),
                      duration: Duration(seconds: 1),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.copy_rounded,
                    size: 19,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        // 4. Danh sách các tùy chọn theo ảnh 2 (Đổi Email, Đổi mật khẩu, Xóa tài khoản)
        Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderLight),
          ),
          child: Column(
            children: [
              _buildAccountActionTile(
                icon: Icons.mail_outline_rounded,
                title: 'Đổi email',
                onTap: _showChangeEmailDialog,
              ),
              const Divider(height: 1, indent: 48),
              _buildAccountActionTile(
                icon: Icons.lock_outline_rounded,
                title: 'Đổi mật khẩu',
                onTap: _showChangePasswordDialog,
              ),
              const Divider(height: 1, indent: 48),
              _buildAccountActionTile(
                icon: Icons.delete_outline_rounded,
                title: 'Xóa tài khoản',
                titleColor: AppColors.danger,
                iconColor: AppColors.danger,
                onTap: _showDeleteAccountDialog,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Nút quay lại danh mục Cài đặt
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () {
              setState(() {
                _currentStep = _SettingsStep.menu;
              });
            },
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppColors.borderLight),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Quay lại danh mục Cài đặt'),
          ),
        ),
      ],
    );
  }

  Widget _buildAccountActionTile({
    required IconData icon,
    required String title,
    Color? iconColor,
    Color? titleColor,
    required VoidCallback onTap,
  }) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: Icon(
        icon,
        size: 21,
        color: iconColor ?? AppColors.textPrimary,
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
          color: titleColor ?? AppColors.textPrimary,
        ),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: AppColors.textMuted,
      ),
      onTap: onTap,
    );
  }

  // ==========================================
  // BƯỚC 2B: LỊCH SỬ GIAO DỊCH VIETQR (ĐỌC THẬT TỪ FIRESTORE)
  // ==========================================
  String _formatTxDateTime(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString();
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/$y • $h:$min';
  }

  Widget _buildTransactionHistoryView() {
    if (_isLoadingTransactions) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (_transactions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: AppColors.surfaceVariant,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.receipt_long_outlined,
                  size: 32,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Chưa có giao dịch nào',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Các đơn thanh toán FoodSave Premium qua VietQR sẽ được lưu tại đây.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.55,
      ),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: _transactions.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final tx = _transactions[index];
          final isPaid = tx.status == 'PAID';
          final isPending = tx.status == 'PENDING';
          final time = tx.paidAt ?? tx.createdAt;

          final statusBg = isPaid
              ? const Color(0xFFE8F5E9)
              : isPending
                  ? const Color(0xFFFEF3C7)
                  : AppColors.surfaceVariant;
          final statusFg = isPaid
              ? const Color(0xFF2E7D32)
              : isPending
                  ? const Color(0xFFD97706)
                  : AppColors.textSecondary;
          final statusText = isPaid
              ? 'Đã thanh toán'
              : isPending
                  ? 'Đang chờ'
                  : 'Đã hủy';

          return Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isPaid
                        ? Icons.verified_rounded
                        : isPending
                            ? Icons.schedule_rounded
                            : Icons.cancel_outlined,
                    color: statusFg,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tx.planLabel,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Mã: ${tx.orderCode} • ${_formatTxDateTime(time)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      PaymentConfig.formatVnd(tx.amount),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: isPaid ? AppColors.primary : AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: statusFg,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
