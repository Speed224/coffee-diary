# ADR-0057: Maintenance reminders: a `maintenance_items` table, due state derived, notifications on the reminders channel

- Status: Accepted · 2026-12-05 (to be implemented in R19, schema **v21**; spec `docs/specs/r19-brew-tools.md`
  §3.5, BT20–BT27)
- Supersedes in part: ADR-0017's channel contract (one Android notification channel, taps always mean a brew,
  no foreground presentation on iOS). The reactive-service decision of ADR-0017 is reused unchanged.
- Builds on ADR-0002 (derived values are never stored), ADR-0025 (local calendar in Dart), ADR-0010/0020 (export,
  import, merge by id), ADR-0058 (export v21).

## Context
Owner, 2026-12-05 (R19, mockup approved): maintenance items such as grinder cleaning or descaling, **every N days or
every N kg ground on a grinder**, a "Fatto oggi" action, and a **notification when due**. The grams ground come from
the brews' dose with that grinder.

## Options
- **Model**
  - **A. A setting list** (JSON in `settings`). Rejected: an item references a grinder (FK, cascade, import
    reference check), and settings merge as a whole on import (merge keeps the device's settings), so items made on
    two phones could never be merged.
  - **B. Columns on `grinders`** (clean every N kg, last cleaned). Rejected: descaling has no grinder, and a grinder
    may need two items (clean every 5 kg, replace burrs every 500 kg).
  - **C. A `maintenance_items` table + an event log table of every "done".** Rejected for now: no screen needs the
    history; two tables for one feature.
  - **D. One `maintenance_items` table with the last done instant (chosen).** History is not kept; a later log
    table can be added without changing this one.
- **Counter source**
  - **Stored counter** incremented on brew save. Rejected: a write side effect on every brew, wrong after brew
    edits, deletes and imports (the ADR-0055 argument).
  - **Derived** Σ `brews.doseGrams` with the grinder after `lastDoneAt` (chosen): always matches the diary.
- **Notifications**
  - `flutter_local_notifications` (repeating, actionable). Rejected again (ADR-0017 reasons); our needs are one-shot.
  - **Extend `coffee_diary/reminders`** (chosen): an optional channel id, a tap id prefix, iOS foreground
    presentation for that prefix.

## Decision
1. **Table** `maintenance_items` (`EntityColumns`):
   - `name` TEXT, trimmed, 1–60 characters.
   - `grinderId` TEXT nullable → `grinders(id)` **ON DELETE CASCADE** (the grinder's maintenance goes with it);
     index `maintenance_items_grinder`.
   - `intervalDays` INTEGER nullable (1–3650) / `intervalGrams` INTEGER nullable (100–1,000,000, multiple of 100 =
     0.1 kg). Exactly one is set; grams need a grinder.
   - `lastDoneAt` DATETIME (UTC instant). "Fatto oggi" = now; a past day picked in the form = the end of that local
     day; today = now.
   - One rule `checkMaintenance` (`core/maintenance/maintenance_rules.dart`) for repository, import and form; only
     `MaintenanceRepository` writes the table.
2. **Due state is derived** (`core/maintenance/maintenance_math.dart`, pure, the only place):
   - Days: due on local day `calendarDateUtc(lastDoneAt.toLocal()) + N` (local calendar arithmetic, DST-safe).
   - Kg: the instant of the brew whose cumulative dose (grinder, `brewedAt > lastDoneAt`) first reaches N.
   - Notify at the first **09:00 local** at or after the due instant (`maintenanceNotifyHour`).
   - Grams ground, progress, days left and due are never stored or exported.
3. **Reads:** the items plus one ordered `(grinderId, brewedAt, doseGrams)` query over `brews` (index
   `brews_grinder`), `readsFrom: {maintenanceItems, brews}`; Dart builds every status. No N+1.
4. **Notifications** (`MaintenanceReminders`, same shape as `RatingReminders`): schedules `maintenance:<itemId>`
   at `notifyAt` when it is in the future, cancels when the item is gone, done, rescheduled or the `notifications`
   master switch is off. Items whose notify time passed are not rescheduled (shown as due in the list).
   Channel changes:
   - `schedule` gains `channelId` (default `rating_reminders`); Android creates the `maintenance` channel on first
     use, named by Dart (`maintenanceChannelName`).
   - iOS `willPresent` shows ids with the `maintenance:` prefix as a banner in the foreground (rating ids keep the
     in-app prompt of ADR-0017).
   - Taps: one Dart dispatcher `notificationTapRoute(id)`: `maintenance:` → the Maintenance list; else the rating
     route. Native code still carries only the id (the intent extra key is unchanged, so alarms scheduled by an
     older build still route).
5. **Export:** array `maintenanceItems` after `grinders`, reference `grinderId → grinders`, merge by id (newer
   `updatedAt` wins; "Fatto oggi" bumps it). Not a sync target. Details in ADR-0058.

## Consequences
- A reboot drops pending alarms until the app is opened (as ADR-0017); the list still shows due items.
- Merging two phones keeps the latest "done" per item; deleted items come back from an older file (no tombstones,
  like every entity).
- A later "history of done" is a new table (`maintenance_log`) with no change here; a later notification hour
  setting is a new settings key.
- Owner device check: the 09:00 notification and its tap (cold and warm start); iOS unverified.
