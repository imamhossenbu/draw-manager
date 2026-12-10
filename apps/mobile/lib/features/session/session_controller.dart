import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/version.dart';
import '../notifications/push_service.dart';

enum GateStatus { loading, ok, maintenance, forceUpdate }

class AppConfig {
  const AppConfig({
    required this.latestVersion,
    required this.minVersion,
    required this.softUpdate,
    required this.maintenance,
    this.maintenanceMessage,
    this.maintenanceUntil,
    this.supportWhatsapp,
    this.supportEmail,
  });

  final String latestVersion;
  final String minVersion;
  final bool softUpdate;
  final bool maintenance;
  final String? maintenanceMessage;
  final DateTime? maintenanceUntil;
  final String? supportWhatsapp;
  final String? supportEmail;

  /// Never `select *` on app_config: name these columns.
  static const columns =
      'latest_version, min_version, soft_update, maintenance, maintenance_message, '
      'maintenance_until, support_whatsapp, support_email';

  factory AppConfig.fromJson(Map<String, dynamic> j) => AppConfig(
        latestVersion: j['latest_version'] as String? ?? '1.0.0',
        minVersion: j['min_version'] as String? ?? '1.0.0',
        softUpdate: j['soft_update'] as bool? ?? true,
        maintenance: j['maintenance'] as bool? ?? false,
        maintenanceMessage: j['maintenance_message'] as String?,
        maintenanceUntil: j['maintenance_until'] == null
            ? null
            : DateTime.tryParse(j['maintenance_until'] as String)?.toLocal(),
        supportWhatsapp: j['support_whatsapp'] as String?,
        supportEmail: j['support_email'] as String?,
      );
}

/// Which gate the app is behind. No config (offline) never blocks the app.
GateStatus gateFor(AppConfig? c, String appVersion) {
  if (c == null) return GateStatus.ok;
  if (c.maintenance) return GateStatus.maintenance;
  if (compareVersions(appVersion, c.minVersion) < 0) return GateStatus.forceUpdate;
  return GateStatus.ok;
}

bool softUpdateFor(AppConfig? c, String appVersion) =>
    c != null && c.softUpdate && compareVersions(appVersion, c.latestVersion) < 0;

class MyProfile {
  const MyProfile({
    required this.id,
    required this.fullName,
    required this.phone,
    this.email,
    required this.emailVerified,
    required this.mustChangePassword,
    required this.isBlocked,
    this.avatarUrl,
  });

  final String id;
  final String fullName;
  final String phone;
  final String? email;
  final bool emailVerified;
  final bool mustChangePassword;
  final bool isBlocked;

  /// Public URL of the profile photo, or null.
  final String? avatarUrl;

  static const columns = 'id, full_name, phone, email, email_verified, must_change_password, is_blocked, avatar_url';

  factory MyProfile.fromJson(Map<String, dynamic> j) => MyProfile(
        id: j['id'] as String,
        fullName: j['full_name'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        email: j['email'] as String?,
        emailVerified: j['email_verified'] as bool? ?? false,
        mustChangePassword: j['must_change_password'] as bool? ?? false,
        isBlocked: j['is_blocked'] as bool? ?? false,
        avatarUrl: j['avatar_url'] as String?,
      );
}

/// Single source of truth for "where should the app be?".
/// The router listens to it (refreshListenable) and redirects.
/// Reads one row; a seam so tests never touch the backend.
typedef RowLoader = Future<Map<String, dynamic>> Function(SupabaseClient client, String? uid);

Future<Map<String, dynamic>> _loadConfigRow(SupabaseClient c, String? _) =>
    c.from('app_config').select(AppConfig.columns).eq('id', 1).single();

Future<Map<String, dynamic>> _loadProfileRow(SupabaseClient c, String? uid) =>
    c.from('profiles').select(MyProfile.columns).eq('id', uid!).single();

class SessionController extends ChangeNotifier {
  SessionController(
    this.client, {
    this.push,
    this.pushTimeout = const Duration(seconds: 4),
    RowLoader? configLoader,
    RowLoader? profileLoader,
  })  : _configLoader = configLoader ?? _loadConfigRow,
        _profileLoader = profileLoader ?? _loadProfileRow {
    _start();
  }

  final SupabaseClient client;
  final PushService? push;
  final Duration pushTimeout;
  final RowLoader _configLoader;
  final RowLoader _profileLoader;
  String? _pushedFor;

  GateStatus gate = GateStatus.loading;
  AppConfig? config;
  String appVersion = '0.0.0';
  bool softUpdateAvailable = false;

  MyProfile? profile;
  bool profileLoaded = false;
  Object? profileError;

  StreamSubscription<AuthState>? _authSub;
  AppLifecycleListener? _lifecycle;
  String? _lastUserId;

  Session? get session => client.auth.currentSession;

  Future<void> _start() async {
    try {
      appVersion = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}
    await loadConfig();
    _authSub = client.auth.onAuthStateChange.listen(_onAuth);
    // maintenance / force update switched from the admin panel while the app is open
    _lifecycle = AppLifecycleListener(onResume: loadConfig);
  }

  Future<void> loadConfig() async {
    try {
      final row = await _configLoader(client, null);
      config = AppConfig.fromJson(row);
    } catch (e) {
      debugPrint('app_config failed: $e'); // offline: keep the last config, don't block
    }
    gate = gateFor(config, appVersion);
    softUpdateAvailable = softUpdateFor(config, appVersion);
    notifyListeners();
  }

  void _onAuth(AuthState state) {
    final uid = state.session?.user.id;
    if (uid == null) _pushedFor = null; // session ended (expiry/revoked): re-register on the next login
    if (uid != _lastUserId || state.event == AuthChangeEvent.initialSession) {
      _lastUserId = uid;
      // never let the previous user's flags (must_change_password / is_blocked) drive a redirect
      profile = null;
      profileLoaded = false;
      profileError = null;
      reloadProfile();
    } else {
      notifyListeners();
    }
  }

  Future<void> reloadProfile() async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) {
      profile = null;
      profileLoaded = true;
      profileError = null;
      notifyListeners();
      return;
    }
    try {
      final row = await _profileLoader(client, uid);
      if (client.auth.currentUser?.id != uid) return; // signed out / switched meanwhile
      profile = MyProfile.fromJson(row);
      profileError = null;
    } catch (e) {
      if (client.auth.currentUser?.id != uid) return;
      if (profile?.id == uid) {
        // A reload after a save failed (flaky network): keep the loaded profile and the
        // user's place. Only a failed first load is fatal (the splash error screen).
        debugPrint('profile reload failed: $e');
      } else {
        profileError = e;
      }
    }
    profileLoaded = true;
    notifyListeners();
    maybeRegisterPush();
  }

  /// Registers this phone once per signed-in user, never for a blocked profile.
  @visibleForTesting
  void maybeRegisterPush() {
    final uid = client.auth.currentUser?.id;
    final p = profile;
    if (uid == null || p == null || p.isBlocked || _pushedFor == uid) return;
    _pushedFor = uid;
    unawaited(push?.registerFor(client)); // never blocks the UI; failures are logged inside
  }

  /// True when a pending push tap may be opened: signed in, profile loaded, no forced screen.
  bool get readyForDeepLink =>
      session != null && profileLoaded && profile != null && !profile!.mustChangePassword && !profile!.isBlocked;

  /// The one sign-out path: drop this phone's push token first (it needs the live session).
  Future<void> signOut() async {
    _pushedFor = null;
    try {
      await push?.unregister(client).timeout(pushTimeout);
    } catch (e) {
      debugPrint('push unregister failed: $e');
    }
    await client.auth.signOut();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }
}

final sessionProvider = Provider<SessionController>((ref) {
  throw UnimplementedError('overridden in main()');
});

/// The signed-in user's profile, rebuilt whenever the session reloads it (a new name or photo
/// shows everywhere at once). Watch this, not `sessionProvider`, to repaint on a change.
final myProfileProvider = Provider<MyProfile?>((ref) {
  final s = ref.watch(sessionProvider);
  void changed() => ref.invalidateSelf();
  s.addListener(changed);
  ref.onDispose(() => s.removeListener(changed));
  return s.profile;
});
