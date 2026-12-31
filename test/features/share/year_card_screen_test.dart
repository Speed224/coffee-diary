import 'dart:typed_data';

import 'package:coffee_diary/core/export/export_providers.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/features/share/ui/year_card.dart';
import 'package:coffee_diary/features/stats/data/stats_models.dart';
import 'package:coffee_diary/features/stats/data/stats_providers.dart';
import 'package:flutter/widgets.dart' show decodeImageFromList;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/data_ui.dart';
import '../../helpers/equipment_ui.dart';
import '../../helpers/fake_file_transfer.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/stats_fixture.dart';
import '../../helpers/stats_ui.dart';
import '../../helpers/temp_dir.dart';

// The Stats card "Your year" and its preview (spec r19 §3.6, BT28-BT30).

Future<void> _seed2025(Fixtures fx) async {
  await statsFixture(fx);
  final lot = await fx.lot(await fx.coffee(name: 'Old'), weight: 250);
  await fx.brew(lot, 1500, brewedAt: DateTime(2025, 6, 1, 8).toUtc());
}

void main() {
  testWidgets('November: the card offers last year; no card without one', (
    tester,
  ) async {
    await openStats(tester, seed: _seed2025, now: DateTime(2026, 11, 25));
    expect(find.text('Your year 2025'), findsOneWidget);
    expect(find.text('1 brew · 1.5 kg'), findsOneWidget);
  });

  testWidgets('filters that leave no brews keep the card (BT30); small mass '
      'is in grams', (tester) async {
    await openStats(
      tester,
      seed: (fx) async {
        final lot = await fx.lot(await fx.coffee(name: 'Old'), weight: 250);
        await fx.brew(lot, 18, brewedAt: DateTime(2025, 6, 1, 8).toUtc());
      },
      now: DateTime(2026, 11, 25),
      overrides: [statsFilterProvider.overrideWith(_NoMatchFilter.new)],
    );
    expect(find.text('Your year 2025'), findsOneWidget);
    expect(find.text('1 brew · 18 g'), findsOneWidget);
  });

  testWidgets('November with this year only: no card', (tester) async {
    await openStats(tester);
    expect(find.textContaining('Your year'), findsNothing);
  });

  testWidgets('December: the preview shares a transparent PNG, chips switch', (
    tester,
  ) async {
    final files = FakeFileTransfer();
    final temp = createTestDir();
    await openStats(
      tester,
      seed: _seed2025,
      now: DateTime(2026, 12, 5),
      overrides: [
        fileTransferProvider.overrideWithValue(files),
        tempDirProvider.overrideWithValue(() async => temp),
      ],
    );
    expect(find.text('Your year 2026'), findsOneWidget);
    await tapText(tester, 'Your year 2026');
    expect(find.byType(YearCard), findsOneWidget);
    expect(find.text('2025'), findsOneWidget); // the year chips
    expect(find.text('My 2026 in coffee'), findsOneWidget);
    expect(find.text('44'), findsOneWidget); // the brews of the year

    await tapText(tester, '2025');
    expect(find.text('My 2025 in coffee'), findsOneWidget);
    await tapText(tester, '2026');

    await tester.tap(find.byTooltip('Share…'));
    await untilIdle(tester);
    final file = files.shared.single;
    expect(file.path, endsWith('/exports/coffee-diary-year-2026.png'));
    await tester.runAsync(() async {
      final image = await decodeImageFromList(file.readAsBytesSync());
      final rgba = (await image.toByteData())!;
      // The rounded corner outside the card is transparent.
      expect(rgba.getUint8(3), 0);
      expect(
        _alphaAt(rgba, image.width, image.width ~/ 2, image.height ~/ 2),
        255,
      );
    });
    expect(tester.takeException(), isNull);
  });
}

int _alphaAt(ByteData rgba, int width, int x, int y) =>
    rgba.getUint8((y * width + x) * 4 + 3);

class _NoMatchFilter extends StatsFilterController {
  @override
  StatsFilter build() => const StatsFilter(favoritesOnly: true);
}
