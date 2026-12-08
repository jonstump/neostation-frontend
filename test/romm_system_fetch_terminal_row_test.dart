import 'package:flutter_test/flutter_test.dart';
import 'package:neostation/services/global_notification_service.dart';
import 'package:neostation/services/romm/romm_metadata_fetch.dart';
import 'package:neostation/widgets/system_emulator_settings_dialog.dart';

/// The row the per-system "Fetch metadata from RomM" pass ends on: what it
/// says and in which tone. A pass the breaker stopped must say why, never the
/// counts, and must never read as a success.
void main() {
  const strings = RommFetchStrings(
    started: 'started',
    preparing: 'preparing',
    progressTemplate: '{done}/{total}',
    summaryTemplate: '{linked} linked, {failed} failed',
    cancelledTemplate: 'cancelled: {summary}',
    busyTemplate: 'busy {system}',
    failedToStartTemplate: 'failed {error}',
    serverStop: 'server stopped',
  );

  test('a completed pass shows its counts as a success', () {
    const s = RommMetadataFetchSummary(linked: 4, filled: 4);
    expect(strings.summary(s), '4 linked, 0 failed');
    expect(rommFetchSummaryType(s), GlobalNotificationType.success);
  });

  test('a pass with failed games is an error', () {
    const s = RommMetadataFetchSummary(linked: 4, filled: 2, failed: 2);
    expect(rommFetchSummaryType(s), GlobalNotificationType.error);
  });

  test('a cancelled pass is informational', () {
    const s = RommMetadataFetchSummary(linked: 4, filled: 1, cancelled: true);
    expect(strings.summary(s), 'cancelled: 4 linked, 0 failed');
    expect(rommFetchSummaryType(s), GlobalNotificationType.info);
  });

  test('a breaker stop says why instead of the counts', () {
    const s = RommMetadataFetchSummary(
      linked: 10,
      filled: 2,
      failed: 5,
      serverProtectionStop: true,
    );
    expect(strings.summary(s), 'server stopped');
    expect(rommFetchSummaryType(s), GlobalNotificationType.error);
  });

  test('a breaker stop on media failures alone is still an error', () {
    // Media transport failures leave a game counted as filled, so the failed
    // count can be zero when the breaker trips.
    const s = RommMetadataFetchSummary(
      linked: 10,
      filled: 5,
      serverProtectionStop: true,
    );
    expect(rommFetchSummaryType(s), GlobalNotificationType.error);
  });
}
