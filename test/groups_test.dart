import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('schedules from the shape', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final punch = punchingChecks(inp);
    final tables = columnGroupTables(inp, punch, topFloor: 10);
    final first = scheduleBySection(tables.first);
    print('group 1: ${first.length} section rows');
    for (final r in first) {
      print('  ${r.section.padRight(8)} x${r.count.toString().padLeft(2)}  util ${(r.maxUtil * 100).toStringAsFixed(0)} %  ${r.columns.map((c) => "C$c").join(",")}');
    }
    final stepped = <int>[];
    for (final c in inp.columns) {
      if (columnSectionOf(c).kind != 'square') stepped.add(inp.columns.indexOf(c) + 1);
    }
    print('stepped shapes: $stepped');
  });
}
