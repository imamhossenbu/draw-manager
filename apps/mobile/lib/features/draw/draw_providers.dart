import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../session/session_controller.dart';
import 'draw_models.dart';
import 'draw_repository.dart';

final drawRepositoryProvider = Provider<DrawRepository>(
  (ref) => DrawRepository.forClient(ref.watch(sessionProvider).client),
);

final drawPreviewProvider = FutureProvider.autoDispose.family<List<PoolEntry>, String>(
  (ref, roundId) => ref.watch(drawRepositoryProvider).preview(roundId),
  retry: (_, _) => null,
);

final roundCollectedProvider = FutureProvider.autoDispose.family<RoundCollected, String>(
  (ref, roundId) => ref.watch(drawRepositoryProvider).collected(roundId),
  retry: (_, _) => null,
);

final cancelledDrawsProvider = FutureProvider.autoDispose.family<List<CancelledDraw>, String>(
  (ref, committeeId) => ref.watch(drawRepositoryProvider).cancelledDraws(committeeId),
  retry: (_, _) => null,
);

/// Live round changes (and channel joins); the channel is open only while something listens.
final roundUpdatesProvider = StreamProvider.autoDispose.family<RoundUpdate, String>(
  (ref, committeeId) => ref.watch(drawRepositoryProvider).roundUpdates(committeeId),
);
