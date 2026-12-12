import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../core/surfaces.dart';
import '../core/theme.dart';
import 'soft_surfaces.dart';

/// The app's dialog card: a soft card (gradient, deep shadow, no border), bold title, muted body,
/// an optional text field, and two full-width buttons side by side (outline cancel, filled confirm).
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    this.body,
    required this.confirmLabel,
    required this.onConfirm,
    required this.onCancel,
    this.cancelLabel,
    this.danger = false,
    this.field,
    this.fieldHint,
    this.extra,
  });

  final String title;
  final String? body;
  final String confirmLabel;
  final String? cancelLabel;
  final bool danger;
  /// Null disables the confirm button (e.g. while a required field is empty).
  final VoidCallback? onConfirm;
  final VoidCallback onCancel;

  /// When set, a text field (for rename) sits between the body and the buttons.
  final TextEditingController? field;
  final String? fieldHint;

  /// Custom content between the body and the buttons (e.g. a date row).
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context);
    return AnimatedPadding(
      duration: Motion.of(context).fast,
      curve: MotionTokens.enter,
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + insets.bottom),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SoftCard(
            padding: EdgeInsets.zero,
            child: Material(
              type: MaterialType.transparency,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(title,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: context.palette.text, height: 1.4)),
                  if (body != null) ...[
                    const SizedBox(height: 8),
                    Text(body!, style: TextStyle(fontSize: 15, color: context.palette.muted, height: 1.55)),
                  ],
                  if (extra != null) ...[
                    const SizedBox(height: 16),
                    extra!,
                  ],
                  if (field != null) ...[
                    const SizedBox(height: 16),
                    TextField(
                      controller: field,
                      autofocus: true,
                      style: const TextStyle(fontSize: 16),
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => onConfirm?.call(),
                      decoration: InputDecoration(
                        hintText: fieldHint,
                        hintStyle: TextStyle(color: context.palette.placeholder, fontSize: 15),
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                        onPressed: onCancel,
                        child: Text(cancelLabel ?? 'common.cancel'.tr()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          textStyle: const TextStyle(fontFamily: kFontFamily, fontSize: 15, fontWeight: FontWeight.w700),
                          foregroundColor: danger ? context.palette.onDanger : context.palette.onPrimary,
                          backgroundBuilder: AppSurfaces.primaryButton(danger: danger),
                        ),
                        onPressed: onConfirm,
                        child: Text(confirmLabel, textAlign: TextAlign.center),
                      ),
                    ),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens [builder] as a modal dialog with a dimmed backdrop and a soft scale/fade in.
Future<T?> showAppDialog<T>(BuildContext context, {required WidgetBuilder builder}) => showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: context.palette.barrier,
      transitionDuration: Motion.of(context).normal,
      pageBuilder: (ctx, _, _) => Builder(builder: builder),
      transitionBuilder: (_, anim, _, child) {
        // Enters with the enter curve; closing plays it backwards (the exact reverse).
        final c = anim.drive(CurveTween(curve: MotionTokens.enter));
        return FadeTransition(
          opacity: c,
          child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(c), child: child),
        );
      },
    );

/// Pops [ctx]'s dialog with [value] only while it is the top route, so a double tap answers once.
void _answer<T>(BuildContext ctx, T value) {
  if (ModalRoute.of(ctx)?.isCurrent ?? false) Navigator.of(ctx).pop(value);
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
  final r = await showAppDialog<bool>(
    context,
    builder: (ctx) => AppDialog(
      title: title,
      body: body,
      confirmLabel: confirmLabel,
      danger: danger,
      onCancel: () => _answer(ctx, false),
      onConfirm: () => _answer(ctx, true),
    ),
  );
  return r ?? false;
}

/// Asks for one line of text (e.g. a rename). Null when cancelled.
Future<String?> promptDialog(
  BuildContext context, {
  required String title,
  required String initial,
  required String confirmLabel,
  String? hint,
}) =>
    showAppDialog<String>(
      context,
      builder: (_) => _PromptDialog(title: title, initial: initial, confirmLabel: confirmLabel, hint: hint),
    );

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({required this.title, required this.initial, required this.confirmLabel, this.hint});
  final String title;
  final String initial;
  final String confirmLabel;
  final String? hint;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final _ctl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        title: widget.title,
        confirmLabel: widget.confirmLabel,
        field: _ctl,
        fieldHint: widget.hint,
        onCancel: () => _answer<String?>(context, null),
        onConfirm: () => _answer(context, _ctl.text),
      );
}

/// Bottom sheet in the app style: surface, rounded top 24, a drag handle on top.
Future<T?> showAppSheet<T>(BuildContext context, {required WidgetBuilder builder}) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // Colors are read from the sheet's own context (not the caller's) so that a theme switch
      // made while the sheet is open repaints it too.
      backgroundColor: Colors.transparent,
      barrierColor: context.palette.barrier,
      showDragHandle: false,
      sheetAnimationStyle: AnimationStyle(
        duration: Motion.of(context).normal,
        reverseDuration: Motion.of(context).fast,
        curve: MotionTokens.enter,
        reverseCurve: MotionTokens.exit,
      ),
      builder: (ctx) => AnimatedContainer(
        duration: Motion.of(ctx).normal,
        decoration: BoxDecoration(
          color: ctx.palette.cardTop,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: ctx.palette.border, borderRadius: BorderRadius.circular(2)),
          ),
          Flexible(child: builder(ctx)),
        ]),
      ),
    );
