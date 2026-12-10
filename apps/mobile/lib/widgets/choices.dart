import 'package:flutter/material.dart';

import '../core/theme.dart';

/// One choice of a group, as a rounded card: primary border, tinted fill and a check circle
/// when selected; a plain border and an empty circle otherwise. Null [onTap] = disabled.
class OptionCard extends StatelessWidget {
  const OptionCard({super.key, required this.title, this.subtitle, required this.selected, required this.onTap});
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: selected ? AppColors.primary.withValues(alpha: 0.10) : AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 1.5 : 1),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 15,
                          height: 1.4,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                          color: AppColors.text)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: const TextStyle(fontSize: 13, color: AppColors.muted, height: 1.4)),
                  ],
                ]),
              ),
              const SizedBox(width: 12),
              _CheckMark(on: selected, round: true),
            ]),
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
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _CheckMark(on: value, round: false),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: const TextStyle(fontSize: 14, height: 1.5, color: AppColors.text))),
            ]),
          ),
        ),
      );
}

class _CheckMark extends StatelessWidget {
  const _CheckMark({required this.on, required this.round});
  final bool on;
  final bool round;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: on ? AppColors.primary : Colors.transparent,
          shape: round ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: round ? null : BorderRadius.circular(7),
          border: Border.all(color: on ? AppColors.primary : AppColors.muted, width: 1.5),
        ),
        child: on ? const Icon(Icons.check_rounded, size: 15, color: AppColors.onPrimary) : null,
      );
}
