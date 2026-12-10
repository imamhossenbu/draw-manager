import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'translations_test.dart' show flatKeys;

void main() {
  test("every literal 'key'.tr() in lib/ exists in bn.json", () {
    final keys = flatKeys(jsonDecode(File('assets/translations/bn.json').readAsStringSync()) as Map<String, dynamic>);
    final re = RegExp(r"'([A-Za-z0-9_.]+)'\.tr\(");
    final missing = <String>{};
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final m in re.allMatches(f.readAsStringSync())) {
        if (!keys.contains(m[1])) missing.add('${f.path}: ${m[1]}');
      }
    }
    expect(missing, isEmpty);
  });
}
