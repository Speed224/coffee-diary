import 'package:coffee_diary/core/catalog/catalog_chips.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/status_chip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

CatalogItem _flavor(String key) => CatalogItem(
  id: CatalogRepository.builtInId(CatalogKind.flavor, key),
  kind: CatalogKind.flavor,
  builtInKey: key,
  label: null,
  createdAt: CatalogRepository.builtInTimestamp,
  updatedAt: CatalogRepository.builtInTimestamp,
);

CatalogItem _custom(String label) => CatalogItem(
  id: 'custom-$label',
  kind: CatalogKind.flavor,
  builtInKey: null,
  label: label,
  createdAt: CatalogRepository.builtInTimestamp,
  updatedAt: CatalogRepository.builtInTimestamp,
);

List<String> _labels(WidgetTester tester) => [
  for (final c in tester.widgetList<StatusChip>(find.byType(StatusChip)))
    c.label,
];

void main() {
  testWidgets('chips follow the catalog (wheel) order, customs last', (
    tester,
  ) async {
    await pumpApp(
      tester,
      Scaffold(
        body: CatalogChips(
          items: [
            _custom('Zesty'),
            _flavor('jasmine'),
            _flavor('blueberry'),
            _flavor('berry'),
          ],
        ),
      ),
    );
    // Wheel order, not alphabetical: Berry (fruity) < Blueberry < Jasmine.
    expect(_labels(tester), ['Berry', 'Blueberry', 'Jasmine', 'Zesty']);
  });

  testWidgets('chips are positive and read-only', (tester) async {
    await pumpApp(
      tester,
      Scaffold(body: CatalogChips(items: [_flavor('berry')])),
    );
    expect(
      tester.widget<StatusChip>(find.byType(StatusChip)).tone,
      StatusTone.positive,
    );
    await tester.tap(find.byType(StatusChip));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('no items: nothing is drawn', (tester) async {
    await pumpApp(tester, const Scaffold(body: CatalogChips(items: [])));
    expect(find.byType(StatusChip), findsNothing);
  });

  testWidgets('chips wrap onto several lines at 360 dp, no overflow', (
    tester,
  ) async {
    usePhoneView(tester);
    final keys = [
      'blackberry',
      'blueberry',
      'raspberry',
      'strawberry',
      'cherry',
    ];
    await pumpApp(
      tester,
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: CatalogChips(items: [for (final k in keys) _flavor(k)]),
        ),
      ),
    );
    final tops = {
      for (final c in find.byType(StatusChip).evaluate())
        tester.getTopLeft(find.byWidget(c.widget)).dy,
    };
    expect(tops.length, greaterThan(1));
    for (final c in find.byType(StatusChip).evaluate()) {
      expect(
        tester.getRect(find.byWidget(c.widget)).right,
        lessThanOrEqualTo(360),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Italian labels', (tester) async {
    await pumpApp(
      tester,
      Scaffold(
        body: CatalogChips(items: [_flavor('jasmine'), _flavor('berry')]),
      ),
      locale: const Locale('it'),
    );
    final labels = _labels(tester);
    expect(labels, hasLength(2));
    expect(labels, isNot(contains('Jasmine')));
  });

  testWidgets('dark theme builds', (tester) async {
    await pumpApp(
      tester,
      Scaffold(body: CatalogChips(items: [_flavor('berry')])),
      settings: const AppSettings(themeMode: ThemeMode.dark),
    );
    expect(find.byType(StatusChip), findsOneWidget);
  });
}
