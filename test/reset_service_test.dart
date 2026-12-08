import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neostation/services/credential_store.dart';
import 'package:neostation/services/reset_service.dart';
import 'package:neostation/services/user_data_location_service.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_credential_backends.dart';

/// The media cache's folder name under the user-data directory. Hardcoded in
/// `ConfigService.getMediaPath`, so the tests mirror it.
const String mediaFolderName = 'media';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CredentialStore.debugUseBackends(secure: MemoryBackend(), file: null);
  });

  tearDown(() {
    CredentialStore.debugReset();
  });

  /// A fake custom user-data folder, registered in preferences the way the
  /// setup wizard does, so every path resolver in the service lands in it.
  Future<Directory> fakeUserDataFolder() async {
    final dir = await Directory.systemTemp.createTemp('reset_test_');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UserDataLocationService.customPathKey, dir.path);
    return dir;
  }

  Future<void> writeCredential(String key) async {
    await CredentialStore.write(key, 'secret-value-for-$key');
  }

  group('clearCredentials', () {
    test('clears every key the app stores from every backend', () async {
      final secure = MemoryBackend();
      final file = MemoryBackend();
      CredentialStore.debugUseBackends(secure: secure, file: file);
      for (final key in const [
        'romm_password',
        'romm_api_key',
        'screenscraper_password',
        'ra_api_key',
        'auth_token',
        'neoassets_scrape_api_key',
      ]) {
        await writeCredential(key);
      }

      await ResetService.clearCredentials();

      for (final key in const [
        'romm_password',
        'romm_api_key',
        'screenscraper_password',
        'ra_api_key',
        'auth_token',
        'neoassets_scrape_api_key',
      ]) {
        expect(await CredentialStore.read(key), isNull, reason: key);
        expect(secure.values, isNot(contains(key)));
        expect(file.values, isNot(contains(key)));
      }
    });
  });

  group('clearPreferences', () {
    test('removes every SharedPreferences key the app wrote', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        UserDataLocationService.customPathKey,
        '/unused/after/reset',
      );
      await prefs.setInt('startup_theme_background', 0xFF15191e);
      await prefs.setInt('startup_theme_foreground', 0xFFecf9ff);
      await prefs.setInt('startup_theme_primary', 0xFF605dff);
      await prefs.setBool('game_session_active', true);
      await prefs.setString('game_session_system_folder', 'nes');
      await prefs.setString('game_session_filename', 'game.nes');
      await prefs.setInt('game_session_start_timestamp', 1234);
      await prefs.setInt('game_session_played_seconds', 5678);
      await prefs.setBool('game_session_skip_startup_scan', true);
      await prefs.setBool('setup_completed_prefs', true);
      await prefs.setString('neoassets_scrape_account', 'someone');
      await prefs.setBool('neoassets_scrape_guest', true);

      await ResetService.clearPreferences();

      final keys = prefs.getKeys();
      expect(keys, isNot(contains(UserDataLocationService.customPathKey)));
      expect(keys, isNot(contains('startup_theme_background')));
      expect(keys, isNot(contains('startup_theme_foreground')));
      expect(keys, isNot(contains('startup_theme_primary')));
      expect(keys, isNot(contains('game_session_active')));
      expect(keys, isNot(contains('game_session_system_folder')));
      expect(keys, isNot(contains('game_session_filename')));
      expect(keys, isNot(contains('game_session_start_timestamp')));
      expect(keys, isNot(contains('game_session_played_seconds')));
      expect(keys, isNot(contains('game_session_skip_startup_scan')));
      expect(keys, isNot(contains('setup_completed_prefs')));
      expect(keys, isNot(contains('neoassets_scrape_account')));
      expect(keys, isNot(contains('neoassets_scrape_guest')));
    });
  });

  group('clearDatabase', () {
    test('deletes the database and its sidecars, not the folder', () async {
      final dir = await fakeUserDataFolder();
      for (final name in const [
        'data.sqlite',
        'data.sqlite-journal',
        'data.sqlite-wal',
        'data.sqlite-shm',
      ]) {
        await File(p.join(dir.path, name)).writeAsString('x');
      }

      await ResetService.clearDatabase();

      for (final name in const [
        'data.sqlite',
        'data.sqlite-journal',
        'data.sqlite-wal',
        'data.sqlite-shm',
      ]) {
        expect(
          File(p.join(dir.path, name)).existsSync(),
          isFalse,
          reason: name,
        );
      }
      expect(dir.existsSync(), isTrue);
    });
  });

  group('clearMediaCache', () {
    test(
      'deletes the media directory including the RomM cover cache',
      () async {
        final dir = await fakeUserDataFolder();
        final covers = p.join(
          dir.path,
          mediaFolderName,
          RommCoverPath.directoryName,
        );
        Directory(covers).createSync(recursive: true);
        await File(p.join(covers, '1.jpg')).writeAsString('cover');
        final rom = p.join(dir.path, 'roms', 'game.nes');
        Directory(p.dirname(rom)).createSync(recursive: true);
        await File(rom).writeAsBytes([1, 2, 3]);

        await ResetService.clearMediaCache();

        expect(
          Directory(p.join(dir.path, mediaFolderName)).existsSync(),
          isFalse,
        );
        expect(File(rom).existsSync(), isTrue);
      },
    );
  });

  group('clearLog', () {
    test('deletes the log file and its rotated copy', () async {
      final dir = await fakeUserDataFolder();
      await File(p.join(dir.path, 'app.log')).writeAsString('log lines');
      await File(p.join(dir.path, 'app.log.old')).writeAsString('old log');

      await ResetService.clearLog();

      expect(File(p.join(dir.path, 'app.log')).existsSync(), isFalse);
      expect(File(p.join(dir.path, 'app.log.old')).existsSync(), isFalse);
    });
  });

  group('steps', () {
    test('run in the order the spec requires', () async {
      final steps = await ResetService.steps();
      expect(steps.map((s) => s.store), [
        ResetService.storeCredentials,
        ResetService.storePreferences,
        ResetService.storeDatabase,
        ResetService.storeMediaCache,
        ResetService.storeLog,
        ResetService.storeAppFiles,
        ResetService.storeSafGrants,
      ]);
    });
  });

  group('clearAppFiles', () {
    ResetUserDataLocation locationFor(
      String path, {
      required bool isCustom,
      String? defaultPath,
    }) => ResetUserDataLocation(
      path: path,
      isCustom: isCustom,
      mediaPath: p.join(path, mediaFolderName),
      logFilePath: p.join(path, 'app.log'),
      databasePath: p.join(path, 'data.sqlite'),
      defaultPath: defaultPath ?? path,
    );

    test('the default folder ends empty but remains', () async {
      final root = await Directory.systemTemp.createTemp('reset_default_');
      addTearDown(() => root.deleteSync(recursive: true));
      final dir = Directory(p.join(root.path, 'user-data'))..createSync();
      await File(p.join(dir.path, 'credentials.enc')).writeAsString('x');
      await File(p.join(dir.path, 'credentials.key')).writeAsString('x');
      await File(p.join(dir.path, 'systems', 'nes.json'))
          .create(recursive: true);
      await File(p.join(dir.path, 'themes', 't', 'a.json'))
          .create(recursive: true);
      await File(p.join(dir.path, 'stray.txt')).writeAsString('x');

      await ResetService.clearAppFiles(
        location: locationFor(dir.path, isCustom: false),
      );

      expect(dir.existsSync(), isTrue);
      expect(dir.listSync(), isEmpty);
    });

    test('a custom folder keeps its roms and loses the named files', () async {
      final dir = await Directory.systemTemp.createTemp('reset_custom_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final owned = [
        'credentials.enc',
        'credentials.key',
        p.join('systems', 'nes.json'),
        p.join('themes', 't', 'a.json'),
      ];
      final foreign = [
        p.join('roms', 'snes', 'game.sfc'),
        p.join('saves', 'a.sav'),
        p.join('states', 'a.state'),
        p.join('bios', 'scph.bin'),
      ];
      for (final name in [...owned, ...foreign]) {
        await File(p.join(dir.path, name)).create(recursive: true);
      }

      await ResetService.clearAppFiles(
        location: locationFor(
          dir.path,
          isCustom: true,
          defaultPath: '/somewhere/else/user-data',
        ),
      );

      for (final name in owned) {
        expect(
          File(p.join(dir.path, name)).existsSync(),
          isFalse,
          reason: name,
        );
      }
      expect(Directory(p.join(dir.path, 'systems')).existsSync(), isFalse);
      expect(Directory(p.join(dir.path, 'themes')).existsSync(), isFalse);
      for (final name in foreign) {
        expect(File(p.join(dir.path, name)).existsSync(), isTrue, reason: name);
      }
    });

    test('ra_cache and temp go, roms stays, in a custom folder', () async {
      final dir = await Directory.systemTemp.createTemp('reset_owned_');
      addTearDown(() => dir.deleteSync(recursive: true));
      await File(p.join(dir.path, 'ra_cache', 'achievement.json'))
          .create(recursive: true);
      await File(p.join(dir.path, 'temp', 'nes', 'game.zip', 'game.nes'))
          .create(recursive: true);
      final rom = File(p.join(dir.path, 'roms', 'nes', 'game.nes'));
      await rom.create(recursive: true);
      await rom.writeAsBytes([1]);

      await ResetService.clearAppFiles(
        location: locationFor(
          dir.path,
          isCustom: true,
          defaultPath: '/somewhere/else/user-data',
        ),
      );

      expect(Directory(p.join(dir.path, 'ra_cache')).existsSync(), isFalse);
      expect(Directory(p.join(dir.path, 'temp')).existsSync(), isFalse);
      expect(rom.existsSync(), isTrue);
    });

    test('a symlinked owned entry is unlinked, never followed', () async {
      final dir = await Directory.systemTemp.createTemp('reset_link_');
      addTearDown(() => dir.deleteSync(recursive: true));
      // The target lives OUTSIDE the folder; the reset must not touch it.
      final outside = await Directory.systemTemp.createTemp('reset_target_');
      addTearDown(() => outside.deleteSync(recursive: true));
      final targetFile = File(p.join(outside.path, 'pack', 't.json'));
      await targetFile.create(recursive: true);
      await Link(p.join(dir.path, 'themes'))
          .create(p.join(outside.path, 'pack'));

      await ResetService.clearAppFiles(
        location: locationFor(
          dir.path,
          isCustom: true,
          defaultPath: '/somewhere/else/user-data',
        ),
      );

      expect(Link(p.join(dir.path, 'themes')).existsSync(), isFalse);
      expect(targetFile.existsSync(), isTrue);
      expect(Directory(p.join(outside.path, 'pack')).existsSync(), isTrue);
    });

    test('the default folder ends empty and the folder itself is kept (ra_cache and temp included)', () async {
      final root = await Directory.systemTemp.createTemp('reset_default2_');
      addTearDown(() => root.deleteSync(recursive: true));
      final dir = Directory(p.join(root.path, 'user-data'))..createSync();
      await File(p.join(dir.path, 'ra_cache', 'achievement.json'))
          .create(recursive: true);
      await File(p.join(dir.path, 'temp', 'nes', 'game.zip', 'game.nes'))
          .create(recursive: true);

      await ResetService.clearAppFiles(
        location: locationFor(dir.path, isCustom: false),
      );

      expect(dir.existsSync(), isTrue);
      expect(dir.listSync(), isEmpty);
    });

    test('refuses to empty a folder that is not clearly the default', () async {
      final dir = await Directory.systemTemp.createTemp('reset_refuse_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File(p.join(dir.path, 'precious.txt'))
        ..writeAsStringSync('x');

      // Not named user-data, even though it matches the default path.
      await expectLater(
        ResetService.clearAppFiles(
          location: locationFor(dir.path, isCustom: false),
        ),
        throwsA(isA<StateError>()),
      );
      // Does not match the resolved default.
      await expectLater(
        ResetService.clearAppFiles(
          location: locationFor(
            dir.path,
            isCustom: false,
            defaultPath: '/elsewhere/user-data',
          ),
        ),
        throwsA(isA<StateError>()),
      );
      for (final bad in const ['', '/']) {
        await expectLater(
          ResetService.clearAppFiles(
            location: locationFor(bad, isCustom: false),
          ),
          throwsA(isA<StateError>()),
          reason: 'path "$bad"',
        );
      }
      final home = Platform.environment['HOME'] ?? '';
      if (home.isNotEmpty) {
        await expectLater(
          ResetService.clearAppFiles(
            location: locationFor(home, isCustom: false),
          ),
          throwsA(isA<StateError>()),
        );
      }
      expect(file.existsSync(), isTrue);
    });
  });

  group('runSteps', () {
    test(
      'continues past a throwing clearer and names it in the summary',
      () async {
        final dir = await fakeUserDataFolder();
        final logFile = File(p.join(dir.path, 'app.log'));
        await logFile.writeAsString('log lines');

        var logCleared = false;
        final summary = await ResetService.runSteps([
          const ResetStep(ResetService.storeMediaCache, _throwingClearer),
          ResetStep(ResetService.storeLog, () async {
            await ResetService.clearLog();
            logCleared = true;
          }),
        ]);

        expect(summary.failed.keys, [ResetService.storeMediaCache]);
        expect(summary.failed[ResetService.storeMediaCache], contains('boom'));
        expect(summary.cleared, [ResetService.storeLog]);
        expect(logCleared, isTrue);
        expect(logFile.existsSync(), isFalse);
      },
    );
  });

  group('resetAll', () {
    test(
      'clears every store and leaves a custom folder\'s roms untouched',
      () async {
        final dir = await fakeUserDataFolder();
        await File(p.join(dir.path, 'data.sqlite')).writeAsString('db');
        await File(p.join(dir.path, 'data.sqlite-journal')).writeAsString('j');
        final mediaFile = File(
          p.join(dir.path, mediaFolderName, 'box2D', 'art.png'),
        );
        await mediaFile.create(recursive: true);
        await mediaFile.writeAsBytes([1]);
        await File(p.join(dir.path, 'app.log')).writeAsString('log');
        final rom = File(p.join(dir.path, 'roms', 'snes', 'game.sfc'));
        await rom.create(recursive: true);
        await rom.writeAsBytes([2]);
        final bios = File(p.join(dir.path, 'bios', 'scph.bin'));
        await bios.create(recursive: true);
        await bios.writeAsBytes([3]);

        final summary = await ResetService.resetAll();

        expect(summary.isFullyCleared, isTrue, reason: '${summary.failed}');
        expect(
          summary.cleared,
          containsAllInOrder([
            ResetService.storeCredentials,
            ResetService.storePreferences,
            ResetService.storeDatabase,
            ResetService.storeMediaCache,
            ResetService.storeLog,
            ResetService.storeSafGrants,
          ]),
        );
        expect(File(p.join(dir.path, 'data.sqlite')).existsSync(), isFalse);
        expect(
          File(p.join(dir.path, 'data.sqlite-journal')).existsSync(),
          isFalse,
        );
        expect(
          Directory(p.join(dir.path, mediaFolderName)).existsSync(),
          isFalse,
        );
        expect(File(p.join(dir.path, 'app.log')).existsSync(), isFalse);
        expect(rom.existsSync(), isTrue);
        expect(bios.existsSync(), isTrue);
        expect(dir.existsSync(), isTrue);
        // The custom path was forgotten, so the wizard asks for it again.
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(UserDataLocationService.customPathKey), isNull);
      },
    );

    test('a locked media file does not stop the other clearers', () async {
      final dir = await fakeUserDataFolder();
      final mediaDir = Directory(p.join(dir.path, mediaFolderName));
      await mediaDir.create(recursive: true);
      await File(p.join(mediaDir.path, 'art.png')).writeAsBytes([1]);
      final logFile = File(p.join(dir.path, 'app.log'));
      await logFile.writeAsString('log lines');

      // A directory without write permission refuses every deletion inside
      // it, standing in for the locked-file scenario on a POSIX host.
      await Process.run('chmod', ['555', mediaDir.path]);
      try {
        final summary = await ResetService.resetAll();

        expect(summary.failed.keys, [ResetService.storeMediaCache]);
        // The log and the grants after it were still cleared.
        expect(summary.cleared, contains(ResetService.storeLog));
        expect(summary.cleared, contains(ResetService.storeSafGrants));
        expect(logFile.existsSync(), isFalse);
        expect(dir.existsSync(), isTrue);
      } finally {
        await Process.run('chmod', ['755', mediaDir.path]);
      }
    });
  });
}

Future<void> _throwingClearer() async {
  throw StateError('boom');
}

/// The RomM cover cache's directory name, kept here because the real constant
/// lives under `lib/services/romm/`, which a unit test about paths need not
/// drag in.
class RommCoverPath {
  static const String directoryName = 'romm_covers';
}
