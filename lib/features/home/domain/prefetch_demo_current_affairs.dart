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
    final live = DailyCaSchedule.paperQuizContentDate();
    final previous = DailyCaSchedule.previousPaperQuizContentDate();
    final dates = <DateTime>[
      ?live,
      if (previous != null && previous != live) previous,
    ];
    if (dates.isEmpty) {
      dates.addAll(DailyCaSchedule.recentTestContentDates(count: 1));
    }
    for (final day in dates) {
      try {
        await repo.ensureCachedForDate(DailyCaSchedule.formatIsoDate(day));
      } on Object {
        // Missing papers (Sunday gap, unpublished day) are fine.
      }
    }
  } on Object {
    // Offline / Firebase not ready — Home can retry when the card opens.
  }
}
