import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Stock Material widgets the app replaces with its own, and the only files allowed to use them
/// (the wrappers). Comment lines are ignored.
const _banned = <String, Set<String>>{
  'SnackBar(': {},
  'AlertDialog(': {},
  'showDatePicker(': {},
  'CircularProgressIndicator(': {},
  'LinearProgressIndicator(': {},
  'AppBar(': {},
  'RadioListTile': {},
  'CheckboxListTile': {},
  'Checkbox(': {},
  'ListTile(': {},
  'showDialog(': {},
  'showDialog<': {},
  'showModalBottomSheet': {'lib/widgets/dialogs.dart'},
};

void main() {
  test('lib/ uses the app widgets, not stock Material ones', () {
    final hits = <String>[];
    final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
    for (final f in files) {
      final path = f.path.replaceAll(r'\', '/');
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (line.startsWith('//')) continue;
        for (final e in _banned.entries) {
          if (line.contains(e.key) && !e.value.contains(path)) hits.add('$path:${i + 1}: ${e.key}');
        }
      }
    }
    expect(hits, isEmpty);
  });
}
