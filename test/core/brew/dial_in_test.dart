import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/brew/cup_taste.dart';
import 'package:coffee_diary/core/brew/dial_in.dart';
import 'package:coffee_diary/core/brew/pour_interval.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_style.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/rating/rating.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

// The rules engine of R22 (ADR-0061, spec docs/specs/r22-suggestions.md §3).
// Pure tests: trials and contexts are built by hand.

const comandante = GrinderScale(name: 'Comandante', min: 0, max: 40, step: 1);
const ode2 = GrinderScale(name: 'Ode 2', min: 1, max: 11, step: 1);
const zp6 = GrinderScale(name: 'ZP6', min: 0, max: 9, step: 0.1);

final MethodTuning v60 = builtInTuning[BuiltInMethod.v60]!;
final MethodTuning chemex = builtInTuning[BuiltInMethod.chemex]!;
final MethodTuning aeropress = builtInTuning[BuiltInMethod.aeropress]!;
final MethodTuning frenchPress = builtInTuning[BuiltInMethod.frenchPress]!;
final MethodTuning customFlow = styleTuning[BrewStyle.percolation]!;
final MethodTuning customSteep = styleTuning[BrewStyle.immersion]!;

DialInTrial trial({
  String id = 'b',
  double dose = 15,
  double? water = 250,
  double? beverage,
  int? tempC = 93,
  String? grinderId = 'g',
  double? grind,
  int? timeS,
  int? pours,
  int? overall,
  Map<RatingAttribute, int> scores = const {},
  Set<String> flavors = const {},
  CupTaste? taste,
  double? tds,
  double? bicarbonate,
}) => DialInTrial(
  brewId: id,
  doseG: dose,
  waterG: water,
  beverageG: beverage,
  tempC: tempC,
  grinderId: grinderId,
  grind: grind,
  timeS: timeS,
  pours: pours,
  overall: overall,
  scores: scores,
  flavorKeys: flavors,
  quickTaste: taste,
  tdsPercent: tds,
  bicarbonateMgL: bicarbonate,
);

DialInContext flowCtx({
  MethodTuning? tuning,
  String? roast,
  GrinderScale? scale,
  RatioBasis basis = RatioBasis.water,
}) => DialInContext(
  style: BrewStyle.percolation,
  tuning: tuning ?? v60,
  ratioBasis: basis,
  roastKey: roast,
  grinder: scale,
);

DialInContext steepCtx(MethodTuning tuning, {GrinderScale? scale}) =>
    DialInContext(style: BrewStyle.immersion, tuning: tuning, grinder: scale);

Suggestion suggest(List<DialInTrial> trials, DialInContext ctx) =>
    suggestNext(trials, ctx)!;

const aroma = RatingAttribute.aroma;
const acidity = RatingAttribute.acidity;
const body = RatingAttribute.body;
const sweetness = RatingAttribute.sweetness;
const aftertaste = RatingAttribute.aftertaste;

/// Runs one table row now; a failure names the row.
void row(String label, void Function() body) {
  try {
    body();
  } on TestFailure catch (e) {
    throw TestFailure('row "$label": ${e.message}');
  }
}

void main() {
  test('no trials, no suggestion', () {
    expect(suggestNext(const [], flowCtx()), isNull);
  });

  group('T1 readTaste', () {
    final table = <String, (DialInTrial, CupTaste?)>{
      'quick taste beats a high rating': (
        trial(overall: 9, taste: CupTaste.sour),
        CupTaste.sour,
      ),
      'overall 8 without a bitter tag is good': (
        trial(overall: 8),
        CupTaste.good,
      ),
      'overall 8 with a bitter tag is bitter': (
        trial(overall: 8, flavors: {'bitter'}),
        CupTaste.bitter,
      ),
      'bitter tag beats a sour tag': (
        trial(flavors: {'sour', 'ashy'}),
        CupTaste.bitter,
      ),
      'low aftertaste and sweetness is bitter': (
        trial(scores: {aftertaste: 3, sweetness: 3}),
        CupTaste.bitter,
      ),
      'low aftertaste, sweetness missing (counts 5) reads nothing': (
        trial(scores: {aftertaste: 3}),
        null,
      ),
      'sour tag': (trial(flavors: {'sourFermented'}), CupTaste.sour),
      'high acidity and low sweetness is sour': (
        trial(scores: {acidity: 7, sweetness: 3}),
        CupTaste.sour,
      ),
      'low body and sweetness is weak': (
        trial(scores: {body: 3, sweetness: 3}),
        CupTaste.weak,
      ),
      'low acidity and aroma is flat': (
        trial(scores: {acidity: 4, aroma: 4}),
        CupTaste.flat,
      ),
      'low acidity alone reads nothing': (trial(scores: {acidity: 4}), null),
      'overall 7 is good': (trial(overall: 7), CupTaste.good),
      'overall 6 reads nothing': (trial(overall: 6), null),
      'no data reads nothing': (trial(), null),
    };
    test('every reading rule, quick taste first', () {
      for (final MapEntry(:key, :value) in table.entries) {
        row(key, () => expect(readTaste(value.$1), value.$2));
      }
    });
  });

  group('T2 flow-through matrix', () {
    // Dose 15 on the generic v60 band 150-210 s.
    const times = <String, int?>{
      'fast': 120,
      'onTime': 180,
      'slow': 240,
      'noTime': null,
    };
    // reading, speed -> change, reason, confidence
    final table =
        <
          (CupTaste?, String, {int? pours, double? water}),
          (SuggestionChange, SuggestionReason, Confidence)
        >{
          (CupTaste.sour, 'fast', pours: null, water: null): (
            SuggestionChange.grindFiner,
            SuggestionReason.sour,
            Confidence.high,
          ),
          (CupTaste.sour, 'onTime', pours: null, water: null): (
            SuggestionChange.grindFiner,
            SuggestionReason.sour,
            Confidence.medium,
          ),
          (CupTaste.sour, 'slow', pours: null, water: null): (
            SuggestionChange.agitateMore,
            SuggestionReason.sourSlow,
            Confidence.low,
          ),
          (CupTaste.sour, 'noTime', pours: null, water: null): (
            SuggestionChange.grindFiner,
            SuggestionReason.sour,
            Confidence.medium,
          ),
          (CupTaste.bitter, 'fast', pours: null, water: null): (
            SuggestionChange.pourGently,
            SuggestionReason.bitterFast,
            Confidence.low,
          ),
          (CupTaste.bitter, 'onTime', pours: null, water: null): (
            SuggestionChange.weaker,
            SuggestionReason.bitterStrength,
            Confidence.medium,
          ),
          (CupTaste.bitter, 'slow', pours: null, water: null): (
            SuggestionChange.grindCoarser,
            SuggestionReason.bitterSlow,
            Confidence.medium,
          ),
          (CupTaste.bitter, 'slow', pours: 5, water: null): (
            SuggestionChange.grindCoarser,
            SuggestionReason.bitterSlow,
            Confidence.medium,
          ),
          (CupTaste.bitter, 'slow', pours: 6, water: null): (
            SuggestionChange.fewerPours,
            SuggestionReason.bitterSlowPours,
            Confidence.low,
          ),
          (CupTaste.bitter, 'noTime', pours: null, water: null): (
            SuggestionChange.weaker,
            SuggestionReason.bitterStrength,
            Confidence.medium,
          ),
          for (final speed in times.keys) ...{
            (CupTaste.weak, speed, pours: null, water: 300): (
              SuggestionChange.stronger,
              SuggestionReason.weakRatio,
              Confidence.medium,
            ),
            (CupTaste.weak, speed, pours: null, water: null): (
              SuggestionChange.grindFiner,
              SuggestionReason.weakNormal,
              Confidence.medium,
            ),
          },
          (CupTaste.flat, 'fast', pours: null, water: null): (
            SuggestionChange.grindFiner,
            SuggestionReason.flatFast,
            Confidence.low,
          ),
          (CupTaste.flat, 'onTime', pours: null, water: null): (
            SuggestionChange.grindCoarser,
            SuggestionReason.flatNotFast,
            Confidence.low,
          ),
          (CupTaste.flat, 'slow', pours: null, water: null): (
            SuggestionChange.grindCoarser,
            SuggestionReason.flatNotFast,
            Confidence.low,
          ),
          (CupTaste.flat, 'noTime', pours: null, water: null): (
            SuggestionChange.grindCoarser,
            SuggestionReason.flatNotFast,
            Confidence.low,
          ),
          (null, 'fast', pours: null, water: null): (
            SuggestionChange.grindFiner,
            SuggestionReason.timeFast,
            Confidence.low,
          ),
          (null, 'onTime', pours: null, water: null): (
            SuggestionChange.keep,
            SuggestionReason.nothingToRead,
            Confidence.low,
          ),
          (null, 'slow', pours: null, water: null): (
            SuggestionChange.grindCoarser,
            SuggestionReason.timeSlow,
            Confidence.low,
          ),
          (null, 'noTime', pours: null, water: null): (
            SuggestionChange.keep,
            SuggestionReason.nothingToRead,
            Confidence.low,
          ),
        };
    test('every reading and speed', () {
      for (final MapEntry(:key, :value) in table.entries) {
        final (taste, speed, :pours, :water) = key;
        row('${taste?.name ?? 'none'} / $speed'
            '${pours == null ? '' : ' / $pours pours'}'
            '${water == null ? '' : ' / water $water'}', () {
          // water 250 g -> 1:16.7 (usual); the "weak ratio" rows use 300 g.
          final s = suggest([
            trial(
              water: water ?? 250,
              timeS: times[speed],
              pours: pours,
              taste: taste,
            ),
          ], flowCtx());
          expect((s.change, s.reason, s.confidence), value);
        });
      }
    });

    test('the time edges: band ends are on time', () {
      for (final (time, speed) in [
        (149, Speed.fast),
        (150, Speed.onTime),
        (210, Speed.onTime),
        (211, Speed.slow),
      ]) {
        expect(suggest([trial(timeS: time)], flowCtx()).speed, speed);
      }
      expect(suggest([trial()], flowCtx()).speed, isNull);
    });
  });

  group('T3 pre-rules', () {
    test('a good cup is kept even with the temperature out of band', () {
      final s = suggest([
        trial(tempC: 98, taste: CupTaste.good),
      ], flowCtx(roast: 'dark'));
      expect(
        (s.change, s.reason),
        (SuggestionChange.keep, SuggestionReason.goodCup),
      );
      expect(s.confidence, Confidence.medium);
    });

    // roast, temperature -> new temperature (null = the rule does not fire).
    final temps = <(String, int), int?>{
      ('light', 85): 94,
      ('light', 89): 94,
      ('light', 90): null, // min - 2: still inside
      ('mediumLight', 85): 92,
      ('mediumLight', 98): null, // max + 1: still inside
      ('mediumLight', 99): 96,
      ('medium', 96): null,
      ('medium', 97): 94,
      ('dark', 98): 89,
    };
    test('temperature per roast, with the slack', () {
      for (final MapEntry(:key, :value) in temps.entries) {
        row('${key.$1} roast at ${key.$2} °C', () {
          final s = suggest([
            trial(tempC: key.$2, taste: CupTaste.sour, timeS: 180),
          ], flowCtx(roast: key.$1));
          if (value == null) {
            expect(s.reason, isNot(SuggestionReason.temperature));
          } else {
            expect(s.reason, SuggestionReason.temperature);
            expect(
              s.change,
              value > key.$2
                  ? SuggestionChange.hotter
                  : SuggestionChange.cooler,
            );
            expect((s.from, s.to), (key.$2, value));
            expect(s.confidence, Confidence.low);
          }
        });
      }
    });

    test('the temperature comes before the refractometer', () {
      final s = suggestNext([
        trial(tempC: 80, beverage: 220, tds: 0.9),
      ], flowCtx(roast: 'light'))!;
      expect(s.extraction, lessThan(18));
      expect(s.reason, SuggestionReason.temperature);
    });

    test('a blend of mixed roasts (no roast key) skips the temperature', () {
      final s = suggest([
        trial(tempC: 98, taste: CupTaste.sour, timeS: 180),
      ], flowCtx());
      expect(s.reason, SuggestionReason.sour);
    });

    test('extraction below or above the usual range moves the grind', () {
      final low = suggest([
        trial(tds: 1.25, beverage: 212, taste: CupTaste.bitter),
      ], flowCtx(scale: comandante));
      expect(
        (low.change, low.reason, low.confidence),
        (
          SuggestionChange.grindFiner,
          SuggestionReason.extractionLow,
          Confidence.high,
        ),
      );
      final high = suggest([
        trial(tds: 1.5, beverage: 300, taste: CupTaste.sour),
      ], flowCtx());
      expect(
        (high.change, high.reason, high.confidence),
        (
          SuggestionChange.grindCoarser,
          SuggestionReason.extractionHigh,
          Confidence.high,
        ),
      );
    });

    test('strength outside 1.15-1.45 % changes the ratio, not the grind', () {
      final weak = suggest(
        [trial(tds: 1.1, beverage: 270)], // EY 19.8 %
        flowCtx(),
      );
      expect(
        (weak.change, weak.reason, weak.confidence, weak.from, weak.to),
        (
          SuggestionChange.stronger,
          SuggestionReason.strength,
          Confidence.high,
          250,
          235,
        ),
      );
      expect(weak.personalStrength, isFalse);
    });

    test('with 4 rated trials the best cups set the strength target', () {
      final history = [
        trial(id: 'a', tds: 1.3, beverage: 250, overall: 8, timeS: 180),
        trial(id: 'b', tds: 1.3, beverage: 250, overall: 8, timeS: 180),
        trial(id: 'c', tds: 1.3, beverage: 250, overall: 6, timeS: 180),
        // 1.20 is inside the generic 1.15-1.45 but under the personal band.
        trial(id: 'd', tds: 1.2, beverage: 250, overall: 5, timeS: 180),
      ];
      final s = suggest(history, flowCtx());
      expect(
        (s.change, s.reason),
        (SuggestionChange.stronger, SuggestionReason.strength),
      );
      expect(s.personalStrength, isTrue);
      // Only 3 rated: the generic band applies and 1.20 is fine.
      final generic = suggest(history.skip(1).toList(), flowCtx());
      expect(generic.reason, isNot(SuggestionReason.strength));
    });
  });

  group('T4 immersion', () {
    // Frenchpress band 240-540 s, step 30. reading, time -> change, to.
    final table =
        <(CupTaste?, int?), (SuggestionChange, SuggestionReason, num?)>{
          (CupTaste.sour, 240): (
            SuggestionChange.steepLonger,
            SuggestionReason.steepLonger,
            270,
          ),
          (CupTaste.weak, 530): (
            SuggestionChange.steepLonger,
            SuggestionReason.steepLonger,
            540, // clamped to the band end
          ),
          (CupTaste.sour, 540): (
            SuggestionChange.grindFiner,
            SuggestionReason.steepFiner,
            null,
          ),
          (CupTaste.sour, null): (
            SuggestionChange.grindFiner,
            SuggestionReason.steepFiner,
            null,
          ),
          (CupTaste.bitter, 300): (
            SuggestionChange.steepShorter,
            SuggestionReason.steepShorter,
            270,
          ),
          (CupTaste.flat, 250): (
            SuggestionChange.steepShorter,
            SuggestionReason.steepShorter,
            240, // clamped to the band start
          ),
          (CupTaste.bitter, 240): (
            SuggestionChange.weaker,
            SuggestionReason.steepWeaker,
            null,
          ),
          (CupTaste.bitter, null): (
            SuggestionChange.weaker,
            SuggestionReason.steepWeaker,
            null,
          ),
        };
    test('steep time per reading and band', () {
      for (final MapEntry(:key, :value) in table.entries) {
        row('${key.$1!.name} at ${key.$2 ?? 'no time'} s', () {
          final s = suggest([
            trial(dose: 30, water: 500, taste: key.$1, timeS: key.$2),
          ], steepCtx(frenchPress));
          expect(
            (s.change, s.reason, s.confidence),
            (value.$1, value.$2, Confidence.medium),
          );
          if (value.$3 != null) {
            expect(s.to, value.$3);
            expect(s.from, key.$2);
          }
        });
      }
    });

    test('nothing read: keep, low', () {
      final s = suggest([
        trial(dose: 30, water: 500, timeS: 300),
      ], steepCtx(frenchPress));
      expect(
        (s.change, s.reason, s.confidence),
        (SuggestionChange.keep, SuggestionReason.nothingToRead, Confidence.low),
      );
    });

    test('the steep band never moves with your best cups', () {
      final history = [
        for (final (i, t) in [260, 270, 280, 400].indexed)
          trial(
            id: 'b$i',
            dose: 30,
            water: 500,
            timeS: t,
            overall: i < 2 ? 9 : 5,
          ),
      ];
      final target = timeTarget(history, steepCtx(frenchPress))!;
      expect(target.personal, isFalse);
      expect(target.band, frenchPress.timeS);
    });
  });

  group('T5 grind', () {
    test('the taste step follows the scale', () {
      expect(comandante.tasteStep, 2); // 41 positions
      expect(zp6.tasteStep, closeTo(0.2, 1e-9)); // 91 positions
      expect(ode2.tasteStep, 1); // 11 positions
    });

    // R24 (ADR-0063): the step is the clicks nearest to 45 microns.
    test('with microns the taste step is about 45 of them', () {
      for (final (microns, clicks) in [
        (8.0, 6),
        (20.0, 2),
        (16.0, 3),
        (12.5, 4),
        (23.3, 2),
        (15.0, 3),
        (31.0, 1),
        (120.0, 1), // never less than one click
      ]) {
        final scale = GrinderScale(
          name: 'g',
          min: 0,
          max: 150,
          step: 1,
          clickMicrons: microns,
        );
        expect(scale.tasteStep, clicks, reason: '$microns um');
      }
    });

    const jUltra = GrinderScale(
      name: '1Zpresso J-Ultra',
      min: 0,
      max: 450,
      step: 1,
      clickMicrons: 8,
      notation: (clicksPerNumber: 10, clicksPerTurn: 100),
    );

    test('a fine-clicked grinder moves 6 clicks, 12 with a personal slope', () {
      final one = suggest([
        trial(grind: 88, timeS: 120, taste: CupTaste.sour),
      ], flowCtx(scale: jUltra));
      expect((one.from, one.to, one.clicks), (88, 82, 6));
      expect(one.bigStep, isFalse);

      // 5 s per click from the user's brews: 60 s short asks for two steps.
      final two = suggest([
        trial(id: 'a', grind: 100, timeS: 60),
        trial(id: 'b', grind: 94, timeS: 90),
        trial(id: 'c', grind: 82, timeS: 150),
        trial(id: 'd', grind: 88, timeS: 120, taste: CupTaste.sour),
      ], flowCtx(scale: jUltra));
      expect((two.from, two.to, two.clicks), (88, 76, 12));
      expect(two.bigStep, isTrue);
      expect(two.secondsPerClick, closeTo(5, 1e-9));
    });

    test('a scale but no dial value: the clicks to turn, no values', () {
      for (final (scale, clicks) in [(jUltra, 6), (comandante, 2)]) {
        final s = suggest([
          trial(timeS: 120, taste: CupTaste.sour),
        ], flowCtx(scale: scale));
        expect((s.clicks, s.from, s.to), (clicks, null, null));
      }
    });

    // Spec section 9: higher number = finer.
    const reversed = GrinderScale(
      name: 'Reversed',
      min: 0,
      max: 40,
      step: 1,
      reversed: true,
    );

    test('a reversed dial: finer raises the value and stops at max', () {
      final s = suggest([
        trial(grind: 24, timeS: 120, taste: CupTaste.sour),
      ], flowCtx(scale: reversed));
      expect(s.change, SuggestionChange.grindFiner);
      expect((s.from, s.to, s.clicks), (24, 26, 2));

      final end = suggest([
        trial(grind: 40, timeS: 120, taste: CupTaste.sour),
      ], flowCtx(scale: reversed));
      expect(end.change, SuggestionChange.grindFiner);
      expect(
        (end.scaleEnd, end.to, end.confidence),
        (true, 40, Confidence.low),
      );
    });

    test('a reversed dial uses the slope only when its direction fits', () {
      List<DialInTrial> history(List<(double, int)> others) => [
        for (final (i, (grind, time)) in others.indexed)
          trial(id: '$i', grind: grind, timeS: time),
        trial(id: 'last', grind: 24, timeS: 120, taste: CupTaste.sour),
      ];
      // Higher = finer = longer: 10 s per click.
      final fits = suggest(
        history([(20, 80), (22, 100), (26, 140)]),
        flowCtx(scale: reversed),
      );
      expect((fits.to, fits.clicks, fits.bigStep), (28, 4, true));
      expect(fits.secondsPerClick, closeTo(10, 1e-9));
      // The other sign contradicts this dial: the plain step.
      final wrong = suggest(
        history([(20, 160), (22, 140), (26, 100)]),
        flowCtx(scale: reversed),
      );
      expect((wrong.to, wrong.clicks, wrong.secondsPerClick), (26, 2, null));
    });

    test('no scale: words only, no numbers', () {
      final s = suggest([
        trial(grind: 26, taste: CupTaste.sour, timeS: 120),
      ], flowCtx());
      expect(s.change, SuggestionChange.grindFiner);
      expect((s.clicks, s.from, s.to), (null, null, null));
    });

    test('the end of the scale stays a grind change at low confidence', () {
      final s = suggest([
        trial(grind: 0, taste: CupTaste.sour, timeS: 120),
      ], flowCtx(scale: comandante));
      expect(s.change, SuggestionChange.grindFiner);
      expect(s.scaleEnd, isTrue);
      expect(s.confidence, Confidence.low);
      expect(s.to, 0);
    });

    test('a slope that disagrees with the taste is ignored', () {
      // More dial units = longer time here, so reaching the target time from
      // 160 s would need a coarser grind: it contradicts "sour -> finer".
      final history = [
        trial(id: 'a', grind: 20, timeS: 100),
        trial(id: 'b', grind: 24, timeS: 120),
        trial(id: 'c', grind: 28, timeS: 140),
        trial(id: 'd', grind: 32, timeS: 160, taste: CupTaste.sour),
      ];
      final s = suggest(history, flowCtx(scale: comandante));
      expect(s.change, SuggestionChange.grindFiner);
      expect((s.from, s.to, s.clicks), (32, 30, 2));
      expect(s.bigStep, isFalse);
      expect(s.secondsPerClick, isNull);
    });

    test('no taste: one step, even when a personal slope is available', () {
      // Longer times at finer settings (-5 s per unit) and a 2:20 cup against
      // 2:30-3:30: the slope alone would ask for 2 steps; without a taste
      // only the time is read, so it is the plain step.
      final history = [
        trial(id: 'a', grind: 36, timeS: 100),
        trial(id: 'b', grind: 32, timeS: 115),
        trial(id: 'c', grind: 30, timeS: 125),
        trial(id: 'd', grind: 28, timeS: 140),
      ];
      final s = suggest(history, flowCtx(scale: comandante));
      expect(s.reason, SuggestionReason.timeFast);
      expect((s.from, s.to, s.clicks), (28, 26, 2));
      expect(s.bigStep, isFalse);
      expect(s.secondsPerClick, isNull);
    });

    test('trialOf reads the grind, time and pours of a brew', () async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final repo = BrewsRepository(
        db,
        DepletionService(LotsRepository(db), db, autoArchive: () => false),
      );
      Future<DialInTrial> read(String id) async =>
          trialOf((await repo.watch(id).first)!);

      final clicks = await fx.brew(
        null,
        15,
        water: 250,
        grindClicks: 24,
        grindSetting: '99',
        totalTimeMs: 130400,
        pours: [const PourInterval(0, 20000), const PourInterval(40000)],
      );
      final comma = await fx.brew(null, 15, grindSetting: '4,5');
      final words = await fx.brew(null, 15, grindSetting: 'medium-fine');

      final a = await read(clicks);
      expect(
        (a.grind, a.timeS, a.pours, a.doseG, a.waterG),
        (24.0, 130, 2, 15.0, 250.0),
      );
      final b = await read(comma);
      expect((b.grind, b.timeS, b.pours), (4.5, null, null));
      expect((await read(words)).grind, isNull);

      // A typed "6" on a dial with a notation is not 6 clicks.
      final kUltra = await fx.grinder(
        clickMin: 0,
        clickMax: 150,
        clickStep: 1,
        clicksPerNumber: 10,
        dialReversed: true,
      );
      final typed = await fx.brew(
        null,
        15,
        grinderId: kUltra,
        grindSetting: '6',
      );
      expect((await read(typed)).grind, isNull);

      final scale = scaleOf((await repo.watch(typed).first)!.grinder)!;
      expect(scale.reversed, isTrue);
      expect(scale.notation, (clicksPerNumber: 10, clicksPerTurn: null));
    });
  });

  group('T6 guards and notes', () {
    test('"weaker" at 1:20 changes the grind instead, with a note', () {
      final s = suggest([
        trial(water: 300, taste: CupTaste.bitter, timeS: 180, grind: 24),
      ], flowCtx(scale: comandante));
      expect(s.reason, SuggestionReason.bitterStrength);
      expect(s.change, SuggestionChange.grindCoarser);
      expect(s.ratioEdge, isTrue);
      expect(s.confidence, Confidence.medium);
    });

    test('a missing water amount moves the grind at low confidence', () {
      final s = suggest([
        trial(water: null, taste: CupTaste.bitter, timeS: 180),
      ], flowCtx());
      expect(s.change, SuggestionChange.grindCoarser);
      expect(s.confidence, Confidence.low);
    });

    test('fewer pours only for a method that has a pour range', () {
      final slowBitter = trial(taste: CupTaste.bitter, timeS: 240, pours: 8);
      expect(
        suggest([slowBitter], flowCtx()).change,
        SuggestionChange.fewerPours,
      );
      const noPours = MethodTuning(
        refDoseG: 15,
        timeS: (min: 150, max: 210),
        ratio: (min: 15, max: 17),
      );
      final s = suggest([slowBitter], flowCtx(tuning: noPours));
      expect(
        (s.change, s.reason),
        (SuggestionChange.grindCoarser, SuggestionReason.bitterSlow),
      );
    });

    test('the hard-water note: only bitter or flat cups, above 100 mg/L', () {
      double? note(CupTaste taste, double hco3) => suggest([
        trial(taste: taste, timeS: 180, bicarbonate: hco3),
      ], flowCtx()).hardWaterMgL;
      expect(note(CupTaste.bitter, 250), 250);
      expect(note(CupTaste.flat, 250), 250);
      expect(note(CupTaste.sour, 250), isNull);
      expect(note(CupTaste.good, 250), isNull);
      expect(note(CupTaste.bitter, 100), isNull);
    });
  });

  group('T7 targets', () {
    DialInContext ctx() => flowCtx(roast: 'light', scale: comandante);

    test('under 4 rated trials the general band applies', () {
      final t = timeTarget([
        trial(id: 'a', timeS: 230, overall: 8),
        trial(id: 'b', timeS: 240, overall: 8),
        trial(id: 'c', timeS: 190, overall: 6),
      ], ctx())!;
      expect((t.personal, t.band), (false, (min: 150, max: 210)));
    });

    test('4 rated trials: the best cups at the same dose set the band', () {
      final t = timeTarget([
        trial(id: 'a', timeS: 230, overall: 8),
        trial(id: 'b', timeS: 240, overall: 8),
        trial(id: 'c', timeS: 190, overall: 6),
        trial(id: 'd', timeS: 170, overall: 5),
      ], ctx())!;
      expect((t.personal, t.band), (true, (min: 220, max: 250)));
    });

    test('best cups without a time cannot set a band', () {
      final t = timeTarget([
        trial(id: 'a', overall: 8),
        trial(id: 'b', overall: 8),
        trial(id: 'c', timeS: 190, overall: 6),
        trial(id: 'd', timeS: 170, overall: 5),
      ], ctx())!;
      expect(t.personal, isFalse);
    });

    // dose -> band: 6 s per gram from 15 g, shift capped at +-10 g.
    final doses = <double, ({int min, int max})>{
      15: (min: 150, max: 210),
      18: (min: 168, max: 228),
      25: (min: 210, max: 270),
      40: (min: 210, max: 270),
      5: (min: 90, max: 150),
    };
    test('general band per dose', () {
      for (final MapEntry(:key, :value) in doses.entries) {
        row('general band at $key g', () {
          expect(timeTarget([trial(dose: key)], flowCtx())!.band, value);
        });
      }
    });

    test('chemex shifts by its own seconds per gram', () {
      final t = timeTarget([
        trial(dose: 45, water: 750),
      ], flowCtx(tuning: chemex))!;
      expect(t.band, (min: 280, max: 370));
    });
  });

  group('T8 prototype cases', () {
    final cases = <String, _Case>{
      '1 sour and fast on a light roast': _Case(
        flowCtx(roast: 'light', scale: comandante),
        [
          trial(
            tempC: 96,
            grind: 26,
            timeS: 130,
            overall: 5,
            scores: {acidity: 8, sweetness: 3},
            flavors: {'sour'},
          ),
        ],
        SuggestionChange.grindFiner,
        Confidence.high,
        from: 26,
        to: 24,
        clicks: 2,
      ),
      '2 bitter, slow, 6 pours': _Case(
        flowCtx(roast: 'medium', scale: ode2),
        [
          trial(
            grind: 4,
            timeS: 250,
            overall: 4,
            flavors: {'bitter'},
            pours: 6,
          ),
        ],
        SuggestionChange.fewerPours,
        Confidence.low,
        from: 6,
        to: 5,
      ),
      '3 bitter, slow, 3 pours': _Case(
        flowCtx(roast: 'medium', scale: ode2),
        [
          trial(
            grind: 4,
            timeS: 250,
            overall: 4,
            flavors: {'bitter'},
            pours: 3,
          ),
        ],
        SuggestionChange.grindCoarser,
        Confidence.medium,
        from: 4,
        to: 5,
        clicks: 1,
      ),
      '4 custom flow-through, bitter, more water': _Case(
        flowCtx(tuning: customFlow, roast: 'medium'),
        [
          trial(
            dose: 20,
            water: 300,
            timeS: 230,
            overall: 5,
            flavors: {'bitter'},
          ),
        ],
        SuggestionChange.weaker,
        Confidence.medium,
        from: 300,
        to: 320,
      ),
      '5 custom flow-through, bitter and fast': _Case(
        flowCtx(tuning: customFlow, roast: 'light'),
        [
          trial(tempC: 95, timeS: 120, overall: 4, flavors: {'ashy'}),
        ],
        SuggestionChange.pourGently,
        Confidence.low,
      ),
      '6 chemex, watery': _Case(
        flowCtx(tuning: chemex, roast: 'light', scale: comandante),
        [
          trial(
            dose: 30,
            water: 540,
            tempC: 96,
            grind: 30,
            timeS: 290,
            overall: 4,
            scores: {body: 2, sweetness: 3},
          ),
        ],
        SuggestionChange.stronger,
        Confidence.medium,
        from: 540,
        to: 510,
      ),
      '7 dark roast, water too hot': _Case(
        flowCtx(roast: 'dark', scale: comandante),
        [trial(tempC: 98, grind: 22, timeS: 180, overall: 5)],
        SuggestionChange.cooler,
        Confidence.low,
        from: 98,
        to: 89,
      ),
      '8 flat and slow on ZP6': _Case(
        flowCtx(roast: 'light', scale: zp6),
        [
          trial(
            tempC: 95,
            grind: 4.8,
            timeS: 225,
            overall: 5,
            scores: {acidity: 3, aroma: 3, sweetness: 5},
          ),
        ],
        SuggestionChange.grindCoarser,
        Confidence.low,
        from: 4.8,
        to: 5.0,
      ),
      '9 batch-size dose, nothing to read': _Case(
        flowCtx(tuning: customFlow, roast: 'medium'),
        [trial(dose: 60, water: 1000, timeS: 220)],
        SuggestionChange.keep,
        Confidence.low,
        reason: SuggestionReason.nothingToRead,
      ),
      '10 french press, sour': _Case(
        steepCtx(frenchPress),
        [
          trial(
            dose: 30,
            water: 500,
            tempC: 94,
            timeS: 240,
            overall: 5,
            flavors: {'sour'},
          ),
        ],
        SuggestionChange.steepLonger,
        Confidence.medium,
        from: 240,
        to: 270,
      ),
      '11 custom immersion, bitter': _Case(
        steepCtx(customSteep, scale: comandante),
        [
          trial(
            dose: 18,
            water: 300,
            grind: 28,
            timeS: 240,
            overall: 4,
            flavors: {'bitter'},
          ),
        ],
        SuggestionChange.steepShorter,
        Confidence.medium,
        from: 240,
        to: 210,
      ),
      '12 aeropress, liked': _Case(
        steepCtx(aeropress),
        [trial(water: 220, tempC: 95, timeS: 120, overall: 8)],
        SuggestionChange.keep,
        Confidence.medium,
        reason: SuggestionReason.goodCup,
      ),
      '13 low extraction from the refractometer': _Case(
        flowCtx(roast: 'light', scale: comandante),
        [
          trial(
            tempC: 96,
            grind: 24,
            timeS: 180,
            overall: 6,
            tds: 1.25,
            beverage: 212,
          ),
        ],
        SuggestionChange.grindFiner,
        Confidence.high,
        from: 24,
        to: 22,
      ),
      '14 right extraction, too strong': _Case(
        flowCtx(roast: 'light', scale: comandante),
        [
          trial(
            dose: 16,
            water: 240,
            tempC: 96,
            grind: 24,
            timeS: 180,
            overall: 6,
            tds: 1.55,
            beverage: 205,
          ),
        ],
        SuggestionChange.weaker,
        Confidence.high,
        from: 240,
        to: 256,
      ),
      '15 hard water': _Case(
        flowCtx(roast: 'medium', scale: comandante),
        [
          trial(
            grind: 24,
            timeS: 190,
            overall: 5,
            flavors: {'bitter'},
            bicarbonate: 250,
          ),
        ],
        SuggestionChange.weaker,
        Confidence.medium,
        from: 250,
        to: 265,
        check: (s) => expect(s.hardWaterMgL, 250),
      ),
      '16 personal band and slope': _Case(
        flowCtx(roast: 'light', scale: comandante),
        [
          trial(id: 'a', tempC: 95, grind: 24, timeS: 230, overall: 8),
          trial(id: 'b', tempC: 95, grind: 24, timeS: 240, overall: 8),
          trial(id: 'c', tempC: 95, grind: 27, timeS: 190, overall: 6),
          trial(
            id: 'd',
            tempC: 95,
            grind: 28,
            timeS: 170,
            overall: 5,
            scores: {acidity: 8, sweetness: 3},
            flavors: {'sour'},
          ),
        ],
        SuggestionChange.grindFiner,
        Confidence.high,
        from: 28,
        to: 24,
        clicks: 4,
        check: (s) {
          expect(s.bigStep, isTrue);
          expect(s.secondsPerClick, closeTo(16, 0.5));
          expect(s.target!.personal, isTrue);
          expect(s.target!.band, (min: 220, max: 250));
        },
      ),
      '17 four rated trials, newest unrated and untasted: time only': _Case(
        flowCtx(roast: 'light', scale: comandante),
        [
          trial(id: 'z', tempC: 95, grind: 25, timeS: 200, overall: 5),
          trial(id: 'a', tempC: 95, grind: 24, timeS: 230, overall: 8),
          trial(id: 'b', tempC: 95, grind: 24, timeS: 240, overall: 8),
          trial(id: 'c', tempC: 95, grind: 27, timeS: 190, overall: 6),
          trial(id: 'd', tempC: 95, grind: 28, timeS: 170),
        ],
        SuggestionChange.grindFiner,
        Confidence.low,
        reason: SuggestionReason.timeFast,
        from: 28,
        to: 26,
        clicks: 2,
        check: (s) {
          expect(s.bigStep, isFalse);
          expect(s.secondsPerClick, isNull);
        },
      ),
    };
    test('every prototype case', () {
      for (final MapEntry(:key, :value) in cases.entries) {
        row(key, () {
          final s = suggest(value.trials, value.ctx);
          expect(s.change, value.change);
          expect(s.confidence, value.confidence);
          if (value.reason != null) expect(s.reason, value.reason);
          expect(s.brewId, value.trials.last.brewId);
          if (value.from != null) expect(s.from, closeTo(value.from!, 1e-9));
          if (value.to != null) expect(s.to, closeTo(value.to!, 1e-9));
          if (value.clicks != null) expect(s.clicks, value.clicks);
          value.check?.call(s);
        });
      }
    });
  });

  group('T9 applySuggestion', () {
    BrewValues values({
      double dose = 15,
      double? water = 250,
      double? beverage,
      int? temp = 93,
      double? clicks,
      String? setting,
    }) => BrewValues(
      doseGrams: dose,
      waterGrams: water,
      beverageGrams: beverage,
      waterTempC: temp,
      grindClicks: clicks,
      grindSetting: setting,
    );

    List<Object?> fields(BrewValues v) => [
      v.doseGrams,
      v.waterGrams,
      v.beverageGrams,
      v.waterTempC,
      v.grinderId,
      v.grindSetting,
      v.grindClicks,
      v.grindRpm,
    ];

    test('clicks: the dial value becomes the suggested one', () {
      final s = suggest([
        trial(grind: 26, taste: CupTaste.sour, timeS: 120),
      ], flowCtx(scale: comandante));
      final out = applySuggestion(values(clicks: 26), s, RatioBasis.water);
      expect(out.grindClicks, 24);
      // Clicks and the text next to them move together.
      final both = applySuggestion(
        values(clicks: 26, setting: '26'),
        s,
        RatioBasis.water,
      );
      expect((both.grindClicks, both.grindSetting), (24, '24'));
      expect(out.waterGrams, 250);
      expect(out.waterTempC, 93);
    });

    test('a text grind setting keeps its decimal separator', () {
      for (final (text, expected) in [('4,8', '4,6'), ('4.8', '4.6')]) {
        final s = suggest([
          trial(
            grind: double.parse(text.replaceAll(',', '.')),
            taste: CupTaste.sour,
            timeS: 120,
          ),
        ], flowCtx(scale: zp6));
        final out = applySuggestion(values(setting: text), s, RatioBasis.water);
        expect(out.grindSetting, expected);
        expect(out.grindClicks, isNull);
      }
    });

    test('the ratio change writes the basis field', () {
      final water = suggest([
        trial(dose: 20, water: 300, taste: CupTaste.bitter, timeS: 180),
      ], flowCtx());
      final a = applySuggestion(
        values(dose: 20, water: 300, beverage: 250),
        water,
        RatioBasis.water,
      );
      expect((a.waterGrams, a.beverageGrams), (320, 250));

      final cup = suggest([
        trial(
          dose: 20,
          water: null,
          beverage: 300,
          taste: CupTaste.bitter,
          timeS: 180,
        ),
      ], flowCtx(basis: RatioBasis.beverage));
      final b = applySuggestion(
        values(dose: 20, water: 400, beverage: 300),
        cup,
        RatioBasis.beverage,
      );
      expect((b.beverageGrams, b.waterGrams), (320, 400));
    });

    test('the temperature change writes the temperature', () {
      final s = suggest([
        trial(tempC: 98, timeS: 180, overall: 5),
      ], flowCtx(roast: 'dark'));
      expect(
        applySuggestion(values(temp: 98), s, RatioBasis.water).waterTempC,
        89,
      );
    });

    test('changes that are not form values leave the values alone', () {
      final cases = <String, Suggestion>{
        'keep': suggest([trial(overall: 8)], flowCtx()),
        'pour gently': suggest([
          trial(taste: CupTaste.bitter, timeS: 120),
        ], flowCtx()),
        'steep longer': suggest([
          trial(taste: CupTaste.sour, timeS: 300),
        ], steepCtx(frenchPress)),
        'grind without a scale': suggest([
          trial(taste: CupTaste.sour, timeS: 120, grind: 26),
        ], flowCtx()),
      };
      final before = values(clicks: 26, setting: '26');
      for (final MapEntry(:key, :value) in cases.entries) {
        expect(
          fields(applySuggestion(before, value, RatioBasis.water)),
          fields(before),
          reason: key,
        );
      }
    });
  });
}

class _Case {
  _Case(
    this.ctx,
    this.trials,
    this.change,
    this.confidence, {
    this.reason,
    this.from,
    this.to,
    this.clicks,
    this.check,
  });

  final DialInContext ctx;
  final List<DialInTrial> trials;
  final SuggestionChange change;
  final Confidence confidence;
  final SuggestionReason? reason;
  final num? from;
  final num? to;
  final int? clicks;
  final void Function(Suggestion)? check;
}
