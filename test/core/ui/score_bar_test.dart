import 'package:coffee_diary/core/rating/rating.dart';
import 'package:coffee_diary/core/ui/score_bar.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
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
  const _Host({this.initial, this.clearable = false, this.onValue})
    : readOnly = false,
      height = null;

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
  });

  group('read-only', () {});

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
  });
}

class _FieldHost extends StatefulWidget {
  const _FieldHost({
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
