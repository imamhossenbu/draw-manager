import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/errors.dart';
import '../core/fmt.dart';
import '../core/motion.dart';
import '../core/surfaces.dart';
import 'app_loader.dart';
import 'motion_widgets.dart';
import 'soft_surfaces.dart';
import 'toast.dart';

export 'app_loader.dart';
export 'app_top_bar.dart';
export 'calendar_sheet.dart';
export 'choices.dart';
export 'motion_widgets.dart';
export 'skeleton.dart';
export 'dialogs.dart';
export 'soft_surfaces.dart';
export 'start_committee_dialog.dart';
export 'toast.dart';
export 'user_avatar.dart';

/// Button that locks itself while its async [onPressed] runs (no double submit)
/// and shows any error through [showError]/[friendlyError]. Null [onPressed] = disabled.
class AppButton extends StatefulWidget {
  const AppButton({super.key, required this.label, required this.onPressed, this.primary = true});

  final String label;
  final Future<void> Function()? onPressed;
  final bool primary;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    if (widget.primary) HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onPressed == null || _busy ? null : _run;
    final child = _busy
        ? AppLoader(size: 22, stroke: 2.6, color: widget.primary ? context.palette.primary : context.palette.text)
        : Text(widget.label);
    return widget.primary
        ? FilledButton(onPressed: onTap, child: child)
        : OutlinedButton(onPressed: onTap, child: child);
  }
}

/// Labelled text field (label above, like the design); [obscure] adds a show/hide toggle.
class AppField extends StatefulWidget {
  const AppField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.obscure = false,
    this.keyboardType,
    this.validator,
    this.autofillHints,
    this.textInputAction,
    this.maxLength,
    this.formatters,
    this.onSubmitted,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;

  /// Placeholder shown inside the empty field, in the muted colour.
  final String? hint;
  final bool obscure;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final int? maxLength;
  final List<TextInputFormatter>? formatters;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;

  @override
  State<AppField> createState() => _AppFieldState();
}

class _AppFieldState extends State<AppField> {
  bool _hidden = true;
  final _focus = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus != _focused) setState(() => _focused = _focus.hasFocus);
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Style B: no outline at rest, a primary ring + lighter fill when focused, a danger ring on
    // error; the InputDecorator animates between them.
    final border = AppSurfaces.fieldBorder(context.palette, focused: _focused);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(bottom: 7), child: FieldLabel(widget.label)),
        // The error line under the field grows in instead of pushing the form down at once (the
        // decorator itself fades the text in).
        AnimatedSize(
          duration: Motion.of(context).normal,
          curve: MotionTokens.enter,
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          child: TextFormField(
            controller: widget.controller,
            focusNode: _focus,
            obscureText: widget.obscure && _hidden,
            keyboardType: widget.keyboardType,
            validator: widget.validator,
            autofillHints: widget.autofillHints,
            textInputAction: widget.textInputAction,
            maxLength: widget.maxLength,
            inputFormatters: widget.formatters,
            onFieldSubmitted: widget.onSubmitted,
            onChanged: widget.onChanged,
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              counterText: '',
              hintText: widget.hint,
              hintStyle: TextStyle(color: context.palette.placeholder, fontSize: 15),
              border: border,
              enabledBorder: border,
              focusedBorder: border,
              errorBorder: AppSurfaces.fieldBorder(context.palette, focused: _focused, error: true),
              focusedErrorBorder: AppSurfaces.fieldBorder(context.palette, focused: true, error: true),
              constraints: const BoxConstraints(minHeight: AppSurfaces.fieldHeight),
              suffixIcon: widget.obscure
                  ? IconButton(
                      tooltip: _hidden ? 'widgets.password.show'.tr() : 'widgets.password.hide'.tr(),
                      icon: AnimatedSwitcher(
                        duration: Motion.of(context).fast,
                        switchInCurve: MotionTokens.enter,
                        switchOutCurve: MotionTokens.exit,
                        child: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, key: ValueKey(_hidden)),
                      ),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

/// The label above a field or a group of choices: 13px, semibold, light grey.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.palette.label));
}

/// The app's card (style B): gradient, deep shadow, top highlight, no border.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Makes the card tappable, with the press scale.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SoftCard(width: double.infinity, padding: padding, onTap: onTap, child: child);
}
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.body, this.action});
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 48, color: context.palette.muted),
            const SizedBox(height: 14),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(body!, textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted, height: 1.5)),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ]),
        ),
      );
}

bool isBangla(BuildContext context) => EasyLocalization.of(context)?.locale.languageCode != 'en';

/// Pull-to-refresh list that can be pulled even when it is shorter than the screen.
class RefreshableList extends StatelessWidget {
  const RefreshableList({super.key, required this.onRefresh, required this.children, this.stagger = false});
  final Future<void> Function() onRefresh;
  final List<Widget> children;

  /// Staggered entry for the children (once, on first build).
  final bool stagger;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        color: context.palette.primary,
        backgroundColor: context.palette.surface2,
        onRefresh: onRefresh,
        child: _maybeStagger(
          ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: stagger ? staggered(children) : children,
          ),
        ),
      );

  Widget _maybeStagger(Widget list) => stagger ? StaggerGroup(child: list) : list;
}

/// Error state of a tab: the friendly message and a retry button.
class TabError extends StatelessWidget {
  const TabError({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
        EmptyState(
          icon: Icons.cloud_off,
          title: friendlyError(error),
          action: OutlinedButton(onPressed: onRetry, child: Text('committee.retry'.tr())),
        ),
      ]);
}

/// "−  ১  +" for a count of names; never goes below [min].
class CountStepper extends StatelessWidget {
  const CountStepper({super.key, required this.value, required this.onChanged, this.min = 1, this.max = 50});
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context) {
    final bangla = isBangla(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      _StepButton(icon: Icons.remove, onTap: value > min ? () => onChanged(value - 1) : null),
      SizedBox(
        width: 44,
        child: Text(bangla ? bnDigits('$value') : '$value',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      ),
      _StepButton(icon: Icons.add, onTap: value < max ? () => onChanged(value + 1) : null),
    ]);
  }
}

/// 44px raised round step button; muted when [onTap] is null.
class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => RaisedCircle(
        onTap: onTap,
        child: Icon(icon, size: 20, color: onTap == null ? context.palette.muted.withValues(alpha: 0.5) : context.palette.text),
      );
}
