import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../lib/main.dart';
import '../lib/plan_inputs.dart';

// Writes the five files the chain reads, assembled by the app's own reader, so a
// run can be made from them without a test in the middle.
void main() {
  test('write the five chain inputs for his plan3', () {
    final rep = analyseDxf(latin1.decode(
        File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final raft = jsonDecode(File('docs/raft.json').readAsStringSync()) as Map<String, dynamic>;
    final files = planInputs(rep, raft: raft, floors: 10);
    final dir = Directory('/tmp/pi')..createSync(recursive: true);
    for (final e in files.entries) {
      File('${dir.path}/${e.key}').writeAsStringSync(e.value);
    }
    print('wrote ${files.keys.join(", ")} to ${dir.path}');
  });
}
