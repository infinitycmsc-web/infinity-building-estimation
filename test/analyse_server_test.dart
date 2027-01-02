import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../lib/analyse_service.dart';
import '../lib/main.dart';
import '../lib/plan_inputs.dart';

// The button's whole path, proved against the sheets that were delivered: the
// app's own reader turns his drawing into the five inputs, the server runs the
// chain, and the sheets that come back are compared byte for byte with docs/.
//
// Run with the API up:  INFINITY_API=http://127.0.0.1:8077 flutter test test/analyse_server_test.dart
void main() {
  final api = Platform.environment['INFINITY_API'];
  test('his plan3 through the app and the server reproduces the delivered sheets', () async {
    final base = Uri.parse(api!);
    final rep = analyseDxf(latin1.decode(
        File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final raft = jsonDecode(File('docs/raft.json').readAsStringSync()) as Map<String, dynamic>;

    final files = planInputs(rep, raft: raft, floors: 10);
    final run = await analyseOnServer(base: base, files: files);

    expect(run.sheets.length, 6, reason: 'the chain renders six sheets');
    final manifest = jsonDecode(File('docs/manifest.json').readAsStringSync()) as Map<String, dynamic>;
    expect(run.headlines, equals(manifest['headlines']),
        reason: 'the run headlines disagree with the delivered run');

    for (final name in run.sheets) {
      final got = await fetchSheet(base, run.sheetUrls[name]!);
      final want = File('docs/$name').readAsBytesSync();
      expect(got.length, want.length, reason: '$name is a different size');
      var same = true;
      for (var i = 0; i < got.length; i++) {
        if (got[i] != want[i]) { same = false; break; }
      }
      expect(same, isTrue, reason: '$name differs from the delivered sheet');
    }
  }, timeout: const Timeout(Duration(minutes: 8)));
}
