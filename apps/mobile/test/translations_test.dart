import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Set<String> flatKeys(Map<String, dynamic> m, [String prefix = '']) {
  final out = <String>{};
  m.forEach((k, v) {
    final key = prefix.isEmpty ? k : '$prefix.$k';
    if (v is Map<String, dynamic>) {
      out.addAll(flatKeys(v, key));
    } else {
      out.add(key);
    }
  });
  return out;
}

void main() {
  test('bn and en have the same keys', () {
    final bn = flatKeys(jsonDecode(File('assets/translations/bn.json').readAsStringSync()) as Map<String, dynamic>);
    final en = flatKeys(jsonDecode(File('assets/translations/en.json').readAsStringSync()) as Map<String, dynamic>);
    expect(bn, isNotEmpty);
    expect(bn.difference(en), isEmpty);
    expect(en.difference(bn), isEmpty);
  });
}
