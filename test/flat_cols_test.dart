import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('derived column sections', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final punch = punchingChecks(inp);
    final cols = designFlatColumns(inp, punch, storeys: 10);
    var bigger = 0;
    for (final c in cols) {
      final drawn = (c.drawnB * 100).round() * (c.drawnH * 100).round();
      final der = (c.derivedB * 100).round() * (c.derivedH * 100).round();
      if (der > drawn) bigger++;
      print('C${c.index} (${c.cx.toStringAsFixed(2)},${c.cy.toStringAsFixed(2)}) '
          'N ${c.n.toStringAsFixed(0)} kN | drawn ${(c.drawnB * 100).round()}x${(c.drawnH * 100).round()} '
          'util ${(c.utilDrawn * 100).toStringAsFixed(0)} % | derived ${(c.derivedB * 100).round()}x${(c.derivedH * 100).round()} '
          'util ${(c.utilDerived * 100).toStringAsFixed(0)} % | drawn carries ${c.storeysDrawn.toStringAsFixed(1)} storeys of this load');
    }
    print('columns where the derived section is bigger than the drawn one: $bigger of ${cols.length}');
    final byUtil = [...cols]..sort((a, b) => b.utilDrawn.compareTo(a.utilDrawn));
    print('most loaded: C${byUtil.first.index} N ${byUtil.first.n.toStringAsFixed(0)} kN util ${(byUtil.first.utilDrawn * 100).toStringAsFixed(0)} %');
  });
}
