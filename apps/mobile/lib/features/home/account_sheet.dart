import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/lang_toggle.dart';
import '../../widgets/motion_widgets.dart';
import '../../widgets/theme_toggle.dart';
import '../session/session_controller.dart';

/// The initial letter in a primary-filled circle.
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, required this.name, required this.radius});
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: context.palette.primary,
        child: Text(name.isEmpty ? '' : name.characters.first,
            style: TextStyle(color: context.palette.onPrimary, fontWeight: FontWeight.w700, fontSize: radius * 0.82)),
      );
}

/// Content of the account bottom sheet: who is signed in, language, theme and log out.
class AccountSheet extends ConsumerWidget {
  const AccountSheet({super.key, required this.onLogout});

  /// Runs the sign-out, after the user confirms (the sheet closes first).
  final Future<void> Function() onLogout;

  Future<void> _confirmLogout(BuildContext context) async {
    HapticFeedback.selectionClick();
    final yes = await confirmDialog(context,
        title: 'account.logoutTitle'.tr(), confirmLabel: 'common.logout'.tr(), danger: true);
    if (!yes || !context.mounted) return;
    Navigator.of(context).pop();
    onLogout();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final profile = ref.watch(sessionProvider).profile;
    final name = profile?.fullName ?? '';
    final bangla = EasyLocalization.of(context)?.locale.languageCode != 'en';
    final phone = profile?.phone ?? '';

    Widget row(String label, Widget trailing) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
            trailing,
          ]),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          AccountAvatar(name: name, radius: 30),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              if (phone.isNotEmpty)
                Text(displayPhone(phone, bangla: bangla), style: TextStyle(fontSize: 14, color: p.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Container(height: 1, color: p.border),
        row('account.language'.tr(), const LangToggle()),
        row('account.theme'.tr(), const ThemeToggle()),
        Container(height: 1, color: p.border),
        const SizedBox(height: 6),
        Pressable(
          key: const ValueKey('account-logout'),
          radius: 14,
          onTap: () => _confirmLogout(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
            child: Row(children: [
              Icon(Icons.logout, color: p.danger, size: 22),
              const SizedBox(width: 12),
              Text('home.logout'.tr(), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.danger)),
            ]),
          ),
        ),
      ]),
    );
  }
}
