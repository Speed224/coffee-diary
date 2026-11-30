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
    required this.bloom,
    required this.pour,
    required this.stop,
    required this.resume,
    required this.save,
    required this.edit,
    required this.rate,
    required this.addPour,
    required this.tapToEdit,
    required this.notes,
  });

  final AppSettings settings;
  final String start, bloom, stop, resume, save, edit, rate, addPour, tapToEdit;
  final String Function(int) pour;
  final String notes;
}

const _en = _L(
  settings: AppSettings(),
  start: 'Start',
  bloom: 'End bloom',
  pour: _pourEn,
  stop: 'Stop',
  resume: 'Resume',
  save: 'Save',
  edit: 'Edit',
  rate: 'Rate',
  addPour: 'Add pour',
  tapToEdit: 'Tap to enter times',
  notes: 'Notes',
);
const _it = _L(
  settings: AppSettings(locale: Locale('it')),
  start: 'Avvia',
  bloom: 'Fine pre-infusione',
  pour: _pourIt,
  stop: 'Ferma',
  resume: 'Riprendi',
  save: 'Salva',
  edit: 'Modifica',
  rate: 'Valuta',
  addPour: 'Aggiungi versata',
  tapToEdit: 'Tocca per inserire i tempi',
  notes: 'Note',
);

String _pourEn(int n) => 'Pour $n';
String _pourIt(int n) => 'Versata $n';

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
    bloomEndMs: 30000,
    pourMarksMs: [75000, 105000],
  );
}

void _barFits(WidgetTester tester) {
  final bar = tester.getRect(find.byType(BrewTimerBar));
  expect(bar.height, lessThanOrEqualTo(200));
  expect(bar.bottom, lessThanOrEqualTo(640));
  expect(bar.left, greaterThanOrEqualTo(0));
  expect(bar.right, lessThanOrEqualTo(360));
}

Future<void> _scrollTo(WidgetTester tester, Finder f) => tester
    .dragUntilVisible(f, find.byType(Scrollable).first, const Offset(0, -150));

void main() {
  for (final (name, l) in [('EN', _en), ('IT', _it)]) {
    group('brew form at phone size $name', () {
      testWidgets('idle, bloom, pour and stopped render', (tester) async {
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
        expect(rig.button(l.bloom), findsOneWidget);
        expect(rig.button(l.stop), findsOneWidget);
        expect(tester.takeException(), isNull);
        _barFits(tester);

        await rig.tapTimer(l.bloom, after: _s(30));
        expect(rig.button(l.pour(1)), findsOneWidget);
        _barFits(tester);
        await rig.tapTimer(l.pour(1), after: _s(40));
        expect(rig.button(l.pour(2)), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Hours-long brew time still fits the display.
        await rig.tapTimer(l.stop, after: _s(3600 * 5));
        await tester.pumpAndSettle();
        expect(find.text('5:01:10'), findsOneWidget);
        expect(rig.button(l.resume), findsOneWidget);
        expect(rig.button(l.save), findsOneWidget);
        expect(tester.takeException(), isNull);
        _barFits(tester);
      });

      testWidgets('notes scroll above the bar', (tester) async {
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
        final bar = tester.getRect(find.byType(BrewTimerBar));
        expect(tester.getRect(notes).bottom, lessThanOrEqualTo(bar.top));
        expect(tester.takeException(), isNull);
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
        expect(tester.widget<FilledButton>(rig.button(l.save)).enabled, isTrue);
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

      testWidgets('times page with 5 pours scrolls and saves', (tester) async {
        final rig = await BrewRig.pump(
          tester,
          phone: true,
          settings: l.settings,
        );
        await rig.openNewBrew();
        await rig.type('Dose', '18');
        await rig.openTimes(time: l.tapToEdit);
        expect(tester.takeException(), isNull);
        await tester.enterText(find.byType(TextFormField).first, '6:00');
        await tester.pump();
        for (var i = 1; i <= 5; i++) {
          await _scrollTo(tester, find.text(l.addPour));
          await tapAndSettle(tester, find.text(l.addPour));
          expect(tester.takeException(), isNull);
        }
        final fields = find.byType(TextFormField);
        expect(fields, findsNWidgets(7)); // total, bloom, 5 pours
        for (var i = 1; i <= 5; i++) {
          final f = fields.at(i + 1);
          await tester.dragUntilVisible(
            f,
            find.byType(Scrollable).first,
            const Offset(0, -100),
          );
          await tester.enterText(f, '$i:00');
          await tester.pump();
        }
        await _scrollTo(tester, find.widgetWithText(FilledButton, l.save));
        await tapAndSettle(tester, find.widgetWithText(FilledButton, l.save));
        expect(tester.takeException(), isNull);
        expect(find.text('6:00'), findsOneWidget);
        await rig.save(label: l.save);
        final brew = await rig.onlyBrew();
        expect(brew.totalTimeMs, 360000);
        expect(brew.pourMarksMs, [60000, 120000, 180000, 240000, 300000]);
      });

      testWidgets('detail and diary render', (tester) async {
        final rig = await BrewRig.pump(
          tester,
          phone: true,
          settings: l.settings,
          seed: (fx) async {
            await _seedFull(fx);
          },
        );
        expect(find.text('Kenya'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tapText(tester, 'Kenya');
        expect(tester.takeException(), isNull);
        expect(find.text(l.rate), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Sweet and clean'),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
        // Scroll to the very end: the FAB does not hide the last tile.
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -2000),
        );
        await tester.pumpAndSettle();
        final fab = tester.getRect(find.byType(FloatingActionButton));
        final last = tester.getRect(find.text('Sweet and clean'));
        expect(last.bottom, lessThanOrEqualTo(fab.top));
        expect(rig.awake.calls, isEmpty);
      });

      testWidgets('edit form renders a stored brew', (tester) async {
        await BrewRig.pump(
          tester,
          phone: true,
          settings: l.settings,
          seed: (fx) async {
            await _seedFull(fx);
          },
        );
        await tapText(tester, 'Kenya');
        await appBarAction(tester, l.edit);
        expect(tester.takeException(), isNull);
        _barFits(tester);
        expect(find.text('2:05'), findsOneWidget);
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
      await rig.tapTimer('Start');
      await rig.tapTimer('End bloom', after: _s(20));
      expect(tester.takeException(), isNull);
      await rig.tapTimer('Stop', after: _s(20));
      await tester.pumpAndSettle();
      await rig.openTimes(time: '0:40');
      expect(tester.takeException(), isNull);
      expect(find.text('Edit times'), findsWidgets);
    });
  });
}
