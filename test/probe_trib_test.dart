import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('tributary widths', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    print('xAxes ${rep.xAxes.map((v) => v.toStringAsFixed(2)).toList()}');
    print('yAxes ${rep.yAxes.map((v) => v.toStringAsFixed(2)).toList()}');
    double tribW(List<double> v, double x) {
      var lo = double.negativeInfinity, hi = double.infinity;
      for (final y in v) {
        if (y < x - 0.05 && y > lo) lo = y;
        if (y > x + 0.05 && y < hi) hi = y;
      }
      final near = hi.isFinite ? hi - x : (lo.isFinite ? x - lo : 0.0);
      final a = lo.isFinite ? (x - lo) / 2 : near / 2;
      final b = hi.isFinite ? (hi - x) / 2 : near / 2;
      return a + b;
    }
    var sum = 0.0;
    for (final c in rep.columns) {
      final tw = tribW(rep.xAxes, c.cx), th = tribW(rep.yAxes, c.cy);
      sum += tw * th;
    }
    print('sum tributary ${sum.toStringAsFixed(1)} m2 over ${rep.columns.length} columns');
    print('column x range ${rep.columns.map((c) => c.cx).reduce(math.min).toStringAsFixed(2)}..${rep.columns.map((c) => c.cx).reduce(math.max).toStringAsFixed(2)}');
    print('column y range ${rep.columns.map((c) => c.cy).reduce(math.min).toStringAsFixed(2)}..${rep.columns.map((c) => c.cy).reduce(math.max).toStringAsFixed(2)}');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
