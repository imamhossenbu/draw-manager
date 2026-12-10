import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/phone.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lang_toggle.dart';
import '../../widgets/theme_toggle.dart';
import '../session/session_controller.dart';
import 'auth_repository.dart';

const _minPassword = 6;
const _resendSeconds = 60;

/// Shared page frame: scrollable, centered column, optional app bar.
class _AuthPage extends StatelessWidget {
  const _AuthPage({required this.children, this.showBack = false, this.langToggle = false});
  final List<Widget> children;
  final bool showBack;

  /// Language and theme toggles at the top right: in the top bar when there is one, else above
  /// the content.
  final bool langToggle;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: showBack ? AppTopBar(actions: [if (langToggle) ...const [LangToggle(), ThemeToggle()]]) : null,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (langToggle && !showBack) ...[
                      const Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        LangToggle(),
                        SizedBox(width: 8),
                        ThemeToggle(),
                      ]),
                      const SizedBox(height: 12),
                    ],
                    ...children,
                  ]),
              ),
            ),
          ),
        ),
      );
}

Widget _heading(String title, {String? subtitle}) => Builder(
      builder: (context) => Column(children: [
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted)),
        ],
        const SizedBox(height: 24),
      ]),
    );

const _gap = SizedBox(height: 14);

String? _phoneError(String? v) => normalizePhone(v ?? '') == null ? 'auth.signup.phoneInvalid'.tr() : null;
String? _passwordError(String? v) => (v ?? '').length < _minPassword ? 'auth.signup.tooShort'.tr() : null;

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await ref.read(authRepositoryProvider).signIn(phone: _phone.text, password: _password.text);
    // the session controller notices the sign-in and the router moves on
  }

  @override
  Widget build(BuildContext context) => _AuthPage(langToggle: true, children: [
        const SizedBox(height: 24),
        _heading('app.name'.tr(), subtitle: 'auth.login.tagline'.tr()),
        Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppField(
              controller: _phone,
              label: 'auth.login.phone'.tr(),
              hint: 'hints.phone'.tr(),
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumber],
              textInputAction: TextInputAction.next,
              validator: _phoneError,
            ),
            _gap,
            AppField(
              controller: _password,
              label: 'auth.login.password'.tr(),
              hint: 'hints.password'.tr(),
              obscure: true,
              autofillHints: const [AutofillHints.password],
              validator: (v) => (v ?? '').isEmpty ? 'auth.signup.tooShort'.tr() : null,
            ),
          ]),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(onPressed: () => context.push('/forgot'), child: Text('auth.login.forgot'.tr())),
        ),
        const SizedBox(height: 4),
        AppButton(label: 'auth.login.submit'.tr(), onPressed: _submit),
        const SizedBox(height: 18),
        Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('auth.login.noAccount'.tr(), style: TextStyle(color: context.palette.muted)),
          TextButton(onPressed: () => context.push('/signup'), child: Text('auth.login.signup'.tr())),
        ]),
      ]);
}

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await ref
        .read(authRepositoryProvider)
        .signUp(name: _name.text.trim(), phone: _phone.text, password: _password.text);
  }

  @override
  Widget build(BuildContext context) => _AuthPage(showBack: true, langToggle: true, children: [
        _heading('auth.signup.title'.tr()),
        Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppField(
              controller: _name,
              label: 'auth.signup.name'.tr(),
              hint: 'hints.name'.tr(),
              autofillHints: const [AutofillHints.name],
              textInputAction: TextInputAction.next,
              validator: (v) => (v ?? '').trim().isEmpty ? 'auth.signup.nameRequired'.tr() : null,
            ),
            _gap,
            AppField(
              controller: _phone,
              label: 'auth.signup.phone'.tr(),
              hint: 'hints.phone'.tr(),
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              validator: _phoneError,
            ),
            _gap,
            AppField(
              controller: _password,
              label: 'auth.signup.password'.tr(),
              hint: 'hints.newPassword'.tr(),
              obscure: true,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
              validator: _passwordError,
            ),
            _gap,
            AppField(
              controller: _confirm,
              label: 'auth.signup.confirm'.tr(),
              hint: 'hints.passwordAgain'.tr(),
              obscure: true,
              validator: (v) => v != _password.text ? 'auth.signup.mismatch'.tr() : null,
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Text('auth.signup.note'.tr(), style: TextStyle(color: context.palette.muted, fontSize: 13, height: 1.5)),
        const SizedBox(height: 18),
        AppButton(label: 'auth.signup.submit'.tr(), onPressed: _submit),
        const SizedBox(height: 14),
        Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('auth.signup.haveAccount'.tr(), style: TextStyle(color: context.palette.muted)),
          TextButton(onPressed: () => context.go('/login'), child: Text('auth.signup.login'.tr())),
        ]),
      ]);
}

const _bnDigits = '০১২৩৪৫৬৭৮৯';

String _latinDigits(String s) => s.split('').map((c) {
      final i = _bnDigits.indexOf(c);
      return i >= 0 ? '$i' : c;
    }).join();

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  Timer? _timer;
  bool _sent = false;
  int _left = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() {
      _sent = true;
      _left = _resendSeconds;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _left--);
      if (_left <= 0) t.cancel();
    });
  }

  Future<void> _send() async {
    if (_phoneError(_phone.text) != null) {
      _form.currentState!.validate();
      return;
    }
    await ref.read(authRepositoryProvider).sendReset(_phone.text);
    if (!mounted) return;
    _startCooldown();
    showOk(context, 'auth.forgot.sent'.tr());
  }

  Future<void> _confirm() async {
    if (!_form.currentState!.validate()) return;
    await ref.read(authRepositoryProvider).confirmReset(
          phone: _phone.text,
          code: _latinDigits(_code.text.trim()),
          newPassword: _password.text,
        );
    if (!mounted) return;
    showOk(context, 'auth.forgot.done'.tr());
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final wa = ref.watch(sessionProvider).config?.supportWhatsapp;
    final waDigits = wa?.replaceAll(RegExp(r'[^0-9]'), '') ?? '';
    final canResend = _left <= 0;
    return _AuthPage(showBack: true, children: [
      _heading('auth.forgot.title'.tr(), subtitle: 'auth.forgot.intro'.tr()),
      Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppField(
            controller: _phone,
            label: 'auth.forgot.phone'.tr(),
            hint: 'hints.phone'.tr(),
            keyboardType: TextInputType.phone,
            validator: _phoneError,
          ),
          if (_sent) ...[
            _gap,
            AppField(
              controller: _code,
              label: 'auth.forgot.code'.tr(),
              hint: 'hints.code'.tr(),
              keyboardType: TextInputType.number,
              maxLength: 6,
              validator: (v) =>
                  RegExp(r'^[0-9]{6}$').hasMatch(_latinDigits((v ?? '').trim())) ? null : 'auth.forgot.codeInvalid'.tr(),
            ),
            _gap,
            AppField(
              controller: _password,
              label: 'auth.forgot.newPassword'.tr(),
              hint: 'hints.newPassword'.tr(),
              obscure: true,
              autofillHints: const [AutofillHints.newPassword],
              validator: _passwordError,
            ),
          ],
        ]),
      ),
      const SizedBox(height: 16),
      if (_sent) ...[
        AppButton(label: 'auth.forgot.submit'.tr(), onPressed: _confirm),
        const SizedBox(height: 10),
        AppButton(
          primary: false,
          label: canResend
              ? 'auth.forgot.resend'.tr()
              : 'auth.forgot.resendIn'.tr(namedArgs: {'seconds': '$_left'}),
          onPressed: canResend ? _send : null,
        ),
      ] else
        AppButton(label: 'auth.forgot.send'.tr(), onPressed: _send),
      const SizedBox(height: 24),
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('auth.forgot.noEmailTitle'.tr(), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('auth.forgot.noEmailBody'.tr(), style: TextStyle(color: context.palette.muted, height: 1.5)),
          if (waDigits.isNotEmpty)
            TextButton(
              onPressed: () => launchUrl(Uri.parse('https://wa.me/$waDigits'), mode: LaunchMode.externalApplication),
              child: Text('auth.forgot.whatsapp'.tr()),
            ),
        ]),
      ),
    ]);
  }
}

/// Shown (and nothing else reachable) while the profile says must_change_password.
class MustChangePasswordScreen extends ConsumerStatefulWidget {
  const MustChangePasswordScreen({super.key});

  @override
  ConsumerState<MustChangePasswordScreen> createState() => _MustChangePasswordScreenState();
}

class _MustChangePasswordScreenState extends ConsumerState<MustChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await ref.read(authRepositoryProvider).changePassword(_password.text);
    // profile reload clears must_change_password; the router leaves this screen
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: _AuthPage(children: [
          _heading('auth.change.title'.tr(), subtitle: 'auth.change.body'.tr()),
          Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AppField(
                controller: _password,
                label: 'auth.change.password'.tr(),
                hint: 'hints.newPassword'.tr(),
                obscure: true,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                validator: _passwordError,
              ),
              _gap,
              AppField(
                controller: _confirm,
                label: 'auth.change.confirm'.tr(),
                hint: 'hints.passwordAgain'.tr(),
                obscure: true,
                validator: (v) => v != _password.text ? 'auth.signup.mismatch'.tr() : null,
              ),
            ]),
          ),
          const SizedBox(height: 18),
          AppButton(label: 'auth.change.submit'.tr(), onPressed: _submit),
          const SizedBox(height: 8),
          TextButton(
            onPressed: ref.read(sessionProvider).signOut,
            child: Text('auth.change.logout'.tr()),
          ),
        ]),
      );
}
