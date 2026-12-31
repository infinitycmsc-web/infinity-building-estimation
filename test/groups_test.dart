import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('schedules by section', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final punch = punchingChecks(inp);
    final tables = columnGroupTables(inp, punch, topFloor: 10);
    for (var i = 0; i < tables.length; i++) {
      final rows = scheduleBySection(tables[i]);
      print('--- ${tables[i].first.label}: ${rows.length} sections, ${tables[i].length} columns ---');
      for (final r in rows) {
        print('  ${r.section.padRight(8)} x${r.count.toString().padLeft(2)}  N max ${r.maxN.toStringAsFixed(0).padLeft(5)}  '
            'util ${(r.maxUtil * 100).toStringAsFixed(0).padLeft(3)} %${r.atFloor ? "  at floor" : ""}'
            '${r.flagged ? "  FLAGGED" : ""}  ${r.flagged ? r.columns.map((c) => "C$c").join(",") : ""}');
      }
    }
  });
}
