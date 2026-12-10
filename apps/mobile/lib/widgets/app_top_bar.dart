import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import 'soft_surfaces.dart';

/// 44px raised round button with one icon (top bar actions, back).
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({super.key, required this.icon, required this.tooltip, required this.onPressed, this.color, this.onHero = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;

  /// Translucent backing and white icon, for the auth hero.
  final bool onHero;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: tooltip,
          excludeSemantics: true,
          child: RaisedCircle(
            onHero: onHero,
            onTap: onPressed,
            child: Icon(icon,
                size: 22,
                color: color ??
                    (onHero
                        ? context.palette.onHero
                        : onPressed == null
                            ? context.palette.muted
                            : context.palette.text)),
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

  /// Left/right inset of the bar: the same 20px as screen content, so the round
  /// actions line up with the cards below them.
  static const sideInset = 20.0;

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final canPop = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final back = showBack && (onBack != null || canPop);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.palette.overlayStyle,
      child: Material(
        color: context.palette.bg,
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: sideInset),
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
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: context.palette.text),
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
