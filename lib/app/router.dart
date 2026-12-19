import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show BuildContext, MaterialPage;

import '../core/catalog/catalog_kind.dart';
import '../core/l10n/l10n.dart';
import '../core/maintenance/maintenance_reminders.dart'
    show maintenanceNotificationPrefix;
import '../core/platform/photo_capture.dart';
import '../core/sync/sync_button.dart';
import '../core/ui/photo_viewer_page.dart';
import '../features/brew/ui/brew_compare_screen.dart';
import '../features/brew/ui/brew_detail_screen.dart';
import '../features/brew/ui/brew_form_screen.dart';
import '../features/brew/ui/diary_screen.dart';
import '../features/brew/ui/suggestions/suggestions_screen.dart';
import '../features/equipment/ui/grinder_form_screen.dart';
import '../features/equipment/ui/grinders_screen.dart';
import '../features/equipment/ui/maintenance_form_screen.dart';
import '../features/equipment/ui/maintenance_screen.dart';
import '../features/equipment/ui/method_form_screen.dart';
import '../features/equipment/ui/methods_screen.dart';
import '../features/equipment/ui/recipe_form_screen.dart';
import '../features/equipment/ui/recipes_screen.dart';
import '../features/equipment/ui/water_form_screen.dart';
import '../features/equipment/ui/waters_screen.dart';
import '../features/rating/ui/rating_screen.dart';
import '../features/scan/data/scan_models.dart';
import '../features/scan/data/water_scan_models.dart';
import '../features/scan/ui/scan_review_screen.dart';
import '../features/scan/ui/water_review_screen.dart';
import '../features/settings/ui/catalog_value_form_screen.dart';
import '../features/settings/ui/catalog_values_screen.dart';
import '../features/settings/ui/data_screen.dart';
import '../features/settings/ui/privacy_screen.dart';
import '../features/settings/ui/settings_screen.dart';
import '../features/settings/ui/source_form_screen.dart';
import '../features/settings/ui/sources_screen.dart';
import '../features/share/ui/qr_card_screen.dart';
import '../features/share/ui/share_card_screen.dart';
import '../features/share/ui/year_card_screen.dart';
import '../features/stats/ui/origins_map_screen.dart';
import '../features/stats/ui/stats_screen.dart';
import '../features/stock/ui/coffee_detail_screen.dart';
import '../features/stock/ui/coffee_form_screen.dart';
import '../features/stock/ui/coffee_import_screen.dart';
import '../features/stock/ui/lot_form_screen.dart';
import '../features/stock/ui/stock_screen.dart';
import 'app_shell.dart';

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

  /// The privacy statement (About section).
  /// The online sync sources (ADR-0043).
  static const String sources = syncSourcesPath;

  /// Adds a sync source.
  static const String sourceNew = '$syncSourcesPath/new';

  /// Edits sync source [id].
  static String sourceEdit(String id) => '$syncSourcesPath/$id/edit';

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

CatalogKind? _kindOf(GoRouterState state) =>
    CatalogKind.values.asNameMap()[state.pathParameters['kind']];

/// Sends an unknown `:kind` back to the settings tab.
String? _knownKind(BuildContext context, GoRouterState state) =>
    _kindOf(state) == null ? AppRoutes.settings : null;

/// The app router: four tabs kept alive in an indexed stack.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.diary,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.diary,
                builder: (context, state) => const DiaryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.stock,
                builder: (context, state) => const StockScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.stats,
                builder: (context, state) => const StatsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      // Full-screen routes: top level, so they open above the tab shell.
      // `/coffees/new` must stay before `/coffees/:coffeeId`.
      GoRoute(
        path: AppRoutes.privacy,
        builder: (context, state) => const PrivacyScreen(),
      ),
      GoRoute(
        path: AppRoutes.statsOrigins,
        builder: (context, state) => const OriginsMapScreen(),
      ),
      GoRoute(
        path: '/stats/year/:year',
        // Not a year (restored state, deep link): back to Stats.
        redirect: (context, state) =>
            int.tryParse(state.pathParameters['year'] ?? '') == null
            ? AppRoutes.stats
            : null,
        builder: (context, state) =>
            YearCardScreen(year: int.parse(state.pathParameters['year']!)),
      ),
      GoRoute(
        path: AppRoutes.coffeeNew,
        builder: (context, state) =>
            CoffeeFormScreen(startWith: state.extra as PhotoSource?),
      ),
      GoRoute(
        path: AppRoutes.coffeeImport,
        // Opened without its link (restored state): go back to the diary.
        redirect: (context, state) =>
            state.extra is String ? null : AppRoutes.diary,
        builder: (context, state) =>
            CoffeeImportScreen(link: state.extra as String),
      ),
      GoRoute(
        path: AppRoutes.scan,
        // Opened without its request (restored state, deep link): go back.
        redirect: (context, state) =>
            state.extra is ScanRequest ? null : AppRoutes.diary,
        pageBuilder: (context, state) => MaterialPage<ScanOutcome>(
          fullscreenDialog: true,
          key: state.pageKey,
          child: ScanReviewScreen(request: state.extra as ScanRequest),
        ),
      ),
      GoRoute(
        path: AppRoutes.scanWater,
        redirect: (context, state) =>
            state.extra is WaterScanRequest ? null : AppRoutes.diary,
        pageBuilder: (context, state) => MaterialPage<WaterPrefill>(
          fullscreenDialog: true,
          key: state.pageKey,
          child: WaterReviewScreen(request: state.extra as WaterScanRequest),
        ),
      ),
      GoRoute(
        path: AppRoutes.photo,
        redirect: (context, state) =>
            state.extra is String ? null : AppRoutes.diary,
        builder: (context, state) => PhotoViewerPage(
          file: File(state.extra as String),
          semanticLabel: context.l10n.photoSemantic,
        ),
      ),
      GoRoute(
        path: '/coffees/:coffeeId',
        builder: (context, state) =>
            CoffeeDetailScreen(coffeeId: state.pathParameters['coffeeId']!),
      ),
      GoRoute(
        path: '/coffees/:coffeeId/edit',
        builder: (context, state) =>
            CoffeeFormScreen(coffeeId: state.pathParameters['coffeeId']),
      ),
      GoRoute(
        path: '/coffees/:coffeeId/share',
        builder: (context, state) => ShareCardScreen(
          target: ShareCoffee(state.pathParameters['coffeeId']!),
        ),
      ),
      GoRoute(
        path: '/coffees/:coffeeId/qr',
        builder: (context, state) =>
            QrCardScreen(coffeeId: state.pathParameters['coffeeId']!),
      ),
      GoRoute(
        path: '/coffees/:coffeeId/lots/new',
        builder: (context, state) => LotFormScreen(
          coffeeId: state.pathParameters['coffeeId'],
          fromScan: state.extra is ScanAddBag
              ? state.extra! as ScanAddBag
              : null,
        ),
      ),
      GoRoute(
        path: '/lots/:lotId/edit',
        builder: (context, state) =>
            LotFormScreen(lotId: state.pathParameters['lotId']),
      ),
      // Brew screens. `new` stays before `:brewId`.
      GoRoute(
        path: AppRoutes.brewNew,
        builder: (context, state) => BrewFormScreen(
          fromBrewId: state.uri.queryParameters['from'],
          suggest: state.uri.queryParameters['suggest'] == '1',
        ),
      ),
      GoRoute(
        path: '/suggestions',
        builder: (context, state) => SuggestionsScreen(
          coffeeIds: {
            for (final id in (state.uri.queryParameters['coffees'] ?? '').split(
              ',',
            ))
              if (id.isNotEmpty) id,
          },
          methodId: state.uri.queryParameters['method'],
        ),
      ),
      GoRoute(
        path: '/brews/:brewId',
        builder: (context, state) =>
            BrewDetailScreen(brewId: state.pathParameters['brewId']!),
      ),
      GoRoute(
        path: '/brews/:brewId/edit',
        builder: (context, state) =>
            BrewFormScreen(brewId: state.pathParameters['brewId']),
      ),
      GoRoute(
        path: '/brews/:brewId/compare/:otherId',
        builder: (context, state) => BrewCompareScreen(
          idA: state.pathParameters['brewId']!,
          idB: state.pathParameters['otherId']!,
        ),
      ),
      GoRoute(
        path: '/brews/:brewId/share',
        builder: (context, state) =>
            ShareCardScreen(target: ShareBrew(state.pathParameters['brewId']!)),
      ),
      GoRoute(
        path: '/brews/:brewId/rate',
        builder: (context, state) =>
            RatingScreen(brewId: state.pathParameters['brewId']!),
      ),
      GoRoute(
        path: AppRoutes.data,
        builder: (context, state) => const DataScreen(),
      ),
      GoRoute(
        path: AppRoutes.sources,
        builder: (context, state) => const SourcesScreen(),
      ),
      GoRoute(
        path: AppRoutes.sourceNew,
        builder: (context, state) => const SourceFormScreen(),
      ),
      GoRoute(
        path: '$syncSourcesPath/:sourceId/edit',
        builder: (context, state) =>
            SourceFormScreen(sourceId: state.pathParameters['sourceId']),
      ),
      // Equipment and catalog screens. `new` stays before the `:id` routes.
      GoRoute(
        path: AppRoutes.methods,
        builder: (context, state) => const MethodsScreen(),
      ),
      GoRoute(
        path: AppRoutes.methodNew,
        builder: (context, state) => const MethodFormScreen(),
      ),
      GoRoute(
        path: '/equipment/methods/:methodId/edit',
        builder: (context, state) =>
            MethodFormScreen(methodId: state.pathParameters['methodId']),
      ),
      GoRoute(
        path: AppRoutes.grinders,
        builder: (context, state) => const GrindersScreen(),
      ),
      GoRoute(
        path: AppRoutes.grinderNew,
        builder: (context, state) => const GrinderFormScreen(),
      ),
      GoRoute(
        path: '/equipment/grinders/:grinderId/edit',
        builder: (context, state) =>
            GrinderFormScreen(grinderId: state.pathParameters['grinderId']),
      ),
      GoRoute(
        path: AppRoutes.waters,
        builder: (context, state) => const WatersScreen(),
      ),
      GoRoute(
        path: AppRoutes.waterNew,
        builder: (context, state) => const WaterFormScreen(),
      ),
      GoRoute(
        path: '/equipment/waters/:waterId/edit',
        builder: (context, state) => WaterFormScreen(
          waterId: state.pathParameters['waterId'],
          prefill: state.extra is WaterPrefill
              ? state.extra! as WaterPrefill
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.maintenance,
        builder: (context, state) => const MaintenanceScreen(),
      ),
      GoRoute(
        path: AppRoutes.maintenanceNew,
        builder: (context, state) => const MaintenanceFormScreen(),
      ),
      GoRoute(
        path: '/equipment/maintenance/:itemId/edit',
        builder: (context, state) =>
            MaintenanceFormScreen(itemId: state.pathParameters['itemId']),
      ),
      GoRoute(
        path: AppRoutes.recipes,
        builder: (context, state) => const RecipesScreen(),
      ),
      GoRoute(
        path: '/equipment/recipes/new',
        builder: (context, state) =>
            RecipeFormScreen(methodId: state.uri.queryParameters['methodId']),
      ),
      GoRoute(
        path: '/equipment/recipes/:recipeId/edit',
        builder: (context, state) =>
            RecipeFormScreen(recipeId: state.pathParameters['recipeId']),
      ),
      GoRoute(
        path: '/catalog/:kind',
        redirect: _knownKind,
        builder: (context, state) => CatalogValuesScreen(_kindOf(state)!),
      ),
      GoRoute(
        path: '/catalog/:kind/new',
        redirect: _knownKind,
        builder: (context, state) => CatalogValueFormScreen(_kindOf(state)!),
      ),
      GoRoute(
        path: '/catalog/:kind/:itemId/edit',
        redirect: _knownKind,
        builder: (context, state) => CatalogValueFormScreen(
          _kindOf(state)!,
          itemId: state.pathParameters['itemId'],
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
