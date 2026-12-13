import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/env.dart';
import '../committees/committee_shell.dart' show committeeLocation;

// The token API is deprecated in favour of FID direct-send, but HTTP v1 `message.token`
// still takes these tokens and the server push is built on it.
// ignore_for_file: deprecated_member_use

/// The committee tab a push of [kind] opens: 1 instalments, 2 draw, 0 summary.
int tabForPushKind(String? kind) => switch (kind) {
      'payment_recorded' || 'reminder_due' => 1,
      'draw_result' || 'draw_cancelled' || 'draw_today' || 'date_changed' || 'payout_given' || 'draw_excluded' ||
      'pot_changed' => 2,
      _ => 0,
    };

/// Opens a tapped push's committee, on the tab its kind belongs to, with [go] once [ready] (signed
/// in, profile loaded, no forced screen). Until then the tap stays pending, so it survives the login
/// gate. Returns the id opened.
String? openPendingCommittee(PushService push, {required bool ready, required void Function(String location) go}) {
  if (push.pendingCommittee.value == null || !ready) return null;
  final tab = tabForPushKind(push.pendingKind);
  final id = push.takePending();
  if (id != null) go(committeeLocation(id, tab: tab));
  return id;
}

/// Opens the notifications list for a tapped broadcast push with [go] once [ready]; a broadcast
/// belongs to no committee, so it has its own pending flag. Returns whether it opened.
bool openPendingNotifications(PushService push, {required bool ready, required void Function(String location) go}) {
  if (!push.pendingNotifications.value || !ready) return false;
  push.pendingNotifications.value = false;
  go('/notifications');
  return true;
}

/// FCM glue. Does nothing when the Firebase defines are missing, so the app runs without push.
/// Every failure is logged and swallowed: push must never block login or logout.
class PushService {
  PushService();

  /// Committee id of a tapped push that has not been opened yet (cold start taps land here
  /// before the app is up or the user is signed in). The app opens it once ready, then calls [takePending].
  final pendingCommittee = ValueNotifier<String?>(null);

  /// A tapped broadcast push that has not been opened yet (it has no committee); see [openPendingNotifications].
  final pendingNotifications = ValueNotifier<bool>(false);

  /// The pending push's kind (picks the tab); set before [pendingCommittee] and taken with it.
  String? pendingKind;

  String? takePending() {
    final id = pendingCommittee.value;
    pendingKind = null;
    pendingCommittee.value = null;
    return id;
  }

  /// Called when a push arrives while the app is open with the push's title, body and data.
  void Function(String? title, String? body, Map<String, dynamic> data)? onForeground;

  bool _ready = false;
  String? _token;
  StreamSubscription<String>? _refreshSub;
  bool _askedPermission = false;

  /// True when the Firebase defines are present.
  static bool get enabled => _options != null;

  static FirebaseOptions? get _options {
    if (Env.firebaseApiKey.isEmpty || Env.firebaseProjectId.isEmpty || Env.firebaseAndroidAppId.isEmpty) {
      return null;
    }
    return FirebaseOptions(
      apiKey: Env.firebaseApiKey,
      appId: Env.firebaseAndroidAppId,
      messagingSenderId: Env.firebaseSenderId,
      projectId: Env.firebaseProjectId,
    );
  }

  /// Committee id from a push data payload, or null when absent/empty.
  static String? committeeIdOf(Map<String, dynamic> data) {
    final id = data['committee_id'];
    return id is String && id.isNotEmpty ? id : null;
  }

  Future<void> init() async {
    final options = _options;
    if (options == null || kIsWeb) return;
    try {
      await Firebase.initializeApp(options: options);
      _ready = true;
      FirebaseMessaging.onMessage.listen(
        (m) => onForeground?.call(m.notification?.title, m.notification?.body, m.data),
      );
      FirebaseMessaging.onMessageOpenedApp.listen(_tapped);
      final first = await FirebaseMessaging.instance.getInitialMessage();
      if (first != null) _tapped(first);
    } catch (e) {
      debugPrint('firebase init failed: $e');
    }
  }

  void _tapped(RemoteMessage m) => handleTapData(m.data);

  /// A tapped push (or a tapped foreground toast): remembers its committee and kind to open.
  void handleTapData(Map<String, dynamic> data) {
    final id = committeeIdOf(data);
    if (id == null) {
      if (data['kind'] == 'broadcast') pendingNotifications.value = true;
      return;
    }
    final kind = data['kind'];
    pendingKind = kind is String ? kind : null;
    pendingCommittee.value = id;
  }

  /// Asks for notification permission (once; Android 13+) and registers this phone for the signed-in user.
  Future<void> registerFor(SupabaseClient c) async {
    if (!_ready || c.auth.currentUser == null) return;
    try {
      if (!_askedPermission) {
        _askedPermission = true;
        final perm = await FirebaseMessaging.instance.requestPermission();
        if (perm.authorizationStatus == AuthorizationStatus.denied) return;
      }
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      await _save(c, token);
      await _refreshSub?.cancel();
      _refreshSub = FirebaseMessaging.instance.onTokenRefresh.listen((t) async {
        try {
          await _save(c, t);
        } catch (e) {
          debugPrint('push token refresh failed: $e');
        }
      });
    } catch (e) {
      debugPrint('push register failed: $e');
    }
  }

  Future<void> _save(SupabaseClient c, String token) async {
    if (c.auth.currentUser == null) return;
    _token = token;
    String version = '';
    try {
      version = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}
    await c.rpc('register_device_token', params: {
      'p_token': token,
      'p_platform': 'android',
      'p_app_version': version,
    });
  }

  /// Call before signing out, while the session can still delete its own row.
  Future<void> unregister(SupabaseClient c) async {
    final token = _token;
    if (!_ready || token == null) return;
    await _refreshSub?.cancel();
    _refreshSub = null;
    try {
      await c.from('device_tokens').delete().eq('token', token);
    } catch (e) {
      debugPrint('push token delete failed: $e');
    }
    try {
      await FirebaseMessaging.instance.deleteToken(); // stop this phone being pushed even if the row delete failed
    } catch (e) {
      debugPrint('push deleteToken failed: $e');
    }
    _token = null;
  }
}
