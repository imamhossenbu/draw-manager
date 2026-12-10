import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'committee_models.dart';
import 'providers.dart';

class CommitteeSettingsScreen extends ConsumerWidget {
  const CommitteeSettingsScreen({super.key, required this.committeeId});
  final String committeeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final committee = ref.watch(committeeProvider(committeeId));
    Widget body;
    if (committee.hasError) {
      body = TabError(error: committee.error!, onRetry: () => ref.invalidate(committeeProvider(committeeId)));
    } else if (!committee.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = _Form(committee: committee.requireValue);
    }
    return Scaffold(appBar: AppBar(title: Text('manager.settings.title'.tr())), body: SafeArea(child: body));
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.committee});
  final Committee committee;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  late final _name = TextEditingController(text: widget.committee.name);
  late UnpaidRule _rule = widget.committee.unpaidRule;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _setup => widget.committee.status == CommitteeStatus.setup;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      showError(context, 'manager.settings.nameRequired'.tr());
      return;
    }
    final id = widget.committee.id;
    await ref.read(committeeRepositoryProvider).updateCommittee(id, name: _name.text, unpaidRule: _rule);
    ref
      ..invalidate(committeeProvider(id))
      ..invalidate(myCommitteesProvider);
    if (mounted) showOk(context, 'manager.settings.saved'.tr());
  }

  Future<void> _delete() async {
    final first = await confirmDialog(context,
        title: 'manager.settings.deleteTitle'.tr(),
        body: 'manager.settings.deleteBody'.tr(),
        confirmLabel: 'manager.settings.deleteYes'.tr(),
        danger: true);
    if (!first || !mounted) return;
    final second = await confirmDialog(context,
        title: 'manager.settings.deleteAgainTitle'.tr(),
        body: 'manager.settings.deleteAgainBody'.tr(namedArgs: {'name': widget.committee.name}),
        confirmLabel: 'manager.settings.deleteFinal'.tr(),
        danger: true);
    if (!second || !mounted) return;
    await ref.read(committeeRepositoryProvider).deleteCommittee(widget.committee.id);
    ref.invalidate(myCommitteesProvider);
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(20), children: [
        AppField(controller: _name, label: 'create.name'.tr(), hint: 'hints.committeeName'.tr()),
        const SizedBox(height: 16),
        Text('create.unpaid'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        RadioGroup<UnpaidRule>(
          groupValue: _rule,
          onChanged: (v) => setState(() => _rule = v ?? _rule),
          child: Column(children: [
            RadioListTile<UnpaidRule>(
                contentPadding: EdgeInsets.zero,
                enabled: _setup,
                value: UnpaidRule.exclude,
                title: Text('create.exclude'.tr())),
            RadioListTile<UnpaidRule>(
                contentPadding: EdgeInsets.zero,
                enabled: _setup,
                value: UnpaidRule.warn,
                title: Text('create.warn'.tr())),
          ]),
        ),
        if (!_setup)
          Text('manager.settings.ruleFrozen'.tr(), style: const TextStyle(color: AppColors.muted, height: 1.5)),
        const SizedBox(height: 20),
        AppButton(label: 'common.save'.tr(), onPressed: _save),
        if (_setup) ...[
          const SizedBox(height: 32),
          AppButton(primary: false, label: 'manager.settings.delete'.tr(), onPressed: _delete),
        ],
      ]);
}
