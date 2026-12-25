import '../brew/recipe_plan.dart';
import '../catalog/catalog_kind.dart';
import '../equipment/brew_field.dart';
import '../equipment/built_in_method.dart';

// The kinds of records online sync can write (ADR-0043). Behaviour is data:
// a new kind of synced record is one [SyncTarget] entry, no engine change.

/// A table column that references a synced row: "used" = any row of
/// [tableKey] whose [column] points at it.
class SyncUse {
  /// Creates the description.
  const SyncUse(
    this.tableKey,
    this.column, {
    this.ignoreLinkedOfSameSource = false,
  });

  /// The `ExportTable.key` of the referencing table, e.g. `brews`.
  final String tableKey;

  /// The JSON key of the referencing column, e.g. `waterId`.
  final String column;

  /// References from rows that are themselves linked to the same source do
  /// not count (a synced method used only by its synced recipes is unused).
  final bool ignoreLinkedOfSameSource;
}

/// A kind of record sync can write (ADR-0043).
class SyncTarget {
  /// Creates a target.
  const SyncTarget({
    required this.key,
    required this.tableKey,
    required this.schemaVersion,
    required this.fields,
    required this.required,
    required this.nameFields,
    required this.uses,
    this.fixed = const {},
    this.refs = const {},
    this.ordered = false,
    this.recordCheck,
    this.upgrade,
  });

  /// The dataset `target`: `waters`, `catalog.variety`, ...
  final String key;

  /// The `ExportTable.key` of the table the rows go to.
  final String tableKey;

  /// The highest record schema this app reads.
  final int schemaVersion;

  /// The JSON keys a record may carry besides `id` (the backup's names).
  final List<String> fields;

  /// The keys every record must carry.
  final Set<String> required;

  /// The fields whose values make the "same name" key, e.g. `methodId|name`.
  final List<String> nameFields;

  /// Where rows of this target are referenced ("used").
  final List<SyncUse> uses;

  /// Values every synced row gets, e.g. `{'kind': 'variety'}`.
  final Map<String, Object?> fixed;

  /// Record field to the target key it may reference (same source).
  final Map<String, String> refs;

  /// The table has `sortOrder` and `archived`: new rows go last.
  final bool ordered;

  /// Rules on the raw record that the table's row check cannot see (enum
  /// names stored as free text). Throws [ArgumentError].
  final void Function(Map<String, Object?> record)? recordCheck;

  /// Converts a record of an older dataset schema to the current shape,
  /// applied to each record before field validation. Throws
  /// [FormatException] for a record it cannot convert.
  final Map<String, Object?> Function(
    Map<String, Object?> record,
    int schemaVersion,
  )?
  upgrade;
}

/// The `catalog.<kind>` target key of [kind].
String catalogTargetKey(CatalogKind kind) => 'catalog.${kind.name}';

/// The prefix of built-in method ids in recipe records (`method:v60`).
const String builtInMethodPrefix = 'method:';

void _checkMethodRecord(Map<String, Object?> record) {
  // Icons are cosmetic (ADR-0048): any text is kept, an unknown name or a bad
  // emoji falls back when shown, and the normalizer cleans emoji values.
  final icon = record['icon'];
  if (icon is! String || icon.isEmpty) {
    throw ArgumentError.value(icon, 'icon', 'not a method icon');
  }
  final fields = record['fields'];
  final names = BrewField.values.asNameMap();
  if (fields is! List ||
      fields.any((f) => f is! String || !names.containsKey(f))) {
    throw ArgumentError.value(fields, 'fields', 'not brew fields');
  }
  // An unknown style is kept and reads as none (ADR-0061).
  final style = record['brewStyle'];
  if (style != null && (style is! String || style.isEmpty)) {
    throw ArgumentError.value(style, 'brewStyle', 'not a brew style');
  }
}

void _checkRecipeRecord(Map<String, Object?> record) {
  final method = record['methodId'];
  if (method is String && method.startsWith(builtInMethodPrefix)) {
    final key = method.substring(builtInMethodPrefix.length);
    if (!BuiltInMethod.values.asNameMap().containsKey(key)) {
      throw ArgumentError.value(method, 'methodId', 'not a built-in method');
    }
  }
}

/// Schema 2 recipe records carry `bloomPourGrams` and `pourGrams`; they become
/// `steps` (ADR-0049). Later schemas are read as they are, so the legacy
/// keys are refused there as unknown fields.
Map<String, Object?> _upgradeRecipeRecord(
  Map<String, Object?> record,
  int schemaVersion,
) => schemaVersion <= 2 ? upgradeLegacyRecipeJson(record) : record;

/// Every target, in apply order (methods before the recipes that use them).
final List<SyncTarget> syncTargets = [
  const SyncTarget(
    key: 'waters',
    tableKey: 'waters',
    schemaVersion: 1,
    fields: [
      'name',
      'brand',
      'kind',
      'tdsMgL',
      'calciumMgL',
      'magnesiumMgL',
      'bicarbonateMgL',
      'ph',
      'conductivityUsCm',
      'sodiumMgL',
      'potassiumMgL',
      'chlorideMgL',
      'sulfateMgL',
      'nitrateMgL',
      'notes',
    ],
    required: {'name'},
    nameFields: ['name'],
    uses: [SyncUse('brews', 'waterId')],
    ordered: true,
  ),
  const SyncTarget(
    key: 'grinders',
    tableKey: 'grinders',
    // 3 (ADR-0063): optional click calibration and `dialReversed`; older
    // records have none (null, false).
    schemaVersion: 3,
    fields: [
      'name',
      'notes',
      'clickMin',
      'clickMax',
      'clickStep',
      'rpmMin',
      'rpmMax',
      'burrType',
      'burrSizeMm',
      'clickMicrons',
      'clicksPerNumber',
      'clicksPerTurn',
      'dialReversed',
    ],
    required: {'name'},
    nameFields: ['name'],
    uses: [
      SyncUse('brews', 'grinderId'),
      SyncUse('recipes', 'grinderId'),
      SyncUse('maintenanceItems', 'grinderId'),
    ],
    ordered: true,
  ),
  const SyncTarget(
    key: 'methods',
    tableKey: 'brewMethods',
    // 2 (ADR-0061): optional `brewStyle`; schema 1 records have none (null).
    schemaVersion: 2,
    fields: ['name', 'icon', 'fields', 'ratioBasis', 'brewStyle'],
    required: {'name', 'icon', 'fields', 'ratioBasis'},
    nameFields: ['name'],
    uses: [
      SyncUse('brews', 'methodId'),
      SyncUse('recipes', 'methodId', ignoreLinkedOfSameSource: true),
    ],
    fixed: {'builtInKey': null},
    ordered: true,
    recordCheck: _checkMethodRecord,
  ),
  const SyncTarget(
    key: 'recipes',
    tableKey: 'recipes',
    // 2 (ADR-0047): the pour plan, bloomPourGrams and pourGrams.
    // 3 (ADR-0049): `steps` replaces both; schema 2 records are converted.
    schemaVersion: 3,
    fields: [
      'methodId',
      'name',
      'doseGrams',
      'waterGrams',
      'beverageGrams',
      'waterTempC',
      'grindSetting',
      'notes',
      'steps',
    ],
    required: {'methodId', 'name', 'doseGrams'},
    nameFields: ['methodId', 'name'],
    uses: [SyncUse('brews', 'recipeId')],
    refs: {'methodId': 'methods'},
    recordCheck: _checkRecipeRecord,
    upgrade: _upgradeRecipeRecord,
  ),
  for (final kind in CatalogKind.values)
    SyncTarget(
      key: catalogTargetKey(kind),
      tableKey: 'catalogItems',
      schemaVersion: 1,
      fields: const ['label'],
      required: const {'label'},
      nameFields: const ['label'],
      uses: const [
        SyncUse('coffeeCatalogItems', 'itemId'),
        SyncUse('coffeeOriginItems', 'itemId'),
        SyncUse('ratingFlavorTags', 'itemId'),
      ],
      fixed: {'kind': kind.name, 'builtInKey': null},
    ),
];

/// The target with [key], or null for a key this app does not know.
SyncTarget? syncTargetOrNull(String key) {
  for (final t in syncTargets) {
    if (t.key == key) return t;
  }
  return null;
}

/// The target with [key]; throws [ArgumentError] for an unknown key.
SyncTarget syncTargetOf(String key) =>
    syncTargetOrNull(key) ??
    (throw ArgumentError.value(key, 'key', 'unknown sync target'));

/// The keys of every target.
Set<String> get allSyncTargetKeys => {for (final t in syncTargets) t.key};
