import 'package:flutter/widgets.dart' show BuildContext;
import 'package:go_router/go_router.dart';

import '../core/catalog/catalog_kind.dart';
import '../core/maintenance/maintenance_reminders.dart'
    show maintenanceNotificationPrefix;
import '../core/sync/sync_button.dart';

/// The route a tapped notification [id] opens (ADR-0057): the maintenance
/// list for `maintenance:` ids, else the rating screen of that brew.
String notificationTapRoute(String id) =>
    id.startsWith(maintenanceNotificationPrefix)
    ? AppRoutes.maintenance
    : AppRoutes.brewRate(id);

/// Top-level route paths.
abstract final class AppRoutes {
  static const String diary = '/diary';
  static const String stock = '/stock';
  static const String stats = '/stats';

  /// The origins map page (opened from the Stats tab).
  static const String statsOrigins = '/stats/origins';

  /// The year in review card preview of calendar [year] (from the Stats tab).
  static String statsYear(int year) => '/stats/year/$year';
  static const String settings = '/settings';

  /// Backup and export page.
  static const String data = '/settings/data';

  /// The online sync sources (ADR-0043).
  static const String sources = syncSourcesPath;

  /// Adds a sync source.
  static const String sourceNew = '$syncSourcesPath/new';

  /// Edits sync source [id].
  static String sourceEdit(String id) => '$syncSourcesPath/$id/edit';

  /// The privacy statement (About section).
  static const String privacy = '/settings/privacy';
  static const String coffeeNew = '/coffees/new';

  /// Label review (`extra`: a `ScanRequest`); pops a `ScanOutcome?`.
  static const String scan = '/scan';

  /// Water label review (`extra`: a `WaterScanRequest`); pops a
  /// `WaterPrefill?`.
  static const String scanWater = '/scan/water';

  /// Full-screen photo viewer (`extra`: the absolute file path).
  static const String photo = '/photo';

  /// New brew form.
  static const String brewNew = '/brews/new';

  /// New brew form starting from brew [id] ("Brew again").
  static String brewAgain(String id) => '$brewNew?from=$id';

  /// The Suggestions page of the coffees [coffeeIds] (a blend has several),
  /// on [methodId] when given (R22).
  static String suggestions({
    required Set<String> coffeeIds,
    String? methodId,
  }) => Uri(
    path: '/suggestions',
    queryParameters: {
      'coffees': (coffeeIds.toList()..sort()).join(','),
      'method': ?methodId,
    },
  ).toString();

  /// New brew form from brew [id] with its suggested change applied.
  static String brewSuggested(String id) => '$brewNew?from=$id&suggest=1';

  /// Compare screen of brews [a] (left) and [b] (right).
  static String brewCompare(String a, String b) => '/brews/$a/compare/$b';

  /// Detail of brew [id].
  static String brew(String id) => '/brews/$id';

  /// Edit form of brew [id].
  static String brewEdit(String id) => '/brews/$id/edit';

  /// Rating screen of brew [id].
  static String brewRate(String id) => '/brews/$id/rate';

  /// Share card preview of brew [id].
  static String brewShare(String id) => '/brews/$id/share';

  /// Import preview of a coffee link (`extra`: the link, a `String`).
  static const String coffeeImport = '/coffees/import';

  /// Share card preview of coffee [id].
  static String coffeeShare(String id) => '/coffees/$id/share';

  /// QR code card of coffee [id].
  static String coffeeQr(String id) => '/coffees/$id/qr';

  /// Detail of coffee [id].
  static String coffee(String id) => '/coffees/$id';

  /// Edit form of coffee [id].
  static String coffeeEdit(String id) => '/coffees/$id/edit';

  /// New-bag form of coffee [coffeeId] (`extra`: an optional `ScanAddBag`).
  static String lotNew(String coffeeId) => '/coffees/$coffeeId/lots/new';

  /// Edit form of bag [id].
  static String lotEdit(String id) => '/lots/$id/edit';

  /// List of brew methods.
  static const String methods = '/equipment/methods';

  /// New custom method form.
  static const String methodNew = '/equipment/methods/new';

  /// Edit form of method [id].
  static String methodEdit(String id) => '/equipment/methods/$id/edit';

  /// List of grinders.
  static const String grinders = '/equipment/grinders';

  /// New grinder form.
  static const String grinderNew = '/equipment/grinders/new';

  /// Edit form of grinder [id].
  static String grinderEdit(String id) => '/equipment/grinders/$id/edit';

  /// List of waters.
  static const String waters = '/equipment/waters';

  /// New water form.
  static const String waterNew = '/equipment/waters/new';

  /// Edit form of water [id] (`extra`: an optional `WaterPrefill`, the values
  /// read from a label, ADR-0046).
  static String waterEdit(String id) => '/equipment/waters/$id/edit';

  /// List of maintenance items.
  static const String maintenance = '/equipment/maintenance';

  /// New maintenance item form.
  static const String maintenanceNew = '/equipment/maintenance/new';

  /// Edit form of maintenance item [id].
  static String maintenanceEdit(String id) => '/equipment/maintenance/$id/edit';

  /// List of recipes.
  static const String recipes = '/equipment/recipes';

  /// New recipe form, optionally starting on [methodId].
  static String recipeNew({String? methodId}) => methodId == null
      ? '/equipment/recipes/new'
      : '/equipment/recipes/new?methodId=$methodId';

  /// Edit form of recipe [id].
  static String recipeEdit(String id) => '/equipment/recipes/$id/edit';

  /// Custom values of a catalog [kind].
  static String catalogValues(CatalogKind kind) => '/catalog/${kind.name}';

  /// New custom value form of [kind].
  static String catalogValueNew(CatalogKind kind) =>
      '/catalog/${kind.name}/new';

  /// Rename form of custom value [id] of [kind].
  static String catalogValueEdit(CatalogKind kind, String id) =>
      '/catalog/${kind.name}/$id/edit';
}

/// Leaves a screen whose row is gone: back when possible, else the diary.
void leaveMissing(BuildContext context) =>
    context.canPop() ? context.pop() : context.go(AppRoutes.diary);
