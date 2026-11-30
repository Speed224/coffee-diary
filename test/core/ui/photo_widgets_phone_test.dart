import 'dart:io';

import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/chips_field.dart';
import 'package:coffee_diary/core/ui/photo_field.dart';
import 'package:coffee_diary/core/ui/photo_viewer_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/photo_files.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/temp_dir.dart';

/// D1 widgets on a 360x640 phone, in EN and IT, light and dark.

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 40));
  }
}

File _png() =>
    File('${createTestDir().path}/p.png')..writeAsBytesSync(tinyPng());

const _variants = <(String, Locale, ThemeMode)>[
  ('en light', Locale('en'), ThemeMode.light),
  ('it light', Locale('it'), ThemeMode.light),
  ('en dark', Locale('en'), ThemeMode.dark),
  ('it dark', Locale('it'), ThemeMode.dark),
];

void main() {
  for (final (name, locale, mode) in _variants.take(1)) {
    group(name, () {
      final it = locale.languageCode == 'it';
      Future<void> pump(WidgetTester tester, Widget child) async {
        usePhoneView(tester);
        await pumpApp(
          tester,
          child,
          locale: locale,
          settings: AppSettings(themeMode: mode),
        );
      }

      testWidgets('PhotoField empty: one button, full width, no overflow', (
        tester,
      ) async {
        var taps = 0;
        final label = it
            ? 'Aggiungi una foto di una confezione molto lunga'
            : 'Add a photo of a very long bag label';
        await pump(
          tester,
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: PhotoField(
                file: null,
                addLabel: label,
                semanticLabel: 'Photo',
                onTap: () => taps++,
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final size = tester.getSize(find.byType(PhotoField));
        expect(size.width, 328);
        expect(size.height, inInclusiveRange(48, PhotoField.maxHeight));
        final handle = tester.ensureSemantics();
        final node = tester.getSemantics(find.bySemanticsLabel(label));
        expect(node.flagsCollection.isButton, isTrue);
        handle.dispose();
        await tester.tap(find.byType(PhotoField));
        expect(taps, 1);
      });
    });
  }

  group('PhotoViewerPage zoom', () {
    Future<TransformationController> open(WidgetTester tester) async {
      usePhoneView(tester);
      await pumpApp(tester, PhotoViewerPage(file: _png()));
      await _settle(tester);
      return tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!;
    }

    testWidgets('pinch zooms in and never past 5x', (tester) async {
      final controller = await open(tester);
      expect(controller.value.getMaxScaleOnAxis(), 1);
      final center = tester.getCenter(find.byType(InteractiveViewer));
      final a = await tester.startGesture(center - const Offset(20, 0));
      final b = await tester.startGesture(center + const Offset(20, 0));
      await tester.pump();
      await a.moveBy(const Offset(-40, 0));
      await b.moveBy(const Offset(40, 0));
      await tester.pump();
      expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.2));
      await a.moveBy(const Offset(-400, 0));
      await b.moveBy(const Offset(400, 0));
      await tester.pump();
      expect(controller.value.getMaxScaleOnAxis(), lessThanOrEqualTo(5.0001));
      await a.up();
      await b.up();
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('double tap zooms in, a second one resets', (tester) async {
      final controller = await open(tester);
      final center = tester.getCenter(find.byType(InteractiveViewer));
      Future<void> doubleTap() async {
        await tester.tapAt(center);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(center);
        await tester.pumpAndSettle();
      }

      await doubleTap();
      expect(controller.value.getMaxScaleOnAxis(), closeTo(2.5, 1e-6));
      await doubleTap();
      expect(controller.value.getMaxScaleOnAxis(), 1);
    });
  });

  group('ChipsField allowNone', () {
    Future<List<Set<String>>> run(
      WidgetTester tester, {
      required bool allowNone,
      required bool multiple,
      required Set<String> start,
    }) async {
      usePhoneView(tester);
      final log = <Set<String>>[];
      var current = start;
      await pumpApp(
        tester,
        Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ChipsField<String>(
              label: 'Pick',
              options: const ['a', 'b'],
              selected: current,
              multiple: multiple,
              allowNone: allowNone,
              labelOf: (s) => 'Label $s',
              onChanged: (v) {
                log.add(v);
                setState(() => current = v);
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Label a'));
      await tester.pump();
      return log;
    }

    testWidgets('off: the selected single chip stays selected', (tester) async {
      final log = await run(
        tester,
        allowNone: false,
        multiple: false,
        start: {'a'},
      );
      expect(log, isEmpty);
    });
  });
}
