import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('the sheet layout is a parameter: a wider sheet comes out wider', () {
    final rep = analyseDxf(
        File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf')
            .readAsStringSync());
    final plan = analysePlan(rep);
    final a3 = buildSheetsFromPlan(rep, plan);
    final wide = buildSheetsFromPlan(rep, plan,
        layout: const SheetLayout(width: 42.0, height: 29.7, planX1: 39.5, planY1: 26.0, titleW: 9.0));
    double maxX(DxfOut o) {
      var m = 0.0;
      for (final e in o.ents) {
        if (e['t'] == 'L') {
          m = [m, e['x1'] as double, e['x2'] as double].reduce((a, b) => a > b ? a : b);
        }
      }
      return m;
    }
    // ignore: avoid_print
    print('LAYOUT a3=${maxX(a3)} wide=${maxX(wide)}');
    // the widest line is the title block edge at sheet width minus the margin
    expect(maxX(a3), closeTo(29.4, 0.01));
    expect(maxX(wide), closeTo(41.4, 0.01));
  });
}
