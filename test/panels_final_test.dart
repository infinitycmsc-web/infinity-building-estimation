import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

class Res {
  final SlabPanelLayer p;
  final SlabAnalysis a;
  final double voidArea;
  Res(this.p, this.a, this.voidArea);
  double get netArea => math.max(0.0, p.area - voidArea);
}

bool inside(List<List<double>> poly, double x, double y) {
  var c = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final xi = poly[i][0], yi = poly[i][1], xj = poly[j][0], yj = poly[j][1];
    if (((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)) c = !c;
  }
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('final panels', (tester) async {
    final f = File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf');
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final set = panelsFromSlabLayers(rep);
    final results = <Res>[];
    for (final p in set.panels) {
      var va = 0.0;
      for (final v in rep.voids) {
        if (v.pts.isEmpty) continue;
        var cx = 0.0, cy = 0.0;
        for (final q in v.pts) { cx += q[0]; cy += q[1]; }
        cx /= v.pts.length; cy /= v.pts.length;
        if (inside(p.pts, cx, cy)) va += v.area;
      }
      results.add(Res(p, analyseSlab(SlabPanel(p.index, [for (final q in p.pts) q[0]], [for (final q in p.pts) q[1]],
          p.area, p.minX, p.maxX, p.minY, p.maxY, p.sides), t: p.thickness), va));
    }
    final fontData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    await (FontLoader('Amiri')..addFont(Future.value(fontData))).load();
    // summary
    var tot = 0.0, va = 0.0, need = 0;
    for (final r in results) { tot += r.netArea; va += r.voidArea; if (r.a.mxPos > r.a.mxPos) {} }
    // ignore: avoid_print
    print('PANELS ${results.length} net area ${tot.toStringAsFixed(2)} voids subtracted ${va.toStringAsFixed(2)}');
    for (final r in results) {
      final plate = solvePlate(a: r.p.width, b: r.p.height, h: 0.5, q: 10.90, t: r.p.thickness);
      final dem = demandMap(plate);
      var peak = 0.0;
      for (var k = 0; k < dem.mx.length; k++) {
        final m = math.max(dem.mx[k].abs(), dem.my[k].abs());
        if (m > peak) peak = m;
      }
      if (dem.zonesNeedingExtra > 0) need++;
      // ignore: avoid_print
      print('P${r.p.index} ${r.p.layer} t${r.p.thickness.toStringAsFixed(2)} ${r.p.width.toStringAsFixed(2)}x${r.p.height.toStringAsFixed(2)} '
          'r${r.p.ratio.toStringAsFixed(2)} peak ${peak.toStringAsFixed(2)} cap ${dem.mCapBase.toStringAsFixed(2)} '
          'extra ${dem.peakExtra.toStringAsFixed(0)} nodes ${dem.zonesNeedingExtra} void ${r.voidArea.toStringAsFixed(2)}');
    }
    // ignore: avoid_print
    print('panels needing extra steel: $need of ${results.length}');
  });
}
