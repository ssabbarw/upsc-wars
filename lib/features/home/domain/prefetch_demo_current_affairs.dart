import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../daily_ca/data/daily_ca_repository.dart';
import '../../daily_ca/domain/daily_ca_schedule.dart';
import '../../daily_ca/providers/daily_ca_providers.dart';

/// Best-effort cache of the last few Daily CA papers for the first-run demo.
Future<void> prefetchDemoCurrentAffairs(WidgetRef ref) {
  return prefetchLatestCurrentAffairs(ref.read(dailyCaRepositoryProvider));
}

/// Caches the live Daily CA paper (or yesterday's, if today's is not open yet)
/// so Home can start the test without waiting on the network.
Future<void> prefetchLatestCurrentAffairs(DailyCaRepository repo) async {
  try {
    final liveId = DailyCaSchedule.paperQuizPaperId();
    final previous = DailyCaSchedule.previousPaperQuizContentDate();
    final ids = <String>[
      ?liveId,
      if (previous != null) DailyCaSchedule.formatIsoDate(previous),
    ];
    if (ids.isEmpty) {
      ids.addAll(
        DailyCaSchedule.recentTestContentDates(
          count: 1,
        ).map(DailyCaSchedule.formatIsoDate),
      );
    }
    for (final id in ids.toSet()) {
      try {
        await repo.ensureCachedForDate(id);
      } on Object {
        // Missing papers (unpublished day, weekly not built yet) are fine.
      }
    }
  } on Object {
    // Offline / Firebase not ready — Home can retry when the card opens.
  }
}
