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
    String state;
    if (committee.hasError) {
      state = 'error';
      body = TabError(error: committee.error!, onRetry: () => ref.invalidate(committeeProvider(committeeId)));
    } else if (!committee.hasValue) {
      state = 'loading';
      body = AppLoader.page;
    } else {
      state = 'data';
      body = _Form(committee: committee.requireValue);
    }
    return Scaffold(
      appBar: AppTopBar(title: 'manager.settings.title'.tr()),
      body: SafeArea(child: StateSwitcher(state: state, child: body)),
    );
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
  Widget build(BuildContext context) => StaggerGroup(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: staggered([
            AppField(controller: _name, label: 'create.name'.tr(), hint: 'hints.committeeName'.tr()),
            const SizedBox(height: 16),
            FieldLabel('create.unpaid'.tr()),
            const SizedBox(height: 8),
            for (final (rule, key) in [(UnpaidRule.exclude, 'create.exclude'), (UnpaidRule.warn, 'create.warn')]) ...[
              OptionCard(
                title: key.tr(),
                selected: _rule == rule,
                onTap: _setup ? () => setState(() => _rule = rule) : null,
              ),
              const SizedBox(height: 8),
            ],
            if (!_setup)
              Text('manager.settings.ruleFrozen'.tr(), style: TextStyle(color: context.palette.muted, height: 1.5)),
            const SizedBox(height: 20),
            AppButton(label: 'common.save'.tr(), onPressed: _save),
            if (_setup) ...[
              const SizedBox(height: 32),
              AppButton(primary: false, label: 'manager.settings.delete'.tr(), onPressed: _delete),
            ],
          ]),
        ),
      );
}
