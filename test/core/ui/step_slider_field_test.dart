import 'package:coffee_diary/core/equipment/grind_scale.dart';
import 'package:coffee_diary/core/ui/step_slider_field.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_kit.dart';

const _scale = GrindScale(min: 0, max: 40, step: 0.5);

String _format(double v) => '$v clicks';

class _Host extends StatefulWidget {
  const _Host({
    required this.initial,
    required this.log,
    this.scale = _scale,
    super.key,
  });

  final double? initial;
  final GrindScale scale;
  final List<double?> log;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late double? _value = widget.initial;

  @override
  Widget build(BuildContext context) => StepSliderField(
    label: 'Grind',
    value: _value,
    scale: widget.scale,
    format: _format,
    onChanged: (v) {
      widget.log.add(v);
      setState(() => _value = v);
    },
  );
}

Future<List<double?>> _pump(
  WidgetTester tester, {
  double? initial,
  GrindScale scale = _scale,
  Brightness brightness = Brightness.light,
  Locale locale = const Locale('en'),
}) async {
  final log = <double?>[];
  await pumpKit(
    tester,
    _Host(key: UniqueKey(), initial: initial, scale: scale, log: log),
    brightness: brightness,
    locale: locale,
  );
  return log;
}

/// The node of the slider itself: the one with an increase action.
SemanticsNode _sliderNode(WidgetTester tester) {
  SemanticsNode? found;
  void walk(SemanticsNode n) {
    if (n.getSemanticsData().hasAction(SemanticsAction.increase)) found = n;
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(tester.getSemantics(find.byType(StepSliderField)));
  return found!;
}

void main() {
  for (final brightness in Brightness.values) {
    group('StepSliderField (${brightness.name})', () {
      testWidgets('null shows a dash, muted thumb, no clear button', (
        tester,
      ) async {
        await _pump(tester, brightness: brightness);
        expect(find.text('–'), findsOneWidget);
        expect(find.byIcon(Icons.close), findsNothing);
        final slider = tester.widget<Slider>(find.byType(Slider));
        expect(slider.value, 20);
        final scheme = Theme.of(tester.element(find.byType(Slider)))
            .colorScheme;
        final theme = SliderTheme.of(tester.element(find.byType(Slider)));
        expect(theme.thumbColor, scheme.outlineVariant);
        expect(tester.takeException(), isNull);
      });

      testWidgets('first tap on the track sets a snapped value', (
        tester,
      ) async {
        final log = await _pump(tester, brightness: brightness);
        final box = tester.getRect(find.byType(Slider));
        await tester.tapAt(Offset(box.left + box.width * 0.8, box.center.dy));
        await tester.pump();
        expect(log, hasLength(1));
        expect(log.single, isNotNull);
        expect((log.single! * 2) % 1, 0, reason: 'on a 0.5 grid');
        expect(log.single, greaterThan(20));
        expect(find.text('–'), findsNothing);
      });

      testWidgets('plus and minus move one step; first press sets the middle', (
        tester,
      ) async {
        final log = await _pump(tester, initial: 10, brightness: brightness);
        await tester.tap(find.byTooltip('Increase'));
        await tester.pump();
        await tester.tap(find.byTooltip('Decrease'));
        await tester.pump();
        await tester.tap(find.byTooltip('Decrease'));
        await tester.pump();
        expect(log, [10.5, 10, 9.5]);
        expect(find.text('9.5 clicks'), findsOneWidget);
      });

      testWidgets('plus from null sets the middle position', (tester) async {
        final log = await _pump(tester, brightness: brightness);
        await tester.tap(find.byTooltip('Increase'));
        await tester.pump();
        expect(log, [20]);
      });

      testWidgets('buttons are disabled at the ends', (tester) async {
        for (final (value, minus, plus) in [
          (0.0, false, true),
          (40.0, true, false),
          (20.0, true, true),
        ]) {
          await _pump(tester, initial: value, brightness: brightness);
          bool enabled(IconData icon) =>
              tester
                  .widget<IconButton>(find.widgetWithIcon(IconButton, icon))
                  .onPressed !=
              null;
          expect(enabled(Icons.remove), minus, reason: '$value minus');
          expect(enabled(Icons.add), plus, reason: '$value plus');
        }
      });

      testWidgets('clear gives null and brings the dash back', (tester) async {
        final log = await _pump(tester, initial: 12.5, brightness: brightness);
        expect(find.text('12.5 clicks'), findsOneWidget);
        await tester.tap(find.byTooltip('Clear'));
        await tester.pump();
        expect(log, [null]);
        expect(find.text('–'), findsOneWidget);
      });

      testWidgets('buttons and the clear button are at least 48 dp', (
        tester,
      ) async {
        await _pump(tester, initial: 5, brightness: brightness);
        for (final tip in ['Decrease', 'Increase', 'Clear']) {
          final size = tester.getSize(find.byTooltip(tip));
          expect(size.width, greaterThanOrEqualTo(48), reason: tip);
          expect(size.height, greaterThanOrEqualTo(48), reason: tip);
        }
      });
    });
  }

  testWidgets('a long scale is continuous and snaps on change', (tester) async {
    const long = GrindScale(min: 0, max: 999, step: 0.25);
    final log = await _pump(tester, scale: long);
    expect(tester.widget<Slider>(find.byType(Slider)).divisions, isNull);
    final box = tester.getRect(find.byType(Slider));
    await tester.tapAt(Offset(box.left + box.width * 0.3, box.center.dy));
    await tester.pump();
    expect((log.single! * 4) % 1, 0);
  });

  testWidgets('a short scale uses one division per step', (tester) async {
    await _pump(tester);
    expect(tester.widget<Slider>(find.byType(Slider)).divisions, 80);
  });

  testWidgets('semantics: slider value, increase and decrease', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, initial: 10);
    final data = _sliderNode(tester).getSemanticsData();
    expect(data.value, '10.0 clicks');
    expect(data.hasAction(SemanticsAction.increase), isTrue);
    expect(data.hasAction(SemanticsAction.decrease), isTrue);
    handle.dispose();
  });

  testWidgets('semantics when unset reads a dash', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    expect(_sliderNode(tester).value, '–');
    handle.dispose();
  });

  testWidgets('Italian tooltips', (tester) async {
    await _pump(tester, initial: 5, locale: const Locale('it'));
    expect(find.byTooltip('Diminuisci'), findsOneWidget);
    expect(find.byTooltip('Aumenta'), findsOneWidget);
    expect(find.byTooltip('Cancella'), findsOneWidget);
  });
}
