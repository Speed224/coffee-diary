import 'package:coffee_diary/core/rating/rating.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/score_bar.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

/// Counts selection ticks sent through the platform channel.
class _Haptics {
  int ticks = 0;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate' &&
              call.arguments == 'HapticFeedbackType.selectionClick') {
            ticks++;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
  }
}

/// Holds the value like a screen would.
class _Host extends StatefulWidget {
  const _Host({
    this.initial,
    this.clearable = false,
    this.readOnly = false,
    this.height,
    this.onValue,
  });

  final int? initial;
  final bool clearable;
  final bool readOnly;
  final double? height;
  final ValueChanged<int?>? onValue;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late int? value = widget.initial;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Padding(
      padding: const EdgeInsets.all(Spacing.m),
      child: Align(
        alignment: Alignment.topCenter,
        child: ScoreBar(
          value: value,
          semanticLabel: 'Aroma',
          clearable: widget.clearable,
          height: widget.height ?? Sizes.minTouch,
          onChanged: widget.readOnly
              ? null
              : (v) {
                  setState(() => value = v);
                  widget.onValue?.call(v);
                },
        ),
      ),
    ),
  );
}

Rect _bar(WidgetTester tester) => tester.getRect(find.byType(ScoreBar));

/// Centre of segment [n] (1-10) of the bar.
Offset _segment(WidgetTester tester, int n) {
  final r = _bar(tester);
  return Offset(r.left + r.width * (n - 0.5) / maxScore, r.center.dy);
}

Future<void> _tap(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump();
}

/// Number of filled segments, read from the segment colors.
int _filled(WidgetTester tester) {
  final scheme = Theme.of(tester.element(find.byType(ScoreBar))).colorScheme;
  var n = 0;
  for (final box in tester.widgetList<DecoratedBox>(
    find.descendant(
      of: find.byType(ScoreBar),
      matching: find.byType(DecoratedBox),
    ),
  )) {
    final d = box.decoration;
    if (d is BoxDecoration && d.color == scheme.secondary) n++;
  }
  return n;
}

void main() {
  group('ScoreBar at 360 dp', () {
    testWidgets('is at least 48 dp tall, spans the width, shows 1 to 10', (
      tester,
    ) async {
      usePhoneView(tester);
      await pumpApp(tester, const _Host());
      final r = _bar(tester);
      expect(r.height, greaterThanOrEqualTo(Sizes.minTouch - 1e-6));
      expect(r.width, closeTo(360 - 2 * Spacing.m, 1e-6));
      for (var n = minScore; n <= maxScore; n++) {
        expect(find.text('$n'), findsOneWidget);
      }
      // 1 is left of 10, never mirrored.
      expect(
        tester.getCenter(find.text('1')).dx,
        lessThan(tester.getCenter(find.text('10')).dx),
      );
    });

    testWidgets('the large variant is taller', (tester) async {
      usePhoneView(tester);
      await pumpApp(tester, const _Host(height: Sizes.scoreBarLarge));
      expect(_bar(tester).height, Sizes.scoreBarLarge);
      expect(Sizes.scoreBarLarge, greaterThan(Sizes.minTouch));
    });

    testWidgets('tapping anywhere in a segment column sets that segment', (
      tester,
    ) async {
      usePhoneView(tester);
      int? seen;
      await pumpApp(tester, _Host(onValue: (v) => seen = v));
      final r = _bar(tester);
      // Top edge, bottom edge and the gap between segments all count.
      await _tap(tester, Offset(_segment(tester, 3).dx, r.top + 1));
      expect(seen, 3);
      await _tap(tester, Offset(_segment(tester, 7).dx, r.bottom - 1));
      expect(seen, 7);
      await _tap(tester, Offset(r.left + r.width * 0.5 - 0.5, r.center.dy));
      expect(seen, 5);
      await _tap(tester, Offset(r.left + r.width * 0.5 + 0.5, r.center.dy));
      expect(seen, 6);
      await _tap(tester, Offset(r.left + 1, r.center.dy));
      expect(seen, 1);
      await _tap(tester, Offset(r.right - 1, r.center.dy));
      expect(seen, 10);
      expect(_filled(tester), 10);
    });

    testWidgets('segments up to the value are filled', (tester) async {
      usePhoneView(tester);
      await pumpApp(tester, const _Host(initial: 4));
      expect(_filled(tester), 4);
      await _tap(tester, _segment(tester, 9));
      await tester.pump();
      expect(_filled(tester), 9);
    });

    testWidgets('a tap gives one haptic tick, repeating it none', (
      tester,
    ) async {
      usePhoneView(tester);
      final haptics = _Haptics()..install();
      await pumpApp(tester, const _Host());
      await _tap(tester, _segment(tester, 4));
      expect(haptics.ticks, 1);
      await _tap(tester, _segment(tester, 4));
      expect(haptics.ticks, 1, reason: 'same value, not clearable: no change');
    });

    testWidgets('a drag sweeps and ticks once per changed value', (
      tester,
    ) async {
      usePhoneView(tester);
      final haptics = _Haptics()..install();
      final seen = <int?>[];
      await pumpApp(tester, _Host(onValue: seen.add));
      final gesture = await tester.startGesture(_segment(tester, 2));
      await tester.pump();
      for (final n in [3, 3, 4, 5, 5, 6]) {
        await gesture.moveTo(_segment(tester, n));
        await tester.pump();
      }
      // Small wiggle inside the same segment emits nothing more.
      await gesture.moveBy(const Offset(2, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(seen.last, 6);
      expect(seen.toSet().length, seen.length, reason: 'no repeated emission');
      expect(haptics.ticks, seen.length);
      expect(_filled(tester), 6);
    });

    testWidgets('dragging back down lowers the value', (tester) async {
      usePhoneView(tester);
      final seen = <int?>[];
      await pumpApp(tester, _Host(initial: 8, onValue: seen.add));
      final gesture = await tester.startGesture(_segment(tester, 8));
      await gesture.moveTo(_segment(tester, 5));
      await tester.pump();
      await gesture.up();
      expect(seen.last, 5);
    });

    testWidgets('dragging past either end clamps to 1 and 10', (tester) async {
      usePhoneView(tester);
      final seen = <int?>[];
      await pumpApp(tester, _Host(onValue: seen.add));
      final gesture = await tester.startGesture(_segment(tester, 5));
      await gesture.moveTo(Offset(_bar(tester).right + 40, _bar(tester).top));
      await tester.pump();
      expect(seen.last, 10);
      await gesture.moveTo(Offset(_bar(tester).left - 40, _bar(tester).top));
      await tester.pump();
      expect(seen.last, 1);
      await gesture.up();
    });
  });

  group('clearable', () {
    testWidgets('tapping the selected segment again clears', (tester) async {
      usePhoneView(tester);
      final haptics = _Haptics()..install();
      final seen = <int?>[];
      await pumpApp(
        tester,
        _Host(initial: 6, clearable: true, onValue: seen.add),
      );
      await _tap(tester, _segment(tester, 6));
      expect(seen, [null]);
      expect(_filled(tester), 0);
      expect(haptics.ticks, 1);
      await _tap(tester, _segment(tester, 6));
      expect(seen, [null, 6]);
    });

    testWidgets('tapping a different segment changes, not clears', (
      tester,
    ) async {
      usePhoneView(tester);
      final seen = <int?>[];
      await pumpApp(
        tester,
        _Host(initial: 6, clearable: true, onValue: seen.add),
      );
      await _tap(tester, _segment(tester, 3));
      expect(seen, [3]);
    });

    testWidgets('a bar that is not clearable keeps its value on re-tap', (
      tester,
    ) async {
      usePhoneView(tester);
      final seen = <int?>[];
      await pumpApp(tester, _Host(initial: 6, onValue: seen.add));
      await _tap(tester, _segment(tester, 6));
      expect(seen, isEmpty);
      expect(_filled(tester), 6);
    });
  });

  group('read-only', () {
    testWidgets('taps and drags change nothing and no haptic plays', (
      tester,
    ) async {
      usePhoneView(tester);
      final haptics = _Haptics()..install();
      await pumpApp(tester, const _Host(initial: 5, readOnly: true));
      await _tap(tester, _segment(tester, 9));
      await tester.dragFrom(_segment(tester, 2), const Offset(100, 0));
      await tester.pump();
      expect(_filled(tester), 5);
      expect(haptics.ticks, 0);
    });

    testWidgets('semantics: not a slider, no actions', (tester) async {
      usePhoneView(tester);
      final handle = tester.ensureSemantics();
      await pumpApp(tester, const _Host(initial: 5, readOnly: true));
      final node = tester.getSemantics(find.bySemanticsLabel('Aroma'));
      final data = node.getSemanticsData();
      expect(data.hasAction(SemanticsAction.increase), isFalse);
      expect(data.hasAction(SemanticsAction.decrease), isFalse);
      expect(data.value, '5/10');
      handle.dispose();
    });
  });

  group('semantics as a slider', () {
    testWidgets('value set: label, value, increase and decrease', (
      tester,
    ) async {
      usePhoneView(tester);
      final handle = tester.ensureSemantics();
      final seen = <int?>[];
      await pumpApp(tester, _Host(initial: 5, onValue: seen.add));
      final node = tester.getSemantics(find.bySemanticsLabel('Aroma'));
      final data = node.getSemanticsData();
      expect(data.label, 'Aroma');
      expect(data.value, '5/10');
      expect(data.increasedValue, '6/10');
      expect(data.decreasedValue, '4/10');
      tester.semantics.increase(find.semantics.byLabel('Aroma'));
      await tester.pump();
      tester.semantics.decrease(find.semantics.byLabel('Aroma'));
      await tester.pump();
      tester.semantics.decrease(find.semantics.byLabel('Aroma'));
      await tester.pump();
      expect(seen, [6, 5, 4]);
      handle.dispose();
    });

    testWidgets('clamps at 1 and 10', (tester) async {
      usePhoneView(tester);
      final handle = tester.ensureSemantics();
      final seen = <int?>[];
      await pumpApp(tester, _Host(initial: 10, onValue: seen.add));
      tester.semantics.increase(find.semantics.byLabel('Aroma'));
      await tester.pump();
      expect(seen, isEmpty, reason: 'already at 10: no change');
      handle.dispose();
    });

    testWidgets('no value: no value text, and decrease does nothing', (
      tester,
    ) async {
      usePhoneView(tester);
      final handle = tester.ensureSemantics();
      final seen = <int?>[];
      await pumpApp(tester, _Host(onValue: seen.add));
      final data = tester
          .getSemantics(find.bySemanticsLabel('Aroma'))
          .getSemanticsData();
      expect(data.value, isEmpty);
      expect(data.increasedValue, isEmpty);
      expect(data.decreasedValue, isEmpty);
      tester.semantics.decrease(find.semantics.byLabel('Aroma'));
      await tester.pump();
      expect(seen, isEmpty);
      handle.dispose();
    });

    testWidgets('the segment numbers are hidden from semantics', (
      tester,
    ) async {
      usePhoneView(tester);
      final handle = tester.ensureSemantics();
      await pumpApp(tester, const _Host(initial: 5));
      expect(find.bySemanticsLabel('7'), findsNothing);
      handle.dispose();
    });

    testWidgets('clearable bar announces the hint, Italian too', (
      tester,
    ) async {
      usePhoneView(tester);
      final handle = tester.ensureSemantics();
      await pumpApp(
        tester,
        const _Host(initial: 5, clearable: true),
        locale: const Locale('it'),
      );
      final data = tester
          .getSemantics(find.bySemanticsLabel('Aroma'))
          .getSemanticsData();
      expect(data.hint, 'Tocca di nuovo il voto scelto per toglierlo');
      handle.dispose();
    });
  });

  group('ScoreField', () {
    Widget field({
      int? initial,
      bool clearable = false,
      bool large = false,
      String? Function(int?)? validator,
      GlobalKey<FormState>? formKey,
      VoidCallback? onFormChanged,
      ValueChanged<int?>? onValue,
    }) => _FieldHost(
      initial: initial,
      clearable: clearable,
      large: large,
      validator: validator,
      formKey: formKey,
      onFormChanged: onFormChanged,
      onValue: onValue,
    );

    testWidgets('shows the label and "–" or "n/10"', (tester) async {
      usePhoneView(tester);
      await pumpApp(tester, field());
      expect(find.text('Aroma'), findsOneWidget);
      expect(find.text('–'), findsOneWidget);
      await _tap(tester, _segment(tester, 8));
      await tester.pump();
      expect(find.text('8/10'), findsOneWidget);
      expect(find.text('–'), findsNothing);
    });

    testWidgets('the large variant has a bigger value text and bar', (
      tester,
    ) async {
      usePhoneView(tester);
      final db = await pumpApp(tester, field(initial: 8));
      final small = tester.getSize(find.text('8/10')).height;
      final smallBar = _bar(tester).height;
      await pumpApp(tester, field(initial: 8, large: true), db: db);
      expect(tester.getSize(find.text('8/10')).height, greaterThan(small));
      expect(_bar(tester).height, greaterThan(smallBar));
      expect(_bar(tester).height, Sizes.scoreBarLarge);
    });

    testWidgets('no validator error before the first interaction', (
      tester,
    ) async {
      usePhoneView(tester);
      await pumpApp(
        tester,
        field(validator: (v) => v == null ? 'Need it' : null),
      );
      expect(find.text('Need it'), findsNothing);
    });

    testWidgets('an error shows after the first interaction and clears', (
      tester,
    ) async {
      usePhoneView(tester);
      await pumpApp(
        tester,
        field(
          initial: 5,
          clearable: true,
          validator: (v) => v == null ? 'Need it' : null,
        ),
      );
      await _tap(tester, _segment(tester, 5)); // clears
      await tester.pump();
      expect(find.text('Need it'), findsOneWidget);
      await _tap(tester, _segment(tester, 2));
      await tester.pump();
      expect(find.text('Need it'), findsNothing);
    });

    testWidgets('Form.validate shows the error without interaction', (
      tester,
    ) async {
      usePhoneView(tester);
      final key = GlobalKey<FormState>();
      await pumpApp(
        tester,
        field(formKey: key, validator: (v) => v == null ? 'Need it' : null),
      );
      expect(key.currentState!.validate(), isFalse);
      await tester.pump();
      expect(find.text('Need it'), findsOneWidget);
    });

    testWidgets('a value changed from outside does not make the Form dirty', (
      tester,
    ) async {
      usePhoneView(tester);
      var formChanges = 0;
      final key = GlobalKey<_FieldHostState>();
      await pumpApp(
        tester,
        _FieldHost(
          key: key,
          initial: 3,
          validator: (v) => v == null ? 'Need it' : null,
          onFormChanged: () => formChanges++,
        ),
      );
      key.currentState!.setOutside(9);
      await tester.pump();
      expect(find.text('9/10'), findsOneWidget);
      expect(formChanges, 0);
      expect(find.text('Need it'), findsNothing);
      // A real tap does notify the Form.
      await _tap(tester, _segment(tester, 2));
      await tester.pump();
      expect(formChanges, 1);
    });

    testWidgets('outside change to null: validator sees it', (tester) async {
      usePhoneView(tester);
      final key = GlobalKey<_FieldHostState>();
      final form = GlobalKey<FormState>();
      await pumpApp(
        tester,
        _FieldHost(
          key: key,
          formKey: form,
          initial: 3,
          validator: (v) => v == null ? 'Need it' : null,
        ),
      );
      key.currentState!.setOutside(null);
      await tester.pump();
      expect(form.currentState!.validate(), isFalse);
    });

    testWidgets('Italian: label and the "n/10" text, no overflow', (
      tester,
    ) async {
      usePhoneView(tester);
      await pumpApp(tester, field(initial: 7), locale: const Locale('it'));
      expect(find.text('7/10'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dark theme builds, filled segments use the secondary color', (
      tester,
    ) async {
      usePhoneView(tester);
      await pumpApp(
        tester,
        field(initial: 4, large: true),
        settings: const AppSettings(themeMode: ThemeMode.dark),
      );
      expect(
        Theme.of(tester.element(find.byType(ScoreBar))).brightness,
        Brightness.dark,
      );
      expect(_filled(tester), 4);
      expect(tester.takeException(), isNull);
    });
  });
}

class _FieldHost extends StatefulWidget {
  const _FieldHost({
    super.key,
    this.initial,
    this.clearable = false,
    this.large = false,
    this.validator,
    this.formKey,
    this.onFormChanged,
    this.onValue,
  });

  final int? initial;
  final bool clearable;
  final bool large;
  final String? Function(int?)? validator;
  final GlobalKey<FormState>? formKey;
  final VoidCallback? onFormChanged;
  final ValueChanged<int?>? onValue;

  @override
  State<_FieldHost> createState() => _FieldHostState();
}

class _FieldHostState extends State<_FieldHost> {
  late int? value = widget.initial;

  void setOutside(int? v) => setState(() => value = v);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Padding(
      padding: const EdgeInsets.all(Spacing.m),
      child: Form(
        key: widget.formKey,
        onChanged: widget.onFormChanged,
        child: ScoreField(
          label: 'Aroma',
          value: value,
          clearable: widget.clearable,
          large: widget.large,
          validator: widget.validator,
          onChanged: (v) {
            setState(() => value = v);
            widget.onValue?.call(v);
          },
        ),
      ),
    ),
  );
}
