import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('arch plan reader', () async {
    final f = File('/downloads/plan-slabs-e9820fc3.dxf');
    if (!f.existsSync()) {
      markTestSkipped('no file');
      return;
    }
    final ents = dxfEntities(latin1.decode(f.readAsBytesSync()));
    final bands = dxfPlanBands(ents);
    print('entities ${ents.length} bands ${bands.length}');
    for (var i = 0; i < bands.length; i++) {
      final p = readArchPlan(ents, bands[i]);
      final total = p.rooms.fold<double>(0, (a, r) => a + r.area);
      print('BAND ${i + 1} y ${bands[i][0].toStringAsFixed(2)}..${bands[i][1].toStringAsFixed(2)} '
          'faces=${p.faces.length} pairs=${p.pairs.length} cols=${p.columns.length} '
          'stairs=${p.stairs.length} rooms=${p.rooms.length} area=${total.toStringAsFixed(1)} '
          'extent=${p.width.toStringAsFixed(2)}x${p.height.toStringAsFixed(2)} '
          'axesX=${p.xAxes.length}${p.xNames} axesY=${p.yAxes.length}${p.yNames}');
      final th = <String, int>{};
      for (final pr in p.pairs) {
        final k = pr.thick.toStringAsFixed(1);
        th[k] = (th[k] ?? 0) + 1;
      }
      print('   thickness $th rooms=${p.rooms.take(8).map((r) => r.area.toStringAsFixed(1)).toList()}');
    }
  });
}
