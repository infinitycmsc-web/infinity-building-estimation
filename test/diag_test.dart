import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('diagnose the flat slab grid coverage', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final inp = readFlatSlab(rep)!;
    print('minX ${inp.minX} minY ${inp.minY} width ${inp.width} height ${inp.height} area ${inp.width * inp.height}');
    print('columns ${inp.columns.length}  openings ${inp.openings.length}');
    final nx = inp.width.round(), ny = inp.height.round();
    var inside = 0, total = 0;
    for (var j = 0; j <= ny; j++) {
      for (var i = 0; i <= nx; i++) {
        final x = inp.minX + i * 1.0, y = inp.minY + j * 1.0;
        total++;
        if (inp.inside(x, y)) inside++;
      }
    }
    print('grid ${nx + 1} x ${ny + 1} = $total points, inside $inside');
    for (final p in [[inp.minX + 1, inp.minY + 1], [inp.minX + inp.width / 2, inp.minY + inp.height / 2], [inp.minX + inp.width - 1, inp.minY + inp.height - 1]]) {
      print('point ${p[0].toStringAsFixed(2)},${p[1].toStringAsFixed(2)} inside ${inp.inside(p[0], p[1])}');
    }
  });
}
