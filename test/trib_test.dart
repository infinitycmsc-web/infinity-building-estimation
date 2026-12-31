import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('tributaries after the edge fix', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final punch = punchingChecks(inp);
    final byN = [...punch]..sort((a, b) => b.n.compareTo(a.n));
    print('largest tributary loads:');
    for (final p in byN.take(4)) {
      print('  C${p.index} (${p.cx.toStringAsFixed(2)},${p.cy.toStringAsFixed(2)}) ${(p.a * 100).round()}x${(p.b * 100).round()} N ${p.n.toStringAsFixed(0)} kN  ${p.note}');
    }
    print('smallest:');
    for (final p in byN.reversed.take(4)) {
      print('  C${p.index} (${p.cx.toStringAsFixed(2)},${p.cy.toStringAsFixed(2)}) ${(p.a * 100).round()}x${(p.b * 100).round()} N ${p.n.toStringAsFixed(0)} kN  ${p.note}');
    }
    for (final p in punch.where((p) => p.index == 17 || p.index == 25)) {
      print('C${p.index} (${p.cx.toStringAsFixed(2)},${p.cy.toStringAsFixed(2)}) ${(p.a * 100).round()}x${(p.b * 100).round()} '
          'N ${p.n.toStringAsFixed(0)} kN q ${p.q.toStringAsFixed(2)} ${p.passes ? "passes" : "FAILS"} ${p.note}');
    }
    final cols = designFlatColumns(inp, punch, storeys: 10);
    for (final c in cols.where((c) => c.index == 17 || c.index == 25)) {
      print('C${c.index} drawn ${(c.drawnB * 100).round()}x${(c.drawnH * 100).round()} N10 ${c.n.toStringAsFixed(0)} '
          'util ${(c.utilDrawn * 100).toStringAsFixed(0)} % storeys ${c.storeysDrawn.toStringAsFixed(1)}');
    }
    final total = punch.fold<double>(0, (a, p) => a + p.n);
    print('sum of all column loads ${total.toStringAsFixed(0)} kN against 10.90 x 297.32 = ${(10.90 * 297.32).toStringAsFixed(0)} kN');
  });
}
