import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../committees/committee_models.dart';
import '../committees/providers.dart';
import '../draw/draw_logic.dart' show dhakaToday;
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

typedef RoundPeriod = ({DateTime from, DateTime to});

/// The days a daily round's instalments cover, as the server's `_round_period` counts them:
/// round 1 from the committee's start day (Asia/Dhaka), each later round from the day after the
/// previous round's scheduled date; always up to the round's own scheduled date, both ends included.
RoundPeriod roundPeriodOf(Committee committee, List<RoundLite> rounds, String roundId) {
  final round = rounds.where((r) => r.id == roundId).firstOrNull;
  final to = round?.scheduledDate;
  if (round == null || to == null) throw const AppException('NOT_FOUND');
  RoundLite? prev;
  for (final r in rounds) {
    if (r.number < round.number && (prev == null || r.number > prev.number)) prev = r;
  }
  final prevDate = prev?.scheduledDate;
  final DateTime from;
  if (prevDate != null) {
    from = DateTime(prevDate.year, prevDate.month, prevDate.day + 1);
  } else {
    final started = committee.startedAt;
    if (started == null) throw const AppException('COMMITTEE_NOT_RUNNING');
    from = dhakaToday(started);
  }
  return (from: from, to: DateTime(to.year, to.month, to.day));
}

final roundPeriodProvider =
    FutureProvider.autoDispose.family<RoundPeriod, ({String committeeId, String roundId})>(
  (ref, k) async {
    // Future.wait (not record .wait): a failure surfaces as itself, so friendlyError can read it.
    final res = await Future.wait<Object?>([
      ref.watch(committeeProvider(k.committeeId).future),
      ref.watch(roundsProvider(k.committeeId).future),
    ]);
    return roundPeriodOf(res[0] as Committee, res[1] as List<RoundLite>, k.roundId);
  },
  retry: (_, _) => null,
);

/// Daily committee: every name on [day] of a round, my own shares first.
final dayKistiProvider =
    FutureProvider.autoDispose.family<List<DayKisti>, ({String committeeId, String roundId, DateTime day})>(
  (ref, k) async {
    final res = await Future.wait<Object?>([
      ref.watch(myMembershipProvider(k.committeeId).future),
      ref.watch(roundPeriodProvider((committeeId: k.committeeId, roundId: k.roundId)).future),
    ]);
    final me = res[0] as MyMembership?;
    final period = res[1] as RoundPeriod;
    return ref.watch(kistiRepositoryProvider).dayKisti(
          roundId: k.roundId,
          day: k.day,
          from: period.from,
          to: period.to,
          myMemberId: me?.id,
        );
  },
  retry: (_, _) => null,
);

/// Daily committee: the days in [from]..[to] that one share has paid (its calendar).
/// Keyed by local-midnight dates, like [dayKistiProvider].
final shareDaysProvider =
    FutureProvider.autoDispose.family<Set<DateTime>, ({String shareId, DateTime from, DateTime to})>(
  (ref, k) => ref.watch(kistiRepositoryProvider).shareDays(shareId: k.shareId, from: k.from, to: k.to),
  retry: (_, _) => null,
);
