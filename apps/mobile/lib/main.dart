import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/env.dart';
import 'core/theme.dart';
import 'core/theme_mode.dart';
import 'features/notifications/push_service.dart';
import 'features/session/session_controller.dart';
import 'router.dart';
import 'widgets/toast.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();
  final themeMode = await loadThemeMode();
  SessionController? session;
  PushService? push;
  if (Env.isConfigured) {
    await Supabase.initialize(url: Env.supabaseUrl, publishableKey: Env.supabaseKey);
    push = PushService();
    await push.init();
    session = SessionController(Supabase.instance.client, push: push);
  }
  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('bn'), Locale('en')],
      path: 'assets/translations',
      startLocale: const Locale('bn'),
      fallbackLocale: const Locale('bn'),
      saveLocale: true,
      useOnlyLangCode: true,
      child: session == null
          ? const _MissingEnvApp()
          : ProviderScope(
              overrides: [
                sessionProvider.overrideWithValue(session),
                initialThemeModeProvider.overrideWithValue(themeMode),
              ],
              child: DrawManagerApp(session: session, push: push!),
            ),
    ),
  );
}

class DrawManagerApp extends ConsumerStatefulWidget {
  const DrawManagerApp({super.key, required this.session, required this.push});
  final SessionController session;
  final PushService push;

  @override
  ConsumerState<DrawManagerApp> createState() => _DrawManagerAppState();
}

class _DrawManagerAppState extends ConsumerState<DrawManagerApp> {
  late final _router = buildRouter(widget.session);

  @override
  void initState() {
    super.initState();
    widget.push.pendingCommittee.addListener(_openPending);
    widget.push.pendingNotifications.addListener(_openPending);
    widget.session.addListener(_openPending);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openPending());
    widget.push.onForeground = _foregroundPush;
  }

  /// A push while the app is open: a top toast; tapping it opens the committee like a tapped notification.
  void _foregroundPush(String? title, String? body, Map<String, dynamic> data) {
    final overlay = _router.routerDelegate.navigatorKey.currentState?.overlay;
    final hasTitle = title != null && title.isNotEmpty;
    final hasBody = body != null && body.isNotEmpty;
    if (overlay == null || (!hasTitle && !hasBody)) return;
    showToastOn(
      overlay,
      title: hasTitle && hasBody ? title : null,
      message: hasBody ? body : title!,
      onTap: PushService.committeeIdOf(data) == null && data['kind'] != 'broadcast' ? null : () => widget.push.handleTapData(data),
    );
  }

  /// Opens a tapped push's committee once the user is signed in with a loaded profile (survives the login gate).
  void _openPending() {
    final ready = widget.session.readyForDeepLink;
    openPendingCommittee(widget.push, ready: ready, go: _router.go);
    // Under Home, so back from the list lands on Home.
    openPendingNotifications(widget.push, ready: ready, go: (l) {
      _router.go('/home');
      _router.push(l);
    });
  }

  @override
  void dispose() {
    widget.push.pendingCommittee.removeListener(_openPending);
    widget.push.pendingNotifications.removeListener(_openPending);
    widget.session.removeListener(_openPending);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      onGenerateTitle: (_) => 'app.name'.tr(),
      debugShowCheckedModeBanner: false,
      theme: buildTheme(AppPalette.light),
      darkTheme: buildTheme(AppPalette.dark),
      themeMode: ref.watch(themeModeProvider),
      // Colours (and the AppPalette extension, via its lerp) interpolate on a theme switch.
      themeAnimationDuration: MotionTokens.theme,
      themeAnimationCurve: MotionTokens.enter,
      builder: themedSystemBars,
      routerConfig: _router,
      locale: context.locale,
      supportedLocales: context.supportedLocales,
      localizationsDelegates: [...context.localizationDelegates, ...GlobalMaterialLocalizations.delegates],
    );
  }
}

/// Status and navigation bar icons follow the current theme (AppTopBar sets the same style).
Widget themedSystemBars(BuildContext context, Widget? child) =>
    AnnotatedRegion<SystemUiOverlayStyle>(value: context.palette.overlayStyle, child: child ?? const SizedBox());

/// Shown when the app was built without --dart-define-from-file.
class _MissingEnvApp extends StatelessWidget {
  const _MissingEnvApp();

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(AppPalette.light),
        darkTheme: buildTheme(AppPalette.dark),
        builder: themedSystemBars,
        locale: context.locale,
        supportedLocales: context.supportedLocales,
        localizationsDelegates: [...context.localizationDelegates, ...GlobalMaterialLocalizations.delegates],
        home: const _MissingEnvScreen(),
      );
}

class _MissingEnvScreen extends StatelessWidget {
  const _MissingEnvScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('env.missing'.tr(), style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text('env.missingHint'.tr(), style: TextStyle(color: context.palette.muted), textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
