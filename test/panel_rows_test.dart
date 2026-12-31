import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('all eleven real panel rows', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final all = panelsFromSlabLayers(rep).panels;
    final voids = rep.voids.where((v) => v.pts.length >= 3).map((v) => v.pts).toList();
    final out = <Map<String, dynamic>>[];
    for (final p in all.where((p) => p.area >= 5 && p.index != 23)) {
      final e = readPanelSides(p, all, voids, beamWidth: 0.25);
      final interior = e.classification == 'interior';
      // A side running along y is the side a free edge across x sits on.
      final openSides = e.sides.where((s) => s.overOpening).toList();
      final freeX = openSides.any((s) => s.lengthM > p.width * 0.9);
      final freeY = openSides.any((s) => s.lengthM <= p.width * 0.9);
      final freeEdge = openSides.isNotEmpty || e.sides.any((s) => s.freeEdge);
      final s = designSlabPanelLayer(p,
          edge: interior ? SlabEdge.interior : SlabEdge.edge,
          freeEdgeX: freeEdge && freeX, freeEdgeY: freeEdge && freeY);
      final partial = e.sides.any((s) => s.overOpening && s.panel > 0.10);
      String detail;
      if (interior) {
        detail = 'none required: no free edge';
      } else if (openSides.isNotEmpty) {
        detail = 'edge reinforcement along the opening: NOT in this schedule';
      } else {
        detail = 'floor perimeter edge detail: NOT in this schedule';
      }
      if (partial) detail += '; opening does not run the full side';
      out.add({
        'index': p.index, 't_mm': (p.thickness * 100).round(),
        'lx': double.parse(p.shortSpan.toStringAsFixed(2)), 'ly': double.parse(p.longSpan.toStringAsFixed(2)),
        'area': double.parse(p.area.toStringAsFixed(1)),
        'cls': e.classification, 'sides': e.sides.map((x) => x.text).toList(),
        'mxPos': double.parse(s.mxPos.toStringAsFixed(2)), 'mxNeg': double.parse(s.mxNeg.toStringAsFixed(2)),
        'myPos': double.parse(s.myPos.toStringAsFixed(2)), 'myNeg': double.parse(s.myNeg.toStringAsFixed(2)),
        'bars': s.lines.map((l) => l.bar.label).toList(),
        'asReq': s.lines.map((l) => double.parse(l.asRequired.toStringAsFixed(0))).toList(),
        'coeffs': s.coeffsLabel, 'detail': detail, 'interior': interior,
      });
      print('P${p.index} ${e.classification} M ${s.mxPos.toStringAsFixed(2)}/${s.mxNeg.toStringAsFixed(2)}/${s.myPos.toStringAsFixed(2)}/${s.myNeg.toStringAsFixed(2)} bars ${s.lines.map((l) => l.bar.label).join(",")} | $detail');
    }
    File('/workspace/repo/docs/panel_rows.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
    print('rows ${out.length}');
  });
}
