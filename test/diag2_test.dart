import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('three paths to the flat slab', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    void show(String label, DxfReport rep) {
      final inp = readFlatSlab(rep);
      if (inp == null) { print('$label: readFlatSlab null'); return; }
      print('$label: outline ${(inp.width * inp.height).toStringAsFixed(2)} m2  ${inp.width.toStringAsFixed(2)} x ${inp.height.toStringAsFixed(2)}  '
          'columns ${inp.columns.length}  openings ${inp.openings.length}  t ${inp.thickness}');
    }
    show('whole file', analyseDxf(text));
    final w = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    show('window 45..70 / -5..35', w);
    print('whole file columns raw ${analyseDxf(text).columns.length}, slabs ${analyseDxf(text).slabs.length}, voids ${analyseDxf(text).voids.length}');
    print('window columns raw ${w.columns.length}, slabs ${w.slabs.length}, voids ${w.voids.length}');
  });
}
