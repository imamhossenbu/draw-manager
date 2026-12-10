import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'committee_models.dart';
import 'providers.dart';

class AddOfflineMemberScreen extends ConsumerStatefulWidget {
  const AddOfflineMemberScreen({super.key, required this.committeeId});
  final String committeeId;

  @override
  ConsumerState<AddOfflineMemberScreen> createState() => _AddOfflineMemberScreenState();
}

class _AddOfflineMemberScreenState extends ConsumerState<AddOfflineMemberScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  int _shares = 1;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit(bool setup) async {
    if (_name.text.trim().isEmpty) {
      showError(context, 'manager.addOffline.nameRequired'.tr());
      return;
    }
    final id = widget.committeeId;
    await ref.read(committeeRepositoryProvider).addOfflineMember(
          id,
          name: _name.text,
          phone: _phone.text,
          shares: setup ? _shares : 0,
        );
    ref
      ..invalidate(membersProvider(id))
      ..invalidate(memberContactsProvider(id));
    if (!mounted) return;
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final committee = ref.watch(committeeProvider(widget.committeeId));
    final setup = committee.value?.status != CommitteeStatus.running && committee.value?.status != CommitteeStatus.finished;
    return Scaffold(
      appBar: AppBar(title: Text('manager.addOffline.title'.tr())),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text('manager.addOffline.intro'.tr(), style: const TextStyle(color: AppColors.muted, height: 1.5)),
          const SizedBox(height: 20),
          AppField(
            controller: _name,
            label: 'manager.addOffline.name'.tr(),
            hint: 'hints.memberName'.tr(),
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 16),
          AppField(
            controller: _phone,
            label: 'manager.addOffline.phone'.tr(),
            hint: 'hints.optional'.tr(),
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: 16),
          if (setup)
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('manager.addOffline.shares'.tr(), style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text('manager.addOffline.sharesHint'.tr(),
                      style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                ]),
              ),
              CountStepper(value: _shares, onChanged: (v) => setState(() => _shares = v)),
            ])
          else
            Text('manager.requests.runningNote'.tr(), style: const TextStyle(color: AppColors.muted, height: 1.5)),
          const SizedBox(height: 24),
          AppButton(label: 'manager.addOffline.submit'.tr(), onPressed: () => _submit(setup)),
        ]),
      ),
    );
  }
}
