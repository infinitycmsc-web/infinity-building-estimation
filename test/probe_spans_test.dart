import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('real spans between adjacent columns', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final xs = <double>[], ys = <double>[];
    for (final c in inp.columns) {
      var bx = 99.0, by = 99.0;
      for (final o in inp.columns) {
        if (identical(o, c)) continue;
        if ((o.cy - c.cy).abs() < 1.5 && (o.cx - c.cx).abs() > 0.1 && (o.cx - c.cx).abs() < bx) bx = (o.cx - c.cx).abs();
        if ((o.cx - c.cx).abs() < 1.5 && (o.cy - c.cy).abs() > 0.1 && (o.cy - c.cy).abs() < by) by = (o.cy - c.cy).abs();
      }
      if (bx < 90) xs.add(bx);
      if (by < 90) ys.add(by);
      print('C(${c.cx.toStringAsFixed(2)},${c.cy.toStringAsFixed(2)}) nearest span x ${bx < 90 ? bx.toStringAsFixed(2) : "-"} y ${by < 90 ? by.toStringAsFixed(2) : "-"}');
    }
    xs.sort(); ys.sort();
    print('x spans ${xs.map((e) => e.toStringAsFixed(2)).toList()}');
    print('y spans ${ys.map((e) => e.toStringAsFixed(2)).toList()}');
    final all = [...xs, ...ys];
    print('min ${all.reduce(math.min).toStringAsFixed(2)} max ${all.reduce(math.max).toStringAsFixed(2)} '
        'ratio ${(all.reduce(math.max) / all.reduce(math.min)).toStringAsFixed(2)}');
  });
}
