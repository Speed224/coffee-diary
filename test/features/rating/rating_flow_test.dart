import 'package:coffee_diary/core/brew/brew_providers.dart';
import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/database_provider.dart';
import 'package:coffee_diary/core/rating/rating_providers.dart';
import 'package:coffee_diary/core/rating/ratings_repository.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/stock_providers.dart';
import 'package:coffee_diary/core/ui/score_bar.dart';
import 'package:coffee_diary/features/brew/ui/brew_detail_screen.dart';
import 'package:coffee_diary/features/brew/ui/brew_form_screen.dart';
import 'package:coffee_diary/features/rating/ui/rating_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';
import '../../helpers/fake_reminder_scheduler.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/rating_ui.dart';

class _FailingBrews extends BrewsRepository {
  _FailingBrews(super.db, super.depletion);

  @override
  Future<void> delete(String id) async => throw Exception('disk full');
}

class _FailingRatings extends RatingsRepository {
  _FailingRatings(super.db);

  @override
  Future<void> delete(String brewId) async => throw Exception('disk full');
}

DateTime _day(int daysAgo) {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day - daysAgo, 12);
}

Finder _inDialog(String text) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

Finder _sheetSearch() => find.descendant(
  of: find.byType(BottomSheet),
  matching: find.byType(TextField),
);

Future<List<Rating>> _ratings(AppDatabase db) => db.select(db.ratings).get();

Future<Set<String>> _tags(AppDatabase db, String brewId) async => {
  for (final t in await (db.select(
    db.ratingFlavorTags,
  )..where((x) => x.brewId.equals(brewId))).get())
    t.itemId,
};

/// One Kenya brew, optionally rated. Returns the brew id.
Future<String> _kenya(
  Fixtures fx, {
  int? overall,
  int? aroma,
  List<String> flavors = const [],
  String? notes,
  DateTime? createdAt,
}) async {
  final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
  final id = await fx.brew(lot, 18, brewedAt: _day(0), createdAt: createdAt);
  if (overall != null) {
    await fx.rating(id, overall, aroma: aroma, flavors: flavors, notes: notes);
  }
  return id;
}

Future<void> _openRating(WidgetTester tester, {String tooltip = 'Rate'}) =>
    tapAndSettle(tester, find.byTooltip(tooltip));

void main() {
  group('rating screen', () {
    testWidgets('diary star opens it; overall is required', (tester) async {
      final rig = await BrewRig.pump(tester, seed: _kenya);
      expect(find.text('8/10'), findsNothing);
      await _openRating(tester);
      expect(find.byType(RatingScreen), findsOneWidget);
      expect(find.text('How was it?'), findsOneWidget);
      expect(find.text('Kenya'), findsOneWidget);
      expect(find.text('Overall'), findsOneWidget);
      expect(find.text('Choose an overall score'), findsNothing);

      await tapSave(tester);
      expect(find.text('Choose an overall score'), findsOneWidget);
      expect(find.byType(RatingScreen), findsOneWidget);
      expect(await _ratings(rig.db), isEmpty);

      await tapScore(tester, 'Overall', 8);
      expect(filledSegments(tester, 'Overall'), 8);
      expect(find.text('8/10'), findsOneWidget);
      expect(find.text('Choose an overall score'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('saves the overall score alone', (tester) async {
      late String id;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async => id = await _kenya(fx),
      );
      await _openRating(tester);
      // Taste details start collapsed on a new rating.
      expect(find.text('Taste details'), findsOneWidget);
      expect(find.text('Aroma'), findsNothing);
      await tapScore(tester, 'Overall', 8);
      await tapSave(tester);

      expect(find.byType(RatingScreen), findsNothing);
      expect(find.text('8/10'), findsOneWidget);
      expect(find.byTooltip('Rate'), findsNothing);
      final r = (await _ratings(rig.db)).single;
      expect(r.brewId, id);
      expect(r.overall, 8);
      expect(
        [r.aroma, r.acidity, r.body, r.sweetness, r.aftertaste],
        [null, null, null, null, null],
      );
      expect(r.notes, isNull);
      expect(await _tags(rig.db, id), isEmpty);
    });

    testWidgets('attributes: set, clear and save only the set ones', (
      tester,
    ) async {
      final rig = await BrewRig.pump(tester, seed: _kenya);
      await _openRating(tester);
      await tapScore(tester, 'Overall', 8);
      await tapText(tester, 'Taste details');
      for (final a in ['Aroma', 'Acidity', 'Body', 'Sweetness', 'Aftertaste']) {
        expect(scoreBar(a), findsOneWidget, reason: a);
      }

      await tapScore(tester, 'Aroma', 7);
      expect(filledSegments(tester, 'Aroma'), 7);
      expect(find.text('7/10'), findsOneWidget);
      // Tapping the selected segment again clears it.
      await tapScore(tester, 'Aroma', 7);
      expect(filledSegments(tester, 'Aroma'), 0);
      expect(find.text('7/10'), findsNothing);
      // The overall score is not clearable.
      await tapScore(tester, 'Overall', 8);
      expect(filledSegments(tester, 'Overall'), 8);

      await tapScore(tester, 'Aroma', 4);
      await tapScore(tester, 'Acidity', 6);
      await tapScore(tester, 'Body', 5);
      await tapScore(tester, 'Body', 5);
      await tapSave(tester);

      final r = (await _ratings(rig.db)).single;
      expect(r.overall, 8);
      expect(r.aroma, 4);
      expect(r.acidity, 6);
      expect(r.body, isNull);
      expect(r.sweetness, isNull);
      expect(r.aftertaste, isNull);
    });

    testWidgets('flavor tags from the grouped sheet, incl. a custom one, '
        'and notes', (tester) async {
      late String id;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async => id = await _kenya(fx),
      );
      await _openRating(tester);
      await tapScore(tester, 'Overall', 9);

      await tapPicker(tester, 'Flavor notes');
      // The wheel root is a header, its terms are listed under it.
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Fruity'),
        ),
        findsWidgets,
      );
      await tester.enterText(_sheetSearch(), 'Smoky jam');
      await tester.pumpAndSettle();
      await tapText(tester, 'Add “Smoky jam”');
      // A multi sheet stays open with the new value ticked.
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.enterText(_sheetSearch(), 'Berry');
      await tester.pumpAndSettle();
      await tapAndSettle(
        tester,
        find.widgetWithText(CheckboxListTile, 'Berry'),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Berry, Smoky jam'), findsOneWidget);

      await typeInto(tester, 'Notes', 'Jammy and long');
      await tapSave(tester);

      final custom = await (rig.db.select(
        rig.db.catalogItems,
      )..where((t) => t.label.equals('Smoky jam'))).getSingle();
      expect(custom.kind, CatalogKind.flavor);
      expect(await _tags(rig.db, id), {
        CatalogRepository.builtInId(CatalogKind.flavor, 'berry'),
        custom.id,
      });
      expect((await _ratings(rig.db)).single.notes, 'Jammy and long');

      // The detail shows chips and notes.
      await tapText(tester, 'Kenya');
      expect(find.text('Berry'), findsOneWidget);
      expect(find.text('Smoky jam'), findsOneWidget);
      expect(find.text('Jammy and long'), findsOneWidget);
    });

    testWidgets('editing starts from the stored rating', (tester) async {
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          await _kenya(
            fx,
            overall: 6,
            aroma: 4,
            flavors: ['berry'],
            notes: 'Juicy',
          );
        },
      );
      final before = (await _ratings(rig.db)).single;
      await tapText(tester, 'Kenya');
      await tapText(tester, 'Edit rating');
      expect(find.byType(RatingScreen), findsOneWidget);
      expect(find.text('Edit rating'), findsOneWidget);
      expect(filledSegments(tester, 'Overall'), 6);
      // Stored attributes open the details section.
      expect(find.text('Aroma'), findsOneWidget);
      expect(filledSegments(tester, 'Aroma'), 4);
      expect(find.text('Berry'), findsOneWidget);
      expect(rig.fieldText('Notes'), 'Juicy');

      await tapScore(tester, 'Overall', 9);
      await tapSave(tester);
      expect(find.byType(RatingScreen), findsNothing);
      expect(find.byType(BrewDetailScreen), findsOneWidget);
      expect(find.text('9/10'), findsOneWidget);
      final after = (await _ratings(rig.db)).single;
      expect(after.overall, 9);
      expect(after.aroma, 4);
      expect(after.createdAt, before.createdAt);
      expect(after.updatedAt.isAfter(before.updatedAt), isTrue);
    });

    testWidgets('leaving after an edit asks to discard; untouched does not', (
      tester,
    ) async {
      final rig = await BrewRig.pump(tester, seed: _kenya);
      await _openRating(tester);
      await goBack(tester);
      expect(find.byType(RatingScreen), findsNothing);
      expect(find.text('Discard changes?'), findsNothing);

      await _openRating(tester);
      await tapScore(tester, 'Overall', 5);
      await goBack(tester);
      expect(find.text('Discard changes?'), findsOneWidget);
      await tapAndSettle(tester, _inDialog('Keep editing'));
      expect(find.byType(RatingScreen), findsOneWidget);
      expect(filledSegments(tester, 'Overall'), 5);
      await goBack(tester);
      await tapAndSettle(tester, _inDialog('Discard'));
      expect(find.byType(RatingScreen), findsNothing);
      expect(await _ratings(rig.db), isEmpty);
    });

    testWidgets('unknown /brews/:id/rate leaves with a message', (
      tester,
    ) async {
      await BrewRig.pump(tester);
      await goTo(tester, '/brews/nope/rate');
      expect(tester.takeException(), isNull);
      expect(find.byType(RatingScreen), findsNothing);
      expect(find.text('This brew was deleted'), findsOneWidget);
      expect(find.text('No brews yet'), findsOneWidget);
    });
  });

  group('diary and detail', () {
    testWidgets('a rated row shows its score, an unrated one a star', (
      tester,
    ) async {
      await BrewRig.pump(
        tester,
        seed: (fx) async {
          await _kenya(fx, overall: 8);
          final lot = await fx.lot(await fx.coffee(name: 'Ethiopia'));
          await fx.brew(lot, 18, brewedAt: _day(1));
        },
      );
      expect(find.text('8/10'), findsOneWidget);
      expect(find.byTooltip('Rate'), findsOneWidget);
      final kenya = find.widgetWithText(ListTile, 'Kenya');
      expect(
        find.descendant(of: kenya, matching: find.text('8/10')),
        findsOneWidget,
      );
      final ethiopia = find.widgetWithText(ListTile, 'Ethiopia');
      expect(
        find.descendant(of: ethiopia, matching: find.byTooltip('Rate')),
        findsOneWidget,
      );
    });

    testWidgets('unrated detail: hint, Rate FAB, no Remove rating', (
      tester,
    ) async {
      await BrewRig.pump(tester, seed: _kenya);
      await tapText(tester, 'Kenya');
      expect(find.text('Rating'), findsOneWidget);
      expect(find.text('Not rated yet'), findsOneWidget);
      expect(find.widgetWithText(FloatingActionButton, 'Rate'), findsOneWidget);
      await tapAndSettle(
        tester,
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byIcon(Icons.more_vert),
        ),
      );
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.text('Remove rating'), findsNothing);
    });

    testWidgets('rated detail: score, read-only bars, chips and notes', (
      tester,
    ) async {
      late String id;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          id = await _kenya(
            fx,
            overall: 8,
            aroma: 7,
            flavors: ['berry', 'honey'],
            notes: 'Sweet finish',
          );
        },
      );
      await tapText(tester, 'Kenya');
      expect(find.text('Not rated yet'), findsNothing);
      expect(find.text('8/10'), findsOneWidget);
      expect(find.text('Aroma'), findsOneWidget);
      expect(find.text('Acidity'), findsNothing, reason: 'unset attributes');
      expect(find.text('Berry'), findsOneWidget);
      expect(find.text('Honey'), findsOneWidget);
      expect(find.text('Sweet finish'), findsOneWidget);
      expect(
        find.widgetWithText(FloatingActionButton, 'Edit rating'),
        findsOneWidget,
      );

      final bar = tester.widget<ScoreBar>(scoreBar('Aroma'));
      expect(bar.onChanged, isNull);
      expect(bar.value, 7);
      await tester.tap(scoreBar('Aroma'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(BrewDetailScreen), findsOneWidget);
      expect((await _ratings(rig.db)).single.aroma, 7);
      expect(id, isNotEmpty);
    });

    testWidgets('Remove rating asks, then the brew is unrated again', (
      tester,
    ) async {
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          await _kenya(fx, overall: 8, flavors: ['berry']);
        },
      );
      await tapText(tester, 'Kenya');
      await appBarAction(tester, 'Remove rating');
      expect(find.text('Remove this rating?'), findsOneWidget);
      await tapAndSettle(tester, _inDialog('Cancel'));
      expect(await _ratings(rig.db), hasLength(1));

      await appBarAction(tester, 'Remove rating');
      await tapAndSettle(tester, _inDialog('Remove rating'));
      expect(await _ratings(rig.db), isEmpty);
      expect(await rig.db.select(rig.db.ratingFlavorTags).get(), isEmpty);
      expect(find.text('Not rated yet'), findsOneWidget);
      expect(find.widgetWithText(FloatingActionButton, 'Rate'), findsOneWidget);

      await goBack(tester);
      expect(find.byTooltip('Rate'), findsOneWidget);
      expect(find.text('8/10'), findsNothing);
    });

    testWidgets('deleting the brew deletes its rating', (tester) async {
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          await _kenya(fx, overall: 8, flavors: ['berry']);
        },
      );
      await tapText(tester, 'Kenya');
      await appBarAction(tester, 'Delete');
      await tapAndSettle(tester, _inDialog('Delete'));
      expect(find.byType(BrewDetailScreen), findsNothing);
      expect(await _ratings(rig.db), isEmpty);
      expect(await rig.db.select(rig.db.ratingFlavorTags).get(), isEmpty);
    });

    group('shared confirm path', () {
      final failBrews = brewsRepositoryProvider.overrideWith(
        (ref) => _FailingBrews(
          ref.watch(appDatabaseProvider),
          ref.watch(depletionServiceProvider),
        ),
      );
      final failRatings = ratingsRepositoryProvider.overrideWith(
        (ref) => _FailingRatings(ref.watch(appDatabaseProvider)),
      );

      testWidgets('Delete: cancel changes nothing', (tester) async {
        final rig = await BrewRig.pump(tester, seed: (fx) => _kenya(fx));
        await tapText(tester, 'Kenya');
        await appBarAction(tester, 'Delete');
        await tapAndSettle(tester, _inDialog('Cancel'));
        expect(find.byType(BrewDetailScreen), findsOneWidget);
        expect(await rig.brews(), hasLength(1));
        expect(find.byType(SnackBar), findsNothing);
      });

      testWidgets('Delete: an Exception shows the save error', (tester) async {
        final rig = await BrewRig.pump(
          tester,
          overrides: [failBrews],
          seed: (fx) => _kenya(fx),
        );
        await tapText(tester, 'Kenya');
        await appBarAction(tester, 'Delete');
        await tapAndSettle(tester, _inDialog('Delete'));
        expect(find.text('Couldn’t save. Try again.'), findsOneWidget);
        expect(find.byType(BrewDetailScreen), findsOneWidget);
        expect(await rig.brews(), hasLength(1));
      });

      testWidgets('Remove rating: an Exception shows the save error', (
        tester,
      ) async {
        final rig = await BrewRig.pump(
          tester,
          overrides: [failRatings],
          seed: (fx) => _kenya(fx, overall: 8),
        );
        await tapText(tester, 'Kenya');
        await appBarAction(tester, 'Remove rating');
        await tapAndSettle(tester, _inDialog('Remove rating'));
        expect(find.text('Couldn’t save. Try again.'), findsOneWidget);
        expect(await _ratings(rig.db), hasLength(1));
        expect(find.text('8/10'), findsOneWidget);
      });

      testWidgets('Remove rating: confirm removes, no snack bar', (
        tester,
      ) async {
        final rig = await BrewRig.pump(
          tester,
          seed: (fx) => _kenya(fx, overall: 8),
        );
        await tapText(tester, 'Kenya');
        await appBarAction(tester, 'Remove rating');
        await tapAndSettle(tester, _inDialog('Remove rating'));
        expect(await _ratings(rig.db), isEmpty);
        expect(find.byType(SnackBar), findsNothing);
      });
    });
  });

  group('reminders', () {
    testWidgets('opening the rating screen cancels the reminder', (
      tester,
    ) async {
      late String id;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async {
          id = await _kenya(fx, createdAt: DateTime.now());
        },
      );
      expect(rig.scheduler.scheduled.map((s) => s.id), [id]);
      expect(rig.scheduler.cancelled, isEmpty);
      await _openRating(tester);
      expect(rig.scheduler.cancelled, contains(id));
    });

    testWidgets('a tap on the notification opens the rating (cold start)', (
      tester,
    ) async {
      final scheduler = FakeReminderScheduler();
      await BrewRig.pump(
        tester,
        scheduler: scheduler,
        seed: (fx) async => scheduler.simulateTap(await _kenya(fx)),
      );
      expect(find.byType(RatingScreen), findsOneWidget);
      expect(find.text('Kenya'), findsOneWidget);
      // Back goes to the Diary.
      await goBack(tester);
      expect(find.byType(RatingScreen), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byTooltip('Rate'), findsOneWidget);
    });

    testWidgets('a tap on the notification opens the rating (running app)', (
      tester,
    ) async {
      late String id;
      final rig = await BrewRig.pump(
        tester,
        seed: (fx) async => id = await _kenya(fx),
      );
      expect(find.byType(RatingScreen), findsNothing);
      rig.scheduler.simulateTap(id);
      await tester.pumpAndSettle();
      expect(find.byType(RatingScreen), findsOneWidget);
      await tapScore(tester, 'Overall', 7);
      await tapSave(tester);
      expect(find.text('7/10'), findsOneWidget);
    });

    group('permission', () {
      testWidgets('a new brew with the reminder on asks after the bag prompt', (
        tester,
      ) async {
        final rig = await BrewRig.pump(
          tester,
          seed: (fx) async {
            await fx.lot(await fx.coffee(name: 'Kenya'), weight: 20);
          },
        );
        await rig.openNewBrew();
        await rig.pick('Coffee', 'Kenya');
        await rig.type('Dose', '20');
        await rig.save();
        expect(find.text('Bag finished'), findsOneWidget);
        expect(rig.scheduler.requests, 0, reason: 'dialog still open');
        await tapAndSettle(tester, _inDialog('Archive'));
        expect(rig.scheduler.requests, 1);
        expect(find.byType(BrewFormScreen), findsNothing);
      });

      testWidgets('a plain new brew asks once', (tester) async {
        final rig = await BrewRig.pump(tester);
        await rig.openNewBrew();
        await rig.type('Dose', '18');
        await rig.save();
        expect(await rig.brews(), hasLength(1));
        expect(rig.scheduler.requests, 1);
      });

      testWidgets('with the reminder off a new brew does not ask', (
        tester,
      ) async {
        final rig = await BrewRig.pump(
          tester,
          settings: const AppSettings(ratingReminderMinutes: 0),
        );
        await rig.openNewBrew();
        await rig.type('Dose', '18');
        await rig.save();
        expect(await rig.brews(), hasLength(1));
        expect(rig.scheduler.requests, 0);
      });

      testWidgets('editing a brew does not ask', (tester) async {
        final rig = await BrewRig.pump(tester, seed: _kenya);
        await tapText(tester, 'Kenya');
        await appBarAction(tester, 'Edit');
        await rig.save();
        expect(rig.scheduler.requests, 0);
      });

      testWidgets('Settings: Off to a value asks, value to value does not', (
        tester,
      ) async {
        final rig = await BrewRig.pump(
          tester,
          settings: const AppSettings(ratingReminderMinutes: 0),
        );
        await tapNavDestination(tester, 'Settings');
        await tapText(tester, 'Rating reminder');
        await tapAndSettle(
          tester,
          find.widgetWithText(RadioListTile<int>, '15 minutes'),
        );
        expect(rig.scheduler.requests, 1);
        await tapText(tester, 'Rating reminder');
        await tapAndSettle(
          tester,
          find.widgetWithText(RadioListTile<int>, '30 minutes'),
        );
        expect(rig.scheduler.requests, 1);
      });

      testWidgets('Settings: Notifications are off asks, then opens settings', (
        tester,
      ) async {
        final rig = await BrewRig.pump(
          tester,
          scheduler: FakeReminderScheduler(
            enabled: false,
            requestResult: false,
          ),
        );
        await tapNavDestination(tester, 'Settings');
        expect(find.text('Notifications are off'), findsOneWidget);
        expect(rig.scheduler.requests, 0);
        await tapText(tester, 'Notifications are off');
        expect(rig.scheduler.requests, 1);
        expect(rig.scheduler.settingsOpened, 1);
        expect(find.text('Notifications are off'), findsOneWidget);
      });

      testWidgets('Settings: granting on the second ask hides the row', (
        tester,
      ) async {
        final rig = await BrewRig.pump(
          tester,
          scheduler: FakeReminderScheduler(enabled: false, requestResult: true),
        );
        await tapNavDestination(tester, 'Settings');
        await tapText(tester, 'Notifications are off');
        expect(rig.scheduler.requests, 1);
        expect(rig.scheduler.settingsOpened, 0);
        expect(find.text('Notifications are off'), findsNothing);
      });

      testWidgets('Settings: no warning when enabled or when reminders off', (
        tester,
      ) async {
        await BrewRig.pump(tester);
        await tapNavDestination(tester, 'Settings');
        expect(find.text('Notifications are off'), findsNothing);
      });

      testWidgets('Settings: no warning while the reminder is off', (
        tester,
      ) async {
        await BrewRig.pump(
          tester,
          settings: const AppSettings(ratingReminderMinutes: 0),
          scheduler: FakeReminderScheduler(enabled: false),
        );
        await tapNavDestination(tester, 'Settings');
        expect(find.text('Notifications are off'), findsNothing);
      });
    });
  });

  group('Italian', () {
    testWidgets('rate, edit and remove a rating', (tester) async {
      final rig = await BrewRig.pump(
        tester,
        settings: const AppSettings(locale: Locale('it')),
        seed: _kenya,
      );
      await _openRating(tester, tooltip: 'Valuta');
      expect(find.text('Com’era?'), findsOneWidget);
      expect(find.text('Complessivo'), findsOneWidget);
      expect(find.text('Dettagli del gusto'), findsOneWidget);
      expect(find.text('Note di sapore'), findsOneWidget);
      await tapSave(tester, label: 'Salva');
      expect(find.text('Scegli un voto complessivo'), findsOneWidget);
      await tapScore(tester, 'Complessivo', 8);
      await tapText(tester, 'Dettagli del gusto');
      expect(find.text('Retrogusto'), findsOneWidget);
      await tapScore(tester, 'Corpo', 6);
      await tapSave(tester, label: 'Salva');
      expect(find.text('8/10'), findsOneWidget);
      expect((await _ratings(rig.db)).single.body, 6);

      await tapText(tester, 'Kenya');
      expect(find.text('Valutazione'), findsOneWidget);
      expect(find.text('Corpo'), findsOneWidget);
      expect(find.text('Modifica valutazione'), findsOneWidget);
      await appBarAction(tester, 'Rimuovi valutazione');
      expect(find.text('Rimuovere questa valutazione?'), findsOneWidget);
      await tapAndSettle(tester, _inDialog('Rimuovi valutazione'));
      expect(find.text('Non ancora valutata'), findsOneWidget);
      expect(find.text('Valuta'), findsOneWidget);
      expect(await _ratings(rig.db), isEmpty);
    });

    testWidgets('the settings warning row', (tester) async {
      await BrewRig.pump(
        tester,
        settings: const AppSettings(locale: Locale('it')),
        scheduler: FakeReminderScheduler(enabled: false),
      );
      await tapNavDestination(tester, 'Impostazioni');
      expect(find.text('Le notifiche sono disattivate'), findsOneWidget);
    });
  });
}
