import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('where the unsupported ends are', () async {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final chains = buildChains(rows, rep);
    final cols = designColumnsFromFrames(rep, rows, chains: chains);
    for (final c in cols.where((c) => !c.settled)) {
      // ignore: avoid_print
      print('C${c.index} (${c.cx.toStringAsFixed(2)},${c.cy.toStringAsFixed(2)}) ${c.note}');
    }
    for (final r in rows) {
      if (r.settled) continue;
      if (!r.reason.contains('one support only')) continue;
      final m = r.member;
      // which end has the support
      final t = r.supportTs.first;
      final atStart = t < m.length / 2;
      final fx = atStart ? m.x2 : m.x1, fy = atStart ? m.y2 : m.y1;
      var bestC = 99.0, bestM = 99.0;
      for (final cc in rep.columns) {
        final d = math.sqrt(math.pow(cc.cx - fx, 2) + math.pow(cc.cy - fy, 2));
        if (d < bestC) bestC = d;
      }
      for (final o in rows) {
        if (identical(o, r)) continue;
        final mm = o.member;
        for (final p in [[mm.x1, mm.y1], [mm.x2, mm.y2]]) {
          final d = math.sqrt(math.pow(p[0] - fx, 2) + math.pow(p[1] - fy, 2));
          if (d < bestM) bestM = d;
        }
      }
      // ignore: avoid_print
      print('M${r.index} unsupported end (${fx.toStringAsFixed(2)},${fy.toStringAsFixed(2)}) '
          'nearest column ${bestC.toStringAsFixed(2)} m, nearest beam end ${bestM.toStringAsFixed(2)} m');
    }
  });
}
