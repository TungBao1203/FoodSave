import '../../../data/repositories/firestore_family_repository.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../data/models/recipe_model.dart';
import '../../../data/repositories/recipe_repository.dart';
import '../../recipe_detail/services/food_availability.dart';

import '../../../core/app_colors.dart';
import '../../../core/router/routes.dart';
import '../../auth/data/auth_service.dart';
import '../../../shared/data/food_repository.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_logo.dart';
import '../../../shared/widgets/section_header.dart';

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
            _TopBar(auth: auth),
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
            _RecipeCard(
              onTap: () => context.push(Routes.recipe('thit_sot_ca_chua')),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final AuthService auth;
  const _TopBar({required this.auth});

  @override
  Widget build(BuildContext context) {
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
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border),
            ),
            child: const Icon(Icons.notifications_none_rounded,
                size: 20, color: AppColors.textDark),
          ),
        ),
      ],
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

class _FamilyCard extends StatelessWidget {
  const _FamilyCard();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: FirestoreFamilyRepository().getFamilyGroup(),
      builder: (context, snapshot) {
        final group = snapshot.data;
        final memberCount = group?.members.length ?? 0;
        final maxMembers = group?.maxMembers ?? 2;

        return AppCard(
          child: Row(
            children: [
              const Icon(
                Icons.groups_rounded,
                size: 35,
                color: AppColors.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      snapshot.hasError
                          ? 'Chưa tải được thành viên'
                          : '$memberCount/$maxMembers thành viên',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Cả nhà đang dùng chung tủ lạnh',
                      style: TextStyle(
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
      },
    );
  }
}

class _Avatar extends StatelessWidget {
  final String letter;
  final bool soft;
  const _Avatar(this.letter, {this.soft = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: soft ? AppColors.primarySoft : AppColors.primary,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.surface, width: 2),
      ),
      child: Text(
        letter,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: soft ? AppColors.primary : Colors.white,
        ),
      ),
    );
  }
}

class _RecipeCard extends StatelessWidget {
  final VoidCallback onTap;

  const _RecipeCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final foods = context.watch<FoodRepository>().items;

    return FutureBuilder<RecipeModel?>(
      future: RecipeRepository().getRecipeById('thit_sot_ca_chua'),
      builder: (context, snapshot) {
        final recipe = snapshot.data;

        if (recipe == null) {
          return const SizedBox.shrink();
        }

        final matched = FoodAvailability.match(recipe, foods);

        return AppCard(
          onTap: onTap,
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.ramen_dining_rounded,
                  size: 40,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      matched.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${matched.cookTimeMinutes} phút · '
                      '${matched.difficulty} · '
                      'Có ${matched.availableIngredientsCount}/'
                      '${matched.totalIngredientsCount} nguyên liệu',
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
      },
    );
  }
}
