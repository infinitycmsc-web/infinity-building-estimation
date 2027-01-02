// Probe: the app's own client sends the five files it built from the drawing to
// a running server, and reads the server's answer. Not a design test - it proves
// the request leaves and a response comes back.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../lib/analyse_service.dart';
import '../lib/main.dart';
import '../lib/plan_inputs.dart';

void main() {
  final api = Platform.environment['INFINITY_API'];
  test('the app posts what it built and the server answers', () async {
    final base = Uri.parse(api!);
    final rep = analyseDxf(latin1.decode(
        File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final raft = jsonDecode(File('docs/raft.json').readAsStringSync()) as Map<String, dynamic>;
    final files = planInputs(rep, raft: raft, floors: 10);
    // ignore: avoid_print
    print('PROBE built ${files.length} files from ${rep.entityCount} entities '
        '(${rep.columns.length} columns, ${rep.beams.length} beams)');
    final id = await startOnServer(base: base, files: files);
    // ignore: avoid_print
    print('PROBE server accepted the run: $id');
    for (var i = 0; i < 18; i++) {
      await Future<void>.delayed(const Duration(seconds: 3));
      final st = await statusOnServer(base: base, runId: id);
      // ignore: avoid_print
      print('PROBE poll $i: ${st['state']} elapsed=${st['elapsed']} '
          'sheets=${(st['sheets'] as List?)?.length ?? 0}');
      if ('${st['state']}' != 'running') {
        // ignore: avoid_print
        print('PROBE final: ${jsonEncode(st)}'.substring(0, 400));
        break;
      }
    }
  }, timeout: const Timeout(Duration(seconds: 90)));
}
