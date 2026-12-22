import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:loona/main.dart';

void main() {
  testWidgets('Connection screen shows server fields', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const LoonaApp());
    await tester.pumpAndSettle();
    expect(find.text('Loona'), findsOneWidget);
    expect(find.text('Indirizzo server'), findsOneWidget);
    expect(find.text('Connetti'), findsOneWidget);
  });
}
