import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:loona/main.dart';

void main() {
  testWidgets('TV login field opens with keyboard activation', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RemoteLoginField(
            label: 'Indirizzo server',
            controller: controller,
            autofocus: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'http://example.test');
    await tester.tap(find.text('Conferma'));
    await tester.pumpAndSettle();
    expect(controller.text, 'http://example.test');
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('Connection screen shows server fields', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.antocom.loona/device'),
          (call) async => false,
        );
    await tester.pumpWidget(const LoonaApp());
    await tester.pumpAndSettle();
    expect(find.text('Loona'), findsOneWidget);
    expect(find.text('Indirizzo server'), findsOneWidget);
    expect(find.text('Connetti'), findsOneWidget);
  });
}
