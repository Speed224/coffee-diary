import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';

void main() {
  testWidgets('app starts on the diary empty state', (tester) async {
    await pumpCoffeeDiary(tester);

    expect(find.text('No brews yet'), findsOneWidget);
  });
}
