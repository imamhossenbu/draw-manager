import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'committee_models.dart';
import 'providers.dart';

class JoinRequestsScreen extends ConsumerWidget {
  const JoinRequestsScreen({super.key, required this.committeeId});
  final String committeeId;

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(joinRequestsProvider(committeeId));
    try {
      await ref.read(joinRequestsProvider(committeeId).future);
    } catch (_) {
      /* the error state shows it */
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reqs = ref.watch(joinRequestsProvider(committeeId));
    final committee = ref.watch(committeeProvider(committeeId));
    Widget body;
    if (reqs.hasError || committee.hasError) {
      body = TabError(error: (reqs.error ?? committee.error)!, onRetry: () => _refresh(ref));
    } else if (!reqs.hasValue || !committee.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final setup = committee.requireValue.status == CommitteeStatus.setup;
      final list = reqs.requireValue;
      body = RefreshableList(
        onRefresh: () => _refresh(ref),
        children: [
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text('manager.requests.empty'.tr())),
            ),
          for (final r in list) ...[
            _RequestCard(key: ValueKey(r.memberId), request: r, setup: setup, committeeId: committeeId),
            const SizedBox(height: 12),
          ],
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text('manager.requests.title'.tr())),
      body: SafeArea(child: body),
    );
  }
}

class _RequestCard extends ConsumerStatefulWidget {
  const _RequestCard({super.key, required this.request, required this.setup, required this.committeeId});
  final JoinRequest request;
  final bool setup;
  final String committeeId;

  @override
  ConsumerState<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<_RequestCard> {
  int _shares = 1;
  late bool _link = widget.request.offlineMatchId != null;

  Future<void> _respond({required bool approve}) async {
    final id = widget.committeeId;
    final linking = approve && _link && widget.request.offlineMatchId != null;
    // A running committee never takes new names, and a linked member keeps the old ones.
    final shares = (!widget.setup || linking) ? 0 : _shares;
    await ref
        .read(committeeRepositoryProvider)
        .respondJoinRequest(
          widget.request.memberId,
          approve: approve,
          shares: approve ? shares : 0,
          linkOfflineId: linking ? widget.request.offlineMatchId : null,
        );
    ref
      ..invalidate(joinRequestsProvider(id))
      ..invalidate(pendingRequestCountProvider(id))
      ..invalidate(membersProvider(id));
  }

  String _ago(DateTime? at, bool bangla) {
    if (at == null) return '';
    final d = DateTime.now().difference(at);
    String n(int v) => bangla ? bnDigits('$v') : '$v';
    if (d.inMinutes < 1) return 'manager.requests.justNow'.tr();
    if (d.inHours < 1) return 'manager.requests.minAgo'.tr(namedArgs: {'n': n(d.inMinutes)});
    if (d.inDays < 1) return 'manager.requests.hourAgo'.tr(namedArgs: {'n': n(d.inHours)});
    return 'manager.requests.dayAgo'.tr(namedArgs: {'n': n(d.inDays)});
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final bangla = isBangla(context);
    final hasMatch = r.offlineMatchId != null;
    final linking = hasMatch && _link;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(r.displayName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(
            '${displayPhone(r.phone, bangla: bangla)} · ${_ago(r.requestedAt, bangla)}',
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          if (hasMatch) ...[
            const SizedBox(height: 12),
            Material(
              color: AppColors.surface2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: AppColors.warning),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'manager.requests.match'.tr(namedArgs: {'name': r.offlineMatchName ?? ''}),
                      style: const TextStyle(height: 1.5),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _link,
                      onChanged: (v) => setState(() => _link = v ?? false),
                      title: Text('manager.requests.link'.tr(), style: const TextStyle(fontSize: 14)),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (!widget.setup)
            Text('manager.requests.runningNote'.tr(), style: const TextStyle(color: AppColors.muted, height: 1.5))
          else if (linking)
            Text('manager.requests.keepsOld'.tr(), style: const TextStyle(color: AppColors.muted))
          else
            Row(
              children: [
                Expanded(child: Text('manager.requests.shares'.tr())),
                CountStepper(value: _shares, onChanged: (v) => setState(() => _shares = v)),
              ],
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  primary: false,
                  label: 'manager.requests.reject'.tr(),
                  onPressed: () => _respond(approve: false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(label: 'manager.requests.approve'.tr(), onPressed: () => _respond(approve: true)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
