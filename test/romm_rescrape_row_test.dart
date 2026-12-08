import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neostation/data/datasources/sqlite_migrations.dart';
import 'package:neostation/l10n/app_locale.dart';
import 'package:neostation/models/game_model.dart';
import 'package:neostation/models/romm_metadata_fetch.dart';
import 'package:neostation/models/system_model.dart';
import 'package:neostation/providers/file_provider.dart';
import 'package:neostation/providers/romm_provider.dart';
import 'package:neostation/repositories/romm_save_map_repository.dart';
import 'package:neostation/repositories/scraper_repository.dart';
import 'package:neostation/screens/game_screen/game_settings_dialog/game_settings_scrapping_tab.dart';
import 'package:neostation/services/global_notification_service.dart';
import 'package:neostation/services/sfx_service.dart';
import 'package:neostation/services/user_data_location_service.dart';
import 'package:neostation/themes/chrome_surface.dart';
import 'package:neostation/themes/corner_radii.dart';
import 'package:neostation/utils/user_data_move_guard.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'database_test_helper.dart';

/// The "Rescrape from RomM" row in a game's Scrapping tab (NEO-109): it says
/// why it can't run (RomM not connected, game not linked), and otherwise asks
/// RomM for the game, by touch or from the controller.

const _snes = SystemModel(
  id: 'snes',
  folderName: 'snes',
  realName: 'Super Nintendo',
  iconImage: '',
  color: '#000000',
  folders: ['snes'],
);

const _game = GameModel(
  romname: 'Game (USA).sfc',
  realname: 'Game (USA)',
  name: 'Game (USA)',
  year: '',
  developer: '',
  publisher: 'Publisher when the dialog opened',
  genre: '',
  players: '',
  rating: 0,
  romPath: '/roms/snes/Game (USA).sfc',
  systemId: 'snes',
);

class _FakeRomm extends RommProvider {
  bool connected = false;
  RommMetadataOutcome outcome = const RommMetadataOutcome(
    kind: RommMetadataOutcomeKind.filled,
    columnsWritten: 1,
  );

  /// When set, a fetch waits for it before answering [outcome].
  Completer<void>? hold;
  final calls = <(String, String, RommMetadataMode)>[];

  @override
  bool get isConnected => connected;

  @override
  Future<bool> ensureAccountChecked() async => true;

  @override
  Future<RommMetadataOutcome> fetchMetadata({
    required GameModel game,
    required SystemModel system,
    required RommMetadataMode mode,
    required FileProvider fileProvider,
  }) async {
    calls.add((game.romname, system.folderName, mode));
    await hold?.future;
    return outcome;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final helper = DatabaseTestHelper();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await FlutterLocalization.instance.ensureInitialized();
    FlutterLocalization.instance.init(
      mapLocales: [MapLocale('en', AppLocale.en)],
      initLanguageCode: 'en',
    );
    SfxService().setEnabled(false);
  });

  late _FakeRomm romm;
  late int updates;
  final tabKey = GlobalKey<GameSettingsScrappingTabState>();

  setUp(() async {
    final db = await helper.setUp();
    await db.execute(SqliteMigrations.createAppRommRomMapTableSql);
    romm = _FakeRomm();
    updates = 0;
  });

  tearDown(() async => helper.tearDown());

  String en(String key) => AppLocale.en[key] as String;

  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<RommProvider>.value(
        value: romm,
        child: ScreenUtilInit(
          designSize: const Size(640, 480),
          builder: (context, child) => MaterialApp(
            localizationsDelegates:
                FlutterLocalization.instance.localizationsDelegates,
            supportedLocales: FlutterLocalization.instance.supportedLocales,
            theme: ThemeData(
              extensions: [ChromeSurface.standard(), CornerRadii.m()],
            ),
            home: Scaffold(
              body: GameSettingsScrappingTab(
                key: tabKey,
                game: _game,
                system: _snes,
                fileProvider: FileProvider(),
                isAllMode: false,
                onGameUpdated: () => updates++,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Presses the row and lets what it starts finish: the success path waits
  /// on real file and database work, which the test clock doesn't run.
  Future<void> press(
    WidgetTester tester,
    Future<void> Function() action,
  ) async {
    await tester.runAsync(action);
    // Real I/O and the test clock's microtasks take turns until it's done.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
  }

  /// Presses the row, then picks [mode] in the chooser it opens.
  Future<void> rescrape(
    WidgetTester tester, {
    RommMetadataMode mode = RommMetadataMode.fillGaps,
  }) async {
    await press(
      tester,
      () => tester.tap(find.text(en(AppLocale.rescrapeFromRomm))),
    );
    expect(
      find.text(en(AppLocale.rommFetchMetadataChooserTitle)),
      findsOneWidget,
    );
    final option = mode == RommMetadataMode.fillGaps
        ? AppLocale.rommFetchMetadataFillGapsOption
        : AppLocale.rommFetchMetadataReplaceOption;
    await press(tester, () => tester.tap(find.text(en(option))));
  }

  Future<void> link() => RommSaveMapRepository.putMapping(
    source: RommLinkSource.auto,
    romname: 'Game (USA).sfc',
    systemFolder: 'snes',
    rommRomId: 42,
  );

  testWidgets('not connected to RomM: it says so and asks nothing', (
    tester,
  ) async {
    await link();
    await mount(tester);

    expect(find.text(en(AppLocale.rescrapeFromRomm)), findsOneWidget);
    expect(find.text(en(AppLocale.rommNotConnected)), findsOneWidget);
    await tester.tap(find.text(en(AppLocale.rescrapeFromRomm)));
    await tester.pumpAndSettle();
    expect(romm.calls, isEmpty);
  });

  testWidgets('a game not linked to RomM: it says so and asks nothing', (
    tester,
  ) async {
    romm.connected = true;
    await mount(tester);

    expect(find.text(en(AppLocale.rommLinkStateNotLinked)), findsOneWidget);
    await press(
      tester,
      () => tester.tap(find.text(en(AppLocale.rescrapeFromRomm))),
    );
    expect(romm.calls, isEmpty);
    expect(
      find.text(en(AppLocale.rommLinkStateNotLinked)),
      findsOneWidget,
      reason: 'the row went back from "Scraping…"',
    );
  });

  testWidgets('connected and linked: a tap rescrapes it from RomM', (
    tester,
  ) async {
    romm.connected = true;
    await link();
    await mount(tester);

    expect(find.text(en(AppLocale.rommNotConnected)), findsNothing);
    expect(find.text(en(AppLocale.rommLinkStateNotLinked)), findsNothing);
    await rescrape(tester);

    expect(romm.calls, [('Game (USA).sfc', 'snes', RommMetadataMode.fillGaps)]);
    expect(updates, 1, reason: 'the game list refreshes the game');
  });

  testWidgets('Replace all in the chooser runs the writer in replace mode', (
    tester,
  ) async {
    romm.connected = true;
    await link();
    await mount(tester);

    await rescrape(tester, mode: RommMetadataMode.replace);

    expect(romm.calls, [('Game (USA).sfc', 'snes', RommMetadataMode.replace)]);
  });

  testWidgets('cancelling the chooser starts nothing', (tester) async {
    romm.connected = true;
    await link();
    await mount(tester);

    await press(
      tester,
      () => tester.tap(find.text(en(AppLocale.rescrapeFromRomm))),
    );
    await press(tester, () => tester.tap(find.text(en(AppLocale.cancel))));

    expect(romm.calls, isEmpty);
    expect(updates, 0);
  });

  testWidgets('a failure leaves the game as it was', (tester) async {
    romm.connected = true;
    romm.outcome = const RommMetadataOutcome.failed('boom');
    await link();
    await mount(tester);

    await rescrape(tester);

    expect(romm.calls, hasLength(1));
    expect(updates, 0);
  });

  testWidgets('from the controller: the third row, after Identify', (
    tester,
  ) async {
    romm.connected = true;
    await link();
    await mount(tester);

    final tab = tabKey.currentState!;
    tab.moveDown();
    tab.moveDown();
    await tester.pump();
    await press(tester, () async => tab.trigger());
    await press(
      tester,
      () =>
          tester.tap(find.text(en(AppLocale.rommFetchMetadataFillGapsOption))),
    );

    expect(romm.calls, hasLength(1));
  });

  testWidgets('linked in the Manage tab after the dialog opened: the press '
      'finds the link', (tester) async {
    romm.connected = true;
    await mount(tester);
    expect(find.text(en(AppLocale.rommLinkStateNotLinked)), findsOneWidget);

    await link();
    await rescrape(tester);

    expect(romm.calls, hasLength(1));
  });

  testWidgets('during a user-data move: it is refused and says why', (
    tester,
  ) async {
    romm.connected = true;
    await link();
    await mount(tester);
    UserDataLocationService.debugMoving = true;
    addTearDown(() {
      UserDataLocationService.debugMoving = false;
      GlobalNotificationService().dismiss(userDataMoveRunningNoticeId);
    });

    await press(
      tester,
      () => tester.tap(find.text(en(AppLocale.rescrapeFromRomm))),
    );

    expect(romm.calls, isEmpty, reason: 'its art would stay in the old folder');
    expect(updates, 0);
    expect(
      GlobalNotificationService().notifier.value.map((n) => n.id),
      contains(userDataMoveRunningNoticeId),
    );
  });

  testWidgets('while it runs, Force Rescrape doesn\'t start', (tester) async {
    romm.connected = true;
    romm.hold = Completer<void>();
    await link();
    await mount(tester);

    await rescrape(tester);
    final before = GlobalNotificationService().notifier.value.length;
    // Without a ScreenScraper account a Force Rescrape that starts posts a
    // notice at once; one that doesn't start posts nothing.
    await press(
      tester,
      () => tester.tap(find.text(en(AppLocale.forceRescrape))),
    );

    expect(
      GlobalNotificationService().notifier.value.length,
      before,
      reason: 'Force Rescrape started alongside',
    );
    romm.outcome = const RommMetadataOutcome.failed('boom');
    romm.hold!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('the dialog closed while it runs: the game list still '
      'refreshes', (tester) async {
    romm.connected = true;
    romm.hold = Completer<void>();
    await link();
    await mount(tester);

    await rescrape(tester);
    await tester.pumpWidget(const SizedBox());
    await press(tester, () async => romm.hold!.complete());

    expect(updates, 1);
  });

  testWidgets('with a row, the editor shows its values, not the game as it '
      'was when the dialog opened', (tester) async {
    await ScraperRepository.saveGameMetadata(
      {'filename': 'Game (USA).sfc', 'real_name': 'From the row'},
      'snes',
      source: MetadataSource.manual,
    );
    await mount(tester);

    expect(find.text('Publisher when the dialog opened'), findsNothing);
  });

  testWidgets(
    'not busy, Force Rescrape does start (the busy test\'s control)',
    (tester) async {
      await mount(tester);
      final before = GlobalNotificationService().notifier.value.length;

      await press(
        tester,
        () => tester.tap(find.text(en(AppLocale.forceRescrape))),
      );

      expect(GlobalNotificationService().notifier.value.length, before + 1);
    },
  );

  testWidgets('saving edits takes the row out of ES-DE\'s hands', (
    tester,
  ) async {
    await ScraperRepository.saveGameMetadata(
      {
        'filename': 'Game (USA).sfc',
        'real_name': 'Imported',
        'esde_imported': 1,
      },
      'snes',
      source: MetadataSource.esde,
    );
    await mount(tester);

    // Save is the host dialog's footer action, which calls the tab's save.
    await press(tester, () async => tabKey.currentState!.save());

    final row = await ScraperRepository.getGameMetadata(
      'snes',
      'Game (USA).sfc',
    );
    expect(row?['esde_imported'], 0);
  });
}
