import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../committees/committee_models.dart';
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

final cancelledDrawsProvider = FutureProvider.autoDispose.family<List<CancelledDraw>, String>(
  (ref, committeeId) => ref.watch(drawRepositoryProvider).cancelledDraws(committeeId),
  retry: (_, _) => null,
);

/// Live round changes; the channel is open only while something listens.
final roundUpdatesProvider = StreamProvider.autoDispose.family<RoundLite, String>(
  (ref, committeeId) => ref.watch(drawRepositoryProvider).roundUpdates(committeeId),
);
