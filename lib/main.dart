import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'features/auth/data/auth_service.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Nếu chưa chạy `flutterfire configure`, app vẫn mở được ở chế độ demo.
  var firebaseReady = false;
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    firebaseReady = true;
  } catch (e) {
    debugPrint('Firebase chưa sẵn sàng: $e');
  }

  runApp(FoodSaveApp(auth: AuthService(firebaseReady: firebaseReady)));
}
