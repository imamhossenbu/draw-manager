import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/fmt.dart';
import '../../core/motion.dart';
import '../../core/surfaces.dart';
import '../../widgets/common.dart';
import 'committee_models.dart';
import 'providers.dart';

class CreateCommitteeScreen extends ConsumerStatefulWidget {
  const CreateCommitteeScreen({super.key});

  @override
  ConsumerState<CreateCommitteeScreen> createState() => _CreateCommitteeScreenState();
}

class _CreateCommitteeScreenState extends ConsumerState<CreateCommitteeScreen> {
  static const _exampleNames = 10;
  final _name = TextEditingController();
  final _installment = TextEditingController();
  final _value = TextEditingController();
  final _drawAmount = TextEditingController();
  KistiMode _mode = KistiMode.perDraw;
  Cadence _cadence = Cadence.monthlyDay;
  UnpaidRule _rule = UnpaidRule.exclude;
  DateTime? _firstDraw;

  @override
  void dispose() {
    _name.dispose();
    _installment.dispose();
    _value.dispose();
    _drawAmount.dispose();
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
      kistiMode: _mode,
      drawAmountText: _drawAmount.text,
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
          kistiMode: _mode,
          drawAmount: _mode == KistiMode.daily ? parseIntInput(_drawAmount.text) : null,
        );
    ref.invalidate(myCommitteesProvider);
    if (!mounted) return;
    context.replace('/c/$id/invite');
  }

  Widget _toggle(String label, bool on, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: InsetBox(
            radius: 12,
            fill: on ? context.palette.primary : context.palette.fieldFill,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: on ? context.palette.onPrimary : context.palette.text)),
          ),
        ),
      );

  /// Only an example: it assumes 10 names, and the text says so.
  Widget _estimate(bool bangla) {
    final daily = parseIntInput(_installment.text);
    final days = dailyTargetDays(daily, parseIntInput(_drawAmount.text), _exampleNames);
    if (daily == null || daily <= 0 || days == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        'create.estimate'.tr(namedArgs: {
          'daily': money(daily, bangla: bangla),
          'total': money(daily * _exampleNames, bangla: bangla),
          'days': bangla ? bnDigits('$days') : '$days',
        }),
        style: TextStyle(fontSize: 14, color: context.palette.muted, height: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bangla = EasyLocalization.of(context)?.locale.languageCode != 'en';
    final monthly = _cadence == Cadence.monthlyDay;
    final daily = _mode == KistiMode.daily;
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
          FieldLabel('create.kisti'.tr()),
          const SizedBox(height: 8),
          for (final (mode, key) in [(KistiMode.perDraw, 'create.perDraw'), (KistiMode.daily, 'create.daily')]) ...[
            OptionCard(
              title: key.tr(),
              selected: _mode == mode,
              onTap: () => setState(() => _mode = mode),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          AppField(
            controller: _installment,
            label: (daily ? 'create.dailyInstallment' : 'create.installment').tr(),
            hint: 'hints.installment'.tr(),
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            maxLength: 9,
            formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9০-৯]'))],
            onChanged: (_) => setState(() {}),
          ),
          AnimatedSize(
            duration: Motion.of(context).normal,
            curve: MotionTokens.enter,
            alignment: Alignment.topCenter,
            child: !daily
                ? const SizedBox(width: double.infinity)
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const SizedBox(height: 16),
                    AppField(
                      controller: _drawAmount,
                      label: 'create.drawAmount'.tr(),
                      hint: 'create.drawAmountHint'.tr(),
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      maxLength: 9,
                      formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9০-৯]'))],
                      onChanged: (_) => setState(() {}),
                    ),
                    _estimate(bangla),
                  ]),
          ),
          const SizedBox(height: 16),
          FieldLabel('create.cadence'.tr()),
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
          FieldLabel('create.firstDraw'.tr()),
          const SizedBox(height: 6),
          InsetBox(
            child: Material(
              type: MaterialType.transparency,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.field)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _pickDate,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        _firstDraw == null ? 'create.pickDate'.tr() : dateLong(_firstDraw!, bangla: bangla),
                        style: TextStyle(
                            fontSize: 16, color: _firstDraw == null ? context.palette.placeholder : context.palette.text),
                      ),
                    ),
                    Icon(Icons.calendar_month_rounded, size: 20, color: context.palette.primary),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FieldLabel('create.unpaid'.tr()),
          const SizedBox(height: 8),
          for (final (rule, key) in [(UnpaidRule.exclude, 'create.exclude'), (UnpaidRule.warn, 'create.warn')]) ...[
            OptionCard(
              title: key.tr(),
              selected: _rule == rule,
              onTap: () => setState(() => _rule = rule),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 16),
          AppButton(label: 'create.submit'.tr(), onPressed: _submit),
        ]),
      ),
    );
  }
}
