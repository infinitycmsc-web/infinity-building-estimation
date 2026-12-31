import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('six tables, all 29 columns', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final punch = punchingChecks(inp);
    final tables = columnGroupTables(inp, punch, topFloor: 10);
    print('groups ${tables.length}, rows per group ${tables.map((t) => t.length).toList()}');
    for (final t in tables) {
      final top = t.first;
      final worst = t.reduce((a, b) => a.utilisation >= b.utilisation ? a : b);
      print('${top.label}: worst C${worst.index} ${(worst.b * 100).round()}x${(worst.h * 100).round()} '
          'N ${worst.n.toStringAsFixed(0)} util ${(worst.utilisation * 100).toStringAsFixed(0)} %; '
          'at floor ${t.where((r) => r.atFloor).length} columns');
    }
    final first = tables.first;
    for (final r in first.take(3)) {
      print('  ${r.label} C${r.index} ${(r.b * 100).round()}x${(r.h * 100).round()} N ${r.n.toStringAsFixed(0)} util ${(r.utilisation * 100).toStringAsFixed(0)} %');
    }
    final last = tables.last;
    for (final r in last.take(3)) {
      print('  ${r.label} C${r.index} ${(r.b * 100).round()}x${(r.h * 100).round()} N ${r.n.toStringAsFixed(0)} util ${(r.utilisation * 100).toStringAsFixed(0)} %');
    }
  });
}
