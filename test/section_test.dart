import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('section from the shape, all 29', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    var i = 0;
    final counts = <String, int>{};
    for (final c in rep.columns) {
      i++;
      final s = columnSectionOf(c);
      counts[s.kind] = (counts[s.kind] ?? 0) + 1;
      final box = '${((c.maxX - c.minX) * 100).round()}x${((c.maxY - c.minY) * 100).round()}';
      final flag = s.label != box ? '   <-- box was $box' : '';
      print('C$i (${c.cx.toStringAsFixed(2)},${c.cy.toStringAsFixed(2)}) shape ${s.label} ${s.kind} '
          '${s.angleDeg.toStringAsFixed(1)} deg$flag');
    }
    print('kinds: $counts');
  });
}
