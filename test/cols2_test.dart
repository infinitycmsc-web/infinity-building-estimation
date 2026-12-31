import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('framing after the footprint fix', () async {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final chains = buildChains(rows, rep);
    final cols = designColumnsFromFrames(rep, rows, chains: chains);
    final none = cols.where((c) => c.reactions.isEmpty && c.settled).length;
    final noBeam = cols.where((c) => !c.settled && c.note.contains('no framing beam')).length;
    final noCase = cols.where((c) => !c.settled && c.note.contains('no case')).toList();
    // ignore: avoid_print
    print('columns ${cols.length} settled ${cols.where((c) => c.settled).length} noFramingBeam $noBeam noCase ${noCase.length}');
    for (final c in noCase) {
      // ignore: avoid_print
      print('  C${c.index}: ${c.note}');
    }
  });
}
