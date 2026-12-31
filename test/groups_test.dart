import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('group table', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final punch = punchingChecks(inp);
    final rows = columnGroupTable(inp, punch, topFloor: 10);
    for (final r in rows) {
      print('${r.label.padRight(17)} above ${r.floorsAbove.toString().padLeft(2)}  N ${r.n.toStringAsFixed(0).padLeft(5)} kN  '
          'section ${(r.b * 100).round()}x${(r.h * 100).round()}${r.atFloor ? " (at floor)" : ""}  '
          'cap ${r.nCap.toStringAsFixed(0).padLeft(5)} kN  util ${(r.utilisation * 100).toStringAsFixed(0).padLeft(3)} %  '
          'spare ${r.spare.toStringAsFixed(0).padLeft(5)} kN');
    }
  });
}
