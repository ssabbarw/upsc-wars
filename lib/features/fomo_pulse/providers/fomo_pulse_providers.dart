import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../data/fomo_pulse_cloud_service.dart';
import '../domain/fomo_pulse_models.dart';
import '../fomo_pulse_constants.dart';

final fomoPulseCloudServiceProvider = Provider<FomoPulseCloudService>(
  (ref) => FomoPulseCloudService(),
);

final fomoPulseRepositoryProvider = Provider<FomoPulseRepository>(
  (ref) => FomoPulseRepository(),
);

final fomoPulsePushServiceProvider = Provider<FomoPulsePushService>(
  (ref) =>
      FomoPulsePushService(cloud: ref.watch(fomoPulseCloudServiceProvider)),
);

typedef FomoPulseDetailData = ({
  FomoPulse pulse,
  FomoPulseAttemptState? attempt,
});

final fomoPulseHistoryProvider =
    AsyncNotifierProvider.autoDispose<
      FomoPulseHistoryNotifier,
      FomoPulseHistoryData
    >(FomoPulseHistoryNotifier.new);

final fomoPulseDetailProvider = AsyncNotifierProvider.autoDispose
    .family<FomoPulseDetailNotifier, FomoPulseDetailData, String>(
      FomoPulseDetailNotifier.new,
    );

class FomoPulseHistoryNotifier extends AsyncNotifier<FomoPulseHistoryData> {
  QueryDocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _loadMoreInFlight = false;

  @override
  Future<FomoPulseHistoryData> build() async {
    _cursor = null;
    final repo = ref.read(fomoPulseRepositoryProvider);
    return repo.loadHistory(
      onStale: (cached) {
        Future.microtask(() {
          if (ref.mounted) state = AsyncData(cached);
        });
      },
    );
  }

  Future<void> refresh({bool force = false}) async {
    final repo = ref.read(fomoPulseRepositoryProvider);
    final previous = state.value;
    if (!force && previous != null && await repo.isHistoryRecentlySynced()) {
      return;
    }
    try {
      final fresh = await repo.refreshHistory(mergeAttemptsFrom: previous);
      _cursor = null;
      if (ref.mounted) state = AsyncData(fresh);
    } catch (e, st) {
      if (previous != null) return;
      if (ref.mounted) state = AsyncError(e, st);
    }
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        !current.hasMore ||
        _loadMoreInFlight ||
        state.isLoading) {
      return;
    }
    _loadMoreInFlight = true;
    try {
      final repo = ref.read(fomoPulseRepositoryProvider);
      final lastSentAt = current.pulses.isEmpty
          ? null
          : current.pulses.last.sentAt;
      final page = await repo.fetchPulsePage(
        startAfter: _cursor,
        startAfterSentAt: _cursor == null ? lastSentAt : null,
      );
      if (page.pulses.isEmpty) {
        if (ref.mounted) {
          state = AsyncData((
            pulses: current.pulses,
            attempts: current.attempts,
            hasMore: false,
          ));
        }
        return;
      }
      _cursor = page.lastDoc;
      final seen = {for (final p in current.pulses) p.pulseId};
      final appended = [
        ...current.pulses,
        for (final p in page.pulses)
          if (!seen.contains(p.pulseId)) p,
      ];
      if (ref.mounted) {
        state = AsyncData((
          pulses: appended,
          attempts: current.attempts,
          hasMore: page.pulses.length >= FomoPulseConstants.historyPageSize,
        ));
      }
    } finally {
      _loadMoreInFlight = false;
    }
  }
}

class FomoPulseDetailNotifier extends AsyncNotifier<FomoPulseDetailData> {
  FomoPulseDetailNotifier(this.pulseId);

  final String pulseId;

  @override
  Future<FomoPulseDetailData> build() async {
    final repo = ref.read(fomoPulseRepositoryProvider);
    return repo.loadPulse(
      pulseId,
      onStale: (cached) {
        Future.microtask(() {
          if (ref.mounted) state = AsyncData(cached);
        });
      },
    );
  }
}
