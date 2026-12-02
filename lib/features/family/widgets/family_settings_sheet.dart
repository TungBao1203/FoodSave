import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';

enum _SettingsStep { menu, personalInfo }

/// BottomSheet Cài đặt chuẩn phân cấp (Drill-down Navigation):
/// - Bước 1: Lúc mở lên CHỈ hiện đúng 3 mục:
///   1. Thông tin cá nhân
///   2. Đăng ký Food Save Premium
///   3. Rời nhóm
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

class _FamilySettingsSheetState extends State<FamilySettingsSheet> {
  _SettingsStep _currentStep = _SettingsStep.menu;

  // Dữ liệu Cá nhân người dùng
  late String _userName;
  late final TextEditingController _nicknameController;
  late String _userEmail;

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
    _userName = widget.currentUserName;
    _nicknameController = TextEditingController(text: _userName);
    final passedEmail = widget.currentUserEmail?.trim();
    final fbEmail = _firebaseUser?.email?.trim();
    if (passedEmail != null && passedEmail.isNotEmpty) {
      _userEmail = passedEmail;
    } else if (fbEmail != null && fbEmail.isNotEmpty) {
      _userEmail = fbEmail;
    } else {
      _userEmail = 'Chế độ demo (chưa liên kết email)';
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
    _nicknameController.dispose();
    super.dispose();
  }

  // 1. Hộp thoại Đổi email (Bắt buộc xác thực mật khẩu với FirebaseAuth thật)
  void _showChangeEmailDialog() {
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    bool obscurePassword = true;
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Đổi email', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Vì lý do bảo mật, vui lòng nhập địa chỉ email mới và mật khẩu hiện tại của bạn để xác nhận:',
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  enabled: !isSubmitting,
                  decoration: const InputDecoration(
                    labelText: 'Địa chỉ email mới',
                    hintText: 'vidu@gmail.com',
                    prefixIcon: Icon(Icons.email_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: passCtrl,
                  obscureText: obscurePassword,
                  enabled: !isSubmitting,
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu xác nhận',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                      onPressed: () {
                        setDialogState(() {
                          obscurePassword = !obscurePassword;
                        });
                      },
                    ),
                    border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                  ),
                ),
              ],
            ),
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
                      final newEmail = emailCtrl.text.trim();
                      final password = passCtrl.text.trim();

                      if (newEmail.isEmpty || !newEmail.contains('@')) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Vui lòng nhập địa chỉ email mới hợp lệ!'),
                            backgroundColor: AppColors.danger,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }

                      if (password.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Vui lòng nhập mật khẩu để xác nhận!'),
                            backgroundColor: AppColors.danger,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }

                      final user = _firebaseUser;
                      if (user != null && user.email != null && user.email!.isNotEmpty) {
                        setDialogState(() => isSubmitting = true);
                        try {
                          final cred = EmailAuthProvider.credential(
                            email: user.email!,
                            password: password,
                          );
                          await user.reauthenticateWithCredential(cred);
                          await user.verifyBeforeUpdateEmail(newEmail);
                          await FirebaseFirestore.instance
                              .collection('users')
                              .doc(user.uid)
                              .set({'pendingEmail': newEmail}, SetOptions(merge: true));

                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Đã gửi liên kết xác minh tới $newEmail. Hãy mở hộp thư để hoàn tất đổi email!',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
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
                                content: Text('Không thể đổi email: $e'),
                                backgroundColor: AppColors.danger,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        }
                        return;
                      }

                      // Chế độ demo
                      setState(() => _userEmail = newEmail);
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Đã cập nhật email thành: $newEmail'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Xác nhận'),
            ),
          ],
        ),
      ),
    );
  }

  // 2. Hộp thoại Đổi mật khẩu (Kết nối FirebaseAuth thật)
  void _showChangePasswordDialog() {
    final oldPassCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Đổi mật khẩu', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: oldPassCtrl,
                  obscureText: true,
                  enabled: !isSubmitting,
                  decoration: const InputDecoration(
                    labelText: 'Mật khẩu hiện tại',
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: newPassCtrl,
                  obscureText: true,
                  enabled: !isSubmitting,
                  decoration: const InputDecoration(
                    labelText: 'Mật khẩu mới',
                    prefixIcon: Icon(Icons.key_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmPassCtrl,
                  obscureText: true,
                  enabled: !isSubmitting,
                  decoration: const InputDecoration(
                    labelText: 'Xác nhận mật khẩu mới',
                    prefixIcon: Icon(Icons.key_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                  ),
                ),
              ],
            ),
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
                      final oldPass = oldPassCtrl.text.trim();
                      final newPass = newPassCtrl.text.trim();
                      final confirmPass = confirmPassCtrl.text.trim();

                      if (oldPass.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Vui lòng nhập mật khẩu hiện tại!'),
                            backgroundColor: AppColors.danger,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }

                      if (newPass.length < 6) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Mật khẩu mới phải có ít nhất 6 ký tự!'),
                            backgroundColor: AppColors.danger,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }

                      if (newPass == oldPass) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Mật khẩu mới không được trùng với mật khẩu cũ!'),
                            backgroundColor: AppColors.danger,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }

                      if (newPass != confirmPass) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Mật khẩu xác nhận không khớp!'),
                            backgroundColor: AppColors.danger,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }

                      final user = _firebaseUser;
                      if (user != null && user.email != null && user.email!.isNotEmpty) {
                        setDialogState(() => isSubmitting = true);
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
                                content: Text('Đã cập nhật mật khẩu mới thành công trên Firebase!'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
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
                                content: Text('Không thể đổi mật khẩu: $e'),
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
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Lưu mật khẩu'),
            ),
          ],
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
                          await FirebaseFirestore.instance
                              .collection('users')
                              .doc(user.uid)
                              .delete();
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
            else
              _buildPersonalInfoView(),

            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // Header (Có nút Back khi đang ở trang con)
  Widget _buildHeader() {
    final isSubPage = _currentStep != _SettingsStep.menu;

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
          _currentStep == _SettingsStep.menu
              ? 'Cài đặt'
              : 'Thông tin cá nhân',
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
  // BƯỚC 1: MENU CHÍNH VỚI ĐÚNG 3 MỤC TINH GỌN (KHÔNG CHỮ NHỎ)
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

        // Mục 3: Rời nhóm (Chọn nhóm muốn rời)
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
        const SizedBox(height: 8),

        // 1. Ô nhập Biệt danh của bạn (Your nickname)
        TextField(
          controller: _nicknameController,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
          decoration: InputDecoration(
            labelText: 'Biệt danh của bạn',
            labelStyle: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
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
}
