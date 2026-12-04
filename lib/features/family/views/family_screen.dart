import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/router/routes.dart';
import '../../../data/models/family_member_model.dart';
import '../../../data/repositories/firestore_recipe_service.dart';
import '../../../features/auth/data/auth_service.dart';
import '../../../shared/data/food_repository.dart';
import '../../../shared/models/food_item.dart';
import '../../../shared/widgets/app_leaf_logo.dart';
import '../viewmodels/family_viewmodel.dart';
import '../widgets/family_settings_sheet.dart';

class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key});

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  late final FamilyViewModel _viewModel;
  StreamSubscription<User?>? _authSub;
  String? _lastAuthUid;
  bool _isDetailView = false;
  bool _isCodeVisible = true;

  @override
  void initState() {
    super.initState();
    _viewModel = FamilyViewModel();
    try {
      _lastAuthUid = FirebaseAuth.instance.currentUser?.uid;
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
        final nextUid = user?.uid;
        if (nextUid != _lastAuthUid && mounted) {
          _lastAuthUid = nextUid;
          _viewModel.loadFamilyGroup();
        }
      });
    } catch (_) {}
    _viewModel.loadFamilyGroup();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _viewModel.dispose();
    super.dispose();
  }

  // 1. Mở BottomSheet Cài đặt (Thông tin cá nhân, Đăng ký Food Save Premium, Lịch sử giao dịch, Rời nhóm)
  void _showSettingsSheet(FamilyGroupModel familyGroup) {
    FamilyMemberModel? currentMember;
    if (familyGroup.members.isNotEmpty) {
      currentMember = familyGroup.members.firstWhere(
        (m) => m.isCurrentUser,
        orElse: () => familyGroup.members.firstWhere(
          (m) => m.isOwner,
          orElse: () => familyGroup.members.first,
        ),
      );
    }

    String? authEmail;
    String? authDisplayName;
    try {
      final authUser = context.read<AuthService>().user;
      authEmail = authUser?.email;
      authDisplayName = authUser?.displayName?.trim();
    } catch (_) {}

    final resolvedName = (currentMember != null && currentMember.isCurrentUser)
        ? currentMember.name
        : ((authDisplayName != null && authDisplayName.isNotEmpty)
            ? authDisplayName
            : (currentMember?.name ?? 'Thành viên'));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => FamilySettingsSheet(
        currentGroupName: familyGroup.name,
        currentUserName: resolvedName,
        currentUserEmail: authEmail ?? currentMember?.email,
        isPremium: _viewModel.userIsPremium,
        onUpdateUserName: (newName) {
          _viewModel.updateCurrentUserName(newName);
        },
        onNavigateToPremium: _navigateToPremium,
        onSignOut: _confirmSignOut,
      ),
    );
  }

  // Hộp thoại xác nhận Đăng xuất tài khoản (từ Cài đặt)
  void _confirmSignOut() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.logout_rounded,
                color: AppColors.danger,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Đăng xuất tài khoản',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
          ],
        ),
        content: const Text(
          'Bạn có chắc chắn muốn đăng xuất khỏi FoodSave trên thiết bị này không?',
          style: TextStyle(
            fontSize: 13.5,
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy', style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await context.read<AuthService>().signOut();
              } catch (_) {
                await FirebaseAuth.instance.signOut();
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
  }

  // Thanh chọn biểu tượng tròn cuộn ngang kiểu NoWaste (dùng cho Tạo nhóm & Chỉnh sửa nhóm)
  Widget _buildGroupIconPicker({
    required String selectedKey,
    required ValueChanged<String> onSelect,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'CHỌN BIỂU TƯỢNG',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
            color: AppColors.textSecondary,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 62,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: FamilyGroupIcons.options.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, idx) {
              final opt = FamilyGroupIcons.options[idx];
              final isSelected = opt.key == selectedKey;
              return Tooltip(
                message: opt.label,
                child: InkWell(
                  onTap: () => onSelect(opt.key),
                  borderRadius: BorderRadius.circular(32),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primaryLight
                          : AppColors.surfaceVariant,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected
                            ? AppColors.primary
                            : AppColors.borderLight,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Icon(
                      opt.icon,
                      size: 25,
                      color: isSelected
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // BottomSheet Tạo nhóm gia đình mới (Chọn biểu tượng + Đặt tên — Dành cho tài khoản Premium)
  void _showCreateGroupDialog() {
    final nameCtrl = TextEditingController();
    String selectedIconKey = FamilyGroupIcons.defaultKey;
    String? errorMsg;
    bool isSaving = false;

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
                      child: Icon(
                        FamilyGroupIcons.resolve(selectedIconKey),
                        color: AppColors.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Tạo nhóm gia đình mới',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: isSaving ? null : () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildGroupIconPicker(
                  selectedKey: selectedIconKey,
                  onSelect: (key) => setSheetState(() => selectedIconKey = key),
                ),
                const SizedBox(height: 18),
                const Text(
                  'TÊN NHÓM',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  enabled: !isSaving,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) {
                    if (errorMsg != null) {
                      setSheetState(() => errorMsg = null);
                    }
                  },
                  decoration: InputDecoration(
                    hintText: 'Ví dụ: Bếp nhà ngoại, Phòng trọ...',
                    errorText: errorMsg,
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: isSaving
                        ? null
                        : () async {
                            final name = nameCtrl.text.trim();
                            if (name.isEmpty) {
                              setSheetState(
                                  () => errorMsg = 'Vui lòng nhập tên nhóm');
                              return;
                            }
                            setSheetState(() {
                              isSaving = true;
                              errorMsg = null;
                            });
                            final err = await _viewModel.createGroup(
                              name,
                              iconKey: selectedIconKey,
                            );
                            if (!ctx.mounted) return;
                            if (err != null) {
                              setSheetState(() {
                                isSaving = false;
                                errorMsg = err;
                              });
                            } else {
                              Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Đã tạo nhóm "$name" thành công!'),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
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
                    child: isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Tạo nhóm',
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

  // BottomSheet Chỉnh sửa nhóm (Chọn biểu tượng + Đổi tên nhóm — Chuẩn kiểu NoWaste)
  void _showRenameDialog(FamilyGroupModel familyGroup) {
    final controller = TextEditingController(text: familyGroup.name);
    controller.selection = TextSelection.fromPosition(
      TextPosition(offset: controller.text.length),
    );
    String selectedIconKey = familyGroup.iconKey;

    const suggestions = [
      'Nhà mình',
      'Gia đình nhỏ',
      'Bếp nhà ngoại',
      'Phòng trọ',
      'Văn phòng',
    ];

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
                      child: Icon(
                        FamilyGroupIcons.resolve(selectedIconKey),
                        color: AppColors.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Chỉnh sửa nhóm',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // 1. Chọn biểu tượng nhóm (scroll ngang giống ảnh tham khảo)
                _buildGroupIconPicker(
                  selectedKey: selectedIconKey,
                  onSelect: (key) => setSheetState(() => selectedIconKey = key),
                ),
                const SizedBox(height: 18),

                // 2. Tên nhóm
                const Text(
                  'TÊN NHÓM',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.text,
                  textCapitalization: TextCapitalization.words,
                  enableSuggestions: true,
                  autocorrect: false,
                  decoration: InputDecoration(
                    hintText: 'Nhập tên nhóm (ví dụ: Nhà mình)',
                    suffixIcon: controller.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              controller.clear();
                              setSheetState(() {});
                            },
                          )
                        : null,
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                  ),
                  onChanged: (_) => setSheetState(() {}),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Gợi ý tên nhanh:',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: suggestions.map((sug) {
                    final isCurrent = controller.text == sug;
                    return InkWell(
                      onTap: () {
                        controller.text = sug;
                        controller.selection = TextSelection.fromPosition(
                          TextPosition(offset: controller.text.length),
                        );
                        setSheetState(() {});
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? AppColors.primaryLight
                              : AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isCurrent
                                ? AppColors.primary
                                : AppColors.borderLight,
                          ),
                        ),
                        child: Text(
                          sug,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                isCurrent ? FontWeight.bold : FontWeight.normal,
                            color: isCurrent
                                ? AppColors.primary
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () {
                      final newName = controller.text.trim();
                      if (newName.isNotEmpty) {
                        _viewModel.updateGroupName(
                          newName,
                          iconKey: selectedIconKey,
                        );
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Đã cập nhật nhóm "$newName" thành công!'),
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
                      'Lưu thay đổi',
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

  // Hộp thoại Tham gia nhóm (Join a location bằng mã mời 6 ký tự thật trên Firestore)
  void _showJoinGroupDialog() {
    final codeCtrl = TextEditingController();
    String? errorMsg;
    bool isJoining = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.location_on_outlined, color: AppColors.primary),
              SizedBox(width: 8),
              Text('Tham gia nhóm', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Nhập mã nhóm gồm 6 ký tự để kết nối với tủ lạnh dùng chung của gia đình:',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: codeCtrl,
                enabled: !isJoining,
                textCapitalization: TextCapitalization.characters,
                maxLength: 6,
                decoration: InputDecoration(
                  labelText: 'Mã nhóm (6 ký tự)',
                  hintText: 'Ví dụ: U4RGDP',
                  errorText: errorMsg,
                  prefixIcon: const Icon(Icons.vpn_key_outlined),
                  border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                ),
                onChanged: (_) {
                  if (errorMsg != null) {
                    setDialogState(() => errorMsg = null);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isJoining ? null : () => Navigator.pop(ctx),
              child: const Text('Hủy', style: TextStyle(color: AppColors.textMuted)),
            ),
            ElevatedButton(
              onPressed: isJoining
                  ? null
                  : () async {
                      final code = codeCtrl.text.trim().toUpperCase();
                      if (code.length != 6) {
                        setDialogState(() => errorMsg = 'Vui lòng nhập đủ 6 ký tự');
                        return;
                      }
                      setDialogState(() {
                        isJoining = true;
                        errorMsg = null;
                      });
                      final err = await _viewModel.joinGroupByCode(code);
                      if (!ctx.mounted) return;
                      if (err != null) {
                        setDialogState(() {
                          isJoining = false;
                          errorMsg = err;
                        });
                      } else {
                        Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                _viewModel.statusMessage ??
                                    'Đã kết nối thành công với nhóm mã $code!',
                              ),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: isJoining
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Tham gia'),
            ),
          ],
        ),
      ),
    );
  }

  // BottomSheet Mời thành viên nhanh
  void _showInviteBottomSheet(FamilyGroupModel familyGroup) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.borderLight,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const Text(
              'Mời thành viên',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Chọn phương thức để mời người thân vào nhóm gia đình:',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.vpn_key_rounded, color: AppColors.primary, size: 22),
              ),
              title: Text(
                'Mã mời: ${familyGroup.inviteCode} (6 ký tự)',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
              ),
              subtitle: const Text(
                'Sao chép mã 6 ký tự để người thân nhập khi tham gia',
                style: TextStyle(fontSize: 12.5),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.copy_rounded, color: AppColors.primary, size: 20),
                tooltip: 'Sao chép mã',
                onPressed: () {
                  Navigator.pop(ctx);
                  Clipboard.setData(ClipboardData(text: familyGroup.inviteCode));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Đã sao chép mã mời: ${familyGroup.inviteCode} (6 ký tự)!'),
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
              ),
              onTap: () {
                Navigator.pop(ctx);
                _showInviteCodeDialog(familyGroup);
              },
            ),
            const Divider(height: 24),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.mail_outline_rounded, color: AppColors.primary, size: 22),
              ),
              title: const Text(
                'Mời bằng Gmail (gmail.com)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
              ),
              subtitle: const Text(
                'Gửi lời mời trực tiếp đến tài khoản Google / Gmail',
                style: TextStyle(fontSize: 12.5),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                Navigator.pop(ctx);
                _showGmailInviteDialog(familyGroup);
              },
            ),
          ],
        ),
      ),
    );
  }

  // Hộp thoại hiển thị Invite Code 6 ký tự
  void _showInviteCodeDialog(FamilyGroupModel familyGroup) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.vpn_key_rounded, color: AppColors.primary, size: 20),
            ),
            const SizedBox(width: 10),
            const Text(
              'Mã mời nhóm gia đình',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              'Chia sẻ mã 6 ký tự dưới đây để người thân tham gia nhóm "${familyGroup.name}":',
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.3), width: 1.5),
              ),
              child: Center(
                child: Text(
                  familyGroup.inviteCode,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 6,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Người thân vào mục "Tham gia nhóm" và nhập mã này để kết nối tủ lạnh.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng', style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: familyGroup.inviteCode));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Đã sao chép mã mời: ${familyGroup.inviteCode}!'),
                  duration: const Duration(seconds: 2),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Sao chép mã'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  // 2. Mở Pop-up Mời qua Gmail (Không giới hạn thành viên gia đình)
  void _showGmailInviteDialog(FamilyGroupModel familyGroup) {
    final emailController = TextEditingController();
    String? errorMessage;
    bool isSending = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.mail_outline_rounded, color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 10),
              const Text(
                'Mời qua Gmail',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Nhập địa chỉ Gmail của người thân. Họ sẽ nhận được lời mời trên FoodSave và có thể chọn Chấp nhận hoặc Từ chối:',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.35),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                autofocus: true,
                enabled: !isSending,
                decoration: InputDecoration(
                  labelText: 'Địa chỉ Gmail',
                  hintText: 'vidu@gmail.com',
                  prefixIcon: const Icon(Icons.mail_outline_rounded, color: AppColors.primary),
                  errorText: errorMessage,
                  border: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                  ),
                  suffixIcon: !isSending &&
                          emailController.text.isNotEmpty &&
                          !emailController.text.contains('@')
                      ? TextButton(
                          onPressed: () {
                            emailController.text = '${emailController.text.trim()}@gmail.com';
                            emailController.selection = TextSelection.fromPosition(
                              TextPosition(offset: emailController.text.length),
                            );
                            setDialogState(() {
                              errorMessage = null;
                            });
                          },
                          child: const Text(
                            '+ @gmail.com',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        )
                      : null,
                ),
                onChanged: (_) {
                  if (errorMessage != null) {
                    setDialogState(() {
                      errorMessage = null;
                    });
                  } else {
                    setDialogState(() {});
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isSending ? null : () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: isSending
                  ? null
                  : () async {
                      var email = emailController.text.trim();
                      if (email.isEmpty) {
                        setDialogState(() {
                          errorMessage = 'Vui lòng nhập địa chỉ Gmail';
                        });
                        return;
                      }
                      if (!email.contains('@')) {
                        email = '$email@gmail.com';
                      }
                      if (!email.contains('.')) {
                        setDialogState(() {
                          errorMessage = 'Địa chỉ email không hợp lệ';
                        });
                        return;
                      }

                      setDialogState(() {
                        isSending = true;
                        errorMessage = null;
                      });

                      final err = await _viewModel.inviteByEmail(email);
                      if (!ctx.mounted) return;
                      if (err != null) {
                        setDialogState(() {
                          isSending = false;
                          errorMessage = err;
                        });
                        return;
                      }

                      Navigator.pop(ctx);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Đã gửi lời mời tới $email. Người nhận cần bấm Chấp nhận để vào nhóm!',
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: isSending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Gửi lời mời'),
            ),
          ],
        ),
      ),
    );
  }

  // Điều hướng sang Màn hình 10 (Premium) và tự động đồng bộ lại dữ liệu khi quay về
  Future<void> _navigateToPremium() async {
    await context.push(Routes.premium);
    if (mounted) {
      await _viewModel.loadFamilyGroup();
    }
  }

  // 4. Hộp thoại Nâng cấp Premium (dành cho Tạo nhiều nhóm gia đình)
  void _showUpgradeDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Tính năng FoodSave Premium'),
        content: const Text(
          'Gói miễn phí hỗ trợ 1 nhóm gia đình mặc định. Nâng cấp lên FoodSave Premium để tạo thêm nhiều nhóm gia đình, dùng Đầu bếp AI không giới hạn hoặc chia sẻ suất cho người thân!',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Để sau'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _navigateToPremium();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Nâng cấp ngay'),
          ),
        ],
      ),
    );
  }

  // BottomSheet 3 lựa chọn khi Chủ hộ bấm menu quản lý nhóm (nhóm có >= 2 thành viên)
  void _showOwnerGroupActionsSheet(FamilyGroupModel familyGroup) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Quản lý nhóm "${familyGroup.name}"',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Bạn đang là Chủ hộ. Hãy chọn hành động bạn muốn thực hiện:',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),

              // Lựa chọn 1: Nhường vị trí Chủ hộ nhưng VẪN Ở LẠI NHÓM
              InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  _showTransferOwnerDialog(
                    familyGroup,
                    leaveAfterTransfer: false,
                  );
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.primaryContainer),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.military_tech_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Chuyển quyền Chủ hộ (vẫn ở lại nhóm)',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Nhường vị trí Chủ hộ cho thành viên khác, bạn chuyển thành Thành viên.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.primary),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Lựa chọn 2: Rời nhóm & chuyển quyền Chủ hộ
              InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  _showTransferOwnerDialog(
                    familyGroup,
                    leaveAfterTransfer: true,
                  );
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.swap_horiz_rounded,
                          color: Color(0xFFD97706),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Rời nhóm & chuyển quyền Chủ hộ',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Chọn 1 thành viên làm Chủ hộ kế tiếp rồi rút tài khoản bạn khỏi nhóm.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Lựa chọn 3: Xóa nhóm vĩnh viễn
              InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmDeleteGroup(familyGroup);
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.danger.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: AppColors.danger.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.delete_forever_rounded,
                          color: AppColors.danger,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Xóa nhóm vĩnh viễn',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.danger,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Giải tán nhóm và xóa toàn bộ liên kết thành viên (không thể hoàn tác).',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.danger),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Hộp thoại chọn thành viên nhận quyền Chủ hộ (dùng chung cho "Chuyển quyền & ở lại" và "Chuyển quyền & rời nhóm")
  void _showTransferOwnerDialog(
    FamilyGroupModel familyGroup, {
    required bool leaveAfterTransfer,
  }) {
    final candidates =
        familyGroup.members.where((m) => !m.isCurrentUser).toList();
    if (candidates.isEmpty) {
      if (leaveAfterTransfer) {
        _confirmDeleteGroup(familyGroup);
      }
      return;
    }

    candidates.sort((a, b) => a.joinedDate.compareTo(b.joinedDate));
    String selectedSuccessorId = candidates.first.id;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            leaveAfterTransfer
                ? 'Chọn Chủ hộ kế tiếp'
                : 'Chuyển quyền Chủ hộ',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  leaveAfterTransfer
                      ? 'Chọn người sẽ tiếp quản quyền Chủ hộ nhóm "${familyGroup.name}" trước khi bạn rời đi:'
                      : 'Chọn thành viên sẽ trở thành Chủ hộ mới của nhóm "${familyGroup.name}". Bạn vẫn ở lại nhóm với vai trò Thành viên:',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
                ...candidates.map((m) {
                  final isSelected = m.id == selectedSuccessorId;
                  return InkWell(
                    onTap: () =>
                        setDialogState(() => selectedSuccessorId = m.id),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primaryLight
                            : AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? AppColors.primary
                              : AppColors.borderLight,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSelected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            color: isSelected
                                ? AppColors.primary
                                : AppColors.textMuted,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          CircleAvatar(
                            radius: 15,
                            backgroundColor: m.avatarBgColor,
                            child: Text(
                              m.avatarLetter,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              m.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (m.hasOwnPremium)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'Premium',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFD97706),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy', style: TextStyle(color: AppColors.textMuted)),
            ),
            ElevatedButton(
              onPressed: () async {
                final successor = candidates.firstWhere(
                  (c) => c.id == selectedSuccessorId,
                );
                Navigator.pop(ctx);
                if (leaveAfterTransfer) {
                  final ok = await _viewModel.leaveGroup(
                    groupId: familyGroup.id,
                    newOwnerUid: successor.id,
                  );
                  if (ok) {
                    setState(() => _isDetailView = false);
                  }
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'Đã chuyển quyền Chủ hộ cho ${successor.name} và rời nhóm!'
                              : (_viewModel.errorMessage ??
                                  'Không thể rời nhóm lúc này.'),
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                } else {
                  final err = await _viewModel.transferOwnership(successor.id);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          err ??
                              'Đã chuyển quyền Chủ hộ cho ${successor.name}. Bạn hiện là Thành viên của nhóm!',
                        ),
                        backgroundColor: err != null ? AppColors.danger : null,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                leaveAfterTransfer ? 'Chuyển quyền & Rời' : 'Chuyển quyền',
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Xử lý Cấp / Thu hồi suất Premium Gia đình cho 1 thành viên
  Future<void> _handleToggleMemberSeat(
    FamilyMemberModel member,
    bool currentlyGrantedByMe,
  ) async {
    if (currentlyGrantedByMe) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Thu hồi suất Premium?'),
          content: Text(
            '${member.name} sẽ quay về gói miễn phí (3 lượt AI/ngày), và bạn sẽ nhận lại 1 suất trống để cấp cho thành viên khác.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white,
              ),
              child: const Text('Thu hồi suất'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      final err = await _viewModel.revokePremiumSeat(member.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err ?? 'Đã thu hồi suất Premium của ${member.name}.',
          ),
          backgroundColor: err != null ? AppColors.danger : null,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      final err = await _viewModel.grantPremiumSeat(member.id);
      if (!mounted) return;
      if (err != null && err.contains('dùng hết')) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text('Đã hết suất Premium'),
            content: Text(err),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Đóng'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _navigateToPremium();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Nâng thêm suất'),
              ),
            ],
          ),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err ?? 'Đã cấp suất Premium cho ${member.name} thành công!',
          ),
          backgroundColor: err != null ? AppColors.danger : null,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // 5. Xác nhận xóa thành viên
  void _confirmDeleteMember(String memberId, String memberName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận xóa'),
        content: Text('Bạn có chắc chắn muốn xóa $memberName khỏi nhóm gia đình?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _viewModel.removeMember(memberId);
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
  }

  // 6. Xác nhận Xóa nhóm (Chỉ dành cho Chủ hộ)
  void _confirmDeleteGroup(FamilyGroupModel familyGroup) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.delete_forever_rounded, color: AppColors.danger, size: 20),
            ),
            const SizedBox(width: 10),
            const Text(
              'Xóa nhóm gia đình',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bạn là Chủ hộ của nhóm "${familyGroup.name}". Bạn có chắc chắn muốn xóa nhóm này không?',
              style: const TextStyle(fontSize: 13.5, color: AppColors.textPrimary, height: 1.4),
            ),
            const SizedBox(height: 10),
            const Text(
              'Toàn bộ dữ liệu tủ lạnh dùng chung và các liên kết thành viên sẽ bị giải tán vĩnh viễn. Hành động này không thể hoàn tác.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.35),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy', style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _viewModel.deleteGroup();
              setState(() => _isDetailView = false);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Đã xóa nhóm "${familyGroup.name}" thành công!'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Xóa nhóm'),
          ),
        ],
      ),
    );
  }

  // 7. Xác nhận Rời nhóm (Dành cho Thành viên)
  void _confirmLeaveGroup(FamilyGroupModel familyGroup) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.logout_rounded, color: AppColors.danger, size: 20),
            ),
            const SizedBox(width: 10),
            const Text(
              'Rời khỏi nhóm',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bạn có chắc chắn muốn rời nhóm "${familyGroup.name}"?',
              style: const TextStyle(fontSize: 13.5, color: AppColors.textPrimary, height: 1.4),
            ),
            const SizedBox(height: 10),
            const Text(
              'Bạn sẽ không còn quyền truy cập vào danh sách thực phẩm trong tủ lạnh dùng chung của gia đình này nữa.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.35),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy', style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _viewModel.leaveGroup(groupId: familyGroup.id);
              setState(() => _isDetailView = false);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Bạn đã rời khỏi nhóm "${familyGroup.name}"!'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Rời nhóm'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _viewModel,
      builder: (context, _) {
        final familyGroup = _viewModel.familyGroup;
        final currentMember = (familyGroup != null && familyGroup.members.isNotEmpty)
            ? familyGroup.members.firstWhere(
                (m) => m.isCurrentUser,
                orElse: () => familyGroup.members.firstWhere(
                  (m) => m.isOwner,
                  orElse: () => familyGroup.members.first,
                ),
              )
            : null;
        final isOwner = currentMember?.isOwner ?? false;

        return Scaffold(
          appBar: AppBar(
            leading: _isDetailView
                ? IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                    onPressed: () => setState(() => _isDetailView = false),
                  )
                : const Padding(
                    padding: EdgeInsets.only(left: 16),
                    child: Center(child: AppLeafLogo(size: 36)),
                  ),
            title: Text(_isDetailView ? '' : 'Gia đình'),
            actions: [
              if (familyGroup != null) ...[
                if (_isDetailView) ...[
                  if (isOwner)
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 22),
                      tooltip: 'Đổi tên nhóm',
                      onPressed: () => _showRenameDialog(familyGroup),
                    ),
                  IconButton(
                    icon: Icon(
                      isOwner
                          ? (familyGroup.members.length >= 2
                              ? Icons.more_vert_rounded
                              : Icons.delete_outline_rounded)
                          : Icons.logout_rounded,
                      size: 22,
                      color: (isOwner && familyGroup.members.length >= 2)
                          ? AppColors.textPrimary
                          : AppColors.danger,
                    ),
                    tooltip: isOwner
                        ? (familyGroup.members.length >= 2
                            ? 'Quản lý nhóm'
                            : 'Xóa nhóm')
                        : 'Rời nhóm',
                    onPressed: () {
                      if (isOwner) {
                        if (familyGroup.members.length >= 2) {
                          _showOwnerGroupActionsSheet(familyGroup);
                        } else {
                          _confirmDeleteGroup(familyGroup);
                        }
                      } else {
                        _confirmLeaveGroup(familyGroup);
                      }
                    },
                  ),
                ] else ...[
                  IconButton(
                    onPressed: () => _showSettingsSheet(familyGroup),
                    icon: const Icon(Icons.settings_outlined, size: 24),
                  ),
                ],
              ],
              const SizedBox(width: 8),
            ],
          ),
          body: PopScope(
            canPop: !_isDetailView,
            onPopInvokedWithResult: (didPop, result) {
              if (!didPop && _isDetailView) {
                setState(() => _isDetailView = false);
              }
            },
            child: _viewModel.isLoading && familyGroup == null
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  )
                : familyGroup == null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.cloud_off_rounded,
                                  size: 48, color: AppColors.textMuted),
                              const SizedBox(height: 12),
                              Text(
                                _viewModel.errorMessage ??
                                    'Không thể tải dữ liệu nhóm gia đình.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: _viewModel.loadFamilyGroup,
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('Thử lại'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _isDetailView
                        ? _buildLocationDetailView(familyGroup, isOwner)
                        : _buildLocationsListView(familyGroup),
          ),
        );
      },
    );
  }

  // ========================================================
  // VIEW 1: DANH SÁCH NHÓM GIA ĐÌNH (CHUẨN THEO ẢNH 1 - LOCATIONS)
  // ========================================================
  Widget _buildLocationsListView(FamilyGroupModel familyGroup) {
    final groups = _viewModel.userGroups.isNotEmpty
        ? _viewModel.userGroups
        : [familyGroup];

    int fridgeCount = 8;
    try {
      fridgeCount = context.watch<FoodRepository>().total;
    } catch (_) {}

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _viewModel.loadFamilyGroup,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Hai nút hành động nhanh trên cùng (Tham gia nhóm, Mời thành viên)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _showJoinGroupDialog,
                    icon: const Icon(Icons.location_on_outlined, size: 16),
                    label: const Text(
                      'Tham gia nhóm',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _showInviteBottomSheet(familyGroup),
                    icon: const Icon(Icons.mail_outline_rounded, size: 16),
                    label: const Text(
                      'Mời thành viên',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),

            // 1B. Lời mời đang chờ xác nhận (nếu có người khác mời bằng Gmail)
            if (_viewModel.receivedInvitations.isNotEmpty) ...[
              Text(
                'LỜI MỜI CHỜ XÁC NHẬN • ${_viewModel.receivedInvitations.length}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFD97706),
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),
              ..._viewModel.receivedInvitations.map((inv) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFFDE68A), width: 1.2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.mark_email_unread_outlined,
                              color: Color(0xFFD97706),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: RichText(
                              text: TextSpan(
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  color: AppColors.textPrimary,
                                  height: 1.35,
                                ),
                                children: [
                                  TextSpan(
                                    text: inv.invitedByName,
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                  const TextSpan(text: ' mời bạn tham gia nhóm '),
                                  TextSpan(
                                    text: '"${inv.familyName}"',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                await _viewModel.declineInvitation(inv.id);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Đã từ chối lời mời vào nhóm "${inv.familyName}".'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.textSecondary,
                                side: const BorderSide(color: AppColors.border),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                padding: const EdgeInsets.symmetric(vertical: 8),
                              ),
                              child: const Text('Từ chối', style: TextStyle(fontWeight: FontWeight.w600)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () async {
                                final err = await _viewModel.acceptInvitation(inv.id);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        err ?? 'Đã tham gia nhóm "${inv.familyName}" thành công!',
                                      ),
                                      backgroundColor: err != null ? AppColors.danger : null,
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
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                padding: const EdgeInsets.symmetric(vertical: 8),
                              ),
                              child: const Text('Chấp nhận', style: TextStyle(fontWeight: FontWeight.w600)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 8),
            ],

            // 2. Tiêu đề mục: NHÓM CỦA BẠN • N
            Text(
              'NHÓM CỦA BẠN • ${groups.length}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppColors.textSecondary,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 10),

            // 3. Danh sách Thẻ Nhóm gia đình (Bấm vào để xem chi tiết như Ảnh 2)
            ...groups.map((group) {
              final isGroupOwner = group.members.any(
                (m) => m.isCurrentUser && m.isOwner,
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  onTap: () async {
                    if (group.id != familyGroup.id) {
                      await _viewModel.selectGroup(group.id);
                    }
                    if (mounted) {
                      setState(() => _isDetailView = true);
                    }
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: group.id == familyGroup.id
                            ? AppColors.primaryContainer
                            : AppColors.borderLight,
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        // Hàng trên: Icon + Tên nhóm + Huy hiệu vai trò + Mũi tên >
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: const BoxDecoration(
                                color: AppColors.primaryContainer,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                group.iconData,
                                color: AppColors.primary,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      group.name,
                                      style: const TextStyle(
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textPrimary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isGroupOwner
                                          ? const Color(0xFFFEF3C7)
                                          : const Color(0xFFE8F5E9),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isGroupOwner
                                            ? const Color(0xFFFDE68A)
                                            : const Color(0xFFC8E6C9),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          isGroupOwner
                                              ? Icons.military_tech_rounded
                                              : Icons.person_outline_rounded,
                                          size: 13,
                                          color: isGroupOwner
                                              ? const Color(0xFFD97706)
                                              : const Color(0xFF2E7D32),
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          isGroupOwner ? 'CHỦ HỘ' : 'THÀNH VIÊN',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: isGroupOwner
                                                ? const Color(0xFFD97706)
                                                : const Color(0xFF2E7D32),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.textMuted,
                              size: 22,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Divider(height: 1),
                        const SizedBox(height: 12),

                        // Hàng dưới: Avatar các thành viên (trái) & Số liệu THÀNH VIÊN • MÓN TRONG TỦ • ĐIỂM (phải)
                        Row(
                          children: [
                            // Avatars thành viên (hiển thị tối đa 3 avatar + "+N" để không tràn dòng)
                            Builder(
                              builder: (_) {
                                final visibleCount = group.members.length > 3
                                    ? 3
                                    : group.members.length;
                                final extraCount =
                                    group.members.length - visibleCount;
                                final totalBubbles =
                                    visibleCount + (extraCount > 0 ? 1 : 0);
                                return SizedBox(
                                  height: 32,
                                  width: (totalBubbles * 20.0) + 14,
                                  child: Stack(
                                    children: [
                                      ...List.generate(visibleCount, (i) {
                                        final m = group.members[i];
                                        return Positioned(
                                          left: i * 18.0,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Colors.white,
                                                width: 2,
                                              ),
                                            ),
                                            child: CircleAvatar(
                                              radius: 14,
                                              backgroundColor: m.avatarBgColor,
                                              child: Text(
                                                m.avatarLetter,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppColors.textPrimary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }),
                                      if (extraCount > 0)
                                        Positioned(
                                          left: visibleCount * 18.0,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Colors.white,
                                                width: 2,
                                              ),
                                            ),
                                            child: CircleAvatar(
                                              radius: 14,
                                              backgroundColor:
                                                  AppColors.primaryLight,
                                              child: Text(
                                                '+$extraCount',
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppColors.primary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            const Spacer(),

                            // Stats: THÀNH VIÊN • MÓN TRONG TỦ • ĐIỂM
                            Row(
                              children: [
                                _buildStatNumber(
                                  '${group.members.length}',
                                  'THÀNH VIÊN',
                                ),
                                const SizedBox(width: 12),
                                _buildStatNumber(
                                  '$fridgeCount',
                                  'MÓN TRONG TỦ',
                                ),
                                const SizedBox(width: 12),
                                _buildStatNumber(
                                  '${group.points}',
                                  'ĐIỂM',
                                  valueColor: AppColors.primary,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(height: 4),

            // 4. Nút viền: Tạo nhóm mới (Mở khóa khi tài khoản có Premium)
            InkWell(
              onTap: () {
                if (_viewModel.userIsPremium) {
                  _showCreateGroupDialog();
                } else {
                  _showUpgradeDialog();
                }
              },
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.border,
                    width: 1.2,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _viewModel.userIsPremium
                          ? Icons.add_home_outlined
                          : Icons.lock_outline_rounded,
                      color: AppColors.primary,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _viewModel.userIsPremium
                          ? 'Tạo nhóm gia đình mới'
                          : 'Tạo nhóm mới • Premium',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  // ========================================================
  // VIEW 2: CHI TIẾT NHÓM KHI NHẤN VÀO THẺ (CHUẨN THEO ẢNH 2)
  // ========================================================
  Widget _buildLocationDetailView(FamilyGroupModel familyGroup, bool isOwner) {
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _viewModel.loadFamilyGroup,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Icon nhóm to tròn & Tên nhóm + Huy hiệu vai trò thật
            Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    familyGroup.iconData,
                    color: AppColors.primary,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        familyGroup.name,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isOwner
                              ? const Color(0xFFFEF3C7)
                              : const Color(0xFFE8F5E9),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isOwner
                                ? const Color(0xFFFDE68A)
                                : const Color(0xFFC8E6C9),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isOwner
                                  ? Icons.military_tech_rounded
                                  : Icons.person_outline_rounded,
                              size: 14,
                              color: isOwner
                                  ? const Color(0xFFD97706)
                                  : const Color(0xFF2E7D32),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isOwner ? 'CHỦ HỘ' : 'THÀNH VIÊN',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isOwner
                                    ? const Color(0xFFD97706)
                                    : const Color(0xFF2E7D32),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(height: 20),

          // 2. Hộp Mã Tham Gia (Invitation code box - Chuẩn theo Ảnh 2)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.borderLight, width: 1),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Thành viên gia đình có thể dùng mã này để tham gia nhóm.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Nút ẩn/hiện mã (Icon con mắt)
                InkWell(
                  onTap: () {
                    setState(() => _isCodeVisible = !_isCodeVisible);
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      _isCodeVisible
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),

                // Hiển thị mã nhóm thật từ Firestore
                Text(
                  _isCodeVisible ? familyGroup.inviteCode : '••••••',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.4,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 4),

                // Nút copy mã
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: familyGroup.inviteCode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Đã sao chép mã nhóm: ${familyGroup.inviteCode}!'),
                        duration: const Duration(seconds: 1),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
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
          const SizedBox(height: 24),

          // 3. Tiêu đề THÀNH VIÊN • N kèm nút "+ Mời" (MEMBERS • 1  + Invite)
          Row(
            children: [
              Text(
                'THÀNH VIÊN • ${familyGroup.members.length}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textSecondary,
                  letterSpacing: 0.8,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: () => _showInviteBottomSheet(familyGroup),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.primaryContainer),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: 15, color: AppColors.primary),
                      SizedBox(width: 4),
                      Text(
                        'Mời',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 3B. Thanh quản lý suất Premium Gia đình (chỉ hiện nếu tài khoản đang giữ Gói Gia đình)
          if (_viewModel.subscription.isFamilyOwner) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.primaryContainer),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Suất Premium Gia đình: ${_viewModel.subscription.usedSeats}/${_viewModel.subscription.seats} đã dùng',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          _viewModel.subscription.remainingShareSlots > 0
                              ? 'Còn ${_viewModel.subscription.remainingShareSlots} suất trống • Bấm "+ Cấp suất" ở thành viên bên dưới'
                              : 'Đã cấp hết suất • Thu hồi hoặc nâng thêm suất nếu cần',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _navigateToPremium,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Nâng thêm',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // 4. Danh sách các thành viên (kèm trạng thái & nút cấp/thu hồi suất Premium Gia đình)
          ...List.generate(familyGroup.members.length, (i) {
            final member = familyGroup.members[i];
            final sub = _viewModel.subscription;
            final grantedByMe = sub.isFamilyOwner &&
                sub.sharedPremiumUids.contains(member.id);

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: grantedByMe
                      ? AppColors.primaryContainer
                      : AppColors.borderLight,
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: member.avatarBgColor,
                    child: Text(
                      member.avatarLetter,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                member.name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (member.isOwner) ...[
                              const SizedBox(width: 5),
                              const Icon(
                                Icons.military_tech_rounded,
                                size: 16,
                                color: Color(0xFFD97706),
                              ),
                            ],
                          ],
                        ),
                        if (member.hasOwnPremium ||
                            grantedByMe ||
                            member.grantedPremiumByUid != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            grantedByMe
                                ? 'Đang dùng suất Premium bạn cấp'
                                : member.hasOwnPremium
                                    ? 'Tài khoản Premium'
                                    : 'Đang dùng suất Premium Gia đình',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (sub.isFamilyOwner &&
                      !member.isCurrentUser &&
                      (grantedByMe || !member.hasEffectivePremium)) ...[
                    InkWell(
                      onTap: () => _handleToggleMemberSeat(member, grantedByMe),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: grantedByMe
                              ? AppColors.primary
                              : AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: grantedByMe
                                ? AppColors.primary
                                : AppColors.primaryContainer,
                          ),
                        ),
                        child: Text(
                          grantedByMe ? '✓ Đã cấp' : '+ Cấp suất',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: grantedByMe
                                ? Colors.white
                                : AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: member.isOwner
                            ? AppColors.primaryLight
                            : const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        member.isOwner ? 'Chủ hộ' : 'Đã tham gia',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: member.isOwner
                              ? AppColors.primary
                              : const Color(0xFF2E7D32),
                        ),
                      ),
                    ),
                  ],
                  if (isOwner && !member.isOwner) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      icon: const Icon(
                        Icons.person_remove_outlined,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () =>
                          _confirmDeleteMember(member.id, member.name),
                    ),
                  ],
                ],
              ),
            );
          }),

          // 5. Danh sách lời mời qua Gmail đang chờ người nhận xác nhận
          if (_viewModel.sentInvitations.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              'ĐANG CHỜ XÁC NHẬN • ${_viewModel.sentInvitations.length}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppColors.textSecondary,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 10),
            ..._viewModel.sentInvitations.map((inv) {
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 19,
                      backgroundColor: Color(0xFFFEF3C7),
                      child: Icon(
                        Icons.mail_outline_rounded,
                        size: 18,
                        color: Color(0xFFD97706),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            inv.invitedEmail,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Chờ người nhận chấp nhận lời mời',
                            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'Đang chờ',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFD97706),
                        ),
                      ),
                    ),
                    if (isOwner) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: AppColors.textMuted,
                        ),
                        tooltip: 'Hủy lời mời',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () async {
                          await _viewModel.cancelInvitation(inv.id);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Đã hủy lời mời gửi tới ${inv.invitedEmail}'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],

          // 6. KHU VỰC LƯU TRỮ • 3 (Ngăn đông, Ngăn mát, Tủ bếp — đồng bộ trực tiếp từ FoodRepository)
          const SizedBox(height: 22),
          _buildInventoryListsSection(),

          // 7. THÀNH TÍCH GIA ĐÌNH (Tổng điểm, số món đã nấu & xem lịch sử nấu ăn từ Firestore)
          const SizedBox(height: 16),
          _buildFamilyAchievementCard(familyGroup),
          const SizedBox(height: 24),
        ],
      ),
      ),
    );
  }

  Widget _buildInventoryListsSection() {
    List<FoodItem> allItems = const [];
    try {
      allItems = context.watch<FoodRepository>().items;
    } catch (_) {}

    const zones = [
      (
        location: StorageLocation.freezer,
        icon: Icons.ac_unit_rounded,
        iconBg: Color(0xFFE3F2FD),
        iconColor: Color(0xFF0284C7),
      ),
      (
        location: StorageLocation.fridge,
        icon: Icons.kitchen_rounded,
        iconBg: AppColors.primaryLight,
        iconColor: AppColors.primary,
      ),
      (
        location: StorageLocation.pantry,
        icon: Icons.shelves,
        iconBg: Color(0xFFFEF3C7),
        iconColor: Color(0xFFD97706),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'KHU VỰC LƯU TRỮ • ${zones.length}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: AppColors.textSecondary,
                letterSpacing: 0.8,
              ),
            ),
            const Spacer(),
            InkWell(
              onTap: () => context.push(Routes.addFood),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.primaryContainer),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add, size: 15, color: AppColors.primary),
                    SizedBox(width: 4),
                    Text(
                      'Thêm món',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...zones.map((z) {
          final zoneItems =
              allItems.where((item) => item.location == z.location).toList();
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              onTap: () => _showStorageZoneItemsSheet(
                location: z.location,
                icon: z.icon,
                iconBg: z.iconBg,
                iconColor: z.iconColor,
                items: zoneItems,
              ),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.borderLight),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: z.iconBg,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(z.icon, color: z.iconColor, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        z.location.label,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      '${zoneItems.length} món',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  void _showStorageZoneItemsSheet({
    required StorageLocation location,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required List<FoodItem> items,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: iconColor, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          location.label,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          '${items.length} thực phẩm đang bảo quản',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (items.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Icon(icon, size: 32, color: AppColors.textMuted),
                      const SizedBox(height: 8),
                      Text(
                        'Chưa có thực phẩm nào trong ${location.label.toLowerCase()}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.45,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final item = items[i];
                      final (badgeBg, badgeFg) = switch (item.status) {
                        ExpiryStatus.expired => (
                            AppColors.danger.withValues(alpha: 0.12),
                            AppColors.danger,
                          ),
                        ExpiryStatus.expiringSoon => (
                            const Color(0xFFFEF3C7),
                            const Color(0xFFD97706),
                          ),
                        ExpiryStatus.fresh => (
                            AppColors.primaryLight,
                            AppColors.primary,
                          ),
                      };
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.borderLight),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                item.category.icon,
                                size: 18,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${item.quantityLabel} • ${item.category.label}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: badgeBg,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                item.daysLeftLabel,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: badgeFg,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        context.go(Routes.fridge);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primaryContainer),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text(
                        'Mở Tủ lạnh',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        context.push(Routes.addFood);
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text(
                        'Thêm món',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFamilyAchievementCard(FamilyGroupModel familyGroup) {
    return InkWell(
      onTap: () => _showFamilyCookingHistorySheet(familyGroup),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.primaryContainer),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.emoji_events_rounded,
                color: Color(0xFFD97706),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Thành tích gia đình',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${familyGroup.points} điểm • ${familyGroup.totalCookedCount} món đã nấu • ${familyGroup.totalRescuedIngredients} nguyên liệu giải cứu',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  void _showFamilyCookingHistorySheet(FamilyGroupModel familyGroup) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.emoji_events_rounded,
                      color: Color(0xFFD97706),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Thành tích "${familyGroup.name}"',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          '${familyGroup.points} điểm • ${familyGroup.totalCookedCount} món đã nấu',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FutureBuilder<List<CookingHistoryItem>>(
                future: FirestoreRecipeService()
                    .loadFamilyCookingHistory(familyGroup.id),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 36),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.primary,
                        ),
                      ),
                    );
                  }
                  final items = snapshot.data ?? const [];
                  if (items.isEmpty) {
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        vertical: 28,
                        horizontal: 16,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Column(
                        children: [
                          Icon(
                            Icons.restaurant_menu_rounded,
                            size: 32,
                            color: AppColors.textMuted,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Chưa có lịch sử nấu ăn nào.\nHãy bấm "Đã nấu xong" ở công thức để tích điểm cho cả nhà!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.5,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final h = items[i];
                        final dt = h.cookedAt;
                        final dateStr =
                            '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} • ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.borderLight),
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
                                  Icons.restaurant_rounded,
                                  size: 18,
                                  color: AppColors.primary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      h.recipeTitle,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textPrimary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${h.cookedByName} • $dateStr',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryLight,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '+${h.pointsEarned}đ',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatNumber(
    String value,
    String label, {
    Color? valueColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: valueColor ?? AppColors.textPrimary,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
            letterSpacing: 0.3,
          ),
        ),
      ],
    );
  }
}
