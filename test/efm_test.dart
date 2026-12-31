import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the line at x 61.95', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    print('--- every column within 1.2 m of x = 61.95 ---');
    for (final c in inp.columns) {
      if ((c.cx - 61.95).abs() <= 1.2) {
        print('  (${c.cx.toStringAsFixed(2)}, ${c.cy.toStringAsFixed(2)}) ${(c.maxX - c.minX).toFixed2()}x${(c.maxY - c.minY).toFixed2()} m from the line ${(c.cx - 61.95).abs().toStringAsFixed(2)}');
      }
    }
    final punch = punchingChecks(inp);
    final frames = flatSlabFrames(inp);
    for (final f in frames.where((f) => !f.alongX && (f.at - 61.95).abs() < 1.5)) {
      print('y-frame at ${f.at.toStringAsFixed(2)}: ${f.count} columns, spans ${f.spans.map((e) => e.toStringAsFixed(2)).toList()}, q ${f.q.toStringAsFixed(1)}');
    }
    final cols = flatSlabColumnMoments(inp, punch, frames);
    final over = cols.where((c) => c.ratio > 1).toList();
    print('short on the frame moment: ${over.length} of ${cols.length}');
    for (final c in over) {
      print('  C${c.index} (${c.cx.toStringAsFixed(2)},${c.cy.toStringAsFixed(2)}) M ${c.columnMoment.toStringAsFixed(1)} cap ${c.mCap.toStringAsFixed(1)} ratio ${c.ratio.toStringAsFixed(2)} | ${c.frame}');
    }
    final byRatio = [...cols]..sort((a, b) => b.ratio.compareTo(a.ratio));
    for (final c in byRatio.take(4)) {
      print('  top C${c.index} beam ${c.beamMoment.toStringAsFixed(1)} col ${c.columnMoment.toStringAsFixed(1)} cap ${c.mCap.toStringAsFixed(1)} ratio ${c.ratio.toStringAsFixed(2)}');
    }
  });
}

extension on double {
  String toFixed2() => (this * 100).round().toString();
}
