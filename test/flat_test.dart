import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('punching after the fix', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final punch = punchingChecks(inp);
    final withCut = punch.where((p) => p.uUsed < p.uFull - 1).toList();
    print('cut perimeters: ${withCut.length}');
    for (final p in withCut) {
      print('  C${p.index} (${p.cx.toStringAsFixed(2)},${p.cy.toStringAsFixed(2)}) ${(p.a * 100).round()}x${(p.b * 100).round()} '
          'N ${p.n.toStringAsFixed(0)} u ${p.uUsed.toStringAsFixed(0)}/${p.uFull.toStringAsFixed(0)} '
          'q ${p.q.toStringAsFixed(2)}/${p.qCap.toStringAsFixed(2)} ${p.passes ? "passes" : "FAILS"}');
    }
    final fail = punch.where((p) => !p.passes).toList();
    print('fails: ${fail.length}');
    final byRatio = [...punch]..sort((a, b) => b.ratio.compareTo(a.ratio));
    for (final p in byRatio.take(5)) {
      print('  top C${p.index} (${p.cx.toStringAsFixed(2)},${p.cy.toStringAsFixed(2)}) ratio ${p.ratio.toStringAsFixed(2)} q ${p.q.toStringAsFixed(2)} ${p.note}');
    }
  });
}
