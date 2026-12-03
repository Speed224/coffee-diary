import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/features/brew/ui/widgets/brew_timeline.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump_kit.dart';

TimingSegment _seg(
  SegmentKind kind,
  int startS,
  int endS, {
  int pour = 0,
  bool unknown = false,
}) => (
  kind: kind,
  pour: pour,
  startMs: startS * 1000,
  endMs: endS * 1000,
  unknownEnd: unknown,
);

final _closed = [
  _seg(SegmentKind.bloomPour, 0, 10),
  _seg(SegmentKind.bloom, 10, 35),
  _seg(SegmentKind.pour, 35, 65, pour: 1),
  _seg(SegmentKind.gap, 65, 70),
  _seg(SegmentKind.pour, 70, 100, pour: 2),
  _seg(SegmentKind.end, 100, 140),
];

AppLocalizations _l10n(WidgetTester tester) =>
    tester.element(find.byType(BrewTimeline)).l10n;

TimelinePainter _painter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((c) => c.painter)
    .whereType<TimelinePainter>()
    .single;

Future<void> _pump(
  WidgetTester tester,
  List<TimingSegment> segments, {
  bool bloomOpen = false,
  bool caption = true,
  double stripHeight = 6,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) => pumpKit(
  tester,
  BrewTimeline(
    segments: segments,
    bloomOpen: bloomOpen,
    captionVisible: caption,
    stripHeight: stripHeight,
  ),
  locale: locale,
  brightness: brightness,
  textScale: textScale,
);

void main() {
  test('the now cursor sits inside the segment that holds the instant', () {
    final rects = timelineRects(_closed, 300);
    final x = timelineX(_closed, rects, 50000);
    expect(x, greaterThan(rects[2].left));
    expect(x, lessThan(rects[2].left + rects[2].width));
    expect(
      timelineX(_closed, rects, 999999),
      rects.last.left + rects.last.width,
    );
    expect(timelineX(const [], const [], 5), 0);
  });

  group('timelineRects', () {
    test('widths, gaps, minimum width, 30 pours, empty', () {
      final rects = timelineRects(_closed, 328);
      expect(rects, hasLength(6));
      final total = rects.fold<double>(0, (a, r) => a + r.width);
      expect(total + 5 * timelineGap, closeTo(328, 0.001));
      expect(rects[5].width / rects[0].width, closeTo(40 / 10, 0.001));
      expect(rects[1].left, closeTo(rects[0].width + timelineGap, 0.001));

      // minimum width, empty

      final short = timelineRects([
        _seg(SegmentKind.bloom, 0, 1),
        _seg(SegmentKind.pour, 1, 600, pour: 1),
      ], 200);
      expect(short[0].width, timelineMinSegment);
      expect(
        short[0].width + short[1].width + timelineGap,
        closeTo(200, 0.001),
      );
      expect(timelineRects(const [], 100), isEmpty);

      // thirty pours never run past the width

      final many = [
        for (var i = 0; i < 30; i++)
          _seg(SegmentKind.pour, i * 5, i * 5 + 5, pour: i + 1),
        _seg(SegmentKind.now, 150, 4000),
      ];
      final big = timelineRects(many, 328);
      expect(big, hasLength(31));
      expect(big.last.left + big.last.width, closeTo(328, 0.001));
      for (final r in big) {
        expect(r.width, greaterThanOrEqualTo(timelineMinSegment - 0.0001));
      }
    });
  });

  for (final brightness in Brightness.values) {
    group('BrewTimeline (${brightness.name})', () {
      testWidgets('caption and colors: bloom green, pours, gaps and tail '
          'muted', (tester) async {
        await _pump(tester, _closed, brightness: brightness);
        // Gaps stay out of the caption; the bloom counts from the start.
        expect(
          find.text('Pour 1 +0:30 · Pour 2 +0:30 · Total 2:20 (+0:40)'),
          findsOneWidget,
        );
        final scheme = Theme.of(tester.element(find.byType(BrewTimeline)))
            .colorScheme;
        expect(_painter(tester).colors, [
          scheme.tertiary,
          scheme.tertiary.withValues(alpha: 0.5),
          scheme.secondary,
          scheme.outlineVariant,
          scheme.outline,
          scheme.outlineVariant,
        ]);
        expect(
          BrewTimeline.partLabel(_l10n(tester), _closed[1]),
          'Blooming +0:35',
        );

        // Before v13 a pour has no end: its start, and the bare total.
        await _pump(tester, [
          _seg(SegmentKind.pour, 60, 180, pour: 1, unknown: true),
          _seg(SegmentKind.end, 180, 180),
        ], brightness: brightness);
        expect(find.text('Pour 1 1:00 · Total 3:00'), findsOneWidget);

        await _pump(
          tester,
          [_seg(SegmentKind.bloomPour, 0, 12)],
          bloomOpen: true,
          brightness: brightness,
        );
        expect(_painter(tester).colors, [scheme.tertiary]);
        expect(find.text('Bloom water +0:12'), findsOneWidget);
      });
    });
  }
}
