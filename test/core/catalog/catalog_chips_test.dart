import 'package:coffee_diary/core/catalog/catalog_chips.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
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
}
