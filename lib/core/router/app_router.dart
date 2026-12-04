import 'package:go_router/go_router.dart';
import '../../data/models/recipe_model.dart';

import '../../features/add_food/presentation/add_food_screen.dart';
import '../../features/add_food/presentation/manual_add_food_screen.dart';
import '../../features/suggestions/views/suggestions_screen.dart';
import '../../features/recipe_detail/views/recipe_detail_screen.dart';
import '../../shared/widgets/placeholder_screen.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/phone_screen.dart';
import '../../features/family/views/family_screen.dart';
import '../../features/fridge/presentation/fridge_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/premium/views/premium_screen.dart';
import '../../features/welcome/presentation/welcome_screen.dart';
import '../../shared/widgets/main_shell.dart';
import '../../features/auth/data/auth_service.dart';
import 'routes.dart';

/// Tạo router gắn với trạng thái đăng nhập:
/// - chưa đăng nhập mà vào màn trong app -> đưa về Chào mừng
/// - đã đăng nhập mà đứng ở Chào mừng/Đăng nhập -> đưa vào Trang chủ
GoRouter createRouter(AuthService auth) => GoRouter(
      initialLocation: Routes.welcome,
      refreshListenable: auth,
      redirect: (context, state) {
        final isPublic = Routes.publicRoutes.contains(state.matchedLocation);
        if (!auth.isSignedIn && !isPublic) return Routes.welcome;
        if (auth.isSignedIn && isPublic) return Routes.home;
        return null;
      },
      routes: [
        // --- Onboarding / auth ---
        GoRoute(
            path: Routes.welcome, builder: (_, __) => const WelcomeScreen()),
        GoRoute(path: Routes.phone, builder: (_, __) => const PhoneScreen()),
        GoRoute(path: Routes.login, builder: (_, __) => const LoginScreen()),

        // --- 4 tab chính (giữ trạng thái từng tab) ---
        StatefulShellRoute.indexedStack(
          builder: (_, __, shell) => MainShell(navigationShell: shell),
          branches: [
            StatefulShellBranch(routes: [
              GoRoute(
                  path: Routes.home, builder: (_, __) => const HomeScreen()),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                  path: Routes.fridge,
                  builder: (_, __) => const FridgeScreen()),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                  path: Routes.aiRecipes,
                  builder: (_, __) => const SuggestionsScreen()),
            ]),
            StatefulShellBranch(routes: [
              GoRoute(
                  path: Routes.family,
                  builder: (_, __) => const FamilyScreen()),
            ]),
          ],
        ),

        // --- Màn push phía trên thanh tab ---
        GoRoute(
            path: Routes.addFood, builder: (_, __) => const AddFoodScreen()),
        GoRoute(
            path: Routes.addFoodManual,
            builder: (_, __) => const ManualAddFoodScreen()),
        GoRoute(
            path: Routes.aiScan,
            builder: (_, __) => const ScannerEntryScreen()),
        GoRoute(
            path: Routes.aiResult,
            builder: (_, __) => const PlaceholderScreen(
                title: 'Kết quả AI', owner: 'Thành viên 2')),
        GoRoute(
            path: Routes.premium, builder: (_, __) => const PremiumScreen()),
        GoRoute(
          path: Routes.recipeDetail,
          builder: (_, state) => RecipeDetailScreen(
            recipeId: state.pathParameters['id'] ?? '',
            initialRecipe:
                state.extra is RecipeModel ? state.extra as RecipeModel : null,
          ),
        ),
      ],
    );
