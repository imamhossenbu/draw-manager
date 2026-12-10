import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';

/// 44px round surface-2 button with one icon (top bar actions, back).
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({super.key, required this.icon, required this.tooltip, required this.onPressed, this.color});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: tooltip,
          excludeSemantics: true,
          child: Material(
            color: AppColors.surface2,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(icon, size: 22, color: color ?? (onPressed == null ? AppColors.muted : AppColors.text)),
              ),
            ),
          ),
        ),
      );
}

/// The app's top bar (committee shell style): chevron back in a round button, 19px bold title,
/// round actions on the right. Back shows when [onBack] is given or the route can be popped.
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTopBar({super.key, this.title, this.actions = const [], this.onBack, this.showBack = true});
  final String? title;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final bool showBack;

  static const height = 64.0;

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final canPop = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final back = showBack && (onBack != null || canPop);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: AppColors.bg,
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                if (back) ...[
                  CircleIconButton(
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'common.back'.tr(),
                    onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                ] else
                  const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    title ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.text),
                  ),
                ),
                for (final a in actions) ...[const SizedBox(width: 8), a],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
