import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'committee_models.dart';
import 'providers.dart';

class CreateCommitteeScreen extends ConsumerStatefulWidget {
  const CreateCommitteeScreen({super.key});

  @override
  ConsumerState<CreateCommitteeScreen> createState() => _CreateCommitteeScreenState();
}

class _CreateCommitteeScreenState extends ConsumerState<CreateCommitteeScreen> {
  final _name = TextEditingController();
  final _installment = TextEditingController();
  final _value = TextEditingController();
  Cadence _cadence = Cadence.monthlyDay;
  UnpaidRule _rule = UnpaidRule.exclude;
  DateTime? _firstDraw;

  @override
  void dispose() {
    _name.dispose();
    _installment.dispose();
    _value.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    // Otherwise focus returns to the last text field when the picker closes and the keyboard reopens.
    FocusManager.instance.primaryFocus?.unfocus();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = await showCalendarSheet(
      context,
      initial: _firstDraw ?? today,
      first: today,
      last: today.add(const Duration(days: 365 * 2)),
    );
    if (d != null && mounted) setState(() => _firstDraw = d);
  }

  Future<void> _submit() async {
    final err = validateCreateForm(
      name: _name.text,
      installmentText: _installment.text,
      cadence: _cadence,
      cadenceValueText: _value.text,
      firstDraw: _firstDraw,
    );
    if (err != null) {
      showError(context, err.tr());
      return;
    }
    final id = await ref.read(committeeRepositoryProvider).createCommittee(
          name: _name.text,
          installment: parseIntInput(_installment.text)!,
          cadence: _cadence,
          cadenceValue: parseIntInput(_value.text)!,
          firstDraw: _firstDraw!,
          unpaidRule: _rule,
        );
    ref.invalidate(myCommitteesProvider);
    if (!mounted) return;
    context.replace('/c/$id/invite');
  }

  Widget _toggle(String label, bool on, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            decoration: BoxDecoration(
              color: on ? AppColors.primary : AppColors.surface2,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: on ? AppColors.primary : AppColors.border),
            ),
            child: Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: on ? AppColors.onPrimary : AppColors.text)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final bangla = EasyLocalization.of(context)?.locale.languageCode != 'en';
    final monthly = _cadence == Cadence.monthlyDay;
    return Scaffold(
      appBar: AppTopBar(title: 'create.title'.tr()),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          AppField(
            controller: _name,
            label: 'create.name'.tr(),
            hint: 'hints.committeeName'.tr(),
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 16),
          AppField(
            controller: _installment,
            label: 'create.installment'.tr(),
            hint: 'hints.installment'.tr(),
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            maxLength: 9,
            formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9০-৯]'))],
          ),
          const SizedBox(height: 16),
          Text('create.cadence'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Row(children: [
            _toggle('create.everyN'.tr(), !monthly, () => setState(() => _cadence = Cadence.everyNDays)),
            const SizedBox(width: 10),
            _toggle('create.monthly'.tr(), monthly, () => setState(() => _cadence = Cadence.monthlyDay)),
          ]),
          const SizedBox(height: 16),
          AppField(
            controller: _value,
            label: monthly ? 'create.monthDay'.tr() : 'create.everyNValue'.tr(),
            hint: (monthly ? 'hints.monthDay' : 'hints.everyN').tr(),
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            maxLength: 3,
            formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9০-৯]'))],
          ),
          const SizedBox(height: 16),
          Text('create.firstDraw'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Material(
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: AppColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _pickDate,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                child: Row(children: [
                  Expanded(
                    child: Text(
                      _firstDraw == null ? 'create.pickDate'.tr() : dateLong(_firstDraw!, bangla: bangla),
                      style: TextStyle(fontSize: 16, color: _firstDraw == null ? AppColors.muted : AppColors.text),
                    ),
                  ),
                  const Icon(Icons.calendar_month_rounded, size: 20, color: AppColors.primary),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('create.unpaid'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          RadioGroup<UnpaidRule>(
            groupValue: _rule,
            onChanged: (v) => setState(() => _rule = v ?? _rule),
            child: Column(children: [
              RadioListTile<UnpaidRule>(
                contentPadding: EdgeInsets.zero,
                value: UnpaidRule.exclude,
                title: Text('create.exclude'.tr()),
              ),
              RadioListTile<UnpaidRule>(
                contentPadding: EdgeInsets.zero,
                value: UnpaidRule.warn,
                title: Text('create.warn'.tr()),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          AppButton(label: 'create.submit'.tr(), onPressed: _submit),
        ]),
      ),
    );
  }
}
