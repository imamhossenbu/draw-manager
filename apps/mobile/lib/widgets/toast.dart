import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme.dart';

enum ToastKind { success, error, info }

/// How long a toast stays before it leaves by itself.
const kToastDuration = Duration(seconds: 3);

void showError(BuildContext context, String message) => _fromContext(context, message, ToastKind.error);

void showOk(BuildContext context, String message) => _fromContext(context, message, ToastKind.success);

void showInfo(BuildContext context, String message, {String? title, VoidCallback? onTap}) =>
    _fromContext(context, message, ToastKind.info, title: title, onTap: onTap);

void _fromContext(BuildContext context, String message, ToastKind kind, {String? title, VoidCallback? onTap}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  showToastOn(overlay, message: message, kind: kind, title: title, onTap: onTap);
}

_ToastHandle? _current;

/// Shows a toast at the top of [overlay] (the root navigator's overlay works from anywhere,
/// even without a Scaffold). A new toast replaces the one on screen.
void showToastOn(
  OverlayState overlay, {
  required String message,
  String? title,
  ToastKind kind = ToastKind.info,
  VoidCallback? onTap,
  Duration duration = kToastDuration,
}) {
  _current?.remove();
  final handle = _ToastHandle();
  handle.entry = OverlayEntry(
    builder: (_) => _Toast(
      key: UniqueKey(),
      message: message,
      title: title,
      kind: kind,
      onTap: onTap,
      duration: duration,
      onGone: handle.remove,
    ),
  );
  _current = handle;
  overlay.insert(handle.entry);
}

class _ToastHandle {
  late final OverlayEntry entry;
  bool _removed = false;

  void remove() {
    if (_removed) return;
    _removed = true;
    if (identical(_current, this)) _current = null;
    entry
      ..remove()
      ..dispose();
  }
}

class _Toast extends StatefulWidget {
  const _Toast({
    super.key,
    required this.message,
    required this.title,
    required this.kind,
    required this.onTap,
    required this.duration,
    required this.onGone,
  });

  final String message;
  final String? title;
  final ToastKind kind;
  final VoidCallback? onTap;
  final Duration duration;
  final VoidCallback onGone;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    reverseDuration: const Duration(milliseconds: 200),
  )..forward();
  Timer? _timer;
  double _drag = 0;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, _dismiss);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  Future<void> _dismiss() async {
    if (_leaving || !mounted) return;
    _leaving = true;
    _timer?.cancel();
    await _anim.reverse();
    widget.onGone();
  }

  void _tap() {
    widget.onTap?.call();
    _dismiss();
  }

  (Color, IconData) get _style => switch (widget.kind) {
        ToastKind.success => (AppColors.primary, Icons.check_rounded),
        ToastKind.error => (AppColors.danger, Icons.error_outline_rounded),
        ToastKind.info => (AppColors.primary, Icons.notifications_none_rounded),
      };

  @override
  Widget build(BuildContext context) {
    final (accent, icon) = _style;
    final top = MediaQuery.paddingOf(context).top + 10;
    final curve = CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return Positioned(
      top: top,
      left: 16,
      right: 16,
      child: Material(
        type: MaterialType.transparency,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: FadeTransition(
              opacity: curve,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, -0.6), end: Offset.zero).animate(curve),
                child: Transform.translate(
                  offset: Offset(0, _drag),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _tap,
                    onVerticalDragUpdate: (d) => setState(() => _drag = (_drag + d.delta.dy).clamp(-120.0, 0.0)),
                    onVerticalDragEnd: (d) {
                      if (_drag < -24 || (d.primaryVelocity ?? 0) < -300) {
                        _dismiss();
                      } else {
                        setState(() => _drag = 0);
                      }
                    },
                    child: Semantics(
                      liveRegion: true,
                      container: true,
                      child: _card(accent, icon),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(Color accent, IconData icon) => Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent.withValues(alpha: 0.55)),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 8))],
        ),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: accent.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(icon, size: 19, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (widget.title != null && widget.title!.isNotEmpty)
                Text(widget.title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontFamily: kFontFamily, fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
              Text(widget.message,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: kFontFamily, fontSize: 14, height: 1.4, color: AppColors.text)),
            ]),
          ),
        ]),
      );
}
