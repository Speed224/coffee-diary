import 'package:coffee_diary/core/ui/waiting_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_kit.dart';

void main() {
  const failed = AsyncError<int>('broken', StackTrace.empty);

  testWidgets('stays empty while loading, tells when a value failed', (
    tester,
  ) async {
    const loading = AsyncLoading<int>();
    await pumpKit(tester, const WaitingPage(of: [AsyncData(1), loading]));
    expect(find.byType(LoadError), findsNothing);

    await pumpKit(tester, const WaitingPage(of: [loading, failed]));
    expect(find.text('Couldn’t load this. Try again.'), findsOneWidget);
  });
}
