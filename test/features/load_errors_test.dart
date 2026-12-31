import 'package:coffee_diary/core/equipment/equipment_providers.dart';
import 'package:coffee_diary/core/stock/stock_providers.dart';
import 'package:coffee_diary/core/ui/waiting_page.dart';
import 'package:coffee_diary/features/brew/ui/brew_form_screen.dart';
import 'package:coffee_diary/features/stock/ui/coffee_detail_screen.dart';
import 'package:coffee_diary/features/stock/ui/lot_form_screen.dart';
import 'package:coffee_diary/features/stock/ui/stock_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';

/// A read that fails shows a message, never a blank page.
void main() {
  final lotsFail = lotStocksProvider.overrideWith(
    (ref) => Stream.error(StateError('broken')),
  );
  // An Exception, as from the database: Riverpod keeps retrying it.
  final watersFail = watersProvider.overrideWith(
    (ref) => Stream.error(Exception('broken')),
  );
  final cases = <(String, Widget, Override)>[
    ('Stock', const StockScreen(), lotsFail),
    ('coffee', const CoffeeDetailScreen(coffeeId: 'c'), lotsFail),
    ('bag form', const LotFormScreen(lotId: 'l'), lotsFail),
    ('brew form', const BrewFormScreen(), watersFail),
  ];
  for (final (name, screen, failure) in cases) {
    testWidgets('$name tells when its data cannot be read', (tester) async {
      await pumpApp(tester, screen, overrides: [failure]);
      expect(find.byType(LoadError), findsOneWidget);
    });
  }
}
