import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('drift on his file', () {
    final rep = analyseDxf(File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf').readAsStringSync());
    final plan = analysePlan(rep, floors: 10, storeyHeight: 3.0);
    final w = storeyWeight(rep, plan, 1.0, 3.0);
    final fb = 0.10 * w * 10; // about 10% of the total weight, for the print only
    for (final d in driftChecks(rep, plan, fb, 3.0, 10, 25.0, 5.0)) {
      // ignore: avoid_print
      print('DRIFT ${d.direction} walls=${d.wallCount} wallK=${d.wallK.round()} frameK=${d.frameK.round()} '
          'share=${(d.wallShare * 100).toStringAsFixed(1)}% V=${d.vBase.round()} '
          'dEl=${d.dElastic.toStringAsFixed(2)}mm dDe=${d.dDesign.toStringAsFixed(2)}mm ratio=${(d.ratio * 100).toStringAsFixed(3)}%');
    }
  });
}
