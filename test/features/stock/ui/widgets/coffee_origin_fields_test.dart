import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_providers.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:coffee_diary/features/stock/ui/widgets/coffee_origin_fields.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump_kit.dart';

CatalogItem _item(CatalogKind kind, String key) => CatalogItem(
  id: CatalogRepository.builtInId(kind, key),
  kind: kind,
  builtInKey: key,
  label: null,
  createdAt: CatalogRepository.builtInTimestamp,
  updatedAt: CatalogRepository.builtInTimestamp,
);

Widget _scope(Widget child, {Handedness hand = Handedness.right}) =>
    ProviderScope(
      overrides: [
        handednessProvider.overrideWithValue(hand),
        catalogItemsProvider.overrideWith(
          (ref, kind) => Stream.value([
            for (final key in kind.builtInKeys.take(3)) _item(kind, key),
          ]),
        ),
      ],
      child: SingleChildScrollView(child: child),
    );

void main() {
  testWidgets('blend block shows percent and remove; single shows neither', (
    tester,
  ) async {
    final c = CoffeeOriginController(
      itemIds: {
        CatalogKind.species: [
          CatalogRepository.builtInId(CatalogKind.species, 'arabica'),
        ],
      },
    );
    addTearDown(c.dispose);
    var removed = 0;
    await pumpKit(
      tester,
      _scope(
        CoffeeOriginFields(
          controller: c,
          index: 1,
          showPercent: true,
          shareHint: 35,
          onRemove: () => removed++,
        ),
      ),
    );
    expect(find.text('Arabica'), findsOneWidget);
    expect(find.text('+ Process'), findsOneWidget);
    expect(find.text('Percentage'), findsOneWidget);
    expect(find.text('≈ 35 %'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove origin'));
    expect(removed, 1);

    await pumpKit(
      tester,
      _scope(CoffeeOriginFields(controller: c, index: 0, showPercent: false)),
    );
    expect(find.text('Percentage'), findsNothing);
    expect(find.byTooltip('Remove origin'), findsNothing);
  });

  testWidgets('picking a chip value updates the controller', (tester) async {
    final c = CoffeeOriginController();
    addTearDown(c.dispose);
    await pumpKit(
      tester,
      _scope(CoffeeOriginFields(controller: c, index: 0, showPercent: false)),
    );
    await tester.tap(find.text('+ Species'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Robusta').last);
    await tester.pumpAndSettle();
    expect(c.idsOf(CatalogKind.species), [
      CatalogRepository.builtInId(CatalogKind.species, 'robusta'),
    ]);
  });
}
