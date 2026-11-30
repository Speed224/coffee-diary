# ADR-0012: One list scaffold for simple entities; in-use errors; replacing custom catalog values

- Status: Accepted · 2026-11-30 (to be implemented in M3)
- Refines ADR-0008 ("renaming and deleting custom values are deferred to M3") without changing it.

## Context
M3 adds four lists that look alike: brew methods, grinders, recipes, and the custom values of each
catalog kind. Each list has rows, an add action, a per-row menu (archive or hide, delete, reset),
confirmations, and "cannot delete, it is in use" errors. CONVENTIONS asks for one generic list/edit
scaffold, and M2 already has `FormPage` for edits. A custom catalog value in use cannot simply be
deleted: `coffee_catalog_items.itemId` is RESTRICT.

## Options for the list scaffold
- **A. A generic `EntityListPage<T>` with callbacks** (`titleOf`, `subtitleOf`, `isArchived`, ...).
  - Con: many function parameters, and the grouping rules (archived, by method) live inside the kit.
- **B. A non-generic `EntityListPage` taking view rows grouped in sections**
  (`EntitySection(title, rows)`, `EntityRow(title, subtitle, icon, onTap, actions)`). **(chosen)**
  - Pro: the screen maps its data to rows. Archived/hidden and "by method" are just sections, and the kit
    knows no entity.
  - Con: each screen writes a small mapper.

## Options for deleting a custom catalog value that is in use
- **Block it** ("used by 3 coffees"). Simple, but merging a typo duplicate into the right value then
  means editing every coffee.
- **Replace it** with another value of the same kind, or remove it from those coffees, in one
  transaction. **(chosen)**

## Decision
- `lib/core/ui/entity_list_page.dart`:
  - `EntityListPage` takes sections, an empty state, a loading or failed state, an optional handed add
    FAB, and per-row `EntityAction`s (label, optional confirm, `Future<void> Function(BuildContext)`).
  - It runs every action the same way:
    - `on InUseException` shows the page's `inUseMessage`.
    - `on Exception` shows `commonSaveError`.
- `lib/core/ui/name_form_page.dart`: `NameFormPage` is a `FormPage` with a name field and optional notes.
  Grinders and catalog values use it. Methods and recipes compose `FormPage` directly.
- `lib/core/db/repository_exceptions.dart`:
  - `InUseException` is the base class for "referenced, cannot delete". `StockInUseException` now
    extends it.
  - `DuplicateNameException` covers a custom catalog label that already exists in its kind.
- Catalog (`CatalogRepository`):
  - `rename`, `watchUsage(kind)`, `deleteCustom` (throws `InUseException` when used) and
    `replace(id, withId?)`.
  - `replace` moves links to `withId` (insert-or-ignore, so a multi-valued coffee that already has the
    target keeps one link), or drops them when `withId` is null. It then deletes the item and bumps
    `updatedAt` of every affected coffee, so its links win a later merge (ADR-0010 link rule).
  - Built-in values are never renamed or deleted (ADR-0008); the repository throws `ArgumentError`.
- Validation runs in the form first (duplicates, ranges). Repository checks are a backstop and should
  never be what the user sees.
- Duplicate checks against **built-in** catalog labels happen in the UI only: those labels are
  locale-dependent ARB strings and repositories have no locale. The repository's duplicate check is a
  backstop over custom labels only.

## Consequences
- New simple entities (M5 custom flavor tags, M8 filters) reuse `EntityListPage` and `NameFormPage`.
- M5 adds `brew_flavor_tags` to `watchUsage` and `replace`, so each has a single query to extend.
- Merge import has no tombstones: a value deleted here can come back from an older backup. This is
  accepted for M6 and documented there.
