import 'package:coffee_diary/core/db/built_ins.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  test('the nine built-in methods are seeded on a fresh database', () async {
    final db = createTestDb();
    final rows = await db.select(db.brewMethods).get();
    expect(rows, hasLength(9));
    expect(rows.map((r) => r.id), contains('method:v60'));
    expect(rows.every((r) => r.createdAt == builtInTimestamp), isTrue);
  });

  test('foreign keys are enforced (lot needs an existing coffee)', () async {
    final db = createTestDb();
    await expectLater(Fixtures(db).lot('missing-coffee'), throwsA(anything));
  });
}
