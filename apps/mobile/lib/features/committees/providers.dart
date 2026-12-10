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
