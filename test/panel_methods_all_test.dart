import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('every real panel, both methods, does the cap hide the difference', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final panels = panelsFromSlabLayers(rep).panels.where((p) => p.area >= 5 && p.index != 23).toList();
    final out = <Map<String, dynamic>>[];
    for (final p in panels) {
      final s = designSlabPanelLayer(p, coeffs: simpleCoeffs);
      final c = designSlabPanelLayer(p, coeffs: interiorCoeffs);
      final sMax = s.lines.map((l) => l.asRequired).reduce((a, b) => a > b ? a : b);
      final cMax = c.lines.map((l) => l.asRequired).reduce((a, b) => a > b ? a : b);
      final sBars = s.lines.map((l) => l.bar.label).join(' ');
      final cBars = c.lines.map((l) => l.bar.label).join(' ');
      out.add({
        'index': p.index, 't_mm': (p.thickness * 100).round(),
        'lx': double.parse(p.shortSpan.toStringAsFixed(3)),
        'ly': double.parse(p.longSpan.toStringAsFixed(3)),
        'simple': {'mxPos': double.parse(s.mxPos.toStringAsFixed(2)), 'mxNeg': double.parse(s.mxNeg.toStringAsFixed(2)),
          'myPos': double.parse(s.myPos.toStringAsFixed(2)), 'myNeg': double.parse(s.myNeg.toStringAsFixed(2)),
          'asMax': double.parse(sMax.toStringAsFixed(0)), 'bars': sBars},
        'cont': {'mxPos': double.parse(c.mxPos.toStringAsFixed(2)), 'mxNeg': double.parse(c.mxNeg.toStringAsFixed(2)),
          'myPos': double.parse(c.myPos.toStringAsFixed(2)), 'myNeg': double.parse(c.myNeg.toStringAsFixed(2)),
          'asMax': double.parse(cMax.toStringAsFixed(0)), 'bars': cBars},
        'barsDiffer': sBars != cBars,
      });
      print('P${p.index} t${(p.thickness * 100).round()} ${p.shortSpan.toStringAsFixed(2)}x${p.longSpan.toStringAsFixed(2)}  '
          'simple M- ${s.mxNeg.toStringAsFixed(2)} As ${sMax.toStringAsFixed(0)} | cont M- ${c.mxNeg.toStringAsFixed(2)} As ${cMax.toStringAsFixed(0)}  '
          'bars differ: ${sBars != cBars}');
    }
    File('/workspace/repo/docs/panel_methods.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
    print('panels ${out.length}, any bar difference: ${out.any((r) => r['barsDiffer'] == true)}');
  });
}
