import '../brew/recipe_plan.dart';
import '../db/app_database.dart';
import '../db/built_ins.dart';
import '../db/legacy_preset_waters.dart';
import '../equipment/built_in_method.dart';
import '../equipment/equipment_order.dart';

/// A decoded `data.json` object.
typedef JsonMap = Map<String, Object?>;

/// `exportSteps[v]` turns a data.json map of version v into version v + 1
/// (ADR-0020). Missing arrays mean "empty" in every version, so steps whose
/// schema change only added tables are the identity. Every `schemaVersion`
/// bump adds an entry here and a fixture test.
final Map<int, JsonMap Function(JsonMap)> exportSteps = {
  1: _same,
  2: _same,
  3: _v3To4,
  4: _same,
  5: _same, // v6 added coffees.photoPath: a v5 row has none (null)
  6: _same, // v7 added the brews_brewed_at index only (M8)
  7: _same, // v8 added grinder scales and brews/recipes grindClicks, grindRpm (null in v7)
  8: _v8To9,
  9: _same, // v10 added waters and brews.waterId (none in v9)
  // v11 added waters.conductivityUsCm (null in v10); presets are not added
  // to old files (ADR-0040).
  10: _same,
  11: _same, // v12 added coffees.altitudeMinM/MaxM (null in v11, ADR-0042)
  12: _v12To13,
  13: _v13To14,
  14: _v14To15,
  15: _v15To16,
  16: _v16To17,
  17: _same, // v18 added coffees.labelColor (null in v17 = Automatic, ADR-0052)
  18: _same, // v19 added lotWithdrawals (a v18 file has none, ADR-0054)
  19: _same, // v20 added lots.openedDate (absent = null, ADR-0055)
  // v21: coffees.favorite (false in v20), brews.tdsPercent, grinders.burrType/
  // burrSizeMm (null), maintenanceItems (none); ADR-0058.
  20: _v20To21,
  // v22: brews.lotId -> brewLots (one row, grams = dose, position 0); ADR-0059.
  21: _v21To22,
  // v23: brewMethods.brewStyle (built-ins get their default), brews.quickTaste
  // (absent = null); ADR-0061.
  22: _v22To23,
  // v24: grinders.clickMicrons/clicksPerNumber/clicksPerTurn (absent = null)
  // and dialReversed (false in v23); ADR-0063.
  23: _v23To24,
};

JsonMap _same(JsonMap json) => json;

/// v20 → v21 (ADR-0058): every coffee gets `favorite: false`; the other new
/// columns are absent = null and `maintenanceItems` is absent = no rows.
JsonMap _v20To21(JsonMap json) {
  final coffees = json['coffees'];
  if (coffees is! List) return json;
  return {
    ...json,
    'coffees': [
      for (final c in coffees)
        if (c is Map && !c.containsKey('favorite'))
          {...c.cast<String, Object?>(), 'favorite': false}
        else
          c,
    ],
  };
}

/// v23 → v24 (ADR-0063): every grinder gets `dialReversed: false`; the click
/// calibration columns are absent = null.
JsonMap _v23To24(JsonMap json) {
  final grinders = json['grinders'];
  if (grinders is! List) return json;
  return {
    ...json,
    'grinders': [
      for (final g in grinders)
        if (g is Map && !g.containsKey('dialReversed'))
          {...g.cast<String, Object?>(), 'dialReversed': false}
        else
          g,
    ],
  };
}

/// v22 → v23 (ADR-0061): a built-in method row without `brewStyle` gets the
/// built-in's default style, like the DB step `from22To23` (so merging an old
/// file never clears it); `quickTaste` absent = null.
JsonMap _v22To23(JsonMap json) {
  final methods = json['brewMethods'];
  if (methods is! List) return json;
  final styles = {
    for (final b in BuiltInMethod.values)
      if (b.style != null) b.name: b.style!.name,
  };
  JsonMap withStyle(Object? m) {
    if (m is! Map) return {};
    final row = m.cast<String, Object?>();
    final style = styles[row['builtInKey']];
    return !row.containsKey('brewStyle') && style != null
        ? {...row, 'brewStyle': style}
        : row;
  }

  return {
    ...json,
    'brewMethods': [for (final m in methods) m is Map ? withStyle(m) : m],
  };
}

/// v21 → v22: brew parts (ADR-0059) and coffee origins (ADR-0060), the same
/// two changes as the DB step `from21To22`.
JsonMap _v21To22(JsonMap json) => _coffeeOrigins(_brewParts(json));

/// ADR-0059: each brew's `lotId` becomes one `brewLots` row (grams = the
/// brew's dose, position 0) and the key goes.
JsonMap _brewParts(JsonMap json) {
  final brews = json['brews'];
  if (brews is! List) return json;
  final parts = <Object?>[
    if (json['brewLots'] case final List<Object?> existing) ...existing,
  ];
  final migrated = <Object?>[];
  for (final b in brews) {
    if (b is! Map) {
      migrated.add(b);
      continue;
    }
    final brew = b.cast<String, Object?>();
    if (brew['lotId'] case final String lotId) {
      parts.add({
        'brewId': brew['id'],
        'lotId': lotId,
        'grams': brew['doseGrams'],
        'position': 0,
      });
    }
    migrated.add({
      for (final MapEntry(:key, :value) in brew.entries)
        if (key != 'lotId') key: value,
    });
  }
  return {...json, 'brews': migrated, 'brewLots': parts};
}

/// ADR-0060: every coffee with a region, an altitude or a linked origin,
/// process or variety gets one origin `<coffeeId>:origin` (position 0, no
/// percentage, no species) holding them; those links move from
/// `coffeeCatalogItems` to `coffeeOriginItems`; `region`, `altitudeMinM` and
/// `altitudeMaxM` leave the coffee. The ids are the DB step's.
JsonMap _coffeeOrigins(JsonMap json) {
  final coffees = json['coffees'];
  if (coffees is! List) return json;
  const moved = {'origin', 'process', 'variety'};
  final kindOf = {
    if (json['catalogItems'] case final List<Object?> items)
      for (final i in items)
        if (i is Map) i['id']: i['kind'],
  };
  final links = [
    if (json['coffeeCatalogItems'] case final List<Object?> l) ...l,
  ];
  bool isMoved(Object? link) =>
      link is Map && moved.contains(kindOf[link['itemId']]);
  final originOf = <Object?>{
    for (final l in links)
      if (isMoved(l)) (l! as Map)['coffeeId'],
  };
  final origins = <Object?>[];
  final migrated = <Object?>[];
  for (final c in coffees) {
    if (c is! Map) {
      migrated.add(c);
      continue;
    }
    final coffee = c.cast<String, Object?>();
    if (coffee['region'] != null ||
        coffee['altitudeMinM'] != null ||
        coffee['altitudeMaxM'] != null ||
        originOf.contains(coffee['id'])) {
      origins.add({
        'id': '${coffee['id']}:origin',
        'coffeeId': coffee['id'],
        'position': 0,
        'percent': null,
        'region': coffee['region'],
        'altitudeMinM': coffee['altitudeMinM'],
        'altitudeMaxM': coffee['altitudeMaxM'],
      });
    }
    migrated.add({
      for (final MapEntry(:key, :value) in coffee.entries)
        if (key != 'region' && key != 'altitudeMinM' && key != 'altitudeMaxM')
          key: value,
    });
  }
  return {
    ...json,
    'coffees': migrated,
    'coffeeOrigins': [
      if (json['coffeeOrigins'] case final List<Object?> existing) ...existing,
      ...origins,
    ],
    'coffeeOriginItems': [
      if (json['coffeeOriginItems'] case final List<Object?> existing)
        ...existing,
      for (final l in links)
        if (isMoved(l))
          {
            'originId': '${(l! as Map)['coffeeId']}:origin',
            'itemId': (l as Map)['itemId'],
          },
    ],
    'coffeeCatalogItems': [
      for (final l in links)
        if (!isMoved(l)) l,
    ],
  };
}

/// Mirrors the DB step `from16To17` (ADR-0049): each recipe's
/// `bloomPourGrams` and `pourGrams` become `steps` (stamps unchanged), and so
/// does the content of every recipe baseline in `syncRecords`. A malformed
/// legacy value throws [FormatException] (invalid data).
JsonMap _v16To17(JsonMap json) {
  final recipes = json['recipes'];
  final records = json['syncRecords'];
  return {
    ...json,
    if (recipes is List)
      'recipes': [
        for (final r in recipes)
          if (r is Map)
            upgradeLegacyRecipeJson(r.cast<String, Object?>())
          else
            r,
      ],
    if (records is List)
      'syncRecords': [
        for (final r in records)
          if (r is Map && r['target'] == 'recipes' && r['baseline'] is String)
            {
              ...r.cast<String, Object?>(),
              'baseline': upgradeLegacyRecipeBaseline(r['baseline'] as String),
            }
          else
            r,
      ],
  };
}

/// Mirrors the DB step `from15To16` (ADR-0047): the built-in methods that
/// had no yield by default gain `beverage` (stamps unchanged). Pour grams,
/// the bloom water grams and the recipe plan are absent (none) in v15.
JsonMap _v15To16(JsonMap json) {
  final methods = json['brewMethods'];
  if (methods is! List) return json;
  const keys = AppDatabase.builtInsWithoutYieldV15;
  return {
    ...json,
    'brewMethods': [
      for (final m in methods)
        if (m is Map &&
            keys.contains(m['builtInKey']) &&
            m['fields'] is List &&
            !(m['fields'] as List).contains('beverage'))
          {
            ...m.cast<String, Object?>(),
            'fields': [...m['fields'] as List, 'beverage'],
          }
        else
          m,
    ],
  };
}

/// Mirrors the DB step `from14To15`: every source of a v14 file is listed
/// (`removed: false`).
JsonMap _v14To15(JsonMap json) {
  final sources = json['syncSources'];
  if (sources is! List) return json;
  return {
    ...json,
    'syncSources': [
      for (final s in sources)
        if (s is Map) {...s.cast<String, Object?>(), 'removed': false} else s,
    ],
  };
}

/// Mirrors the DB step `from3To4`: a brew without a method gets the built-in
/// V60, a brew without pour marks gets none.
JsonMap _v3To4(JsonMap json) {
  final brews = json['brews'];
  if (brews is! List) return json;
  return {
    ...json,
    'brews': [
      for (final b in brews)
        if (b is Map)
          {
            ...b.cast<String, Object?>(),
            'methodId': b['methodId'] ?? builtInId('method', 'v60'),
            'pourMarksMs': b['pourMarksMs'] ?? const <int>[],
          }
        else
          b,
    ],
  };
}

/// Mirrors the DB step `from12To13`: each pour mark becomes a pour starting
/// there with an unknown end; the bloom pour end is unknown (ADR-0044).
JsonMap _v12To13(JsonMap json) {
  final brews = json['brews'];
  if (brews is! List) return json;
  return {
    ...json,
    'brews': [
      for (final b in brews)
        if (b is Map)
          {
            for (final MapEntry(:key, :value)
                in b.cast<String, Object?>().entries)
              if (key != 'pourMarksMs') key: value,
            'bloomPourEndMs': null,
            'pours': [
              if (b['pourMarksMs'] case final List<Object?> marks)
                for (final ms in marks) {'startMs': ms, 'endMs': null},
            ],
          }
        else
          b,
    ],
  };
}

/// Mirrors the DB step `from8To9`: methods and grinders get `sortOrder` from
/// the default order of the file's rows (ADR-0038).
JsonMap _v8To9(JsonMap json) {
  List<Map<String, Object?>> rows(String key) => [
    for (final r in json[key] is List ? json[key]! as List : const [])
      if (r is Map) r.cast<String, Object?>(),
  ];
  String? text(Object? v) => v is String ? v : null;
  final methods = rows('brewMethods');
  final grinders = rows('grinders');
  final methodAt = defaultMethodPositions([
    for (final m in methods)
      (
        id: '${m['id']}',
        builtInKey: text(m['builtInKey']),
        name: text(m['name']),
      ),
  ]);
  final grinderAt = defaultGrinderPositions([
    for (final g in grinders) (id: '${g['id']}', name: text(g['name']) ?? ''),
  ]);
  return {
    ...json,
    if (json['brewMethods'] is List)
      'brewMethods': [
        for (final m in methods) {...m, 'sortOrder': methodAt['${m['id']}']},
      ],
    if (json['grinders'] is List)
      'grinders': [
        for (final g in grinders) {...g, 'sortOrder': grinderAt['${g['id']}']},
      ],
  };
}

/// Mirrors the DB step `from13To14` (ADR-0043): drops the preset waters of
/// ADR-0040 that are untouched and used by no brew of the file, so a merge
/// cannot bring them back. Adds no source and no sync records.
JsonMap _v13To14(JsonMap json) {
  final waters = json['waters'];
  if (waters is! List) return json;
  final brews = json['brews'];
  final used = {
    if (brews is List)
      for (final b in brews)
        if (b is Map && b['waterId'] is String) b['waterId'],
  };
  return {
    ...json,
    'waters': [
      for (final w in waters)
        if (w is! Map ||
            used.contains(w['id']) ||
            !isUntouchedLegacyPreset(w.cast<String, Object?>()))
          w,
    ],
  };
}

/// Applies the steps from version [from] up to the current schema version and
/// sets `schemaVersion`; [json] is not modified.
JsonMap migrateExport(JsonMap json, int from) {
  var current = json;
  for (var v = from; v < AppDatabase.latestSchemaVersion; v++) {
    final step = exportSteps[v];
    if (step == null) throw StateError('No export step for version $v');
    current = step(current);
  }
  return {...current, 'schemaVersion': AppDatabase.latestSchemaVersion};
}
