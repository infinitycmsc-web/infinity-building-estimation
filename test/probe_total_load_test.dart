import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the total load, two ways', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final plan = analysePlan(rep, slabT: 0.20, use: 'residential', floors: 10, storeyHeight: 3.0);
    print('loads: dead ${plan.loads.dead.toStringAsFixed(2)} live ${plan.loads.live.toStringAsFixed(2)} governing ${plan.loads.governing.toStringAsFixed(2)} kN/m2');
    print('bayArea ${plan.bayArea.toStringAsFixed(2)} m2, bays ${plan.bays.length}');
    final sw = storeyWeight(rep, plan, 1.0, 3.0);
    print('storeyWeight (slab+beams+columns, service, live share 1.0): ${sw.toStringAsFixed(0)} kN per floor');
    final swDead = storeyWeight(rep, plan, 0.0, 3.0);
    print('  dead only: ${swDead.toStringAsFixed(0)} kN, live: ${(sw - swDead).toStringAsFixed(0)} kN');
    // the column tributary sum, same formula the column design uses
    double gapTo(List<double> list, double v) {
      var best = double.infinity;
      for (final x in list) {
        final d = (x - v).abs();
        if (d > 1e-6 && d < best) best = d;
      }
      return best.isFinite ? best : 0.0;
    }
    var sumTrib = 0.0;
    final tribs = <String>[];
    for (final c in rep.columns) {
      final trib = (gapTo(rep.xAxes, c.cx) / 2).clamp(0.0, 6.0) * (gapTo(rep.yAxes, c.cy) / 2).clamp(0.0, 6.0);
      sumTrib += trib <= 0 ? 1.0 : trib;
      tribs.add(trib.toStringAsFixed(2));
    }
    print('sum of column tributary areas ${sumTrib.toStringAsFixed(2)} m2 over ${rep.columns.length} columns');
    print('  first ten: ${tribs.take(10).join(", ")}');
    print('axes x ${rep.xAxes.length} y ${rep.yAxes.length}');
    final cols = designColumns(rep, plan);
    final sumDesign = cols.fold<double>(0, (a, c) => a + c.axialKN);
    print('sum design axial ${sumDesign.toStringAsFixed(0)} kN over 10 floors = ${(sumDesign / 10).toStringAsFixed(0)} kN per floor');
    print('sum service axial ${(sumDesign / 1.5).toStringAsFixed(0)} kN');
    print('plan area 12.70 x 22.07 = ${(12.70 * 22.07).toStringAsFixed(1)} m2');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
