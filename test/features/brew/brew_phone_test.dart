import 'package:coffee_diary/core/brew/pour_interval.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/features/brew/ui/widgets/brew_timer_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';

/// Phone-size (360x640) tests of the brew screens, English and Italian.
/// Keyboard-open layouts are not asserted here (compact bar, Dario).

/// Labels per language.
class _L {
  const _L({
    required this.settings,
    required this.start,
    required this.endPour,
    required this.endBloom,
    required this.startPour,
    required this.pause,
    required this.resume,
    required this.save,
    required this.tapToEdit,
    required this.notes,
  });

  final AppSettings settings;
  final String start, endPour, endBloom, startPour, pause, resume, save;
  final String tapToEdit, notes;
}

const _en = _L(
  settings: AppSettings(),
  start: 'Start timer',
  endPour: 'End pour',
  endBloom: 'End blooming',
  startPour: 'Start pour',
  pause: 'Pause',
  resume: 'Resume',
  save: 'Save',
  tapToEdit: 'Tap to enter times',
  notes: 'Notes',
);
const _it = _L(
  settings: AppSettings(locale: Locale('it')),
  start: 'Avvia timer',
  endPour: 'Fine versata',
  endBloom: 'Fine blooming',
  startPour: 'Inizia versata',
  pause: 'Pausa',
  resume: 'Riprendi',
  save: 'Salva',
  tapToEdit: 'Tocca per inserire i tempi',
  notes: 'Note',
);

Duration _s(int s) => Duration(seconds: s);

Future<String> _seedFull(Fixtures fx) async {
  final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
  final grinder = await fx.grinder(name: 'Niche');
  return fx.brew(
    lot,
    18,
    grinderId: grinder,
    water: 300,
    tempC: 93,
    grindSetting: '15',
    notes: 'Sweet and clean',
    brewedAt: DateTime.now(),
    totalTimeMs: 125000,
    bloomPourEndMs: 10000,
    bloomEndMs: 30000,
    pours: const [PourInterval(35000, 60000), PourInterval(75000, 105000)],
  );
}

void _barFits(WidgetTester tester) {
  final bar = tester.getRect(find.byType(BrewTimerBar));
  // 202 dp: the bar's 194 dp content plus the 8 dp rounded-corner margin
  // that SafeBottom adds under it; the budget is 210 on purpose.
  expect(bar.height, lessThanOrEqualTo(210));
  expect(bar.bottom, lessThanOrEqualTo(640));
  expect(bar.left, greaterThanOrEqualTo(0));
  expect(bar.right, lessThanOrEqualTo(360));
}

Future<void> _scrollTo(WidgetTester tester, Finder f) => tester
    .dragUntilVisible(f, find.byType(Scrollable).first, const Offset(0, -150));

void main() {
  for (final (name, l) in [('EN', _en), ('IT', _it)]) {
    group('brew form at phone size $name', () {
      testWidgets('idle, bloom, pour and paused render', (tester) async {
        final rig = await BrewRig.pump(
          tester,
          phone: true,
          settings: l.settings,
        );
        await rig.openNewBrew();
        expect(tester.takeException(), isNull);
        _barFits(tester);
        expect(rig.button(l.start), findsOneWidget);
        expect(rig.button(l.save), findsOneWidget);
        expect(find.text(l.tapToEdit), findsOneWidget);

        await rig.tapTimer(l.start);
        expect(rig.button(l.endPour), findsOneWidget);
        expect(rig.button(l.pause), findsOneWidget);
        _barFits(tester);
        await rig.tapTimer(l.endPour, after: _s(10));
        await rig.tapTimer(l.endBloom, after: _s(20));
        await rig.tapTimer(l.startPour, after: _s(5));
        expect(rig.button(l.endPour), findsOneWidget);
        expect(tester.takeException(), isNull);
        _barFits(tester);

        // Hours-long brew time still fits the display.
        await rig.tapTimer(l.pause, after: _s(3600 * 5));
        await tester.pumpAndSettle();
        expect(find.text('5:00:35'), findsOneWidget);
        expect(rig.button(l.resume), findsOneWidget);
        expect(rig.button(l.save), findsOneWidget);
        expect(tester.takeException(), isNull);
        _barFits(tester);
      });

      testWidgets('invalid dose scrolled out of view: error, no write', (
        tester,
      ) async {
        final rig = await BrewRig.pump(
          tester,
          phone: true,
          settings: l.settings,
        );
        await rig.openNewBrew();
        final notes = fieldOf(l.notes);
        await _scrollTo(tester, notes);
        await tester.enterText(notes, 'Sweet');
        await tester.pump();
        await tester.tap(rig.button(l.save));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(await rig.brews(), isEmpty);
        // Save can be tapped again.
        expect(saveEnabled(tester, label: l.save), isTrue);
        // The form scrolled to or can scroll to the error.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
        await tester.pumpAndSettle();
        expect(
          tester
              .widgetList<InputDecorator>(find.byType(InputDecorator))
              .any((d) => d.decoration.errorText != null),
          isTrue,
        );
      });
    });
  }

  group('dark theme', () {
    testWidgets('diary, detail, form, running bar and times page', (
      tester,
    ) async {
      final rig = await BrewRig.pump(
        tester,
        phone: true,
        settings: const AppSettings(themeMode: ThemeMode.dark),
        seed: (fx) async {
          await _seedFull(fx);
        },
      );
      expect(tester.takeException(), isNull);
      await tapText(tester, 'Kenya');
      expect(tester.takeException(), isNull);
      await goBack(tester);
      await rig.openNewBrew();
      await rig.tapTimer('Start timer');
      await rig.tapTimer('End pour', after: _s(10));
      await rig.tapTimer('End blooming', after: _s(10));
      expect(tester.takeException(), isNull);
      await rig.tapTimer('Pause', after: _s(20));
      await tester.pumpAndSettle();
      await rig.openTimes(time: '0:40');
      expect(tester.takeException(), isNull);
      expect(find.text('Edit times'), findsWidgets);
    });
  });
}
