import 'package:flutter_test/flutter_test.dart';
import 'package:neostation/l10n/app_locale.dart';
import 'package:neostation/models/romm_scrape_step.dart';
import 'package:neostation/services/metadata_provider_service.dart';
import 'package:neostation/services/screenscraper_service.dart';

/// The per-game chain with NeoAssets as the active provider: RomM goes
/// first, and NeoAssets runs only for what RomM did not supply.
// Governing: ADR-0006, SPEC-0006 REQ "RomM Scrape Step"
void main() {
  final neoAssetsCalls = <String>[];
  final targets = <RommScrapeTarget>[];

  setUp(() {
    neoAssetsCalls.clear();
    targets.clear();
    MetadataProviderService.activeOverride = () async =>
        MetadataProviderKind.neoAssets;
    MetadataProviderService.neoAssetsScrapeOverride = (romName) async {
      neoAssetsCalls.add(romName);
      return {'success': true, 'message': AppLocale.scrapeSuccessful};
    };
  });

  tearDown(() {
    MetadataProviderService.activeOverride = null;
    MetadataProviderService.neoAssetsScrapeOverride = null;
  });

  RommScrapeStep stepAnswering(RommScrapeStepStatus status) => (target) async {
    targets.add(target);
    return RommScrapeStepResult(status: status);
  };

  Future<Map<String, dynamic>> scrape({
    RommScrapeStep? rommStep,
    bool forceOverwrite = false,
  }) => MetadataProviderService.scrapeSingleGame(
    appSystemId: 'snes',
    romName: 'ct.sfc',
    systemFolder: 'snes',
    romPath: '/roms/snes/ct.sfc',
    forceOverwrite: forceOverwrite,
    rommStep: rommStep,
  );

  test('a game RomM scraped never reaches NeoAssets', () async {
    final result = await scrape(
      rommStep: stepAnswering(RommScrapeStepStatus.scraped),
    );

    expect(neoAssetsCalls, isEmpty);
    expect(result['success'], isTrue);
    expect(result['source'], ScreenScraperService.scrapeSourceRomm);
    expect(result['rommAttempted'], isTrue);
  });

  test('RomM with nothing falls through to NeoAssets', () async {
    final result = await scrape(
      rommStep: stepAnswering(RommScrapeStepStatus.empty),
      forceOverwrite: true,
    );

    expect(neoAssetsCalls, ['ct.sfc']);
    expect(result['success'], isTrue);
    expect(result['source'], MetadataProviderService.scrapeSourceNeoAssets);
    expect(result['rommAttempted'], isTrue);
    expect(targets.single.filename, 'ct.sfc');
    expect(targets.single.appSystemId, 'snes');
    expect(targets.single.forceOverwrite, isTrue);
  });

  test(
    'an already-complete RomM row still offers NeoAssets the rest',
    () async {
      await scrape(
        rommStep: stepAnswering(RommScrapeStepStatus.alreadyComplete),
      );

      expect(neoAssetsCalls, ['ct.sfc']);
    },
  );

  test(
    'a step that throws is a failed step, and NeoAssets still runs',
    () async {
      final result = await scrape(rommStep: (_) async => throw StateError('x'));

      expect(neoAssetsCalls, ['ct.sfc']);
      expect(result['source'], MetadataProviderService.scrapeSourceNeoAssets);
    },
  );

  test(
    'an unreachable RomM is reported as such, not as "had nothing"',
    () async {
      final result = await scrape(
        rommStep: stepAnswering(RommScrapeStepStatus.serverSkipped),
      );

      expect(neoAssetsCalls, ['ct.sfc']);
      expect(result['rommUnavailable'], isTrue);
    },
  );

  test('RomM with nothing is not reported as unreachable', () async {
    final result = await scrape(
      rommStep: stepAnswering(RommScrapeStepStatus.notFound),
    );

    expect(result['rommUnavailable'], isFalse);
  });

  test('without RomM, NeoAssets runs and RomM is not claimed', () async {
    final result = await scrape();

    expect(neoAssetsCalls, ['ct.sfc']);
    expect(result['source'], MetadataProviderService.scrapeSourceNeoAssets);
    expect(result['rommAttempted'], isFalse);
  });

  test('a NeoAssets failure keeps its own message', () async {
    MetadataProviderService.neoAssetsScrapeOverride = (_) async => {
      'success': false,
      'message': AppLocale.scrapeGameNotFound,
    };

    final result = await scrape(
      rommStep: stepAnswering(RommScrapeStepStatus.notLinked),
    );

    expect(result['success'], isFalse);
    expect(result['message'], AppLocale.scrapeGameNotFound);
    expect(result['source'], MetadataProviderService.scrapeSourceNeoAssets);
  });
}
