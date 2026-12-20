import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/built_ins.dart' as ids;
import '../db/repository_exceptions.dart';
import '../utils/ids.dart';
import '../utils/text.dart';
import 'brew_field.dart';
import 'brew_method_config.dart';
import 'brew_style.dart';
import 'built_in_method.dart';
import 'equipment_order.dart';
import 'method_icon.dart';

/// Form values of a method (immutable); normalized by the repository.
class MethodDraft {
  /// Creates a draft.
  const MethodDraft({
    this.name,
    required this.icon,
    required this.fields,
    required this.ratioBasis,
    this.style,
    this.keepBrewStyle,
  });

  /// Starts from a stored method.
  factory MethodDraft.of(BrewMethod m) => MethodDraft(
    name: m.name,
    icon: m.methodIcon,
    fields: m.fields,
    ratioBasis: m.ratioBasis,
    style: m.style,
  );

  /// Defaults of a new custom method (P7).
  static const MethodDraft initial = MethodDraft(
    icon: MethodIcon.cup,
    fields: {
      BrewField.dose,
      BrewField.water,
      BrewField.temperature,
      BrewField.grinder,
      BrewField.grindSetting,
    },
    ratioBasis: RatioBasis.water,
  );

  /// Name of a custom method; ignored for built-ins.
  final String? name;

  /// The icon: a library icon or one emoji (ADR-0048).
  final MethodIconValue icon;

  /// The shown fields; the dose is added on save.
  final Set<BrewField> fields;

  /// Preferred ratio basis; normalized on save.
  final RatioBasis ratioBasis;

  /// The suggestion family; null = no suggestions.
  final BrewStyle? style;

  /// The stored style text kept when [style] is null (an unknown value of a
  /// newer app stays until the user touches the chips).
  final String? keepBrewStyle;
}

/// Reads and writes brew methods, built-in and custom (ADR-0011).
class MethodsRepository {
  /// Creates a repository; [now] is injectable for tests.
  MethodsRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  /// Deterministic id of a built-in method: `method:<key>`.
  static String builtInId(BuiltInMethod m) => ids.builtInId('method', m.name);

  /// Inserts every built-in method that is missing (idempotent), at the end
  /// of the user's order in [BuiltInMethod] order (0, 1, ... on a new device).
  Future<void> seedBuiltIns() => _db.transaction(() async {
    final t = _db.brewMethods;
    final stored = {
      for (final r in await (_db.selectOnly(t)..addColumns([t.id])).get())
        r.read(t.id),
    };
    final missing = [
      for (final m in BuiltInMethod.values)
        if (!stored.contains(builtInId(m))) m,
    ];
    if (missing.isEmpty) return;
    final next = await nextSortOrder(_db, t, t.sortOrder);
    await _db.batch((batch) {
      batch.insertAll(t, [
        for (final (i, m) in missing.indexed)
          BrewMethodsCompanion.insert(
            id: builtInId(m),
            builtInKey: Value(m.name),
            icon: m.icon.name,
            fields: m.fields,
            ratioBasis: m.ratioBasis,
            brewStyle: Value(m.style?.name),
            sortOrder: Value(next + i),
            createdAt: ids.builtInTimestamp,
            updatedAt: ids.builtInTimestamp,
          ),
      ], mode: InsertMode.insertOrIgnore);
    });
  });

  /// Streams every method, hidden included (unsorted).
  Stream<List<BrewMethod>> watchAll() => _db.select(_db.brewMethods).watch();

  /// Streams one method, or null when it does not exist.
  Stream<BrewMethod?> watch(String id) => (_db.select(
    _db.brewMethods,
  )..where((t) => t.id.equals(id))).watchSingleOrNull();

  Set<BrewField> _fields(MethodDraft d) => {
    ...d.fields,
    ...BrewField.alwaysOnFields,
  };

  /// Adds a custom method at the end of the user's order and returns its id.
  /// The name is required.
  Future<String> create(MethodDraft draft) async {
    final name = requireName(draft.name);
    final fields = _fields(draft);
    final now = _now().toUtc();
    final id = newId();
    await _db.transaction(() async {
      final t = _db.brewMethods;
      final next = await nextSortOrder(_db, t, t.sortOrder);
      await _db
          .into(_db.brewMethods)
          .insert(
            BrewMethodsCompanion.insert(
              id: id,
              name: Value(name),
              icon: draft.icon.stored,
              fields: fields,
              ratioBasis: effectiveRatioBasis(fields, draft.ratioBasis),
              brewStyle: Value(draft.style?.name ?? draft.keepBrewStyle),
              sortOrder: Value(next),
              createdAt: now,
              updatedAt: now,
            ),
          );
    });
    return id;
  }

  /// Puts [ids] first, in this order; the other methods follow in their
  /// current order. Only moved rows change (and bump `updatedAt`).
  Future<void> reorder(List<String> ids) => _db.transaction(() async {
    final all = await _db.select(_db.brewMethods).get();
    final current = [
      for (final m in all..sort(compareMethods))
        (id: m.id, sortOrder: m.sortOrder),
    ];
    final now = _now().toUtc();
    for (final MapEntry(key: id, value: order) in reorderedPositions(
      ids,
      current,
    ).entries) {
      await (_db.update(_db.brewMethods)..where((t) => t.id.equals(id))).write(
        BrewMethodsCompanion(sortOrder: Value(order), updatedAt: Value(now)),
      );
    }
  });

  /// The method [id]; throws [NotFoundException] when it does not exist.
  Future<BrewMethod> _get(String id) async =>
      await (_db.select(
        _db.brewMethods,
      )..where((t) => t.id.equals(id))).getSingleOrNull() ??
      (throw const NotFoundException());

  /// Updates a method. For a built-in the name is ignored and stays null.
  Future<void> update(String id, MethodDraft draft) => _db.transaction(
    () async {
      final method = await _get(id);
      final name = method.isBuiltIn ? null : requireName(draft.name);
      final fields = _fields(draft);
      await (_db.update(_db.brewMethods)..where((t) => t.id.equals(id))).write(
        BrewMethodsCompanion(
          name: Value(name),
          icon: Value(draft.icon.stored),
          fields: Value(fields),
          ratioBasis: Value(effectiveRatioBasis(fields, draft.ratioBasis)),
          brewStyle: Value(draft.style?.name ?? draft.keepBrewStyle),
          updatedAt: Value(_now().toUtc()),
        ),
      );
    },
  );

  /// Hides ([archived] true) or shows a method.
  Future<void> setArchived(String id, bool archived) =>
      (_db.update(_db.brewMethods)..where((t) => t.id.equals(id))).write(
        BrewMethodsCompanion(
          archived: Value(archived),
          updatedAt: Value(_now().toUtc()),
        ),
      );

  /// Restores a built-in method's defaults, keeping [BrewMethod.archived].
  Future<void> resetBuiltIn(String id) => _db.transaction(() async {
    final key = (await _get(id)).builtInKey;
    final builtIn = BuiltInMethod.values.asNameMap()[key];
    if (builtIn == null) throw ArgumentError.value(id, 'id', 'not a built-in');
    await (_db.update(_db.brewMethods)..where((t) => t.id.equals(id))).write(
      BrewMethodsCompanion(
        icon: Value(builtIn.icon.name),
        fields: Value(builtIn.fields),
        ratioBasis: Value(builtIn.ratioBasis),
        brewStyle: Value(builtIn.style?.name),
        updatedAt: Value(_now().toUtc()),
      ),
    );
  });

  /// Deletes a custom method and its recipes.
  ///
  /// Throws [ArgumentError] for a built-in and [InUseException] when in use.
  Future<void> delete(String id) => _db.transaction(() async {
    final method = await _get(id);
    if (method.isBuiltIn) {
      throw ArgumentError.value(id, 'id', 'built-in methods cannot be deleted');
    }
    if (await _inUse(id)) throw const InUseException();
    await (_db.delete(_db.brewMethods)..where((t) => t.id.equals(id))).go();
  });

  Future<bool> _inUse(String id) async {
    final brew =
        await (_db.select(_db.brews)
              ..where((t) => t.methodId.equals(id))
              ..limit(1))
            .get();
    return brew.isNotEmpty;
  }
}
