import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('panels with a side over an opening', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final all = panelsFromSlabLayers(rep).panels;
    final voids = rep.voids.where((v) => v.pts.length >= 3).map((v) => v.pts).toList();
    for (final idx in [16, 13, 17]) {
      final p = all.firstWhere((q) => q.index == idx);
      final e = readPanelSides(p, all, voids, beamWidth: 0.25);
      // a side running along y is the one a free edge across x sits on
      final freeX = e.sides.any((s) => s.overOpening) && p.height > p.width ? false : false;
      final openSide = e.sides.where((s) => s.overOpening).toList();
      final s = designSlabPanelLayer(p, edge: e.classification.startsWith('interior') ? SlabEdge.interior : SlabEdge.edge,
          freeEdgeX: openSide.isEmpty ? false : (openSide.first.lengthM > 0 && idx == 17),
          freeEdgeY: openSide.isEmpty ? false : (idx == 13));
      print('P$idx ${e.classification}: M ${s.mxPos.toStringAsFixed(2)}/${s.myPos.toStringAsFixed(2)} neg ${s.mxNeg.toStringAsFixed(2)}/${s.myNeg.toStringAsFixed(2)} '
          '${s.lines.map((l) => '${l.where}=${l.bar.label}').join(' ')}  coeff "${s.coeffsLabel}"');
    }
  });
}
