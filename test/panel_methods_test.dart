import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('two methods side by side on a long panel', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final panels = panelsFromSlabLayers(rep).panels;
    for (final idx in [17, 16]) {
      final p = panels.firstWhere((q) => q.index == idx);
      for (final c in [simpleCoeffs, interiorCoeffs]) {
        final s = designSlabPanelLayer(p, coeffs: c);
        print('P$idx ${c.label}: M+ ${s.mxPos.toStringAsFixed(2)}/${s.myPos.toStringAsFixed(2)} '
            'M- ${s.mxNeg.toStringAsFixed(2)}/${s.myNeg.toStringAsFixed(2)} | '
            '${s.lines.map((l) => '${l.where}=${l.bar.label}(${l.bar.provided.toStringAsFixed(0)})').join('  ')}');
      }
    }
    final amb = panels.firstWhere((q) => q.index == 16);
    final a = designSlabPanelLayer(amb, edge: SlabEdge.ambiguous);
    print('ambiguous: hasMoments ${a.hasMoments}  M ${a.mxPos}  support "${a.support}"');
    expect(a.hasMoments, false);
    expect(a.mxPos, 0);
  });
}
