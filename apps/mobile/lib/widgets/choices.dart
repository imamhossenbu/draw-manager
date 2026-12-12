import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import 'motion_widgets.dart';
import 'soft_surfaces.dart';

/// One choice of a group, as a soft card: a primary ring and a check circle when selected; an
/// empty circle otherwise. Null [onTap] = disabled.
class OptionCard extends StatelessWidget {
  const OptionCard(
      {super.key, required this.title, this.subtitle, this.leading, required this.selected, required this.onTap});
  final String title;

  /// Shown before the text (e.g. an avatar).
  final Widget? leading;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final card = SoftCard(
      animate: true,
      ring: selected ? context.palette.primary : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: context.palette.text)),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: TextStyle(fontSize: 13, color: context.palette.muted, height: 1.4)),
            ],
          ]),
        ),
        const SizedBox(width: 12),
        CheckMark(on: selected, round: true),
      ]),
    );
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: PressScale(
          builder: (context, pressed) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled
                ? () {
                    HapticFeedback.selectionClick();
                    onTap!();
                  }
                : null,
            onTapDown: enabled ? (_) => pressed(true) : null,
            onTapUp: enabled ? (_) => pressed(false) : null,
            onTapCancel: enabled ? () => pressed(false) : null,
            child: card,
          ),
        ),
      ),
    );
  }
}

/// A tappable row with a custom tick box (replaces Checkbox / CheckboxListTile).
class ToggleRow extends StatelessWidget {
  const ToggleRow({super.key, required this.label, required this.value, required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
        checked: value,
        enabled: onChanged != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onChanged == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onChanged!(!value);
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CheckMark(on: value, round: false),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: TextStyle(fontSize: 14, height: 1.5, color: context.palette.text))),
            ]),
          ),
        ),
      );
}

/// The tick of [ToggleRow] (square) and [OptionCard] (round), for custom rows.
class CheckMark extends StatelessWidget {
  const CheckMark({super.key, required this.on, this.round = false});
  final bool on;
  final bool round;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Motion.of(context).fast,
        curve: MotionTokens.enter,
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: on ? context.palette.primary : Colors.transparent,
          shape: round ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: round ? null : BorderRadius.circular(7),
          border: Border.all(color: on ? context.palette.primary : context.palette.muted, width: 1.5),
        ),
        child: on ? Icon(Icons.check_rounded, size: 15, color: context.palette.onPrimary) : null,
      );
}
