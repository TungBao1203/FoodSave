import '../../../shared/data/food_repository.dart';
import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/routes/app_routes.dart';
import '../../../data/models/family_member_model.dart';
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
  bool _isDetailView = false;
  bool _isCodeVisible = true;
  static const String _groupInviteCode = 'U4RGDP';

  @override
  void initState() {
    super.initState();
    _viewModel = FamilyViewModel();
    _viewModel.loadFamilyGroup();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  // 1. Mở BottomSheet Cài đặt (Thông tin cá nhân, Đăng ký Food Save Premium, Rời nhóm)
  void _showSettingsSheet(FamilyGroupModel familyGroup) {
    final currentMember = familyGroup.members.firstWhere(
      (m) => m.isCurrentUser || m.isOwner,
      orElse: () => familyGroup.members.first,
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => FamilySettingsSheet(
        currentGroupName: familyGroup.name,
        currentUserName: currentMember.name,
        isPremium: familyGroup.isPremium,
        onUpdateUserName: (newName) {
          _viewModel.updateCurrentUserName(newName);
        },
        onNavigateToPremium: _navigateToPremium,
        onLeaveGroup: () => _showSelectGroupToLeaveDialog(familyGroup),
      ),
    );
  }

  // Hộp thoại Chọn nhóm muốn rời (Hỗ trợ khi có nhiều nhóm, kể cả Chủ hộ rời nhóm mình tạo mà không xóa nhóm)
  void _showSelectGroupToLeaveDialog(FamilyGroupModel familyGroup) {
    // Danh sách nhóm của người dùng (nhóm chính và nhóm phụ)
    final groups = [
      {
        'id': familyGroup.id,
        'name': familyGroup.name,
        'role': 'Chủ hộ',
        'members': '${familyGroup.members.length} thành viên',
        'isOwner': true,
      },
      {
        'id': 'family_sub_02',
        'name': 'Bếp nhà ngoại',
        'role': 'Thành viên',
        'members': '3 thành viên',
        'isOwner': false,
      },
    ];

    String selectedGroupId = groups.first['id'] as String;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final selectedGroup =
              groups.firstWhere((g) => g['id'] == selectedGroupId);
          final groupName = selectedGroup['name'] as String;
          final isOwnerOfGroup = selectedGroup['isOwner'] as bool;

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.logout_rounded,
                      color: AppColors.danger, size: 20),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Chọn nhóm muốn rời',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Chọn nhóm gia đình mà bạn muốn rời khỏi tủ lạnh dùng chung:',
                    style:
                        TextStyle(fontSize: 13, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 14),
                  ...groups.map((g) {
                    final isSelected = g['id'] == selectedGroupId;
                    return InkWell(
                      onTap: () {
                        setDialogState(() {
                          selectedGroupId = g['id'] as String;
                        });
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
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
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        g['name'] as String,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: (g['isOwner'] as bool)
                                              ? const Color(0xFFFEF3C7)
                                              : const Color(0xFFE8F5E9),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          g['role'] as String,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: (g['isOwner'] as bool)
                                                ? const Color(0xFFD97706)
                                                : const Color(0xFF2E7D32),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    g['members'] as String,
                                    style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline_rounded,
                            size: 16, color: Color(0xFFD97706)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isOwnerOfGroup
                                ? 'Bạn là Chủ hộ nhóm "$groupName". Rời nhóm chỉ rút tài khoản bạn ra khỏi nhóm, các thành viên khác vẫn giữ nguyên và sử dụng bình thường (nhóm không bị xóa).'
                                : 'Bạn sẽ không còn truy cập tủ lạnh dùng chung của nhóm "$groupName" sau khi rời.',
                            style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF92400E),
                                height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Hủy',
                    style: TextStyle(color: AppColors.textMuted)),
              ),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  if (selectedGroupId == familyGroup.id) {
                    await _viewModel.leaveGroup();
                    setState(() => _isDetailView = false);
                  }
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                            'Bạn đã rời khỏi nhóm "$groupName" thành công!'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Rời nhóm'),
              ),
            ],
          );
        },
      ),
    );
  }

  // Mở hộp thoại Đổi tên nhóm trực tiếp từ Màn hình 9 (Hoặc từ Settings)
  void _showRenameDialog(FamilyGroupModel familyGroup) {
    final controller = TextEditingController(text: familyGroup.name);
    controller.selection = TextSelection.fromPosition(
      TextPosition(offset: controller.text.length),
    );

    const suggestions = [
      'Nhà mình',
      'Gia đình nhỏ',
      'Tổ ấm thân yêu',
      'Bếp ấm',
      'Căn bếp vui vẻ',
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.edit_outlined,
                    color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 10),
              const Text(
                'Đổi tên nhóm',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: TextInputType.text,
                  textCapitalization: TextCapitalization.words,
                  enableSuggestions: true,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'Tên nhóm gia đình',
                    hintText: 'Nhập tên mới (ví dụ: Nhà mình)',
                    suffixIcon: controller.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              controller.clear();
                              setDialogState(() {});
                            },
                          )
                        : null,
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                    ),
                  ),
                  onChanged: (_) => setDialogState(() {}),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Gợi ý tên nhanh:',
                  style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500),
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
                        setDialogState(() {});
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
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
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () {
                final newName = controller.text.trim();
                if (newName.isNotEmpty) {
                  _viewModel.updateGroupName(newName);
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Đã đổi tên nhóm thành "$newName"')),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  // Hộp thoại Tham gia nhóm (Join a location)
  void _showJoinGroupDialog() {
    final codeCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.location_on_outlined, color: AppColors.primary),
            SizedBox(width: 8),
            Text('Tham gia nhóm',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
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
              textCapitalization: TextCapitalization.characters,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'Mã nhóm (Ví dụ: U4RGDP)',
                prefixIcon: Icon(Icons.vpn_key_outlined),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12))),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                const Text('Hủy', style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () {
              final code = codeCtrl.text.trim();
              if (code.isNotEmpty) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Đã kết nối thành công với nhóm mã $code!'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Tham gia'),
          ),
        ],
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
            Material(
                color: Colors.transparent,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.vpn_key_rounded,
                        color: AppColors.primary, size: 22),
                  ),
                  title: const Text(
                    'Mã mời: U4RGDP (6 ký tự)',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  subtitle: const Text(
                    'Sao chép mã 6 ký tự để người thân nhập khi tham gia',
                    style: TextStyle(fontSize: 12.5),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.copy_rounded,
                        color: AppColors.primary, size: 20),
                    tooltip: 'Sao chép mã',
                    onPressed: () {
                      Navigator.pop(ctx);
                      Clipboard.setData(
                          const ClipboardData(text: _groupInviteCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              'Đã sao chép mã mời: $_groupInviteCode (6 ký tự)!'),
                          duration: Duration(seconds: 2),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showInviteCodeDialog(familyGroup);
                  },
                )),
            const Divider(height: 24),
            Material(
                color: Colors.transparent,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.mail_outline_rounded,
                        color: AppColors.primary, size: 22),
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
                )),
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
              child: const Icon(Icons.vpn_key_rounded,
                  color: AppColors.primary, size: 20),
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
              style:
                  const TextStyle(fontSize: 13, color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    width: 1.5),
              ),
              child: const Center(
                child: Text(
                  _groupInviteCode,
                  style: TextStyle(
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
          TextButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _showQRDialog(familyGroup);
            },
            icon: const Icon(Icons.qr_code_2_rounded, size: 16),
            label: const Text('Mã QR'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Clipboard.setData(const ClipboardData(text: _groupInviteCode));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Đã sao chép mã mời: $_groupInviteCode!'),
                  duration: Duration(seconds: 2),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Sao chép mã'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  // 2. Mở Pop-up Quét mã QR
  void _showQRDialog(FamilyGroupModel familyGroup) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Center(
          child: Column(
            children: [
              const Text(
                'Mã QR Nhóm Gia Đình',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              const SizedBox(height: 4),
              Text(
                familyGroup.name,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.borderLight, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(
                Icons.qr_code_2_rounded,
                size: 160,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'Mã nhóm: $_groupInviteCode',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Người thân chỉ cần mở camera điện thoại quét mã này để tham gia tủ lạnh gia đình.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          Center(
            child: ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Đóng'),
            ),
          ),
        ],
      ),
    );
  }

  // 3. Mở Pop-up Mời qua Gmail (gmail.com)
  void _showGmailInviteDialog(FamilyGroupModel familyGroup) {
    if (familyGroup.isFull && !familyGroup.isPremium) {
      _showUpgradeDialog();
      return;
    }

    final emailController = TextEditingController();
    String? errorMessage;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.mail_outline_rounded,
                    color: AppColors.primary, size: 20),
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
                'Nhập địa chỉ Gmail để gửi lời mời tham gia nhóm quản lý tủ lạnh gia đình:',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Địa chỉ Gmail',
                  hintText: 'vidu@gmail.com',
                  prefixIcon: const Icon(Icons.mail_outline_rounded,
                      color: AppColors.primary),
                  errorText: errorMessage,
                  border: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                  ),
                  suffixIcon: emailController.text.isNotEmpty &&
                          !emailController.text.contains('@')
                      ? TextButton(
                          onPressed: () {
                            emailController.text =
                                '${emailController.text.trim()}@gmail.com';
                            emailController.selection =
                                TextSelection.fromPosition(
                              TextPosition(offset: emailController.text.length),
                            );
                            setDialogState(() {
                              errorMessage = null;
                            });
                          },
                          child: const Text(
                            '+ @gmail.com',
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.bold),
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
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () {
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
                Navigator.pop(ctx);
                _viewModel.inviteByEmail(email);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Đã gửi lời mời tham gia nhóm tới $email!'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Gửi lời mời'),
            ),
          ],
        ),
      ),
    );
  }

  // Điều hướng sang Màn hình 10 (Premium) và tự động đồng bộ lại dữ liệu khi quay về
  Future<void> _navigateToPremium() async {
    await Navigator.pushNamed(context, AppRoutes.premium);
    if (mounted) {
      await _viewModel.loadFamilyGroup();
    }
  }

  // 4. Hộp thoại Nâng cấp Premium
  void _showUpgradeDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đã đạt giới hạn thành viên'),
        content: const Text(
          'Gói miễn phí chỉ hỗ trợ tối đa 2 thành viên trong gia đình. Nâng cấp lên FoodSave Premium để chia sẻ không giới hạn!',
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
            child: const Text('Nâng cấp ngay'),
          ),
        ],
      ),
    );
  }

  // 5. Xác nhận xóa thành viên
  void _confirmDeleteMember(String memberId, String memberName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận xóa'),
        content:
            Text('Bạn có chắc chắn muốn xóa $memberName khỏi nhóm gia đình?'),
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
              child: const Icon(Icons.delete_forever_rounded,
                  color: AppColors.danger, size: 20),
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
              style: const TextStyle(
                  fontSize: 13.5, color: AppColors.textPrimary, height: 1.4),
            ),
            const SizedBox(height: 10),
            const Text(
              'Toàn bộ dữ liệu tủ lạnh dùng chung và các liên kết thành viên sẽ bị giải tán vĩnh viễn. Hành động này không thể hoàn tác.',
              style: TextStyle(
                  fontSize: 12.5, color: AppColors.textSecondary, height: 1.35),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                const Text('Hủy', style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _viewModel.deleteGroup();
              setState(() => _isDetailView = false);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content:
                        Text('Đã xóa nhóm "${familyGroup.name}" thành công!'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Xóa nhóm'),
          ),
        ],
      ),
    );
  }

  // 7. Xác nhận Rời nhóm (Dành cho Thành viên)
  void _confirmLeaveGroup(FamilyGroupModel familyGroup) {
    final currentMember = familyGroup.members.firstWhere(
      (m) => m.isCurrentUser,
      orElse: () => familyGroup.members.first,
    );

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
              child: const Icon(Icons.logout_rounded,
                  color: AppColors.danger, size: 20),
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
              style: const TextStyle(
                  fontSize: 13.5, color: AppColors.textPrimary, height: 1.4),
            ),
            const SizedBox(height: 10),
            const Text(
              'Bạn sẽ không còn quyền truy cập vào danh sách thực phẩm trong tủ lạnh dùng chung của gia đình này nữa.',
              style: TextStyle(
                  fontSize: 12.5, color: AppColors.textSecondary, height: 1.35),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                const Text('Hủy', style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _viewModel.removeMember(currentMember.id);
              setState(() => _isDetailView = false);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content:
                        Text('Bạn đã rời khỏi nhóm "${familyGroup.name}"!'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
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
        final currentMember = familyGroup != null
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
                    icon:
                        const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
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
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 22),
                    tooltip: 'Đổi tên nhóm',
                    onPressed: () => _showRenameDialog(familyGroup),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded,
                        size: 22, color: AppColors.danger),
                    tooltip: isOwner ? 'Xóa nhóm' : 'Rời nhóm',
                    onPressed: () {
                      if (isOwner) {
                        _confirmDeleteGroup(familyGroup);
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
            child: _viewModel.isLoading || familyGroup == null
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  )
                : _isDetailView
                    ? _buildLocationDetailView(familyGroup)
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
    return SingleChildScrollView(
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

          // 2. Tiêu đề mục: NHÓM CỦA BẠN • 1 (YOUR LOCATIONS • 1)
          const Text(
            'NHÓM CỦA BẠN • 1',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppColors.textSecondary,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),

          // 3. Thẻ Nhóm gia đình (Bấm vào để xem chi tiết như Ảnh 2)
          InkWell(
            onTap: () {
              setState(() => _isDetailView = true);
            },
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.borderLight, width: 1.2),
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
                  // Hàng trên: Icon + Tên nhóm + Huy hiệu CHỦ HỘ + Mũi tên >
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: AppColors.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.cottage_rounded,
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
                                familyGroup.name,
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
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: const Color(0xFFFDE68A),
                                  width: 0.8,
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.military_tech_rounded,
                                    size: 13,
                                    color: Color(0xFFD97706),
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'CHỦ HỘ',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFD97706),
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

                  // Hàng dưới: Avatar các thành viên (trái) & Số liệu (phải)
                  Row(
                    children: [
                      // Avatars thành viên
                      SizedBox(
                        height: 32,
                        width: (familyGroup.members.length * 22.0) + 16,
                        child: Stack(
                          children:
                              List.generate(familyGroup.members.length, (i) {
                            final m = familyGroup.members[i];
                            return Positioned(
                              left: i * 20.0,
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border:
                                      Border.all(color: Colors.white, width: 2),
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
                        ),
                      ),
                      const Spacer(),

                      // Stats: THÀNH VIÊN • MÓN TRONG TỦ (Không thêm LISTS theo đúng yêu cầu dự án)
                      Row(
                        children: [
                          _buildStatNumber(
                            '${familyGroup.members.length}',
                            'THÀNH VIÊN',
                          ),
                          const SizedBox(width: 14),
                          Consumer<FoodRepository>(
                            builder: (context, foodRepo, child) {
                              return _buildStatNumber(
                                '${foodRepo.total}',
                                'MÓN TRONG TỦ',
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 4. Nút viền: Tạo nhóm mới (New location)
          InkWell(
            onTap: () {
              if (familyGroup.isPremium) {
                _showRenameDialog(familyGroup);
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
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    color: AppColors.primary,
                    size: 18,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Tạo nhóm mới • Premium',
                    style: TextStyle(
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
    );
  }

  // ========================================================
  // VIEW 2: CHI TIẾT NHÓM KHI NHẤN VÀO THẺ (CHUẨN THEO ẢNH 2)
  // ========================================================
  Widget _buildLocationDetailView(FamilyGroupModel familyGroup) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Icon nhóm to tròn & Tên nhóm + Huy hiệu Chủ hộ
          Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: const BoxDecoration(
                  color: AppColors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cottage_rounded,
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
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: const Color(0xFFFDE68A),
                          width: 0.8,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.military_tech_rounded,
                            size: 14,
                            color: Color(0xFFD97706),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'CHỦ HỘ',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFD97706),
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

                // Hiển thị mã nhóm
                Text(
                  _isCodeVisible ? _groupInviteCode : '••••••',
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
                    Clipboard.setData(
                        const ClipboardData(text: _groupInviteCode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content:
                            Text('Đã sao chép mã nhóm: $_groupInviteCode!'),
                        duration: Duration(seconds: 1),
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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

          // 4. Danh sách các thành viên (Thẻ từng người giống Ảnh 2)
          ...List.generate(familyGroup.members.length, (i) {
            final member = familyGroup.members[i];
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.borderLight),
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
                  Text(
                    member.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (member.isOwner) ...[
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.military_tech_rounded,
                      size: 16,
                      color: Color(0xFFD97706),
                    ),
                  ],
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                  if (!member.isOwner) ...[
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
        ],
      ),
    );
  }

  Widget _buildStatNumber(String value, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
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
