import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the flat slab drawing on its own', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    print('columns ${rep.columns.length} beams ${rep.beams.length} slabs ${rep.slabs.length} voids ${rep.voids.length}');
    print('extent ${rep.spanX.toStringAsFixed(2)} x ${rep.spanY.toStringAsFixed(2)}  unitsScale ${rep.unitsScale} inferred ${rep.unitsInferred}');
    for (final s in rep.slabs) {
      print('slab ${s.layer} t=${(s.thickness * 100).round()} closed=${s.closed} area=${s.area.toStringAsFixed(2)} pts=${s.pts.length}');
    }
    for (final v in rep.voids) {
      print('void area=${v.area.toStringAsFixed(2)} closed=${v.closed} pts=${v.pts.length}');
    }
    final xs = rep.columns.map((c) => c.cx).toList()..sort();
    final ys = rep.columns.map((c) => c.cy).toList()..sort();
    print('column xs ${xs.map((e) => e.toStringAsFixed(2)).toList()}');
    print('column ys ${ys.map((e) => e.toStringAsFixed(2)).toList()}');
    print('axes x ${rep.xAxes.map((e) => e.toStringAsFixed(2)).toList()}');
    print('axes y ${rep.yAxes.map((e) => e.toStringAsFixed(2)).toList()}');
    for (final c in rep.columns) {
      print('  col (${c.cx.toStringAsFixed(2)},${c.cy.toStringAsFixed(2)}) ${((c.maxX - c.minX) * 100).round()}x${((c.maxY - c.minY) * 100).round()} cm');
    }
  });
}
