import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../session/session_controller.dart';
import 'committee_models.dart';
import 'committee_repository.dart';

final committeeRepositoryProvider = Provider<CommitteeRepository>(
  (ref) => CommitteeRepository.forClient(ref.watch(sessionProvider).client),
);

/// autoDispose: leaving Home (or signing out) drops the list, so another user never sees it.
/// No automatic retry: Home shows the error with a retry button instead of spinning.
final myCommitteesProvider = FutureProvider.autoDispose<List<CommitteeCard>>(
  (ref) => ref.watch(committeeRepositoryProvider).myCommittees(),
  retry: (_, _) => null,
);

// Per-committee reads. autoDispose + no retry, like the home list.
final committeeProvider = FutureProvider.autoDispose.family<Committee, String>(
  (ref, id) => ref.watch(committeeRepositoryProvider).committee(id),
  retry: (_, _) => null,
);

final membersProvider = FutureProvider.autoDispose.family<List<Member>, String>(
  (ref, id) => ref.watch(committeeRepositoryProvider).members(id),
  retry: (_, _) => null,
);

final roundsProvider = FutureProvider.autoDispose.family<List<RoundLite>, String>(
  (ref, id) => ref.watch(committeeRepositoryProvider).rounds(id),
  retry: (_, _) => null,
);

/// My own row: role and status. Null when I have none.
final myMembershipProvider = FutureProvider.autoDispose.family<MyMembership?, String>(
  (ref, id) => ref.watch(committeeRepositoryProvider).myMembership(id),
  retry: (_, _) => null,
);

/// Join requests waiting for me. Zero (no call) unless I am the manager.
final pendingRequestCountProvider = FutureProvider.autoDispose.family<int, String>(
  (ref, id) async {
    final me = await ref.watch(myMembershipProvider(id).future);
    if (me == null || !me.isManager || !me.isApproved) return 0;
    return ref.watch(committeeRepositoryProvider).pendingRequestCount(id);
  },
  retry: (_, _) => null,
);

/// Pending join requests (manager only).
final joinRequestsProvider = FutureProvider.autoDispose.family<List<JoinRequest>, String>(
  (ref, id) => ref.watch(committeeRepositoryProvider).pendingJoinRequests(id),
  retry: (_, _) => null,
);

/// member id -> phone. Manager only.
final memberContactsProvider = FutureProvider.autoDispose.family<Map<String, String>, String>(
  (ref, id) => ref.watch(committeeRepositoryProvider).memberContacts(id),
  retry: (_, _) => null,
);
