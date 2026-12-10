import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/env.dart';
import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/app_loader.dart';
import '../session/session_controller.dart';

bool _isBangla(BuildContext context) => context.locale.languageCode == 'bn';

class _Centered extends StatelessWidget {
  const _Centered({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(mainAxisSize: MainAxisSize.min, children: children),
              ),
            ),
          ),
        ),
      );
}

Widget _iconTile(IconData icon, Color fg) => Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.border),
      ),
      child: Icon(icon, size: 46, color: fg),
    );

Widget _title(String text) => Text(text, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700));

Widget _body(String text) => Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 16, color: AppColors.muted, height: 1.6),
    );

class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final error = s.profileError;
    return _Centered(children: [
      _iconTile(Icons.groups_rounded, AppColors.primary),
      const SizedBox(height: 20),
      Text('app.name'.tr(), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
      const SizedBox(height: 24),
      if (error == null)
        const AppLoader()
      else ...[
        Text(friendlyError(error), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.danger)),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: s.reloadProfile, child: Text('common.retry'.tr())),
        const SizedBox(height: 8),
        TextButton(onPressed: s.signOut, child: Text('common.logout'.tr())),
      ],
    ]);
  }
}

class ForceUpdateScreen extends ConsumerWidget {
  const ForceUpdateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final bangla = _isBangla(context);
    String v(String x) => bangla ? bnDigits(x) : x;
    return _Centered(children: [
      _iconTile(Icons.system_update_rounded, AppColors.primary),
      const SizedBox(height: 22),
      _title('gate.update.title'.tr()),
      const SizedBox(height: 10),
      _body('gate.update.body'.tr()),
      const SizedBox(height: 18),
      Text('gate.update.yours'.tr(namedArgs: {'version': v(s.appVersion)}),
          style: const TextStyle(color: AppColors.muted)),
      Text('gate.update.latest'.tr(namedArgs: {'version': v(s.config?.latestVersion ?? '')}),
          style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
      if (Env.downloadUrl.isNotEmpty) ...[
        const SizedBox(height: 22),
        FilledButton(
          onPressed: () => launchUrl(Uri.parse(Env.downloadUrl), mode: LaunchMode.externalApplication),
          child: Text('gate.update.button'.tr()),
        ),
      ],
    ]);
  }
}

/// "6 December, 3:05 PM" in the current language.
String maintenanceTimeLabel(DateTime until, {required bool bangla}) {
  String d(Object x) => bangla ? bnDigits('$x') : '$x';
  final h = until.hour % 12 == 0 ? 12 : until.hour % 12;
  final date = dateLong(until, bangla: bangla).split(',').first;
  return '$date, ${d(h)}:${d(until.minute.toString().padLeft(2, '0'))} ${until.hour < 12 ? 'AM' : 'PM'}';
}

class MaintenanceScreen extends ConsumerWidget {
  const MaintenanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final until = s.config?.maintenanceUntil;
    final msg = s.config?.maintenanceMessage;
    return _Centered(children: [
      _iconTile(Icons.build_rounded, AppColors.warning),
      const SizedBox(height: 22),
      _title('gate.maintenance.title'.tr()),
      const SizedBox(height: 10),
      _body(msg != null && msg.isNotEmpty ? msg : 'gate.maintenance.defaultMessage'.tr()),
      if (until != null) ...[
        const SizedBox(height: 18),
        Text('gate.maintenance.backAt'.tr(), style: const TextStyle(fontSize: 13, color: AppColors.muted)),
        Text(
          maintenanceTimeLabel(until, bangla: _isBangla(context)),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.primary),
        ),
      ],
      const SizedBox(height: 22),
      OutlinedButton(onPressed: s.loadConfig, child: Text('common.retry'.tr())),
    ]);
  }
}

/// The user's account was blocked by an admin.
class BlockedScreen extends ConsumerWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final email = s.config?.supportEmail;
    return _Centered(children: [
      _iconTile(Icons.block_rounded, AppColors.danger),
      const SizedBox(height: 22),
      _title('gate.blocked.title'.tr()),
      const SizedBox(height: 10),
      _body('gate.blocked.body'.tr()),
      if (email != null && email.isNotEmpty) ...[
        const SizedBox(height: 18),
        TextButton.icon(
          onPressed: () => launchUrl(Uri(scheme: 'mailto', path: email)),
          icon: const Icon(Icons.mail_outline_rounded),
          label: Text(email),
        ),
      ],
      const SizedBox(height: 12),
      OutlinedButton(onPressed: s.reloadProfile, child: Text('gate.blocked.checkAgain'.tr())),
      const SizedBox(height: 8),
      TextButton(onPressed: s.signOut, child: Text('gate.blocked.logout'.tr())),
    ]);
  }
}
