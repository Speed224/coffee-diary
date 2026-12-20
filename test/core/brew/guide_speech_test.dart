import 'package:coffee_diary/core/brew/guide_speech.dart';
import 'package:coffee_diary/core/brew/guided_plan.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:flutter_test/flutter_test.dart';

// The voice cue timeline of a guided plan (ADR-0062, spec r23 §1-§2): the
// worked timelines are tables, the cues are compared as short strings.

RecipeStep _w(RecipeStepKind k, int start, int end, double grams) =>
    RecipeStep(k, startMs: start * 1000, endMs: end * 1000, grams: grams);

RecipeStep _a(RecipeStepKind k, int at) => RecipeStep(k, startMs: at * 1000);

GuidedPlan _plan(List<RecipeStep> steps) =>
    GuidedPlan(checkRecipePlan(RecipePlan(steps)));

final _classic = _plan([
  _w(RecipeStepKind.bloom, 0, 10, 45),
  _a(RecipeStepKind.swirl, 10),
  _w(RecipeStepKind.pour, 45, 65, 105),
  _w(RecipeStepKind.pour, 75, 95, 100),
  _a(RecipeStepKind.swirl, 100),
  _a(RecipeStepKind.drawdownEnd, 180),
]);

String _t(int ms) {
  final base = '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}';
  return ms % 1000 == 0
      ? base
      : '$base.${(ms % 1000).toString().padLeft(3, '0')}';
}

/// "0:10 say[swirl] wait->0:45", "0:42 count 3", "1:40 say[swirl] drawdown".
String _show(GuideCue c) {
  if (c.count != null) return '${_t(c.atMs)} count ${c.count}';
  final kinds = c.steps.map((s) => s.kind.name).join(',');
  final wait = c.drawdown
      ? ' drawdown'
      : c.waitUntilMs != null
      ? ' wait->${_t(c.waitUntilMs!)}'
      : '';
  return '${_t(c.atMs)} say[$kinds]$wait';
}

List<String> _cues(GuidedPlan g) => [for (final c in guideCues(g)) _show(c)];

List<String> _count(String a, String b, String c) => [
  '$a count 3',
  '$b count 2',
  '$c count 1',
];

void main() {
  test('classic plan: the 16 cues of the worked timeline', () {
    expect(_cues(_classic), [
      '0:00 say[bloom]',
      ..._count('0:07', '0:08', '0:09'),
      '0:10 say[swirl] wait->0:45',
      ..._count('0:42', '0:43', '0:44'),
      '0:45 say[pour]',
      '1:05 say[] wait->1:15',
      ..._count('1:12', '1:13', '1:14'),
      '1:15 say[pour]',
      // 1:35 pour end: 5 s to the swirl, silent.
      '1:40 say[swirl] drawdown',
      '3:00 say[drawdownEnd]',
    ]);
  });

  final timelines = <String, (List<RecipeStep>, List<String>)>{
    'immersion (steep, press, no drawdown step)': (
      [
        _w(RecipeStepKind.pour, 0, 20, 240),
        _a(RecipeStepKind.steep, 20),
        _a(RecipeStepKind.press, 240),
      ],
      [
        '0:00 say[pour]',
        ..._count('0:17', '0:18', '0:19'),
        '0:20 say[steep] wait->4:00',
        ..._count('3:57', '3:58', '3:59'),
        '4:00 say[press]',
      ],
    ),
    'first step after 0:00: Start says the wait': (
      [
        _w(RecipeStepKind.pour, 10, 30, 200),
        _a(RecipeStepKind.drawdownEnd, 90),
      ],
      [
        '0:00 say[] wait->0:10',
        ..._count('0:07', '0:08', '0:09'),
        '0:10 say[pour]',
        '0:30 say[] drawdown',
        '1:30 say[drawdownEnd]',
      ],
    ),
    '5 s between two pours: silent': (
      [
        _w(RecipeStepKind.pour, 0, 10, 100),
        _w(RecipeStepKind.pour, 15, 25, 100),
      ],
      ['0:00 say[pour]', '0:15 say[pour]'],
    ),
    '6 s between two pours: wait and countdown': (
      [
        _w(RecipeStepKind.pour, 0, 10, 100),
        _w(RecipeStepKind.pour, 16, 26, 100),
      ],
      [
        '0:00 say[pour]',
        '0:10 say[] wait->0:16',
        ..._count('0:13', '0:14', '0:15'),
        '0:16 say[pour]',
      ],
    ),
    'swirl during a pour: no wait while the pour is open': (
      [
        _w(RecipeStepKind.pour, 45, 65, 100),
        _a(RecipeStepKind.swirl, 55),
        _w(RecipeStepKind.pour, 75, 95, 100),
      ],
      [
        '0:00 say[] wait->0:45',
        ..._count('0:42', '0:43', '0:44'),
        '0:45 say[pour]',
        ..._count('0:52', '0:53', '0:54'),
        '0:55 say[swirl]',
        '1:05 say[] wait->1:15',
        ..._count('1:12', '1:13', '1:14'),
        '1:15 say[pour]',
      ],
    ),
  };
  for (final e in timelines.entries) {
    test(
      'timeline: ${e.key}',
      () => expect(_cues(_plan(e.value.$1)), e.value.$2),
    );
  }

  test('steps up to 3 s apart are one cue, further apart are two', () {
    GuidedPlan withNote(int noteMs) => _plan([
      _w(RecipeStepKind.pour, 0, 10, 100),
      _a(RecipeStepKind.swirl, 20),
      RecipeStep(RecipeStepKind.note, startMs: noteMs, text: 'Tilt'),
    ]);
    final lead = [
      '0:00 say[pour]',
      '0:10 say[] wait->0:20',
      ..._count('0:17', '0:18', '0:19'),
    ];
    expect(_cues(withNote(23000)), [...lead, '0:20 say[swirl,note]']);
    // 3.001 s: two cues, no wait or count between (gap under 6 s).
    expect(_cues(withNote(23001)), [
      ...lead,
      '0:20 say[swirl]',
      '0:23.001 say[note]',
    ]);
  });

  group('guideSpeechAt', () {
    final cues = guideCues(_classic);
    // 0 bloom, 1-3 counts, 4 swirl+wait, 5-7 counts, 8 pour, 9 wait,
    // 10-12 counts, 13 pour, 14 swirl+drawdown, 15 drawdownEnd.

    String at(int elapsed, int said, {int shift = 0}) {
      final r = guideSpeechAt(
        cues,
        elapsedMs: elapsed,
        shiftMs: shift,
        said: said,
      );
      final s = r.speech;
      final what = s == null
          ? 'silent'
          : '[${s.steps.map((x) => x.kind.name).join(',')}]'
                ' wait=${s.waitMs} drawdown=${s.drawdown} count=${s.count}';
      return '$what said=${r.said} next=${r.nextAtMs}';
    }

    const none = 'wait=null drawdown=false count=null';
    final table = <String, (String, String)>{
      'on time: instructions only': (
        at(0, 0),
        '[bloom] $none said=1 next=7000',
      ),
      'nothing due yet': (at(6000, 1), 'silent said=1 next=7000'),
      'a count on time': (
        at(7000, 1),
        '[] wait=null drawdown=false count=3 said=2 next=8000',
      ),
      'on time: the wait is the time left': (
        at(10000, 4),
        '[swirl] wait=35000 drawdown=false count=null said=5 next=42000',
      ),
      '0.5 s late: the wait is shorter': (
        at(10500, 4),
        '[swirl] wait=34500 drawdown=false count=null said=5 next=42000',
      ),
      '1 s late: wait dropped, steps kept': (
        at(11000, 4),
        '[swirl] $none said=5 next=42000',
      ),
      'drawdown phrase on time': (
        at(100000, 14),
        '[swirl] wait=null drawdown=true count=null said=15 next=180000',
      ),
      'drawdown phrase dropped when late': (
        at(105000, 14),
        '[swirl] $none said=15 next=180000',
      ),
      'catch-up: steps joined, old counts dropped, late pour': (
        at(50000, 1),
        '[swirl,pour] $none said=9 next=65000',
      ),
      'catch-up ending on a count: steps kept, count dropped': (
        at(42000, 3),
        '[swirl] $none said=6 next=43000',
      ),
      'catch-up over counts only: the last one is said': (
        at(9000, 1),
        '[] wait=null drawdown=false count=1 said=4 next=10000',
      ),
      'skip: shifted cue due now, wait from the shifted time': (
        at(60000, 9, shift: -5000),
        '[] wait=10000 drawdown=false count=null said=10 next=67000',
      ),
      'skip: a shifted swirl is due early': (
        at(1000, 4, shift: -9000),
        '[swirl] wait=35000 drawdown=false count=null said=5 next=33000',
      ),
      'the last cue ends the list': (
        at(180000, 15),
        '[drawdownEnd] $none said=16 next=null',
      ),
      'nothing left after the list': (
        at(200000, 16),
        'silent said=16 next=null',
      ),
    };
    for (final e in table.entries) {
      test(e.key, () => expect(e.value.$1, e.value.$2));
    }

    test('asking again with the returned count repeats nothing', () {
      final first = guideSpeechAt(cues, elapsedMs: 10000, shiftMs: 0, said: 4);
      expect(first.speech, isNotNull);
      final again = guideSpeechAt(
        cues,
        elapsedMs: 10000,
        shiftMs: 0,
        said: first.said,
      );
      expect(again.speech, isNull);
      expect(again.said, first.said);
    });
  });
}
