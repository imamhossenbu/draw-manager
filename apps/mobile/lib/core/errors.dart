import 'dart:async';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A locally detected problem that carries one of [hintCodes] (e.g. INVALID_PHONE).
class AppException implements Exception {
  const AppException(this.code);
  final String code;
  @override
  String toString() => 'AppException($code)';
}

/// Codes our SQL functions (HINT) and Edge Functions (`{"error": CODE}`) use.
const Set<String> hintCodes = {
  'NOT_AUTH', 'INVALID_PHONE', 'PHONE_TAKEN', 'INVALID_CODE', 'ALREADY_MEMBER',
  'NOT_MANAGER', 'NOT_MEMBER', 'NOT_FOUND', 'COMMITTEE_BLOCKED', 'COMMITTEE_NOT_SETUP',
  'COMMITTEE_NOT_RUNNING', 'COMMITTEE_RUNNING', 'NOT_ENOUGH_SHARES', 'MEMBER_HAS_SHARES',
  'SOLE_MANAGER', 'SAME_MEMBER', 'INVALID_AMOUNT', 'INVALID_CADENCE', 'INVALID_COUNT',
  'INVALID_DATE', 'INVALID_NAME', 'INVALID_METHOD', 'INVALID_PLATFORM', 'INVALID_TOKEN',
  'ALREADY_PAID', 'ROUND_DRAWN', 'ROUND_NOT_NEXT', 'TOO_EARLY', 'NO_ELIGIBLE', 'NOT_DRAWN',
  'POOL_SHRUNK', 'ALREADY_CANCELLED', 'NOT_LATEST_DRAW', 'CANCEL_WINDOW_PASSED',
  'REASON_REQUIRED', 'RESET_NOT_ALLOWED', 'ROLE_LOCKED', 'INVALID_AVATAR',
  'FIRST_DRAW_BEFORE_START', 'DATE_OUT_OF_ORDER', 'DAY_OUT_OF_RANGE', 'WRONG_KISTI_MODE',
  // Edge Functions
  'WEAK_PASSWORD', 'TOO_MANY_REQUESTS', 'SIGNUP_FAILED', 'EMAIL_NOT_CONFIGURED',
};

/// The known hint code inside [e], or null.
String? hintOf(Object e) {
  String? code;
  if (e is AppException) {
    code = e.code;
  } else if (e is PostgrestException) {
    code = e.hint;
  } else if (e is FunctionException) {
    final d = e.details;
    if (d is Map && d['error'] is String) code = d['error'] as String;
  }
  return code != null && hintCodes.contains(code) ? code : null;
}

/// Turns any error into a short message in the chosen language.
String friendlyError(Object error) {
  final hint = hintOf(error);
  if (hint != null) return 'errors.hint.$hint'.tr();
  if (error is AuthException) return _auth(error);
  if (error is SocketException || error is TimeoutException) return 'errors.network'.tr();
  if (error is PostgrestException && error.code == '42501') return 'errors.noPermission'.tr();
  final s = error.toString();
  if (s.contains('SocketException') || s.contains('Failed host lookup') || s.contains('ClientException')) {
    return 'errors.network'.tr();
  }
  return 'errors.generic'.tr();
}

String _auth(AuthException e) {
  final code = e.code ?? '';
  final msg = e.message.toLowerCase();
  switch (code) {
    case 'invalid_credentials':
      return 'errors.auth.invalidCredentials'.tr();
    case 'otp_expired':
      return 'errors.auth.codeInvalid'.tr();
    case 'over_email_send_rate_limit':
    case 'over_request_rate_limit':
      return 'errors.auth.rateLimit'.tr();
    case 'weak_password':
      return 'errors.auth.weakPassword'.tr();
    case 'user_already_exists':
    case 'email_exists':
      return 'errors.auth.accountExists'.tr();
    case 'same_password':
      return 'errors.auth.samePassword'.tr();
    case 'user_banned':
      return 'errors.auth.banned'.tr();
  }
  if (msg.contains('invalid login')) return 'errors.auth.invalidCredentials'.tr();
  if (msg.contains('expired') || msg.contains('invalid') && msg.contains('token')) {
    return 'errors.auth.codeInvalid'.tr();
  }
  if (msg.contains('rate limit') || e.statusCode == '429') return 'errors.auth.rateLimit'.tr();
  return 'errors.auth.generic'.tr();
}
