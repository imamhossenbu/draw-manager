import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../core/fmt.dart';
import '../core/theme.dart';
import 'calendar_sheet.dart';
import 'common.dart' show isBangla;
import 'dialogs.dart';

/// What the manager chose on the start confirmation. [firstDraw] is set only when the date was changed.
class StartChoice {
  const StartChoice({this.firstDraw});
  final DateTime? firstDraw;
}

/// Asks to start the committee and shows the first draw date, which can be changed here.
/// While that date is before [today] the start button stays off. Null when cancelled.
Future<StartChoice?> showStartCommitteeDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  required DateTime? firstDraw,
  required DateTime today,
}) => showAppDialog<StartChoice>(
  context,
  builder: (_) => _StartDialog(
    title: title,
    body: body,
    confirmLabel: confirmLabel,
    firstDraw: firstDraw,
    today: today,
  ),
);

class _StartDialog extends StatefulWidget {
  const _StartDialog({
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.firstDraw,
    required this.today,
  });
  final String title;
  final String body;
  final String confirmLabel;
  final DateTime? firstDraw;
  final DateTime today;

  @override
  State<_StartDialog> createState() => _StartDialogState();
}

class _StartDialogState extends State<_StartDialog> {
  late DateTime? _date = widget.firstDraw;
  bool _changed = false;

  bool get _passed => _date != null && _date!.isBefore(widget.today);

  void _answer(StartChoice? v) {
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      Navigator.of(context).pop(v);
    }
  }

  Future<void> _change() async {
    final today = widget.today;
    final d = await showCalendarSheet(
      context,
      initial: _passed || _date == null ? today : _date,
      first: today,
      last: today.add(const Duration(days: 365 * 2)),
      today: today,
    );
    if (d != null && mounted) {
      setState(() {
        _date = d;
        _changed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bangla = isBangla(context);
    final p = context.palette;
    return AppDialog(
      title: widget.title,
      body: widget.body,
      confirmLabel: widget.confirmLabel,
      onCancel: () => _answer(null),
      onConfirm: _passed
          ? null
          : () => _answer(StartChoice(firstDraw: _changed ? _date : null)),
      extra: _date == null
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'manager.invite.firstDraw'.tr(),
                            style: TextStyle(fontSize: 13, color: p.muted),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            dateLong(_date!, bangla: bangla),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _passed ? p.danger : p.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      flex: 2,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _change,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Text(
                            'manager.invite.changeDate'.tr(),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: p.primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                AnimatedSize(
                  duration: Motion.of(context).fast,
                  curve: MotionTokens.enter,
                  alignment: Alignment.topCenter,
                  child: _passed
                      ? Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            'manager.invite.datePassed'.tr(),
                            style: TextStyle(
                              fontSize: 14,
                              color: p.danger,
                              height: 1.5,
                            ),
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
    );
  }
}
