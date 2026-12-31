import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('three-moment validation and the frames', () {
    // two equal spans of 4 m under 20 kN/m: the interior support moment is
    // -qL^2/8 = -40 kN.m, which is the case that can be computed by hand
    final m = threeMoment([4.0, 4.0], 20.0);
    print('two equal spans: ${m.map((e) => e.toStringAsFixed(2)).toList()} against -40.00 expected');
    final m3 = threeMoment([4.0, 5.0, 4.0], 20.0);
    print('three unequal spans: ${m3.map((e) => e.toStringAsFixed(2)).toList()}');
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    final punch = punchingChecks(inp);
    final frames = flatSlabFrames(inp);
    print('frames: ${frames.length}');
    for (final f in frames.take(6)) {
      print('  ${f.alongX ? "x" : "y"}-frame at ${f.at.toStringAsFixed(2)}: ${f.count} columns, '
          'spans ${f.spans.map((e) => e.toStringAsFixed(2)).toList()}, q ${f.q.toStringAsFixed(1)} kN/m');
    }
    final cols = flatSlabColumnMoments(inp, punch, frames);
    final over = cols.where((c) => c.ratio > 1).toList();
    print('columns whose drawn section is short on the frame moment: ${over.length} of ${cols.length}');
    for (final c in over.take(8)) {
      print('  C${c.index} (${c.cx.toStringAsFixed(2)},${c.cy.toStringAsFixed(2)}) M col ${c.columnMoment.toStringAsFixed(1)} '
          'cap ${c.mCap.toStringAsFixed(1)} ratio ${c.ratio.toStringAsFixed(2)} | ${c.frame}');
    }
    final byRatio = [...cols]..sort((a, b) => b.ratio.compareTo(a.ratio));
    for (final c in byRatio.take(5)) {
      print('  top C${c.index} beam M ${c.beamMoment.toStringAsFixed(1)} col M ${c.columnMoment.toStringAsFixed(1)} '
          'cap ${c.mCap.toStringAsFixed(1)} ratio ${c.ratio.toStringAsFixed(2)}');
    }
  });
}
