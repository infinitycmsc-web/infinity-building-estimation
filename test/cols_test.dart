import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('columns', () async {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final chains = buildChains(rows, rep);
    final cols = designColumnsFromFrames(rep, rows, chains: chains);
    final set = panelsFromSlabLayers(rep);
    var minX = double.infinity, maxX = -double.infinity;
    for (final p in set.panels) { minX = minX < p.minX ? minX : p.minX; maxX = maxX > p.maxX ? maxX : p.maxX; }
    final solid = cols.where((c) => c.cx >= minX - 1 && c.cx <= maxX + 1).toList();
    // ignore: avoid_print
    print('columns total ${cols.length}, on the solid floor ${solid.length}, settled ${solid.where((c) => c.settled).length}, failing ${solid.where((c) => c.settled && !c.passes).length}');
    for (final c in solid.take(8)) {
      // ignore: avoid_print
      print('  C${c.index} ${(c.w*100).round()}x${(c.h*100).round()} N ${c.n.toStringAsFixed(0)} kN M ${c.mx.toStringAsFixed(1)} '
          'k ${c.stiffnessRatio.toStringAsFixed(2)} ${c.passes ? "ok" : c.note}');
    }
  });
}
