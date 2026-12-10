import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../core/fmt.dart';
import '../core/theme.dart';
import 'app_top_bar.dart';
import 'common.dart' show isBangla;
import 'dialogs.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Bottom-sheet calendar. Days before [first] or after [last] cannot be picked.
/// Resolves to the chosen day, or null when the sheet is closed without choosing.
Future<DateTime?> showCalendarSheet(
  BuildContext context, {
  DateTime? initial,
  required DateTime first,
  required DateTime last,
  DateTime? today,
}) => showAppSheet<DateTime>(
  context,
  builder: (_) => CalendarSheet(initial: initial, first: first, last: last, today: today),
);

class CalendarSheet extends StatefulWidget {
  const CalendarSheet({super.key, this.initial, required this.first, required this.last, this.today});
  final DateTime? initial;
  final DateTime first;
  final DateTime last;

  /// Injectable for tests; defaults to now.
  final DateTime? today;

  /// Key of the cell for [d], for tests.
  static Key dayKey(DateTime d) => ValueKey('cal-${d.year}-${d.month}-${d.day}');

  @override
  State<CalendarSheet> createState() => _CalendarSheetState();
}

class _CalendarSheetState extends State<CalendarSheet> {
  late final DateTime _today = _day(widget.today ?? DateTime.now());
  late final DateTime _first = _day(widget.first);
  late final DateTime _last = _day(widget.last);
  late DateTime? _selected = widget.initial == null ? null : _day(widget.initial!);
  late DateTime _month = DateTime((_selected ?? _first).year, (_selected ?? _first).month);

  static const _weekdays = ['sat', 'sun', 'mon', 'tue', 'wed', 'thu', 'fri'];

  bool _enabled(DateTime d) => !d.isBefore(_first) && !d.isAfter(_last);

  bool get _canPrev => DateTime(_month.year, _month.month).isAfter(DateTime(_first.year, _first.month));
  bool get _canNext => DateTime(_month.year, _month.month).isBefore(DateTime(_last.year, _last.month));

  void _shift(int months) => setState(() => _month = DateTime(_month.year, _month.month + months));

  @override
  Widget build(BuildContext context) {
    final bangla = isBangla(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleIconButton(
                  icon: Icons.chevron_left_rounded,
                  tooltip: 'calendar.prev'.tr(),
                  onPressed: _canPrev ? () => _shift(-1) : null,
                ),
                Expanded(
                  child: Text(
                    monthYear(_month, bangla: bangla),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text),
                  ),
                ),
                CircleIconButton(
                  icon: Icons.chevron_right_rounded,
                  tooltip: 'calendar.next'.tr(),
                  onPressed: _canNext ? () => _shift(1) : null,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (final w in _weekdays)
                  Expanded(
                    child: Text(
                      'calendar.wd.$w'.tr(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            _grid(bangla),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _selected == null ? null : () => Navigator.of(context).pop(_selected),
              style: FilledButton.styleFrom(
                disabledBackgroundColor: AppColors.surface2,
                disabledForegroundColor: AppColors.muted,
              ),
              child: Text('calendar.choose'.tr()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _grid(bool bangla) {
    // Saturday-first week: Saturday (6) is column 0.
    final lead = (DateTime(_month.year, _month.month).weekday + 1) % 7;
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox(),
      for (var d = 1; d <= days; d++) _cell(DateTime(_month.year, _month.month, d), bangla),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox());
    }
    return Column(
      children: [
        for (var r = 0; r < cells.length; r += 7)
          Row(children: [for (final c in cells.sublist(r, r + 7)) Expanded(child: c)]),
      ],
    );
  }

  Widget _cell(DateTime d, bool bangla) {
    final enabled = _enabled(d);
    final selected = _selected == d;
    final today = d == _today;
    final label = bangla ? bnDigits('${d.day}') : '${d.day}';
    return SizedBox(
      height: 46,
      child: Center(
        child: GestureDetector(
          key: CalendarSheet.dayKey(d),
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? () => setState(() => _selected = d) : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? AppColors.primary : Colors.transparent,
              border: today && !selected ? Border.all(color: AppColors.primary, width: 1.5) : null,
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: selected || today ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? AppColors.onPrimary
                    : enabled
                    ? AppColors.text
                    : AppColors.muted.withValues(alpha: 0.35),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
