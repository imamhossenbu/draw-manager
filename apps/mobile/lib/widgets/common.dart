import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/errors.dart';
import '../core/fmt.dart';
import '../core/theme.dart';

void showError(BuildContext context, String message) => _toast(context, message, AppColors.danger);

void showOk(BuildContext context, String message) => _toast(context, message, AppColors.primary);

void _toast(BuildContext context, String message, Color accent) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surface2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: accent),
      ),
      content: Text(message, style: const TextStyle(color: AppColors.text, height: 1.4)),
    ));
}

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
        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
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

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(widget.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
          TextFormField(
            controller: widget.controller,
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
              hintStyle: const TextStyle(color: AppColors.muted, fontSize: 15),
              suffixIcon: widget.obscure
                  ? IconButton(
                      tooltip: _hidden ? 'widgets.password.show'.tr() : 'widgets.password.hide'.tr(),
                      icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    )
                  : null,
            ),
          ),
        ],
      );
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: child,
      );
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
            Icon(icon, size: 48, color: AppColors.muted),
            const SizedBox(height: 14),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(body!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, height: 1.5)),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ]),
        ),
      );
}

bool isBangla(BuildContext context) => EasyLocalization.of(context)?.locale.languageCode != 'en';

/// Pull-to-refresh list that can be pulled even when it is shorter than the screen.
class RefreshableList extends StatelessWidget {
  const RefreshableList({super.key, required this.onRefresh, required this.children});
  final Future<void> Function() onRefresh;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: children,
        ),
      );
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

/// Asks before something irreversible. Resolves true only on confirm; the buttons answer
/// once (a second tap while the dialog closes does nothing).
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  String? body,
  required String confirmLabel,
  bool danger = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      void answer(bool v) {
        if (ModalRoute.of(ctx)?.isCurrent ?? false) Navigator.of(ctx).pop(v);
      }

      return AlertDialog(
        title: Text(title),
        content: body == null ? null : Text(body),
        actions: [
          TextButton(onPressed: () => answer(false), child: Text('common.cancel'.tr())),
          TextButton(
            onPressed: () => answer(true),
            child: Text(confirmLabel, style: danger ? const TextStyle(color: AppColors.danger) : null),
          ),
        ],
      );
    },
  );
  return r ?? false;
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
      IconButton.outlined(
        onPressed: value > min ? () => onChanged(value - 1) : null,
        icon: const Icon(Icons.remove),
      ),
      SizedBox(
        width: 44,
        child: Text(bangla ? bnDigits('$value') : '$value',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      ),
      IconButton.outlined(
        onPressed: value < max ? () => onChanged(value + 1) : null,
        icon: const Icon(Icons.add),
      ),
    ]);
  }
}
