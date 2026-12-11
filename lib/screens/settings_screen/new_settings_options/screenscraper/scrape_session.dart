import 'package:flutter/material.dart';
import 'package:flutter_localization/flutter_localization.dart';
import 'package:provider/provider.dart';
import 'package:neostation/l10n/app_locale.dart';
import 'package:neostation/providers/file_provider.dart';
import 'package:neostation/providers/romm_provider.dart';
import 'package:neostation/services/romm/romm_server_guard.dart';
import 'package:neostation/providers/scraping_provider.dart';
import 'package:neostation/services/global_notification_service.dart';
import 'package:neostation/services/logger_service.dart';
import 'package:neostation/services/screenscraper_service.dart';
import 'package:neostation/services/screenscraper/screenscraper_exceptions.dart';
import 'package:neostation/widgets/custom_notification.dart';
import 'package:neostation/utils/user_data_move_guard.dart';

final _log = LoggerService.instance;

/// Starts a full scrape session: syncs system IDs, then scrapes every
/// enabled system, reporting progress through the persistent global
/// notification. A connected RomM server takes part as the first source, and
/// is enough on its own when no ScreenScraper account is signed in.
///
/// The session outlives the widget that started it, so leaving the settings
/// screen mid-scrape lets it finish and report through the notification.
/// [onFinished] runs once the session ends, whatever the outcome.
Future<void> startScrapeSession(
  BuildContext context, {
  VoidCallback? onFinished,
}) async {
  // Refused during a user-data move: scraped art would stay in the old folder.
  if (refuseWhileUserDataMoves()) {
    onFinished?.call();
    return;
  }

  final scrapingProvider = context.read<ScrapingProvider>();
  const notificationId = 'scraping_progress';

  // Resolve strings before any async gap so the completion updates below
  // (which may run after the settings screen is gone) can use them safely.
  final localeScrapingInProgress = AppLocale.scrapingInProgress.getString(
    context,
  );
  final localeSyncError = AppLocale.syncError.getString(context);
  final localeAllGamesUpToDate = AppLocale.allGamesUpToDate.getString(context);
  final localeScrapingCompleted = AppLocale.scrapingCompleted.getString(
    context,
  );
  final localeScrapingCancelled = AppLocale.scrapingCancelled.getString(
    context,
  );
  final localeMetadataError = AppLocale.metadataError.getString(context);
  final localeRommUnreachableStopped = AppLocale.scrapeStoppedRommUnreachable
      .getString(context);
  final localeScrapeQuotaExceeded = AppLocale.scrapeQuotaExceeded.getString(
    context,
  );

  final rommProvider = context.read<RommProvider>();
  final fileProvider = context.read<FileProvider>();

  final credentials = await ScreenScraperService.getSavedCredentials();
  final maxThreads = int.tryParse(credentials?['maxthreads'] ?? '4') ?? 4;
  // RomM takes part when it is connected; the step is null otherwise.
  // One guard for the whole run, so the service can report what it did and a
  // cancel interrupts a Retry-After pause.
  final rommGuard = RommServerGuard(
    shouldStop: () => !scrapingProvider.isScraping,
  );
  final rommStep = await rommProvider.bulkScrapeStep(
    fileProvider,
    guard: rommGuard,
  );

  // The run needs ScreenScraper credentials or a connected RomM; with
  // neither it refuses here, before anything is started.
  if (!ScreenScraperService.canStartBulkScrape(
    credentials: credentials,
    rommStep: rommStep,
  )) {
    if (context.mounted) {
      AppNotification.showNotification(
        context,
        AppLocale.scrapeBulkNoSourceAvailable.getString(context),
        type: NotificationType.error,
      );
    }
    return;
  }
  final rommOnly = credentials == null;
  if (rommOnly && context.mounted) {
    AppNotification.showNotification(
      context,
      AppLocale.scrapeBulkRommOnlyStarted.getString(context),
      type: NotificationType.info,
    );
  } else if (rommStep != null && context.mounted) {
    // Both sources: say which goes first, so the tally that follows reads.
    AppNotification.showNotification(
      context,
      AppLocale.scrapeBulkRommFirstStarted.getString(context),
      type: NotificationType.info,
    );
  }

  scrapingProvider.startScraping(maxThreads: maxThreads);

  try {
    // Show the persistent progress notification up front. Its progress bar
    // is kept in sync by the app-level ScrapingNotificationListener, so it
    // keeps advancing regardless of which screen is visible.
    GlobalNotificationService().show(
      id: notificationId,
      message: localeScrapingInProgress,
      type: GlobalNotificationType.info,
      progress: 0,
      ongoing: true,
    );

    _log.i('Step 1: Synchronizing system IDs...');
    final syncSuccess = await ScreenScraperService.syncSystemIds();

    if (!syncSuccess) {
      if (!rommOnly) {
        GlobalNotificationService().update(
          id: notificationId,
          message: localeSyncError,
          type: GlobalNotificationType.error,
          progress: null,
        );
        scrapingProvider.stopScraping();
        return;
      }
      // The ScreenScraper system sync needs credentials, so it cannot
      // succeed on a RomM-only run; the run goes ahead with the systems
      // that are already mapped.
      _log.w('ScreenScraper system sync failed; continuing with RomM only');
    }

    _log.i('Step 2: Starting metadata scraping...');
    // The context is only used inside the service for the final summary
    // dialog, which is itself guarded by `context.mounted`, so starting the
    // session is safe even after the settings screen was disposed mid-sync.
    // Not returning early lets the background session finish and the global
    // notification report the result after the user moved elsewhere.
    final scrapingSuccess = await ScreenScraperService.startMetadataScraping(
      // ignore: use_build_context_synchronously
      context,
      scrapingProvider,
      shouldCancel: () => !scrapingProvider.isScraping,
      rommStep: rommStep,
      rommGuard: rommGuard,
    );

    if (scrapingSuccess) {
      if (scrapingProvider.successfulGames > 0) {
        scrapingProvider.markArtworkUpdated();
      }
      final summary = scrapingProvider.totalGames > 0
          ? '${scrapingProvider.processedGames} / ${scrapingProvider.totalGames}'
          : '';
      final message = scrapingProvider.totalGames == 0
          ? localeAllGamesUpToDate
          : '$localeScrapingCompleted ${summary.isNotEmpty ? '($summary)' : ''}';
      GlobalNotificationService().update(
        id: notificationId,
        message: message,
        type: GlobalNotificationType.success,
        progress: null,
      );
    } else if (rommOnly && rommGuard.tripped) {
      // RomM was the only source and its server stopped answering: say so,
      // rather than reporting a cancel or a generic metadata error.
      GlobalNotificationService().update(
        id: notificationId,
        message: localeRommUnreachableStopped,
        type: GlobalNotificationType.error,
        progress: null,
      );
    } else if (!scrapingProvider.isScraping) {
      // Cancelled by the user: report it as info, not as an error.
      GlobalNotificationService().update(
        id: notificationId,
        message: localeScrapingCancelled,
        type: GlobalNotificationType.info,
        progress: null,
      );
    } else {
      GlobalNotificationService().update(
        id: notificationId,
        message: localeMetadataError,
        type: GlobalNotificationType.error,
        progress: null,
      );
    }
  } on ScreenscraperQuotaExceededException {
    GlobalNotificationService().update(
      id: notificationId,
      message: localeScrapeQuotaExceeded,
      type: GlobalNotificationType.error,
      progress: null,
    );
  } catch (e) {
    GlobalNotificationService().update(
      id: notificationId,
      message: 'Error: ${e.toString()}',
      type: GlobalNotificationType.error,
      progress: null,
    );
  } finally {
    scrapingProvider.stopScraping();
    onFinished?.call();
  }
}

/// Asks the running session to stop after its in-flight games finish.
void stopScrapeSession(BuildContext context) {
  context.read<ScrapingProvider>().stopScraping();
  AppNotification.showNotification(
    context,
    AppLocale.stoppingScraping.getString(context),
    type: NotificationType.info,
  );
}
