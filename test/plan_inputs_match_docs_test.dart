import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../lib/main.dart';
import '../lib/plan_inputs.dart';

// The five files the chain reads used to be assembled inside five separate
// tests that wrote them to docs/. The assembly now lives in lib/plan_inputs.dart
// so the button can call it. This test proves the library produces the same five
// documents the committed docs/ files hold, field for field.
void main() {
  test('lib assembly reproduces the committed chain inputs', () {
    final rep = analyseDxf(latin1.decode(
        File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final raft = jsonDecode(File('docs/raft.json').readAsStringSync()) as Map<String, dynamic>;

    final built = planInputs(rep, raft: raft, floors: 10);

    for (final name in built.keys) {
      final committed = File('docs/$name');
      expect(committed.existsSync(), isTrue, reason: 'docs/$name is missing');
      final a = jsonDecode(built[name]!);
      final b = jsonDecode(committed.readAsStringSync());
      expect(a, equals(b), reason: 'lib/plan_inputs.dart disagrees with docs/$name');
    }

    // The counts the sheets quote, read off the assembled documents themselves.
    final geo = jsonDecode(built['plan_geometry.json']!) as Map<String, dynamic>;
    expect((geo['beams'] as List).length, 47);
    expect((geo['columns'] as List).length, 29);
    final cont = jsonDecode(built['continuity_list.json']!) as List;
    expect(cont.length, 107);
    final rc = jsonDecode(built['raft_columns.json']!) as Map<String, dynamic>;
    expect((rc['columns'] as List).length, 29);
    expect((rc['groups'] as List).length, 13);
  });
}
