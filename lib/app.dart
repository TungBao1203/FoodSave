import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/app_theme.dart';
import 'core/router/app_router.dart';
import 'features/auth/data/auth_service.dart';
import 'shared/data/food_repository.dart';
import 'shared/data/food_firestore_sync.dart';

class FoodSaveApp extends StatefulWidget {
  final AuthService auth;
  const FoodSaveApp({super.key, required this.auth});

  @override
  State<FoodSaveApp> createState() => _FoodSaveAppState();
}

class _FoodSaveAppState extends State<FoodSaveApp> {
  // Tạo router đúng một lần để không mất trạng thái điều hướng khi rebuild.
  late final GoRouter _router = createRouter(widget.auth);
  late final FoodRepository _foods = FoodRepository.seeded();
  FoodFirestoreSync? _sync;

  @override
  void initState() {
    super.initState();
    if (widget.auth.firebaseReady) {
      _sync = FoodFirestoreSync(_foods);
    }
  }

  @override
  void dispose() {
    _sync?.dispose();
    _foods.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthService>.value(value: widget.auth),
        ChangeNotifierProvider<FoodRepository>.value(value: _foods),
      ],
      child: MaterialApp.router(
        title: 'FoodSave',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        routerConfig: _router,
      ),
    );
  }
}
