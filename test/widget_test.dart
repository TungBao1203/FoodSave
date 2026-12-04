import 'package:flutter_test/flutter_test.dart';
import 'package:foodsave/app.dart';
import 'package:foodsave/features/auth/data/auth_service.dart';

void main() {
  testWidgets('FoodSave app smoke test', (WidgetTester tester) async {
    final auth = AuthService(firebaseReady: false);
    await tester.pumpWidget(FoodSaveApp(auth: auth));
    await tester.pumpAndSettle();

    // Verify that the WelcomeScreen is rendered when signed out
    expect(find.text('Đăng nhập'), findsOneWidget);
  });
}
