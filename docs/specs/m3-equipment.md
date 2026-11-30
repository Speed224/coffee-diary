# M3 — Equipment (spec)

Owner: **Arturo** · F3 · Branch `feat/m3-equipment` (off `main` after M2 is merged) · ADR-0007,
ADR-0008, ADR-0010, **ADR-0011** (methods as data), **ADR-0012** (entity scaffold, catalog replace).

Goal: the user manages brew methods (9 localized built-ins and custom ones), grinders and recipes, and
renames or deletes the custom catalog values created in M2. Every method decides, as data, which values
the brew form asks for and which timer phases exist. M4 consumes this unchanged (§7). One list scaffold
and one form scaffold serve every simple entity. Everything is offline and exportable.

## 0. Product decisions (owner delegated until the first final version)
Each item below is a **Coordinator decision — validate at final test**.

| # | Decision |
|---|---|
| P1 | Equipment lives in **Settings**: a section "Equipment" (Brew methods, Grinders, Recipes) and a section "Coffee lists" (one row per catalog kind). There is no new tab. Each row opens a full-screen list. |
| P2 | **Built-in methods** can have their icon, fields and ratio edited, can be hidden and shown, and can be reset to defaults. They cannot be renamed or deleted. |
| P3 | **No manual reordering.** Lists show built-ins in a fixed order, then custom methods A–Z. M4's method picker shows recently used methods first. |
| P4 | **Dose is always recorded** for every method, because stock depends on it. Its chip is shown as on and locked. |
| P5 | **Bloom and pours** are timer phases, switched on per method like fields. "Has bloom" means the bloom chip is on. |
| P6 | The **ratio** is computed from water or from yield, chosen per method. The choice is shown only when both are on. |
| P7 | A new custom method starts with the cup icon, dose + water + temperature + grinder + grind setting, no timer phases, and ratio from water. |
| P8 | Built-in defaults are in the table in §2.3. |
| P9 | **Recipes** store dose, water, yield, temperature, grinder, grind setting and notes. They store no bloom or pour targets (later). On save, values for fields the method does not show are dropped. |
| P10 | Deleting a **custom method** also deletes its recipes, after a confirm that shows the count. A **grinder** used by a recipe cannot be deleted: archive it. (From M4, a method or grinder used by brews cannot be deleted: hide or archive it.) |
| P11 | **Recipes** have no archive. Delete is always allowed. |
| P12 | **Grinders** can be created on the spot from the grinder picker, like catalog values. Grinder names may repeat. |
| P13 | **Coffee lists** show and edit **custom values only**: add, rename, delete. Built-ins are never edited. Labels are unique per kind (case-insensitive, built-in labels included). Deleting a value used by coffees asks for a replacement value, or "Remove from those coffees". |
| P14 | **Units**: grams with up to 1 decimal; temperature in whole °C, 0–100. |

## 1. Dependencies
**None.** Icons come from the bundled Material icon font (`Icons.*`).

## 2. Data — schema v3

### 2.1 Shared DB helpers — `lib/core/db/`
- `built_ins.dart`:
  - `final DateTime builtInTimestamp = DateTime.utc(2026);`
  - `String builtInId(String namespace, String key) => '$namespace:$key';`

  `CatalogRepository.builtInTimestamp` and `builtInId` keep their signatures and delegate to these
  (tests use them).
- `repository_exceptions.dart`:
  - `class InUseException implements Exception { const InUseException(); }`: a referenced row
    cannot be deleted.
  - `class DuplicateNameException implements Exception { const DuplicateNameException(); }`
  - `lib/core/stock/lots_repository.dart`: `StockInUseException extends InUseException` (const ctor
    kept). Its M2 behaviour is unchanged.

### 2.2 Tables — `lib/core/db/tables/`
Every table uses `EntityColumns`. Optional text is trimmed and blank is stored as `null` (`blankToNull`).

| File → class (data class) | Columns | Keys / FKs |
|---|---|---|
| `grinders_table.dart` → `Grinders` (`Grinder`) | `name` text, `notes` text?, `archived` bool (default false). *Changed in F1 (spec f1, ADR-0035): + click/RPM scale columns.* | |
| `brew_methods_table.dart` → `BrewMethods` (`BrewMethod`) | `builtInKey` text? **unique**, `name` text? (custom only), `icon` text (`MethodIcon` name), `fields` text `.map(BrewFieldSetConverter())`, `ratioBasis` textEnum `RatioBasis`, `archived` bool (default false) | |
| `recipes_table.dart` → `Recipes` (`Recipe`) | `methodId`, `name` text, `doseGrams` real, `waterGrams` real?, `beverageGrams` real?, `waterTempC` int?, `grinderId` text?, `grindSetting` text?, `notes` text? | `methodId` → brew_methods **CASCADE**, index `recipes_method`; `grinderId` → grinders **RESTRICT**, index `recipes_grinder` |

`brews` is **not** changed in M3 (M4 owns it, §7).

### 2.3 Equipment domain — `lib/core/equipment/` (Sergio unless marked Dario)
Code that M4's brew feature also needs lives here, as `core/stock` and `core/catalog` do.
- `brew_field.dart`:
  - `enum BrewInput { grams, celsius, grinder, text, timer }`
  - `enum BrewField` with `const BrewField(this.input, {this.min, this.max, this.decimals = 0, this.alwaysOn = false})`.
    Its fields are `input`, `num? min`, `num? max`, `int decimals`, `bool alwaysOn`, and the getter
    `bool get isTimer => input == BrewInput.timer`. The values are the single source of form and
    repository ranges:

    | Value | input | min–max | decimals | alwaysOn |
    |---|---|---|---|---|
    | `dose` | grams | 1–1000 | 1 | **true** |
    | `water` | grams | 1–10000 | 1 | |
    | `beverage` (UI "Yield") | grams | 1–10000 | 1 | |
    | `temperature` | celsius | 0–100 | 0 | |
    | `grinder` | grinder | | | |
    | `grindSetting` | text | | | |
    | `bloom` | timer | | | |
    | `pours` | timer | | | |

  - `enum RatioBasis { water(BrewField.water), beverage(BrewField.beverage); final BrewField field; }`
  - `RatioBasis effectiveRatioBasis(Set<BrewField> fields, RatioBasis preferred)`: returns `preferred`
    if its field is in `fields`, otherwise the other basis if its field is in `fields`, otherwise
    `preferred`.
  - `class BrewFieldSetConverter extends TypeConverter<Set<BrewField>, String> with JsonTypeConverter2<Set<BrewField>, String, List<Object?>>`
    (ADR-0011):
    - SQL form: names joined with `,`, in **enum order**.
    - JSON form: a list of names in enum order.
    - Unknown names are dropped when reading.
  - `extension BrewMethodConfig on BrewMethod`:
    - `bool get isBuiltIn`, `bool get hasBloom`, `bool get hasPours`.
    - `List<BrewField> get valueFields`: the non-timer fields, in enum order.
    - `MethodIcon get methodIcon`.
- `method_icon.dart`: `enum MethodIcon { cup, pourOver, machine, press, siphon, kettle, drop, cold }`
  with `static MethodIcon parse(String? name)`, which falls back to `cup`. It has no Flutter import.
- `built_in_method.dart`: `enum BuiltInMethod` (`icon`, `Set<BrewField> fields`, `RatioBasis ratioBasis`).
  The key is `name`, and the order is the list order. Every set includes `dose` (P8):

  | Key | icon | fields (besides dose) | ratio |
  |---|---|---|---|
  | `v60` | pourOver | water, temperature, grinder, grindSetting, bloom, pours | water |
  | `chemex` | pourOver | water, temperature, grinder, grindSetting, bloom, pours | water |
  | `espresso` | machine | beverage, temperature, grinder, grindSetting | beverage |
  | `aeropress` | press | water, temperature, grinder, grindSetting, bloom | water |
  | `frenchPress` | press | water, temperature, grinder, grindSetting | water |
  | `moka` | kettle | water, grinder, grindSetting | water |
  | `siphon` | siphon | water, temperature, grinder, grindSetting | water |
  | `hoop` | drop | water, temperature, grinder, grindSetting | water |
  | `coldBrew` | cold | water, grinder, grindSetting | water |

- `brew_values.dart`:
  - `class BrewValues` (immutable; reused by M4 brews):
    - Fields: `doseGrams`, `waterGrams`, `beverageGrams` (`double?`), `waterTempC` (`int?`),
      `grinderId`, `grindSetting` (`String?`).
    - `BrewValues only(Set<BrewField> fields)` sets every value whose field is not in `fields` to null.
      `dose` is kept.
    - `num? amountOf(BrewField f)` returns the numeric value of a grams or celsius field. It is the
      **only** switch over `BrewField` values.
  - `BrewValues checkBrewValues(BrewValues v)`: trims `grindSetting` (blank → null) and returns the
    normalized values. It throws `ArgumentError` when `doseGrams` is null or a value is non-finite, and
    `RangeError.value` when a value is outside its field's `min`–`max`. It **rejects** (`ArgumentError`,
    no rounding) a value with more decimals than its field's `decimals` (coordinator decision on review
    #8): forms already enforce them, an app-made export never has more, and M6 import refuses the file.
  - `double? brewRatio(BrewValues v, RatioBasis basis)`: `amountOf(basis.field) / doseGrams`, or null
    when either is missing.
  - `extension RecipeValues on Recipe { BrewValues get values; }`
- `methods_repository.dart`:
  - `class MethodDraft { String? name; MethodIcon icon; Set<BrewField> fields; RatioBasis ratioBasis; }`
    has `static const MethodDraft initial` (P7) and `factory MethodDraft.of(BrewMethod)`.
  - `MethodsRepository(AppDatabase, {now})` has:
    - `static String builtInId(BuiltInMethod m)`, which returns `builtInId('method', m.name)`.
    - `seedBuiltIns()`: one batch of insert-or-ignore, with timestamps at `builtInTimestamp` (ADR-0011).
    - `Stream<List<BrewMethod>> watchAll()` (hidden included, unsorted) and
      `Stream<BrewMethod?> watch(String id)`.
    - `Future<String> create(MethodDraft)`: the name is required and non-blank.
    - `update(String id, MethodDraft)`: for a built-in, `name` is ignored and stays null.
    - `setArchived(String id, bool)`, `resetBuiltIn(String id)` (restores the defaults and keeps
      `archived`; `ArgumentError` for a custom method), and `delete(String id)`:
      - It throws `ArgumentError` for a built-in.
      - A custom method's recipes are cascaded.
      - Write the usage check as one private `_inUse(id)` that returns false in M3. M4 adds the brews
        clause there, and `delete` then throws `InUseException`.
    - Normalization on every write:
      - `fields ∪ {dose}`.
      - `ratioBasis = effectiveRatioBasis(...)`.
      - The name is trimmed.
      - `updatedAt` is bumped.
- `grinders_repository.dart`:
  - `class GrinderDraft { String name; String? notes; }`
  - `GrindersRepository(AppDatabase, {now})` has:
    - `Stream<List<Grinder>> watchAll()`.
    - `Future<Grinder> create(GrinderDraft)`, which uses `insertReturning` so the picker's `onCreate`
      can return the row.
    - `update(String id, GrinderDraft)`, `setArchived(String id, bool)`, and `delete(String id)`, which
      throws `InUseException` when `_inUse(id)` is true (recipes in M3; M4 adds brews).
    - A blank name throws `ArgumentError`.
- `recipes_repository.dart`:
  - `class RecipeDraft { String methodId; String name; BrewValues values; String? notes; }`
  - `RecipesRepository(AppDatabase, {now})` has:
    - `Stream<List<Recipe>> watchAll()`, `Stream<Recipe?> watch(String id)`.
    - `Future<String> create(RecipeDraft)`, `update(String id, RecipeDraft)`, `delete(String id)`.
    - In one transaction, `create` and `update` read the method and store
      `checkBrewValues(draft.values.only(method.fields))` (P9).
    - A blank name throws `ArgumentError`.
- `equipment_providers.dart`:
  - `methodsRepositoryProvider`, `grindersRepositoryProvider`, `recipesRepositoryProvider`.
  - `brewMethodsProvider`, `grindersProvider`, `recipesProvider` (`StreamProvider<List<…>>`, unsorted).
  - `brewMethodProvider`, `grinderProvider`, `recipeProvider` (`StreamProvider.family<…?, String>`).
- `method_labels.dart` (**Dario**). It holds the only switches that map these enums to l10n and icons:
  - `String methodLabel(AppLocalizations, BrewMethod)`: built-ins use `brewMethodName(key)`, with
    `''` falling back to the key; customs use `name`.
  - `List<BrewMethod> sortMethods(List<BrewMethod>, AppLocalizations)`: built-ins in `BuiltInMethod`
    order (unknown keys after them), then customs by lower-cased label.
  - `String brewFieldLabel(AppLocalizations, BrewField)`, through the `brewField` select.
  - `IconData methodIconData(MethodIcon)`: the one exhaustive switch. Suggested icons: cup
    `local_cafe_outlined`, pourOver `filter_alt_outlined`, machine `coffee_maker_outlined`, press
    `compress`, siphon `science_outlined`, kettle `emoji_food_beverage_outlined`, drop
    `water_drop_outlined`, cold `ac_unit`.
  - `String methodIconLabel(AppLocalizations, MethodIcon)`, for semantics and tooltips, through the
    `methodIconName` select.
- `brew_values_format.dart` (**Dario**): `String brewValuesSummary(AppLocalizations, BrewValues, {RatioBasis? basis, String? grinderLabel})`.
  - It joins the non-null parts with ` · `, e.g. `18 g · 36 g · 1:2 · 93 °C · Niche 15`.
  - Grams use `unitGramsDecimal`, the ratio uses `brewRatioValue` (rounded to 1 decimal before
    formatting), and the temperature uses `unitCelsius`.
  - The last part is `grinderLabel` and `grindSetting`, joined with a space. Either one can stand
    alone.
  - M4 diary rows reuse it.

### 2.4 Catalog additions — `lib/core/catalog/catalog_repository.dart` (ADR-0012)
- `Future<void> rename(String id, String label)`:
  - It trims the label; blank → `ArgumentError`.
  - A built-in → `ArgumentError`.
  - Another custom of the same kind with the same label (case-insensitive) → `DuplicateNameException`.
  - It bumps `updatedAt`.
- `Stream<Map<String, int>> watchUsage(CatalogKind kind)`: the number of coffees per item id, from one
  `GROUP BY itemId` query joined on kind.
- `Future<void> deleteCustom(String id)`: a built-in → `ArgumentError`; in use → `InUseException`.
- `Future<void> replace(String id, String? withId)`: custom only, in one transaction.
  - `withId` must be another item of the same kind, else `ArgumentError`.
  - It insert-or-ignores `(coffeeId, withId)` for each linked coffee, deletes the old links and the item,
    and bumps `updatedAt` of the affected coffees.
- `catalog_providers.dart`: `catalogUsageProvider = StreamProvider.family<Map<String, int>, CatalogKind>`.

### 2.5 Database, migration, CI — `lib/core/db/app_database.dart`
- `@DriftDatabase` adds `Grinders`, `BrewMethods`, `Recipes`. `schemaVersion => 3`.
- `stepByStep(from1To2: …, from2To3: (m, schema) async { … })` creates `schema.grinders`,
  `schema.brewMethods`, `schema.recipes` and the indexes `schema.recipesMethod` and `schema.recipesGrinder`.
  It uses the **v3 `schema` argument** only.
- `beforeOpen`: foreign keys on → catalog seed → `MethodsRepository(this).seedBuiltIns()`.
- Run `dart run drift_dev make-migrations`. If the DB does not compile without the new step, remove
  `from2To3` temporarily (Sergio's M2 note). Commit `drift_schema_v3.json`, the steps file and
  `test/drift/app_database/**`. The CI drift step (M2) must pass unchanged.

### 2.6 Export (ADR-0010)
`data.json.schemaVersion` = **3**. New arrays come from drift `toJson(serializer: exportSerializer)`:
- `grinders`: `id, name, notes, archived, createdAt, updatedAt`.
- `brewMethods`: `id, builtInKey, name, icon, fields, ratioBasis, archived, createdAt, updatedAt`.
  Built-ins are included. `fields` is a JSON array of names in enum order.
- `recipes`: `id, methodId, name, doseGrams, waterGrams, beverageGrams, waterTempC, grinderId, grindSetting, notes, createdAt, updatedAt`.

Merge (M6) uses newer `updatedAt` per row. Built-in methods merge by their deterministic ids.

## 3. UI

### 3.1 Shared kit — `lib/core/ui/` (Dario)
- `entity_list_page.dart` (ADR-0012):
  ```dart
  class EntityAction {
    const EntityAction({required this.label, required this.onSelected, this.confirm});
    final String label;
    final Future<void> Function(BuildContext context) onSelected;
    final EntityConfirm? confirm; // title, message?, confirmLabel, destructive
  }
  class EntityRow {
    const EntityRow({required this.id, required this.title, this.subtitle, this.icon,
      required this.onTap, this.actions = const []});
  }
  class EntitySection { const EntitySection({this.title, required this.rows}); }
  class EntityListPage extends ConsumerWidget {
    const EntityListPage({required this.title, required this.sections, // null = loading
      this.failed = false, required this.emptyIcon, required this.emptyTitle, this.emptyMessage,
      this.addLabel, this.onAdd, this.inUseMessage});
  }
  ```
  - The page is a `Scaffold` with an AppBar title and a `ListView` with bottom padding
    `Sizes.fabClearance`.
  - A section shows a `SectionHeader` when it has a title. Empty sections are skipped.
  - Each row is a `ListTile`. The row's `icon` leads; tapping runs `onTap`. A trailing `PopupMenuButton`
    appears only when the row has actions.
  - An action with `confirm` first runs `showConfirmDialog`. Then `onSelected(context)` runs inside
    `try`:
    - `on InUseException` shows a SnackBar with `inUseMessage ?? commonSaveError`.
    - `on Exception` shows `commonSaveError`.
  - When every section is empty, the page shows an `EmptyState`.
  - `failed` shows an `EmptyState` with `commonLoadError`, which closes the M2 L5 gap for these screens.
  - The add action is a `FloatingActionButton.extended` (`heroTag: null`) at
    `handednessProvider.fabLocation`.
- `name_form_page.dart`:
  `NameFormPage({required title, required nameLabel, String? initialName, String? initialNotes, bool withNotes = false, String? Function(String trimmed)? nameError, required Future<void> Function(String name, String? notes) onSave})`.
  - It is a `FormPage` (`guardDiscard: true`) with a required name field (`validationRequired`, then
    `nameError`) and an optional notes field.
  - Grinder and catalog-value forms use it.
- `chips_field.dart`:
  `ChipsField<T>({required String label, required List<T> options, required Set<T> selected, required ValueChanged<Set<T>> onChanged, required String Function(T) labelOf, IconData Function(T)? iconOf, bool multiple = false, bool iconOnly = false, Set<T> locked = const {}, String? helperText})`.
  - The label sits above a `Wrap` of `FilterChip`s (multiple) or `ChoiceChip`s (single).
  - `locked` chips are selected and disabled.
  - `iconOnly` shows the icon with `labelOf` as tooltip and semantics.
  - It is used for the method icon (single, iconOnly), the fields (multi) and the ratio basis (single).
- `choice_sheet.dart`:
  - It adds `IconData Function(T)? iconOf` to both entry points (a leading icon in the tiles).
  - It adds `showPickSheet<T>({context, title, options, labelOf, iconOf, searchable, onCreate})`, which
    returns `({T value})?`. It is the same private sheet with **no current value**: no radio is checked
    and nothing is inserted. It is used for the catalog replace flow, and in M4 to pick a recipe.
- No change to `FormPage`, `PickerField`, `NumberField` or `SettingTile`.

### 3.2 Equipment pickers and value fields — `lib/core/equipment/` (Dario; M4 reuses them)
These pickers show the active items plus the current selection, even when it is archived or hidden.
- `method_field.dart`:
  `MethodField({required String? selectedId, required ValueChanged<String> onChanged})`.
  - It is a `PickerField` labelled `fieldMethod` that opens `showChoiceSheet<BrewMethod>`. The options
    are `sortMethods(active + current)`, with `iconOf` from `methodIconData`.
  - The field is required: the sheet has no "Not set" option.
- `grinder_field.dart`:
  `GrinderField({required String? selectedId, required ValueChanged<String?> onChanged})`.
  - It opens `showChoiceSheet<Grinder?>` with the options `[null, ...active + current]` sorted by name.
  - The sheet uses `searchable: true` and `onCreate: (t) => repo.create(GrinderDraft(name: t))` (P12).
- `brew_values_fields.dart`:
  - `class BrewValuesController extends ChangeNotifier`:
    - Its constructor is `({required String locale, BrewValues initial = const BrewValues()})`.
    - It owns the text controllers and `grinderId`.
    - `BrewValues toValues()` parses with `parseDecimal`.
    - `void load(BrewValues)` formats with `NumberFormat('0.#', locale)` and notifies (this is M4's
      recipe prefill).
  - `BrewValuesFields({required BrewMethod method, required BrewValuesController controller})`:
    - For each `method.valueFields` there is **one** `switch (field.input)`:
      - grams → `NumberField` (label `brewFieldLabel`, `decimals`/`min`/`max` from the field,
        `required: field.alwaysOn`, suffix `unitGramsSuffix`).
      - celsius → `NumberField` (suffix `unitCelsiusSuffix`).
      - grinder → `GrinderField`.
      - text → `TextFormField`.
    - Below the fields it shows `brewRatioLabel(ratio)` when `brewRatio` is computable. The line updates
      as the user types.

### 3.3 Routes — `lib/app/router.dart`
These are all top-level, full-screen routes outside the shell (as in M2):

| Route | Helper | Screen |
|---|---|---|
| `/equipment/methods` | `AppRoutes.methods` | `MethodsScreen` |
| `/equipment/methods/new` | `methodNew` | `MethodFormScreen()` |
| `/equipment/methods/:methodId/edit` | `methodEdit(id)` | `MethodFormScreen(methodId:)` |
| `/equipment/grinders` | `grinders` | `GrindersScreen` |
| `/equipment/grinders/new` | `grinderNew` | `GrinderFormScreen()` |
| `/equipment/grinders/:grinderId/edit` | `grinderEdit(id)` | `GrinderFormScreen(grinderId:)` |
| `/equipment/recipes` | `recipes` | `RecipesScreen` |
| `/equipment/recipes/new` (optional `?methodId=`) | `recipeNew({methodId})` | `RecipeFormScreen(methodId:)` |
| `/equipment/recipes/:recipeId/edit` | `recipeEdit(id)` | `RecipeFormScreen(recipeId:)` |
| `/catalog/:kind` | `catalogValues(kind)` | `CatalogValuesScreen(kind)` |
| `/catalog/:kind/new` | `catalogValueNew(kind)` | `CatalogValueFormScreen(kind)` |
| `/catalog/:kind/:itemId/edit` | `catalogValueEdit(kind, id)` | `CatalogValueFormScreen(kind, itemId:)` |

`:kind` is parsed with `CatalogKind.values.asNameMap()`; an unknown kind redirects to `/settings`.

### 3.4 Screens
Every file stays ≤ 300 lines. Every list is an `EntityListPage`, and every form is a `FormPage` or
`NameFormPage`. On success a form `pop`s, and while it is still loading it shows `Scaffold(appBar: AppBar())`.
- `features/settings/ui/settings_screen.dart`:
  - Add the section `settingsSectionCatalog` after Stock, with one row per `CatalogKind` (loop) titled
    `catalogKindPlural(kind.name)`, which pushes `catalogValues(kind)`.
  - Add the section `settingsSectionEquipment` after Brewing, with the rows `equipmentMethods`,
    `equipmentGrinders` and `equipmentRecipes`.
  - The navigation rows are built from one private const list (icon, title getter, route) and render as
    `ListTile` with a trailing `chevron_right`. Do not write a new kit widget: it has one use.
- `features/equipment/ui/methods_screen.dart`:
  - Sections: active (no title), and hidden (`methodsHidden`). Each set is sorted with `sortMethods`.
  - A row shows `methodIconData` as its icon, `methodLabel` as title and `methodRecipeCount(n)` as
    subtitle (counted from `recipesProvider`). Tapping opens `methodEdit`.
  - Actions:
    - `methodHide` or `methodShow`.
    - Built-in: `methodReset` (confirm `methodResetTitle`).
    - Custom: `commonDelete` (destructive confirm `methodDeleteTitle` + `methodDeleteMessage(recipeCount)`).
  - `inUseMessage: methodInUse`. FAB: `methodAdd` → `methodNew`.
- `features/equipment/ui/method_form_screen.dart` (`FormPage`, `guardDiscard`):
  - Title: `methodNew`, or `methodLabel` when editing.
  - Fields:
    - Name: a `TextFormField`, required, shown for custom methods only.
    - `ChipsField<MethodIcon>` (single, iconOnly), label `methodIcon`.
    - `ChipsField<BrewField>` (multi) over the non-timer fields, label `methodFields`, with `locked: {dose}`
      and helper `methodDoseAlwaysOn`.
    - `ChipsField<BrewField>` (multi) over the timer fields, label `methodTimer`.
    - `ChipsField<RatioBasis>` (single, label `methodRatioBasis`, option labels from `brewFieldLabel(basis.field)`).
      It is shown only when both water and beverage are selected.
  - Chip changes call `FormPageController.markDirty()`.
  - Save → `create` or `update` with a `MethodDraft`.
- `features/equipment/ui/grinders_screen.dart`:
  - Sections: active, and archived (`grindersArchived`). Both are sorted by name, and the subtitle is
    the notes' first line.
  - Actions: `commonArchive` or `commonUnarchive`, and `commonDelete` (destructive confirm
    `grinderDeleteTitle`).
  - `inUseMessage: grinderInUse`. FAB: `grinderAdd`.
- `features/equipment/ui/grinder_form_screen.dart`: `NameFormPage(withNotes: true)`, titled
  `grinderNew` or `grinderEditTitle`.
- `features/equipment/ui/recipes_screen.dart`:
  - One section per method that has recipes, in `sortMethods` order, titled with `methodLabel`. Rows are
    sorted by name.
  - The subtitle is `brewValuesSummary(recipe.values, basis: method.ratioBasis, grinderLabel: …)`.
  - Action: `commonDelete` (confirm `recipeDeleteTitle`). FAB: `recipeAdd` → `recipeNew()`.
- `features/equipment/ui/recipe_form_screen.dart` (`FormPage`, `guardDiscard`):
  - Fields: `MethodField` first (when creating: the `methodId` argument, otherwise the first active
    method in `sortMethods` order), then the name (required), `BrewValuesFields(method, controller)`
    and notes.
  - Changing the method re-renders the fields and keeps the typed values. Hidden values are dropped
    only on save (P9).
  - Picker and controller changes call `markDirty`.
  - Save → `RecipeDraft(methodId, name, controller.toValues(), notes)`.
- `features/settings/ui/catalog_values_screen.dart`:
  - One section with the kind's custom items, sorted by `sortCatalog`. The subtitle is
    `catalogUsage(count)` from `catalogUsageProvider`. Tapping opens the rename form.
  - The empty state is `catalogCustomEmptyTitle|Message`. FAB: `catalogAddValue`.
  - The `commonDelete` action has no `confirm`; its `onSelected` runs the flow itself:
    - When the count is 0: `showConfirmDialog(catalogDeleteTitle, destructive)`, then `deleteCustom`.
    - Otherwise: `showPickSheet<CatalogItem?>`, titled `catalogReplaceTitle(label, count)`, with the
      options `[null (catalogRemoveEverywhere), ...other items of the kind, sorted]`. It is searchable.
      A pick → `replace(id, picked.value?.id)`; dismissing does nothing.
- `features/settings/ui/catalog_value_form_screen.dart`: `NameFormPage(nameLabel: catalogKindTitle(kind))`.
  - `nameError` returns `validationDuplicate` when any **other** item of the kind (built-in labels in the
    current locale included) has the same label, case-insensitive.
  - Save → `createCustom` or `rename`.

### 3.5 Strings (EN template + IT), Dario
Every key has a description.
- **Settings:** `settingsSectionEquipment` (Equipment / Attrezzatura), `settingsSectionCatalog`
  (Coffee lists / Elenchi del caffè), `equipmentMethods`, `equipmentGrinders`, `equipmentRecipes`.
- **Catalog:**
  - `catalogKindPlural` (select: Origins, Processes, Roast levels, Varieties, Flavor notes).
  - `catalogUsage` (plural: `=0{Not used}`, one coffee, N coffees).
  - `catalogAddValue`, `catalogNewValue`, `catalogEditValue`, `catalogCustomEmptyTitle|Message`
    ("Values you add while editing a coffee appear here.").
  - `catalogDeleteTitle`.
  - `catalogReplaceTitle` (`{label}`, plural `{count}`: "Replace “{label}” in {count} coffees with…").
  - `catalogRemoveEverywhere`.
- **Methods:**
  - `brewMethodName` (select over the 9 keys; names stay "V60", "Chemex", "AeroPress", "Hoop" in IT).
  - `methodIconName` (select over `MethodIcon`).
  - `brewField` (select: Dose, Water, Yield, Water temperature, Grinder, Grind setting, Bloom, Pours).
  - Screens and list: `methodAdd`, `methodNew`, `methodsHidden`, `methodHide`, `methodShow`, `methodRecipeCount` (plural).
  - Reset: `methodReset`, `methodResetTitle`.
  - Delete: `methodDeleteTitle`, `methodDeleteMessage` (plural on the recipe count), `methodInUse`
    ("Brews in your diary use it. Hide it instead.").
  - Form: `methodIcon`, `methodFields`, `methodTimer`, `methodRatioBasis`, `methodDoseAlwaysOn`.
- **Grinders:** `grinderAdd`, `grinderNew`, `grinderEditTitle`, `grindersEmptyTitle|Message`,
  `grindersArchived`, `grinderDeleteTitle`, `grinderInUse` ("Recipes or brews use it. Archive it
  instead.").
- **Recipes:** `recipeAdd`, `recipeNew`, `recipeEditTitle`, `recipesEmptyTitle|Message`,
  `recipeDeleteTitle`, `fieldMethod`.
- **Units and ratio:**
  - `unitGramsDecimal` (`{grams}` double, `decimalPattern`), `unitCelsius` (`{value} °C`, int),
    `unitCelsiusSuffix`.
  - `brewRatioValue` (`1:{ratio}`, double `decimalPattern`) and `brewRatioLabel` (`Ratio {ratio}`, String).
- **Common:** `commonArchive`, `commonUnarchive`, `commonLoadError`, `validationDuplicate`
  ("Already exists"). Keep `lotArchive`/`lotUnarchive` for M2. Do not rename existing keys.

## 4. Tasks (order: S1 → D1 → S2; Tommaso starts the unit tests after S1)

**S1 — Sergio: data layer.** Covers §2, except `method_labels.dart` and `brew_values_format.dart`. AC:
- `build_runner`, `make-migrations` and the CI drift step are clean. The v3 snapshot, steps and
  migration tests are committed.
- `BrewField` ranges are the only numeric limits. Repositories call `checkBrewValues`, and there are no
  duplicated literals.
- No `switch` over `BrewField` values outside `BrewValues.amountOf`. No per-method branch anywhere.
- Every repository validates **before** writing: blank names, ranges, the kind of a replacement, and
  built-in immutability.
- `StockInUseException extends InUseException`. The M2 tests still pass untouched.
- Your hand-off lists the changed files from `git diff --stat main...HEAD`. Every claim is checked
  against the diff.

**D1 — Dario: kit, labels, pickers, strings.** Covers §3.1, §3.2, `method_labels.dart`,
`brew_values_format.dart`, ARB EN+IT (§3.5), and the DESIGN.md kit section (EntityListPage,
NameFormPage, ChipsField, showPickSheet, `iconOf`). AC:
- The kit files know no entity: no repository, catalog or equipment import in `core/ui/`.
- `BrewValuesFields` has the only `switch (field.input)`, and `method_labels.dart` has the only enum →
  ARB/IconData switches.
- Every `BuiltInMethod`, `BrewField` and `MethodIcon` key has a non-empty label in EN and IT.
- Dark mode is checked for the chips. No hex values or spacing outside tokens/theme.
- Async callbacks in the kit catch `on Exception` with a localized SnackBar (M2 lesson). No `on Object`.

**S2 — Sergio: screens and routes.** Covers §3.3 and §3.4. AC:
- Every list is an `EntityListPage`, and every form is a `FormPage`/`NameFormPage`. No screen has its
  own Scaffold+FAB list, Save button, discard dialog or try/catch for save.
- Primary actions are only the handed FAB or `HandedActionArea` (through the kit).
- No hard-coded strings or colors.
- Errors: `on InUseException` / `on Exception` only.
- Forms validate everything the repository checks: required, ranges from `BrewField`, duplicate
  labels.
- Never patch a kit defect locally: report it to Dario.
- Smoke-test each form with a real pump at 360×640 before hand-off.
- The hand-off is verified against `git diff`.

**T1 — Tommaso: tests.** Reuse `createTestDb`, `Fixtures` (add `grinder`, `method`, `recipe`
builders), `pumpCoffeeDiary`, `useTallView`, and the M2 phone-size setup (promote it to
`test/helpers/pump_app.dart` as `usePhoneView` if it is still local).
- Unit tests:
  - `core/equipment/brew_field_test`:
    - The converter round-trips through SQL and through `jsonEncode`/`jsonDecode`, outputs enum order,
      and drops unknown names.
    - `effectiveRatioBasis` truth table. `isTimer` and `alwaysOn` flags.
  - `core/equipment/built_in_method_test`: every set has dose, and every ratio basis field is in its
    set. Espresso = {dose, beverage, temperature, grinder, grindSetting}/beverage. V60 has bloom + pours.
  - `core/equipment/brew_values_test`:
    - `only` keeps dose.
    - `checkBrewValues`: boundaries (min, max, min−0.1, max+0.1), dose null, NaN and infinity, too many
      decimals (15.25 g, 92.5 °C → `ArgumentError`), and grind setting trim.
    - `brewRatio` null cases and 250/15 → 16.67.
  - `core/equipment/methods_repository_test`:
    - Seeding is idempotent (9 rows, `method:<key>` ids, `builtInTimestamp`).
    - Create: dose is forced, the basis is normalized, and a blank name → `ArgumentError`.
    - Updating a built-in keeps `name` null. `setArchived` bumps `updatedAt`.
    - `resetBuiltIn` restores the defaults and keeps `archived`.
    - Deleting a built-in → `ArgumentError`. Deleting a custom method cascades its recipes.
  - `core/equipment/grinders_repository_test`: create returns the row, trims, and stores blank notes as
    null. Archive bumps `updatedAt`. Delete is blocked by a recipe (`InUseException`) and passes when
    the grinder is unused.
  - `core/equipment/recipes_repository_test`:
    - Values are reduced to the method's fields (water dropped for espresso).
    - Dose is required, and ranges are enforced.
    - The grinder FK holds.
    - The stream emits on insert.
  - `core/catalog/catalog_repository_test` (extend):
    - `rename`: trim, blank, duplicate → `DuplicateNameException`, built-in → `ArgumentError`, and
      `updatedAt` bumped.
    - `watchUsage` counts.
    - `deleteCustom`: unused, used → `InUseException`, built-in.
    - `replace`: moves links and bumps the coffee's `updatedAt`. With null it removes the links. For a
      multi kind it gives no duplicate-PK error when the coffee already has the target. A cross-kind
      target → `ArgumentError`.
  - `core/equipment/method_labels_test`:
    - Every built-in, `BrewField` and `MethodIcon` label is non-empty in both locales
      (`lookupAppLocalizations`).
    - Unknown keys fall back.
    - `sortMethods` order.
  - `core/equipment/brew_values_format_test`: EN `18 g · 36 g · 1:2 · 93 °C`; IT shows `15,5 g` and
    `1:16,7`.
  - `core/export/export_serializer_test` (extend): grinders, brewMethods (`fields` is a JSON list) and
    recipes round-trip through `jsonEncode`. The key sets equal the §2.6 lists.
  - `core/db/app_database_test`: schema version 3, 9 tables, and built-in methods present on a fresh DB.
- Migration test: v2 → v3 passes `migrateAndValidate` (v1 → v3 as well). v2 rows (settings, a custom
  catalog item, a coffee, a lot, a brew) survive. The 9 built-in methods exist after the upgrade.
- Widget tests:
  - `core/ui/entity_list_page_test`:
    - Sections, empty, loading and failed states.
    - A confirm cancelled does not run the action.
    - `InUseException` → `inUseMessage`; another `Exception` → `commonSaveError`.
    - The FAB follows each of the 3 handedness modes.
    - At 360×640 the last row's menu can be tapped above the FAB.
  - `core/ui/name_form_page_test`: required name, `nameError` shown, notes hidden when `withNotes`
    is false, and `onSave` receives the trimmed name and null for blank notes.
  - `core/ui/chips_field_test`: single and multi selection, a locked chip cannot be toggled, and
    iconOnly semantics.
  - `core/ui/choice_sheet_test` (extend): `showPickSheet` has no checked radio, returns the pick, and
    returns null on dismiss. `iconOf` renders the icons.
  - `core/equipment/brew_values_fields_test`:
    - Espresso shows dose, yield, temperature, grinder and grind setting, and no water. V60 shows no
      yield. The order is enum order.
    - The ratio line updates as the user types.
    - `load`/`toValues` round-trips in IT (`15,5`).
    - The grinder sheet creates a grinder on the spot. An archived current grinder is still shown.
- Flow tests, `features/equipment/equipment_flow_test.dart`:
  - Settings → Brew methods lists the 9 built-ins in order with EN names, and with IT names in IT.
  - Hide Siphon → it moves to "Hidden"; show it again.
  - Create the custom method "Kalita" with bloom.
  - Edit V60 to turn off pours, then reset: pours is back.
  - Delete a custom method with 2 recipes: the message says 2, and the recipes are gone.
  - Grinder:
    - Add, edit and archive one.
    - Delete one used by a recipe → `grinderInUse`.
    - Delete one that is unused.
  - Recipe:
    - New espresso recipe: there is no water field. Create the grinder "Niche" in the sheet and save.
      The list subtitle is `18 g · 36 g · 1:2 · 93 °C · Niche 15`.
    - Switching the form to V60 shows the water field.
  - The discard guard works on the recipe and method forms.
  - Catalog:
    - Processes → rename a custom value. Adding a duplicate (also one equal to a built-in label) is
      rejected.
    - Delete an unused value.
    - Delete a used value → replace it with "Washed": the coffee detail shows "Washed".
- Phone tests, `features/equipment/equipment_phone_test.dart` (360×640, no tall view):
  - For each of the 4 forms (method, grinder, recipe, catalog value): put an invalid value in the field
    that is furthest down (e.g. temperature 150, a blank required name). Scroll it out of view, then tap
    Save. No repository write happens, the error is shown, and Save is enabled again.
  - The Save button and every chip are reachable.
  - In IT, every equipment screen renders with no overflow.

## 5. Definition of done
- CI is green, including the drift-schema step. `flutter analyze` reports 0 issues, and
  `dart format` is clean.
- EN and IT are complete. DESIGN.md (kit) is updated by Dario. The doc updates in §8 are applied on the
  branch. CHANGELOG has the M3 entry, and ROADMAP shows M3 as done.
- The migration test is committed. There is no new dependency.
- Every form has a phone-size test. No `on Object` in `lib/`.
- Every agent hand-off is checked against `git diff` / `git status` by the coordinator before review.
- Rita's checklist passes. The coordinator checks it on emulator/simulator before merge (the owner tests only the final version). The P-decisions in §0 are listed
  in the PR for validation at the final test.

## 6. Deferred (not M3)
- Recipe bloom/pour targets and timer guidance (P9), and "Save brew as recipe" (M4 or later).
- Manual ordering of methods (P3). Recency ordering comes in M4.
- Hiding built-in catalog values.
- A duplicate check on grinder names (P12).
- Tombstones for merge import (ADR-0012, M6).
- Error states for the M2 stock screens (L5): `EntityListPage.failed` is the pattern to copy.

## 7. What M4 (brew logging + timer) gets from M3
- **Schema (M4 migration v3 → v4):** `brews` gains these columns:
  - `methodId` (NOT NULL → brew_methods RESTRICT). Superseded by spec m4 §2.7: the rebuild fills
    `methodId` with `method:v60` via a data transformer so M3-era test brew rows survive.
  - `recipeId?` (→ recipes SET NULL) and `grinderId?` (→ grinders RESTRICT).
  - The value columns are named as in `recipes`: `waterGrams`, `beverageGrams`, `waterTempC`,
    `grindSetting`.
  - Plus `totalTimeMs`, `bloomEndMs`, `pourMarksMs` and `notes` (no `brew_marks` table — ADR-0013).
- **Values:** `BrewDraft` holds a `BrewValues`. The repository stores
  `checkBrewValues(values.only(method.fields))` inside `DepletionService.track(...)`.
- **Form:** `MethodField` → `BrewValuesFields(method, controller)`. The recipe picker uses
  `showPickSheet` over the method's recipes, then `controller.load(recipe.values)`, and keeps the lot
  picker from M2. `brewValuesSummary` is used for diary rows.
- **Timer phases from data:**
  - `method.hasBloom`: tap 2 ends the bloom.
  - `method.hasPours`: further taps add pour marks.
  - Neither: start/stop only.
  - Cold brew: allow typing the total time instead of running the timer (hours).
- **Usage checks:** add the brews clause to `MethodsRepository._inUse` and `GrindersRepository._inUse`.
  The screens already map `InUseException` to `methodInUse`/`grinderInUse`.
- **Display rule:** a brew's detail shows every non-null value, even if its method no longer lists the
  field.
- **Ordering:** `MethodField` gains an optional recency order (last `brewedAt` per method, derived),
  and the brew form defaults to the last used method.

## 8. Doc updates to apply (on the M3 branch)
- **ARCHITECTURE.md**
  - Layout:
    - Add `core/equipment/  # brew fields, built-in methods, methods/grinders/recipes repos, pickers — shared by equipment and brew (ADR-0011)`.
    - `features/settings/` also holds the catalog value screens.
    - `core/db/` also holds `built_ins.dart` and `repository_exceptions.dart`.
  - Stack table: none.
  - Data model:
    - Schema version **3** (M3).
    - `grinders`: unchanged.
    - `brew_methods`: `builtInKey (unique, nullable), name (custom only), icon (MethodIcon name), fields (set of BrewField, text), ratioBasis (water | beverage), archived`. Drop `hasBloom` and `sortOrder`.
    - `recipes`: `methodId → brew_methods (cascade), name, doseGrams, waterGrams, beverageGrams, waterTempC, grinderId → grinders (restrict), grindSetting, notes`.
    - The planned `brews` columns: `yieldGrams` → `beverageGrams`; add the FK rules of ADR-0011.
  - Rules:
    - Rewrite "Method behaviour is data": `BrewField` = `dose, water, beverage, temperature, grinder,
      grindSetting, bloom, pours`. Dose is always on. Bloom and pours are timer phases; there is no
      `hasBloom` column.
    - Ratio = `water / dose` or `beverage / dose` per the method's `ratioBasis` (replaces "espresso-like").
    - Add: built-in methods are seeded rows `method:<key>`, editable but never renamed or deleted
      (ADR-0011).
    - Add: a referenced row throws `InUseException`; the UI suggests archive or hide. Pickers show
      active items plus the current selection.
    - Add: a new value in a persisted enum bumps `schemaVersion` (ADR-0011).
  - Export:
    - The example `schemaVersion: 3`.
    - Arrays per table (M3): `grinders`, `brewMethods` (built-ins included), `recipes`; the field lists
      are in [specs/m3-equipment.md](specs/m3-equipment.md#26-export-adr-0010).
- **CONVENTIONS.md** (Rita): the "generic list/edit scaffold" line should name `EntityListPage` +
  `FormPage`/`NameFormPage` (ADR-0012).
- **DESIGN.md** (Dario, in D1): the kit entries of §3.1/§3.2; "Built-in methods are localized through
  `brewMethodName`".
- **PRODUCT.md** (owner approval): after the final test, record the validated P-decisions under F3.
- **ROADMAP.md / CHANGELOG.md** (Carlo): the M3 status and entry.
