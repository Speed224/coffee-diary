import 'package:coffee_diary/core/equipment/grind_scale.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  group('GrindScale', () {
    const clicks = GrindScale(min: 0, max: 40, step: 1);

    test('steps counts the positions', () {
      expect(clicks.steps, 40);
      expect(const GrindScale(min: 1, max: 3, step: 0.1).steps, 20);
    });

    test('snap rounds to a position and clamps', () {
      expect(clicks.snap(12.4), 12);
      expect(clicks.snap(-3), 0);
      expect(clicks.snap(99), 40);
      const fine = GrindScale(min: 0, max: 10, step: 0.25);
      expect(fine.snap(3.1), 3.0);
      expect(fine.snap(3.2), 3.25);
      const tenth = GrindScale(min: 0, max: 10, step: 0.1);
      expect(tenth.snap(0.30000000000000004), 0.3);
    });

    test('including widens only for a value outside', () {
      expect(clicks.including(null), same(clicks));
      expect(clicks.including(20), same(clicks));
      final wide = clicks.including(55);
      expect((wide.min, wide.max, wide.step), (0, 55, 1));
      final off = const GrindScale(min: 0, max: 10, step: 1).including(12.3);
      expect((off.min, off.max), (0, 13));
      final low = const GrindScale(min: 2, max: 10, step: 0.5).including(1.2);
      expect((low.min, low.max, low.step), (1, 10, 0.5));
    });
  });

  group('checkGrinderScales', () {
    test('nothing, full clicks and full rpm pass', () {
      checkGrinderScales();
      checkGrinderScales(clickMin: 0, clickMax: 40, clickStep: 1);
      checkGrinderScales(clickMin: 0, clickMax: 10, clickStep: 0.1);
      checkGrinderScales(rpmMin: 400, rpmMax: 1200);
      checkGrinderScales(
        clickMin: 0,
        clickMax: 40,
        clickStep: 1,
        rpmMin: 10,
        rpmMax: 5000,
      );
    });

    test('a partial set is an ArgumentError', () {
      expect(
        () => checkGrinderScales(clickMin: 0, clickMax: 40),
        throwsArgumentError,
      );
      expect(() => checkGrinderScales(clickStep: 1), throwsArgumentError);
      expect(() => checkGrinderScales(rpmMin: 100), throwsArgumentError);
      expect(() => checkGrinderScales(rpmMax: 100), throwsArgumentError);
    });

    test('step must be one of the offered steps', () {
      expect(
        () => checkGrinderScales(clickMin: 0, clickMax: 10, clickStep: 0.3),
        throwsArgumentError,
      );
    });

    test('limits and order are RangeErrors', () {
      expect(
        () => checkGrinderScales(clickMin: -1, clickMax: 10, clickStep: 1),
        throwsRangeError,
      );
      expect(
        () => checkGrinderScales(clickMin: 0, clickMax: 1000, clickStep: 1),
        throwsRangeError,
      );
      expect(
        () => checkGrinderScales(clickMin: 5, clickMax: 5, clickStep: 1),
        throwsRangeError,
      );
      expect(
        () => checkGrinderScales(clickMin: 6, clickMax: 5, clickStep: 1),
        throwsRangeError,
      );
      expect(
        () => checkGrinderScales(rpmMin: 5, rpmMax: 100),
        throwsRangeError,
      );
      expect(
        () => checkGrinderScales(rpmMin: 100, rpmMax: 5010),
        throwsRangeError,
      );
      expect(
        () => checkGrinderScales(rpmMin: 200, rpmMax: 200),
        throwsRangeError,
      );
    });

    test('decimals, whole steps, step count and rpm multiples', () {
      expect(
        () => checkGrinderScales(clickMin: 0.123, clickMax: 10, clickStep: 1),
        throwsArgumentError,
      );
      expect(
        () => checkGrinderScales(clickMin: 0, clickMax: 10.5, clickStep: 1),
        throwsArgumentError,
      );
      expect(
        () => checkGrinderScales(clickMin: 0, clickMax: 300, clickStep: 0.1),
        throwsArgumentError,
      );
      expect(
        () => checkGrinderScales(rpmMin: 105, rpmMax: 1200),
        throwsArgumentError,
      );
      expect(
        () => checkGrinderScales(
          clickMin: double.nan,
          clickMax: 10,
          clickStep: 1,
        ),
        throwsArgumentError,
      );
    });
  });

  test('Grinder.clickScale and rpmScale', () async {
    final db = createTestDb();
    final f = Fixtures(db);
    final id = await f.grinder(
      clickMin: 0,
      clickMax: 30,
      clickStep: 0.5,
      rpmMin: 400,
      rpmMax: 1200,
    );
    final bare = await f.grinder();
    final all = await db.select(db.grinders).get();
    final g = all.firstWhere((g) => g.id == id);
    expect(g.clickScale!.steps, 60);
    expect(g.rpmScale!.steps, 80);
    expect(g.rpmScale!.step, rpmStep);
    final b = all.firstWhere((g) => g.id == bare);
    expect(b.clickScale, isNull);
    expect(b.rpmScale, isNull);
  });
}
