import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the 47 cm side', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    var i = 0;
    for (final c in rep.columns) {
      i++;
      final w = (c.maxX - c.minX), h = (c.maxY - c.minY);
      if ((w - 0.47).abs() < 0.02 || (h - 0.47).abs() < 0.02) {
        print('C$i centre (${c.cx.toStringAsFixed(3)}, ${c.cy.toStringAsFixed(3)}) '
            'bbox ${(w * 100).toStringAsFixed(1)} x ${(h * 100).toStringAsFixed(1)} cm  '
            'x ${c.minX.toStringAsFixed(3)}..${c.maxX.toStringAsFixed(3)} y ${c.minY.toStringAsFixed(3)}..${c.maxY.toStringAsFixed(3)}');
      }
    }
  });
}
