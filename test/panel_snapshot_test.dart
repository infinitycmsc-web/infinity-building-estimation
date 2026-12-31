import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('snapshot the 25 panels as they stand', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final set = panelsFromSlabLayers(rep);
    final rows = <Map<String, dynamic>>[];
    for (final p in set.panels) {
      rows.add({
        'index': p.index, 'layer': p.layer, 't_mm': (p.thickness * 100).round(),
        'area_m2': double.parse(p.area.toStringAsFixed(3)),
        'width_m': double.parse(p.width.toStringAsFixed(3)),
        'height_m': double.parse(p.height.toStringAsFixed(3)),
        'short_m': double.parse(p.shortSpan.toStringAsFixed(3)),
        'long_m': double.parse(p.longSpan.toStringAsFixed(3)),
        'ratio': double.parse(p.ratio.toStringAsFixed(3)),
        'sides': p.sides, 'closed': p.closed, 'analysable': p.analysable,
        'fill_pct': double.parse((p.fillRatio * 100).toStringAsFixed(1)),
        'exclude': p.excludeReason,
        'pts': p.pts.map((q) => [double.parse(q[0].toStringAsFixed(3)), double.parse(q[1].toStringAsFixed(3))]).toList(),
      });
    }
    final out = {
      'panels': rows.length,
      'area_m2': double.parse(rows.fold<double>(0, (a, r) => a + (r['area_m2'] as double)).toStringAsFixed(2)),
      'analysable': rows.where((r) => r['analysable'] == true).length,
      'rows': rows,
      'note': 'Geometry only. No panel in this path carries a moment, a steel area or a spacing: those have never been computed per panel.',
    };
    File('/workspace/repo/docs/panel_snapshot_before.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
    print('panels ${out['panels']}  area ${out['area_m2']}  analysable ${out['analysable']}');
  });
}
