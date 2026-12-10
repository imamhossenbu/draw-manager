import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../committees/providers.dart';
import '../session/session_controller.dart';
import 'kisti_models.dart';
import 'kisti_repository.dart';

final kistiRepositoryProvider = Provider<KistiRepository>(
  (ref) => KistiRepository.forClient(ref.watch(sessionProvider).client),
);

/// Who paid this round; my own shares come first.
final roundKistiProvider =
    FutureProvider.autoDispose.family<List<ShareKisti>, ({String committeeId, String roundId})>(
  (ref, k) async {
    final me = await ref.watch(myMembershipProvider(k.committeeId).future);
    return ref.watch(kistiRepositoryProvider).roundKisti(k.roundId, myMemberId: me?.id);
  },
  retry: (_, _) => null,
);

final paymentLogProvider = FutureProvider.autoDispose.family<List<PaymentLogEntry>, String>(
  (ref, committeeId) => ref.watch(kistiRepositoryProvider).paymentLog(committeeId),
  retry: (_, _) => null,
);
