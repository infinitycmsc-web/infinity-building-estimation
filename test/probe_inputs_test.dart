// Probe: the app's own reader turns the 157-entity plan3.dxf into the five
// files the server wants, and writes them where a curl can post them.
// Measurement, not a test of the chain - the chain runs in the next step.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../lib/main.dart';
import '../lib/plan_inputs.dart';

void main() {
  test('build the five inputs from the fuller plan3', () {
    final raw = latin1.decode(
        File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxf(raw);
    final raft = jsonDecode(File('docs/raft.json').readAsStringSync()) as Map<String, dynamic>;
    final files = planInputs(rep, raft: raft, floors: 10);
    final dir = Directory('/tmp/inputs')..createSync(recursive: true);
    for (final e in files.entries) {
      File('${dir.path}/${e.key}').writeAsStringSync(e.value);
    }
    final geo = jsonDecode(files['plan_geometry.json']!) as Map<String, dynamic>;
    // ignore: avoid_print
    print('PROBE entities=${rep.entityCount} columns=${rep.columns.length} '
        'beams=${rep.beams.length} slabs=${rep.slabs.length} walls=${rep.walls.length}');
    // ignore: avoid_print
    print('PROBE plan_geometry beams=${(geo['beams'] as List).length} '
        'columns=${(geo['columns'] as List).length} slabs=${(geo['slabs'] as List).length}');
    // ignore: avoid_print
    print('PROBE files=${files.keys.join(",")}');
  });
}
