import 'dart:convert';
import 'dart:io';

import 'package:draw_manager/core/errors.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _load(String lang) =>
    jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;

void main() {
  test('every hint code has a message in both languages', () {
    for (final lang in ['bn', 'en']) {
      final hints = (_load(lang)['errors'] as Map<String, dynamic>)['hint'] as Map<String, dynamic>;
      for (final c in hintCodes) {
        expect(hints[c], isA<String>(), reason: '$lang $c');
        expect((hints[c] as String).trim(), isNotEmpty, reason: '$lang $c');
      }
    }
  });
  test('generic, network and auth keys exist in both languages', () {
    for (final lang in ['bn', 'en']) {
      final e = _load(lang)['errors'] as Map<String, dynamic>;
      expect(e['generic'], isA<String>());
      expect(e['network'], isA<String>());
      expect((e['auth'] as Map)['invalidCredentials'], isA<String>());
    }
  });
  test('PostgrestException with hint maps to its code', () {
    expect(hintOf(PostgrestException(message: 'x', hint: 'NOT_ENOUGH_SHARES')), 'NOT_ENOUGH_SHARES');
    expect(hintOf(PostgrestException(message: 'x', hint: 'WHATEVER')), isNull);
  });
  test('signup function error body maps too', () {
    expect(hintOf(const FunctionException(status: 409, details: {'error': 'PHONE_TAKEN'})), 'PHONE_TAKEN');
    expect(hintOf(const FunctionException(status: 500, details: 'oops')), isNull);
  });
  test('AppException maps to its code', () {
    expect(hintOf(const AppException('INVALID_PHONE')), 'INVALID_PHONE');
    expect(hintOf(const AppException('NOPE')), isNull);
  });
}
