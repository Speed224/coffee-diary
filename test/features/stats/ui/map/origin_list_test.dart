import 'package:coffee_diary/features/stats/data/origin_stats.dart';
import 'package:coffee_diary/features/stats/ui/map/origin_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump_app.dart';

const _empty = OriginRows(
  countries: [],
  custom: [],
  unknownBrews: 0,
  byIso: {},
);

Widget _list({VoidCallback? onClearFilters}) => Scaffold(
  body: OriginList(
    data: _empty,
    items: const {},
    metric: MapMetric.brews,
    onTap: (_) {},
    onClearFilters: onClearFilters,
  ),
);

void main() {
  testWidgets('empty without filters: the period text, no action', (t) async {
    await pumpApp(t, _list());
    expect(find.text('No brews match these filters'), findsNothing);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('empty because of filters: says so and clears them (IT)', (
    t,
  ) async {
    var cleared = 0;
    await pumpApp(
      t,
      _list(onClearFilters: () => cleared++),
      locale: const Locale('it'),
    );
    expect(find.text('Nessuna estrazione con questi filtri'), findsOneWidget);
    await t.tap(find.text('Azzera filtri'));
    expect(cleared, 1);
  });
}
