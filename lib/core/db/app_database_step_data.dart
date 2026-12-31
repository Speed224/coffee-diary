part of 'app_database.dart';

/// What the schema steps do to the rows. Each is frozen with the column list of
/// its version.
extension _StepData on AppDatabase {
  /// v13 → v14 (ADR-0043): deletes each preset water of ADR-0040 that is
  /// untouched ([isUntouchedLegacyPreset]) and used by no brew. Kept ones
  /// become ordinary user rows. Raw SQL with the v13 column list.
  Future<void> _dropUntouchedLegacyPresets() async {
    final rows = await customSelect(
      'SELECT w.*, EXISTS (SELECT 1 FROM brews b WHERE b.water_id = w.id) '
      "AS used FROM waters w WHERE w.id LIKE 'water:%'",
    ).get();
    for (final r in rows) {
      if (r.read<bool>('used')) continue;
      final json = <String, Object?>{
        'id': r.read<String>('id'),
        'name': r.read<String>('name'),
        'brand': r.readNullable<String>('brand'),
        'kind': r.read<String>('kind'),
        'notes': r.readNullable<String>('notes'),
        'archived': r.read<bool>('archived'),
        for (final (_, key, column) in legacyWaterColumns)
          key: r.readNullable<double>(column),
      };
      if (!isUntouchedLegacyPreset(json)) continue;
      await customUpdate(
        'DELETE FROM waters WHERE id = ?',
        variables: [Variable.withString(json['id']! as String)],
        updates: {waters},
        updateKind: UpdateKind.delete,
      );
    }
  }

  /// v15 → v16 (ADR-0047): adds the yield to [builtInsWithoutYieldV15] rows
  /// that lack it (its absence there was never the user's choice) and bumps
  /// their `updatedAt`. Raw SQL on the v15 column list.
  Future<void> _addYieldToBuiltIns() async {
    final keys = AppDatabase.builtInsWithoutYieldV15
        .map((k) => "'$k'")
        .join(', ');
    final rows = await customSelect(
      'SELECT id, fields FROM brew_methods WHERE built_in_key IN ($keys)',
    ).get();
    const converter = BrewFieldSetConverter();
    final now = Variable<DateTime>(DateTime.now().toUtc());
    for (final r in rows) {
      final fields = converter.fromSql(r.read<String>('fields'));
      if (!fields.add(BrewField.beverage)) continue;
      await customUpdate(
        'UPDATE brew_methods SET fields = ?, updated_at = ? WHERE id = ?',
        variables: [
          Variable.withString(converter.toSql(fields)),
          now,
          Variable.withString(r.read<String>('id')),
        ],
        updates: {brewMethods},
      );
    }
  }

  /// v16 → v17 (ADR-0049): each recipe's `bloom_pour_grams` and `pour_grams`
  /// become `steps` (grams-only plan). `updated_at` is not bumped: same
  /// content, new shape. Raw SQL on the v16 column list.
  Future<void> _recipePlansToSteps() async {
    final rows = await customSelect(
      'SELECT id, bloom_pour_grams, pour_grams FROM recipes '
      'WHERE bloom_pour_grams IS NOT NULL OR pour_grams IS NOT NULL',
    ).get();
    const converter = RecipeStepsConverter();
    for (final r in rows) {
      final pours = r.readNullable<String>('pour_grams');
      final plan = legacyRecipePlan(
        r.readNullable<double>('bloom_pour_grams'),
        [if (pours != null && pours.isNotEmpty) ..._legacyPours(pours)],
      );
      if (plan.isEmpty) continue;
      await customUpdate(
        'UPDATE recipes SET steps = ? WHERE id = ?',
        variables: [
          Variable.withString(converter.toSql(plan.steps)),
          Variable.withString(r.read<String>('id')),
        ],
        updates: {recipes},
      );
    }
  }

  /// The numbers of a v16 `pour_grams` text (anything else is dropped, as
  /// the old converter did).
  static List<double> _legacyPours(String text) {
    try {
      final decoded = jsonDecode(text);
      return decoded is List
          ? [
              for (final g in decoded)
                if (g is num) g.toDouble(),
            ]
          : const [];
    } on FormatException {
      return const [];
    }
  }

  /// v16 → v17: every recipe baseline of sync gets the new shape, or a
  /// linked recipe would read as edited and be released (ADR-0043).
  Future<void> _upgradeRecipeBaselines() async {
    final rows = await customSelect(
      "SELECT id, baseline FROM sync_records WHERE target = 'recipes' "
      'AND baseline IS NOT NULL',
    ).get();
    for (final r in rows) {
      final old = r.read<String>('baseline');
      String next;
      try {
        next = upgradeLegacyRecipeBaseline(old);
      } on FormatException {
        continue; // a corrupt baseline stays as it is
      }
      if (next == old) continue;
      await customUpdate(
        'UPDATE sync_records SET baseline = ? WHERE id = ?',
        variables: [
          Variable.withString(next),
          Variable.withString(r.read<String>('id')),
        ],
        updates: {syncRecords},
      );
    }
  }

  /// v8 → v9: the user order starts as the order the lists had (ADR-0038).
  Future<void> _seedSortOrders() async {
    Future<void> write(String table, Map<String, int> positions) async {
      for (final MapEntry(key: id, value: order) in positions.entries) {
        await customUpdate(
          'UPDATE $table SET sort_order = ? WHERE id = ?',
          variables: [Variable.withInt(order), Variable.withString(id)],
        );
      }
    }

    final methods = await customSelect(
      'SELECT id, built_in_key, name FROM brew_methods',
    ).get();
    await write(
      'brew_methods',
      defaultMethodPositions([
        for (final r in methods)
          (
            id: r.read<String>('id'),
            builtInKey: r.readNullable<String>('built_in_key'),
            name: r.readNullable<String>('name'),
          ),
      ]),
    );
    final grinders = await customSelect('SELECT id, name FROM grinders').get();
    await write(
      'grinders',
      defaultGrinderPositions([
        for (final r in grinders)
          (id: r.read<String>('id'), name: r.read<String>('name')),
      ]),
    );
  }

  /// v10 → v11 only (ADR-0040, frozen): inserts the [LegacyPresetWater]s
  /// after the existing waters, skipping a preset whose name is taken. The
  /// v13 → v14 step removes the untouched, unused ones again (ADR-0043). Raw
  /// SQL with the v11 column list.
  Future<void> _seedLegacyPresets() async {
    final rows = await customSelect('SELECT name, sort_order FROM waters')
        .get();
    final taken = {for (final r in rows) syncNameKey(r.read<String>('name'))};
    var next = rows.isEmpty
        ? 0
        : rows.map((r) => r.read<int>('sort_order')).reduce(max) + 1;
    final stamp = Variable<DateTime>(builtInTimestamp);
    for (final p in LegacyPresetWater.values) {
      if (!taken.add(syncNameKey(p.label))) continue;
      Variable<double> value(WaterParam param) =>
          Variable<double>(p.analysis[param]);
      final inserted = await customUpdate(
        'INSERT INTO waters (id, created_at, updated_at, name, brand, kind, '
        'tds_mg_l, calcium_mg_l, magnesium_mg_l, bicarbonate_mg_l, ph, '
        'conductivity_us_cm, sodium_mg_l, potassium_mg_l, chloride_mg_l, '
        'sulfate_mg_l, nitrate_mg_l, notes, sort_order, archived) VALUES '
        "(?, ?, ?, ?, NULL, 'bottled', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, "
        '?, 0) ON CONFLICT(id) DO NOTHING',
        variables: [
          Variable.withString(legacyPresetWaterId(p)),
          stamp,
          stamp,
          Variable.withString(p.label),
          value(WaterParam.tds),
          value(WaterParam.calcium),
          value(WaterParam.magnesium),
          value(WaterParam.bicarbonate),
          value(WaterParam.ph),
          value(WaterParam.conductivity),
          value(WaterParam.sodium),
          value(WaterParam.potassium),
          value(WaterParam.chloride),
          value(WaterParam.sulfate),
          value(WaterParam.nitrate),
          Variable.withInt(next),
        ],
        updateKind: UpdateKind.insert,
      );
      // An id already taken inserts nothing: no gap in the order.
      if (inserted > 0) next++;
    }
  }
}
