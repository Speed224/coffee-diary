import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:coffee_diary/core/sync/sync_plan.dart';
import 'package:flutter_test/flutter_test.dart';

/// The sync rules (spec §4.3 with owner answer Q1), table-driven on plain
/// strings: the planner never sees a database.
void main() {
  const src = 'src';
  const target = 'waters';
  String k(String id) => syncLocalId(src, target, id);

  UpstreamRecord<String> up(
    String id,
    String content, {
    String? name,
    bool refsMissing = false,
  }) => UpstreamRecord(
    recordId: id,
    row: id,
    content: content,
    nameKey: name ?? id,
    refsMissing: refsMissing,
  );

  KnownRecord linked(String baseline, {bool gone = false}) => KnownRecord(
    state: SyncState.linked,
    baseline: baseline,
    goneUpstream: gone,
  );

  SyncTargetPlan<String> plan({
    List<UpstreamRecord<String>> upstream = const [],
    Map<String, KnownRecord> records = const {},
    Map<String, String> rows = const {},
    Set<String> used = const {},
    Set<String> taken = const {},
    bool complete = true,
  }) => planTarget(
    sourceId: src,
    targetKey: target,
    upstream: upstream,
    records: records,
    rows: {
      for (final e in rows.entries)
        e.key: LocalRow(content: e.value, nameKey: e.key),
    },
    used: used,
    takenNameKeys: taken,
    complete: complete,
  );

  // One line per rule of §4.3: situation -> inserts, updates, record states,
  // report.
  final cases =
      <
        ({
          String name,
          SyncTargetPlan<String> Function() run,
          List<String> inserts,
          List<String> updates,
          Map<String, SyncState> states,
          Map<SyncOutcome, int> counts,
        })
      >[
        (
          name: '1 id or name taken: skipped',
          run: () => plan(
            upstream: [
              up('a', 'A'),
              up('b', 'B', name: 'mine'),
            ],
            rows: {k('a'): 'x'},
            taken: {'mine'},
          ),
          inserts: [],
          updates: [],
          states: {},
          counts: {SyncOutcome.skippedTaken: 2},
        ),
        (
          name: '2 referenced row missing: skipped',
          run: () => plan(upstream: [up('r', 'R', refsMissing: true)]),
          inserts: [],
          updates: [],
          states: {},
          counts: {SyncOutcome.skippedMissingMethod: 1},
        ),
        (
          name: '3 new: added (a second record with the same name is skipped)',
          run: () => plan(
            upstream: [
              up('a', 'A', name: 'n'),
              up('b', 'B', name: 'n'),
            ],
          ),
          inserts: ['a'],
          updates: [],
          states: {'a': SyncState.linked},
          counts: {SyncOutcome.added: 1, SyncOutcome.skippedTaken: 1},
        ),
        (
          name: '4 released: never touched or re-added',
          run: () => plan(
            upstream: [up('a', 'A2')],
            records: {'a': const KnownRecord(state: SyncState.released)},
          ),
          inserts: [],
          updates: [],
          states: {},
          counts: {},
        ),
        (
          name: '5 row deleted: released, not re-added',
          run: () =>
              plan(upstream: [up('a', 'A2')], records: {'a': linked('A')}),
          inserts: [],
          updates: [],
          states: {'a': SyncState.released},
          counts: {},
        ),
        (
          name: '6 edited, upstream changed: released, kept',
          run: () => plan(
            upstream: [up('a', 'A2')],
            records: {'a': linked('A')},
            rows: {k('a'): 'mine'},
          ),
          inserts: [],
          updates: [],
          states: {'a': SyncState.released},
          counts: {SyncOutcome.keptEdited: 1},
        ),
        (
          name: '6 edited, upstream same: released silently',
          run: () => plan(
            upstream: [up('a', 'A')],
            records: {'a': linked('A')},
            rows: {k('a'): 'mine'},
          ),
          inserts: [],
          updates: [],
          states: {'a': SyncState.released},
          counts: {},
        ),
        (
          name: '7 used, upstream same: stays linked (Q1)',
          run: () => plan(
            upstream: [up('a', 'A')],
            records: {'a': linked('A')},
            rows: {k('a'): 'A'},
            used: {k('a')},
          ),
          inserts: [],
          updates: [],
          states: {},
          counts: {},
        ),
        (
          name: '7 back upstream: goneUpstream cleared',
          run: () => plan(
            upstream: [up('a', 'A')],
            records: {'a': linked('A', gone: true)},
            rows: {k('a'): 'A'},
          ),
          inserts: [],
          updates: [],
          states: {'a': SyncState.linked},
          counts: {},
        ),
        (
          name: '8 used, upstream changed: released, row untouched (Q1)',
          run: () => plan(
            upstream: [up('a', 'A2')],
            records: {'a': linked('A')},
            rows: {k('a'): 'A'},
            used: {k('a')},
          ),
          inserts: [],
          updates: [],
          states: {'a': SyncState.released},
          counts: {SyncOutcome.keptUsed: 1},
        ),
        (
          name: '9 untouched, unused, changed: updated',
          run: () => plan(
            upstream: [up('a', 'A2')],
            records: {'a': linked('A')},
            rows: {k('a'): 'A'},
          ),
          inserts: [],
          updates: ['a'],
          states: {'a': SyncState.linked},
          counts: {SyncOutcome.updated: 1},
        ),
        (
          name: 'missing upstream, complete: gone (used too), deleted released',
          run: () => plan(
            records: {'a': linked('A'), 'b': linked('B'), 'c': linked('C')},
            rows: {k('a'): 'A', k('b'): 'B'},
            used: {k('b')},
          ),
          inserts: [],
          updates: [],
          states: {
            'a': SyncState.linked,
            'b': SyncState.linked,
            'c': SyncState.released,
          },
          counts: {SyncOutcome.goneUpstream: 2},
        ),
        (
          name: 'missing upstream, incomplete: nothing',
          run: () => plan(
            records: {'a': linked('A')},
            rows: {k('a'): 'A'},
            complete: false,
          ),
          inserts: [],
          updates: [],
          states: {},
          counts: {},
        ),
      ];

  for (final c in cases) {
    test(c.name, () {
      final p = c.run();
      expect([for (final r in p.inserts) r.recordId], c.inserts);
      expect([for (final r in p.updates) r.recordId], c.updates);
      expect({for (final w in p.records) w.recordId: w.state}, c.states);
      expect(p.counts, c.counts);
    });
  }

  test('a gone record is marked once, not reported again', () {
    final p = plan(
      records: {'a': linked('A', gone: true)},
      rows: {k('a'): 'A'},
    );
    expect(p.records, isEmpty);
    expect(p.counts, isEmpty);
  });

  test('second run after an add is a no-op', () {
    final first = plan(upstream: [up('a', 'A')]);
    final w = first.records.single;
    final second = plan(
      upstream: [up('a', 'A')],
      records: {'a': KnownRecord(state: w.state, baseline: w.baseline)},
      rows: {k('a'): 'A'},
      taken: {'a'},
    );
    expect(second.inserts, isEmpty);
    expect(second.updates, isEmpty);
    expect(second.records, isEmpty);
  });
}
