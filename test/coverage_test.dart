import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('panel coverage on the solid floor', () async {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final set = panelsFromSlabLayers(rep);
    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (final p in set.panels) { minX = math.min(minX, p.minX); maxX = math.max(maxX, p.maxX); minY = math.min(minY, p.minY); maxY = math.max(maxY, p.maxY); }
    final byLayer = <String, int>{};
    for (final p in set.panels) { byLayer[p.layer] = (byLayer[p.layer] ?? 0) + 1; }
    // ignore: avoid_print
    print('panels ${set.panels.length} byLayer $byLayer area ${set.totalArea.toStringAsFixed(2)} '
        'dropped ${set.droppedDegenerate} notFour ${set.keptNotFourSided}');
    // ignore: avoid_print
    print('floor bbox ${(maxX - minX).toStringAsFixed(2)} x ${(maxY - minY).toStringAsFixed(2)} = ${((maxX - minX) * (maxY - minY)).toStringAsFixed(2)} m2 '
        'coverage ${(100 * set.totalArea / ((maxX - minX) * (maxY - minY))).toStringAsFixed(1)} %');
    // voids inside the solid floor
    var vin = 0.0, vout = 0.0;
    for (final v in rep.voids) {
      if (v.pts.isEmpty) continue;
      var cx = 0.0, cy = 0.0;
      for (final q in v.pts) { cx += q[0]; cy += q[1]; }
      cx /= v.pts.length; cy /= v.pts.length;
      if (cx >= minX - 0.5 && cx <= maxX + 0.5) vin += v.area; else vout += v.area;
    }
    // ignore: avoid_print
    print('voids inside the solid floor ${vin.toStringAsFixed(2)} m2, on the other drawing ${vout.toStringAsFixed(2)} m2');
  });
}
