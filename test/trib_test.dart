import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('nearest-column areas and the gate', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final areas = tributaryAreas(inp);
    final sum = areas.fold<double>(0, (a, b) => a + b);
    final live = inp.area - inp.openings.fold<double>(0, (a, o) => a + o.area);
    print('sum of areas ${sum.toStringAsFixed(2)} m2 against live ${live.toStringAsFixed(2)} m2, ratio ${(sum / live).toStringAsFixed(4)}');
    final punch = punchingChecks(inp);
    final total = punch.fold<double>(0, (a, p) => a + p.n);
    print('sum of column loads ${total.toStringAsFixed(0)} kN against 10.90 x ${live.toStringAsFixed(2)} = ${(10.90 * live).toStringAsFixed(0)} kN');
    final byN = [...punch]..sort((a, b) => b.n.compareTo(a.n));
    for (final p in byN.take(4)) {
      print('  largest C${p.index} (${p.cx.toStringAsFixed(2)},${p.cy.toStringAsFixed(2)}) ${(p.a * 100).round()}x${(p.b * 100).round()} N ${p.n.toStringAsFixed(0)} kN ${p.passes ? "passes" : "FAILS"}');
    }
    for (final p in byN.reversed.take(3)) {
      print('  smallest C${p.index} (${p.cx.toStringAsFixed(2)},${p.cy.toStringAsFixed(2)}) ${(p.a * 100).round()}x${(p.b * 100).round()} N ${p.n.toStringAsFixed(0)} kN');
    }
    final cols = designFlatColumns(inp, punch, storeys: 10);
    for (final c in cols.where((c) => c.index == 17 || c.index == 25 || c.index == 19)) {
      print('C${c.index} drawn ${(c.drawnB * 100).round()}x${(c.drawnH * 100).round()} N10 ${c.n.toStringAsFixed(0)} util ${(c.utilDrawn * 100).toStringAsFixed(0)} % storeys ${c.storeysDrawn.toStringAsFixed(1)}');
    }
    final over = punch.where((p) => !p.passes).toList();
    print('punching failures: ${over.length}');
    for (final p in over) {
      print('  C${p.index} N ${p.n.toStringAsFixed(0)} u ${p.uUsed.toStringAsFixed(0)}/${p.uFull.toStringAsFixed(0)} q ${p.q.toStringAsFixed(2)}/${p.qCap.toStringAsFixed(2)}');
    }
  });
}
