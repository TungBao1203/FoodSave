import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/app_colors.dart';
import '../../../core/router/routes.dart';
import '../../../data/models/family_member_model.dart';
import '../../../data/models/recipe_model.dart';
import '../../../data/repositories/firestore_family_repository.dart';
import '../../../data/repositories/recipe_repository.dart';
import '../../../shared/data/food_repository.dart';
import '../../../shared/models/food_item.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_logo.dart';
import '../../../shared/widgets/section_header.dart';
import '../../auth/data/auth_service.dart';
import '../../recipe_detail/services/food_availability.dart';

/// Màn hình 02: Trang chủ "Nhà mình".
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 11) return 'Chào buổi sáng';
    if (h < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<FoodRepository>();
    final auth = context.watch<AuthService>();

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          children: [
            _TopBar(auth: auth, repo: repo),
            const SizedBox(height: 14),
            Text(
              '${_greeting()}, ${auth.displayName} 👋',
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Nhớ ghi thực phẩm mới để cả nhà luôn cập nhật kịp thời.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: InfoCard(
                    label: 'thực phẩm trong tủ',
                    value: '${repo.total}',
                    icon: Icons.kitchen_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InfoCard(
                    label: 'món sắp hết hạn',
                    value: '${repo.expiringSoon.length}',
                    icon: Icons.schedule_rounded,
                    color: AppColors.warning,
                    background: AppColors.warningSoft,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _QuickAddCard(onTap: () => context.push(Routes.addFood)),
            const SizedBox(height: 22),
            SectionHeader(
              title: 'Thành viên nhà mình',
              actionLabel: 'Xem tất cả ›',
              onAction: () => context.go(Routes.family),
            ),
            const SizedBox(height: 10),
            const _FamilyCard(),
            const SizedBox(height: 22),
            SectionHeader(
              title: 'Gợi ý món hôm nay',
              actionLabel: 'Xem món AI ›',
              onAction: () => context.go(Routes.aiRecipes),
            ),
            const SizedBox(height: 10),
            const _RecipeCard(),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final AuthService auth;
  final FoodRepository repo;
  const _TopBar({required this.auth, required this.repo});

  List<FoodItem> _getAlertFoods() {
    final alerts = repo.items
        .where((item) => item.status != ExpiryStatus.fresh)
        .toList();
    alerts.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return alerts;
  }

  void _showNotificationsSheet(BuildContext context, List<FoodItem> alertFoods) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return _NotificationsSheet(
          alertFoods: alertFoods,
          onOpenFridge: () {
            Navigator.pop(sheetContext);
            context.go(Routes.fridge);
          },
          onOpenAiRecipes: () {
            Navigator.pop(sheetContext);
            context.go(Routes.aiRecipes);
          },
          onOpenFamily: () {
            Navigator.pop(sheetContext);
            context.go(Routes.family);
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final alertFoods = _getAlertFoods();
    final hasAlerts = alertFoods.isNotEmpty;

    return Stack(
      alignment: Alignment.center,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          // Bấm logo để mở menu tài khoản.
          child: PopupMenuButton<String>(
            tooltip: 'Tài khoản',
            padding: EdgeInsets.zero,
            onSelected: (v) {
              if (v == 'logout') auth.signOut();
            },
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Text(
                  auth.contact,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              const PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, size: 18),
                    SizedBox(width: 10),
                    Text('Đăng xuất'),
                  ],
                ),
              ),
            ],
            child: const AppLogo(size: 32),
          ),
        ),
        const Text(
          'Nhà mình',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: AppColors.surface,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _showNotificationsSheet(context, alertFoods),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Icon(
                      hasAlerts
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_none_rounded,
                      size: 20,
                      color: AppColors.textDark,
                    ),
                  ),
                  if (hasAlerts)
                    Positioned(
                      right: -1,
                      top: -1,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.danger,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppColors.surface,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          alertFoods.length > 9 ? '9+' : '${alertFoods.length}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NotificationsSheet extends StatelessWidget {
  final List<FoodItem> alertFoods;
  final VoidCallback onOpenFridge;
  final VoidCallback onOpenAiRecipes;
  final VoidCallback onOpenFamily;

  const _NotificationsSheet({
    required this.alertFoods,
    required this.onOpenFridge,
    required this.onOpenAiRecipes,
    required this.onOpenFamily,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<FamilyInvitationModel>>(
      future: FirestoreFamilyRepository()
          .getReceivedInvitations()
          .catchError((_) => <FamilyInvitationModel>[]),
      builder: (context, snapshot) {
        final invitations = snapshot.data ?? const <FamilyInvitationModel>[];
        final isEmpty = alertFoods.isEmpty && invitations.isEmpty;

        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.72,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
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
                      const Icon(
                        Icons.notifications_rounded,
                        color: AppColors.primary,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Thông báo',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textDark,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.textMuted,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (isEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Column(
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: const BoxDecoration(
                                color: AppColors.primarySoft,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.check_circle_outline_rounded,
                                color: AppColors.primary,
                                size: 30,
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Không có thông báo mới',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Tủ lạnh nhà bạn hiện chưa có thực phẩm nào sắp hết hạn hoặc lời mời chờ xác nhận.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.textMuted,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ] else ...[
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          if (invitations.isNotEmpty) ...[
                            const Padding(
                              padding: EdgeInsets.only(top: 4, bottom: 8),
                              child: Text(
                                'LỜI MỜI GIA ĐÌNH',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textMuted,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            for (final inv in invitations)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: AppCard(
                                  onTap: onOpenFamily,
                                  color: AppColors.primarySoft,
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    children: [
                                      const CircleAvatar(
                                        radius: 18,
                                        backgroundColor: AppColors.surface,
                                        child: Icon(
                                          Icons.group_add_rounded,
                                          size: 18,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Mời vào nhóm "${inv.familyName}"',
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.textDark,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Từ ${inv.invitedByName} · Chạm để xem & xác nhận',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(
                                        Icons.chevron_right_rounded,
                                        color: AppColors.primary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            const SizedBox(height: 8),
                          ],
                          if (alertFoods.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 4, bottom: 8),
                              child: Text(
                                'CẢNH BÁO HẠN SỬ DỤNG (${alertFoods.length})',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textMuted,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            for (final item in alertFoods)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: AppCard(
                                  onTap: onOpenFridge,
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          color: item.status ==
                                                  ExpiryStatus.expired
                                              ? AppColors.dangerSoft
                                              : AppColors.warningSoft,
                                          borderRadius:
                                              BorderRadius.circular(11),
                                        ),
                                        child: Icon(
                                          item.category.icon,
                                          size: 20,
                                          color: item.status ==
                                                  ExpiryStatus.expired
                                              ? AppColors.danger
                                              : AppColors.warning,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.textDark,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${item.quantityLabel} · ${item.location.label}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.textMuted,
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
                                          color: item.status ==
                                                  ExpiryStatus.expired
                                              ? AppColors.dangerSoft
                                              : AppColors.warningSoft,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          item.daysLeftLabel,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: item.status ==
                                                    ExpiryStatus.expired
                                                ? AppColors.danger
                                                : AppColors.warning,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                    if (alertFoods.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: onOpenAiRecipes,
                          icon: const Icon(
                            Icons.auto_awesome_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                          label: const Text(
                            'Gợi ý món giải cứu ngay',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QuickAddCard extends StatelessWidget {
  final VoidCallback onTap;
  const _QuickAddCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: AppColors.primarySoft,
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cất đồ vào tủ trong 5 giây',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  '4 cách nhập nhanh: OCR hóa đơn, mã vạch, chụp ảnh hoặc nhập tay.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.document_scanner_outlined,
                color: AppColors.primary),
          ),
        ],
      ),
    );
  }
}

class _FamilyCard extends StatefulWidget {
  const _FamilyCard();

  @override
  State<_FamilyCard> createState() => _FamilyCardState();
}

class _FamilyCardState extends State<_FamilyCard> {
  final FirestoreFamilyRepository _familyRepo = FirestoreFamilyRepository();
  FamilyGroupModel? _activeGroup;
  int _totalGroupCount = 1;
  bool _isLoading = true;
  bool _hasError = false;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _familySub;
  String? _lastFamilyId;

  @override
  void initState() {
    super.initState();
    _loadFamilySummary();
    _listenActiveFamilyChanges();
  }

  void _listenActiveFamilyChanges() {
    try {
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
        _userSub?.cancel();
        _familySub?.cancel();
        _lastFamilyId = null;
        if (user == null) {
          _loadFamilySummary();
          return;
        }
        _userSub = FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .snapshots()
            .listen((snap) {
          final familyId = snap.data()?['familyId'] as String?;
          if (familyId != _lastFamilyId) {
            _lastFamilyId = familyId;
            _familySub?.cancel();
            if (familyId != null && familyId.isNotEmpty) {
              _familySub = FirebaseFirestore.instance
                  .collection('families')
                  .doc(familyId)
                  .snapshots()
                  .listen((_) => _loadFamilySummary(), onError: (_) {});
            } else {
              _loadFamilySummary();
            }
          }
        }, onError: (_) {});
      });
    } catch (_) {
      // Môi trường test hoặc Demo chưa khởi tạo Firebase
    }
  }

  Future<void> _loadFamilySummary() async {
    try {
      final results = await Future.wait([
        _familyRepo.getFamilyGroup(),
        _familyRepo.getUserFamilyGroups(),
      ]);
      if (!mounted) return;
      final group = results[0] as FamilyGroupModel;
      final groups = results[1] as List<FamilyGroupModel>;
      setState(() {
        _activeGroup = group;
        _totalGroupCount = groups.isNotEmpty ? groups.length : 1;
        _isLoading = false;
        _hasError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _hasError = true;
      });
    }
  }

  @override
  void dispose() {
    _familySub?.cancel();
    _userSub?.cancel();
    _authSub?.cancel();
    super.dispose();
  }

  Widget _buildAvatarStack(FamilyGroupModel? group) {
    final members = group?.members ?? const <FamilyMemberModel>[];
    if (members.isEmpty) {
      return Container(
        width: 42,
        height: 42,
        decoration: const BoxDecoration(
          color: AppColors.primarySoft,
          shape: BoxShape.circle,
        ),
        child: Icon(
          group?.iconData ?? Icons.groups_rounded,
          size: 22,
          color: AppColors.primary,
        ),
      );
    }

    const maxVisible = 3;
    final visible = members.take(maxVisible).toList();
    final overflowCount = members.length - visible.length;
    final totalSlots = visible.length + (overflowCount > 0 ? 1 : 0);
    const avatarSize = 34.0;
    const overlap = 22.0;
    final stackWidth = avatarSize + (totalSlots - 1) * overlap;

    return SizedBox(
      width: stackWidth,
      height: avatarSize,
      child: Stack(
        children: [
          for (int i = 0; i < visible.length; i++)
            Positioned(
              left: i * overlap,
              child: Container(
                width: avatarSize,
                height: avatarSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: visible[i].avatarBgColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
                child: Text(
                  visible[i].avatarLetter,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
              ),
            ),
          if (overflowCount > 0)
            Positioned(
              left: visible.length * overlap,
              child: Container(
                width: avatarSize,
                height: avatarSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
                child: Text(
                  '+$overflowCount',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final group = _activeGroup;
    final memberCount = group?.members.length ?? 0;
    final groupName = group?.name ?? 'Nhà mình';

    return AppCard(
      onTap: () => context.go(Routes.family),
      child: Row(
        children: [
          _buildAvatarStack(group),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      group?.iconData ?? Icons.cottage_rounded,
                      size: 15,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        _hasError
                            ? 'Chưa tải được thành viên'
                            : _isLoading && group == null
                                ? 'Đang tải nhóm...'
                                : '$groupName · $memberCount thành viên',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  _totalGroupCount > 1
                      ? 'Đang tham gia $_totalGroupCount nhóm · Chạm để đổi'
                      : 'Cả nhà đang dùng chung tủ lạnh',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textMuted,
          ),
        ],
      ),
    );
  }
}

class _RecipeCard extends StatefulWidget {
  const _RecipeCard();

  @override
  State<_RecipeCard> createState() => _RecipeCardState();
}

class _RecipeCardState extends State<_RecipeCard> {
  List<RecipeModel> _recipes = const [];

  @override
  void initState() {
    super.initState();
    _loadRecipes();
  }

  Future<void> _loadRecipes() async {
    final list = await RecipeRepository().getSuggestedRecipes();
    if (!mounted) return;
    setState(() {
      _recipes = list;
    });
  }

  Widget _buildImagePlaceholder() {
    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Icon(
        Icons.ramen_dining_rounded,
        size: 38,
        color: AppColors.primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final foods = context.watch<FoodRepository>().items;
    if (_recipes.isEmpty) {
      return const SizedBox.shrink();
    }

    final matchedList =
        _recipes.map((r) => FoodAvailability.match(r, foods)).toList();

    if (foods.isNotEmpty) {
      matchedList.sort((a, b) {
        final cmpExp =
            b.expiringIngredientsCount.compareTo(a.expiringIngredientsCount);
        if (cmpExp != 0) return cmpExp;

        final cmpAvail =
            b.availableIngredientsCount.compareTo(a.availableIngredientsCount);
        if (cmpAvail != 0) return cmpAvail;

        return a.missingIngredientsCount.compareTo(b.missingIngredientsCount);
      });
    }

    final best = matchedList.first;
    final hasFoods = foods.isNotEmpty;
    final Color badgeBg;
    final Color badgeFg;
    final String badgeText;

    if (!hasFoods) {
      badgeBg = AppColors.warningSoft;
      badgeFg = AppColors.warning;
      badgeText = 'Thêm thực phẩm để gợi ý sát hơn';
    } else if (best.expiringIngredientsCount > 0) {
      badgeBg = AppColors.warningSoft;
      badgeFg = AppColors.warning;
      badgeText = 'Ưu tiên: cứu ${best.expiringIngredientsCount} món cận hạn';
    } else if (best.missingIngredientsCount == 0) {
      badgeBg = AppColors.primarySoft;
      badgeFg = AppColors.primary;
      badgeText = 'Đủ nguyên liệu để nấu ngay';
    } else {
      badgeBg = AppColors.primarySoft;
      badgeFg = AppColors.primary;
      badgeText =
          'Có ${best.availableIngredientsCount}/${best.totalIngredientsCount} nguyên liệu';
    }

    return AppCard(
      onTap: () => context.push(Routes.recipe(best.id)),
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(
              best.imageUrl,
              width: 96,
              height: 96,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _buildImagePlaceholder(),
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return _buildImagePlaceholder();
              },
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  best.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${best.cookTimeMinutes} phút · ${best.difficulty}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badgeText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: badgeFg,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textMuted,
          ),
        ],
      ),
    );
  }
}
