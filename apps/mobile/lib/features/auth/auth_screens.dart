import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

const _heroTall = 360.0;
const _heroShort = 220.0;
const _overlap = 36.0;

/// Shared page frame: a coloured hero (toggles or back button, logo and title) whose lower edge
/// the form card overlaps. The hero scrolls with the content, so the keyboard never hides it.
class _AuthPage extends StatelessWidget {
  const _AuthPage({
    required this.title,
    required this.card,
    this.tagline,
    this.below = const [],
    this.big = false,
    this.showBack = false,
    this.langToggle = false,
  });

  final String title;
  final String? tagline;

  /// Children of the form card.
  final List<Widget> card;

  /// Children under the card (links, support box).
  final List<Widget> below;

  /// Tall hero with the logo and tagline (login); otherwise the short one.
  final bool big;
  final bool showBack;

  /// Language and theme toggles at the top right of the hero.
  final bool langToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final heroHeight =
        (big ? _heroTall : _heroShort) + MediaQuery.paddingOf(context).top;
    final canBack = showBack && Navigator.of(context).canPop();
    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: p.overlayStyle.copyWith(
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        child: SingleChildScrollView(
          // The hero is there at once; the form card rises after it.
          child: StaggerGroup(
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: heroHeight,
                  child: _Hero(
                    title: title,
                    tagline: tagline,
                    big: big,
                    back: canBack,
                    langToggle: langToggle,
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420 + 32),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(height: heroHeight - _overlap),
                            StaggerIn(
                              index: 1,
                              child: SoftCard(
                                radius: 24,
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  20,
                                  20,
                                  22,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: card,
                                ),
                              ),
                            ),
                            if (below.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              for (final b in below)
                                StaggerIn(index: 2, child: b),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.title,
    required this.tagline,
    required this.big,
    required this.back,
    required this.langToggle,
  });
  final String title;
  final String? tagline;
  final bool big;
  final bool back;
  final bool langToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const radius = BorderRadius.vertical(bottom: Radius.circular(36));
    return Container(
      key: const ValueKey('auth-hero'),
      // Dark: a radial glow that melts into the page. Light: a clean teal diagonal with a soft
      // highlight at the top left; fading to the light page there left a muddy grey patch.
      decoration: p.isDark
          ? BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.4, -0.6),
                radius: 1.1,
                colors: [p.heroTop, p.heroMid, p.heroEnd],
                stops: const [0, 0.55, 1],
              ),
              borderRadius: radius,
            )
          : BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [p.heroTop, p.heroMid],
              ),
              borderRadius: radius,
            ),
      foregroundDecoration: p.isDark
          ? null
          : BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.6, -0.8),
                radius: 0.9,
                colors: [
                  p.onHero.withValues(alpha: 0.16),
                  p.onHero.withValues(alpha: 0),
                ],
              ),
              borderRadius: radius,
            ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            10,
            20,
            big ? _overlap : _overlap + 4,
          ),
          child: Column(
            children: [
              SizedBox(
                height: 44,
                child: Row(
                  children: [
                    if (back)
                      CircleIconButton(
                        onHero: true,
                        icon: Icons.chevron_left_rounded,
                        tooltip: 'common.back'.tr(),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    const Spacer(),
                    if (langToggle) ...[
                      const LangToggle(onHero: true),
                      const SizedBox(width: 8),
                      const ThemeToggle(onHero: true),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (big) ...[
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: p.heroTile,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: CustomPaint(painter: _LogoPainter(p.onHero)),
                      ),
                      const SizedBox(height: 14),
                    ],
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: big ? 28 : 24,
                        fontWeight: FontWeight.w700,
                        color: p.onHero,
                      ),
                    ),
                    if (tagline != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        tagline!,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, color: p.heroTagline),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A rounded square with three dots, like a die.
class _LogoPainter extends CustomPainter {
  const _LogoPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: 38,
      height: 38,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box.deflate(1.2), const Radius.circular(8)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    final dot = Paint()..color = color;
    final c = size.center(Offset.zero);
    for (final d in const [Offset(-7, -7), Offset(0, 0), Offset(7, 7)]) {
      canvas.drawCircle(c + d, 2.3, dot);
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.color != color;
}

Widget _intro(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(bottom: 16),
  child: Text(
    text,
    style: TextStyle(color: context.palette.muted, height: 1.5),
  ),
);

const _gap = SizedBox(height: 14);

String? _phoneError(String? v) =>
    normalizePhone(v ?? '') == null ? 'auth.signup.phoneInvalid'.tr() : null;
String? _passwordError(String? v) =>
    (v ?? '').length < _minPassword ? 'auth.signup.tooShort'.tr() : null;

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
    await ref
        .read(authRepositoryProvider)
        .signIn(phone: _phone.text, password: _password.text);
    // the session controller notices the sign-in and the router moves on
  }

  @override
  Widget build(BuildContext context) => _AuthPage(
    big: true,
    langToggle: true,
    title: 'app.name'.tr(),
    tagline: 'auth.login.tagline'.tr(),
    card: [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
              validator: (v) =>
                  (v ?? '').isEmpty ? 'auth.signup.tooShort'.tr() : null,
            ),
          ],
        ),
      ),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: TextButton(
          onPressed: () => context.push('/forgot'),
          child: Text('auth.login.forgot'.tr()),
        ),
      ),
      const SizedBox(height: 4),
      AppButton(label: 'auth.login.submit'.tr(), onPressed: _submit),
    ],
    below: [
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'auth.login.noAccount'.tr(),
            style: TextStyle(color: context.palette.muted),
          ),
          TextButton(
            onPressed: () => context.push('/signup'),
            child: Text('auth.login.signup'.tr()),
          ),
        ],
      ),
    ],
  );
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
        .signUp(
          name: _name.text.trim(),
          phone: _phone.text,
          password: _password.text,
        );
  }

  @override
  Widget build(BuildContext context) => _AuthPage(
    showBack: true,
    langToggle: true,
    title: 'auth.signup.title'.tr(),
    card: [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppField(
              controller: _name,
              label: 'auth.signup.name'.tr(),
              hint: 'hints.name'.tr(),
              autofillHints: const [AutofillHints.name],
              textInputAction: TextInputAction.next,
              validator: (v) => (v ?? '').trim().isEmpty
                  ? 'auth.signup.nameRequired'.tr()
                  : null,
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
              validator: (v) =>
                  v != _password.text ? 'auth.signup.mismatch'.tr() : null,
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Text(
        'auth.signup.note'.tr(),
        style: TextStyle(
          color: context.palette.muted,
          fontSize: 13,
          height: 1.5,
        ),
      ),
      const SizedBox(height: 18),
      AppButton(label: 'auth.signup.submit'.tr(), onPressed: _submit),
    ],
    below: [
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'auth.signup.haveAccount'.tr(),
            style: TextStyle(color: context.palette.muted),
          ),
          TextButton(
            onPressed: () => context.go('/login'),
            child: Text('auth.signup.login'.tr()),
          ),
        ],
      ),
    ],
  );
}

const _bnDigits = '০১২৩৪৫৬৭৮৯';

String _latinDigits(String s) => s.split('').map((c) {
  final i = _bnDigits.indexOf(c);
  return i >= 0 ? '$i' : c;
}).join();

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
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
    await ref
        .read(authRepositoryProvider)
        .confirmReset(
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
    return _AuthPage(
      showBack: true,
      title: 'auth.forgot.title'.tr(),
      card: [
        _intro(context, 'auth.forgot.intro'.tr()),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                      RegExp(r'^[0-9]{6}$')
                          .hasMatch(_latinDigits((v ?? '').trim()))
                      ? null
                      : 'auth.forgot.codeInvalid'.tr(),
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
            ],
          ),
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
      ],
      below: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'auth.forgot.noEmailTitle'.tr(),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'auth.forgot.noEmailBody'.tr(),
                style: TextStyle(color: context.palette.muted, height: 1.5),
              ),
              if (waDigits.isNotEmpty)
                TextButton(
                  onPressed: () => launchUrl(
                    Uri.parse('https://wa.me/$waDigits'),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: Text('auth.forgot.whatsapp'.tr()),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Shown (and nothing else reachable) while the profile says must_change_password.
class MustChangePasswordScreen extends ConsumerStatefulWidget {
  const MustChangePasswordScreen({super.key});

  @override
  ConsumerState<MustChangePasswordScreen> createState() =>
      _MustChangePasswordScreenState();
}

class _MustChangePasswordScreenState
    extends ConsumerState<MustChangePasswordScreen> {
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
    child: _AuthPage(
      title: 'auth.change.title'.tr(),
      card: [
        _intro(context, 'auth.change.body'.tr()),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                validator: (v) =>
                    v != _password.text ? 'auth.signup.mismatch'.tr() : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        AppButton(label: 'auth.change.submit'.tr(), onPressed: _submit),
      ],
      below: [
        TextButton(
          onPressed: ref.read(sessionProvider).signOut,
          child: Text('auth.change.logout'.tr()),
        ),
      ],
    ),
  );
}
