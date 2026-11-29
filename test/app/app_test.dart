import 'package:coffee_diary/app/app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('app starts and shows its name', (tester) async {
    await tester.pumpWidget(const CoffeeDiaryApp());

    expect(find.text(CoffeeDiaryApp.appName), findsOneWidget);
  });
}
