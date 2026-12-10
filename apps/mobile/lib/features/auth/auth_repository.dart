import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors.dart';
import '../../core/phone.dart';
import '../session/session_controller.dart';

/// All account calls. Phone numbers are normalized here, so any way of writing a number works,
/// and a bad number fails locally (AppException INVALID_PHONE) without touching the network.
class AuthRepository {
  AuthRepository(this._c, {Future<void> Function()? reloadProfile}) : _reload = reloadProfile;

  final SupabaseClient _c;
  final Future<void> Function()? _reload;

  String _phone(String raw) => normalizePhone(raw) ?? (throw const AppException('INVALID_PHONE'));

  Future<void> signUp({required String name, required String phone, required String password}) async {
    final p = _phone(phone);
    await _c.functions.invoke('signup', body: {'full_name': name, 'phone': p, 'password': password});
    await _signIn(p, password);
  }

  Future<void> signIn({required String phone, required String password}) => _signIn(_phone(phone), password);

  Future<void> _signIn(String normalized, String password) =>
      _c.auth.signInWithPassword(email: authEmailFor(normalized), password: password);

  /// Always succeeds from the user's point of view; the server never says whether the number has an email.
  Future<void> sendReset(String phone) =>
      _c.functions.invoke('email-code', body: {'action': 'send_reset', 'phone': _phone(phone)});

  Future<void> confirmReset({required String phone, required String code, required String newPassword}) =>
      _c.functions.invoke('email-code', body: {
        'action': 'confirm_reset',
        'phone': _phone(phone),
        'code': code,
        'new_password': newPassword,
      });

  Future<void> changePassword(String newPassword) async {
    await _c.auth.updateUser(UserAttributes(password: newPassword));
    await _c.rpc('mark_password_changed');
    await _reload?.call();
  }

  Future<void> signOut() => _c.auth.signOut();
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final s = ref.watch(sessionProvider);
  return AuthRepository(s.client, reloadProfile: s.reloadProfile);
});
