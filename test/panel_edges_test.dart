import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

bool inside(List<List<double>> poly, double x, double y) {
  var c = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final xi = poly[i][0], yi = poly[i][1], xj = poly[j][0], yj = poly[j][1];
    if (((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)) c = !c;
  }
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('edge condition of every real panel, read from the drawing', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final all = panelsFromSlabLayers(rep).panels;
    final real = all.where((p) => p.area >= 5 && p.index != 23).toList();
    const n = 24;
    const off = 0.35;
    final out = <Map<String, dynamic>>[];
    for (final p in real) {
      final x0 = p.minX, x1 = p.maxX, y0 = p.minY, y1 = p.maxY;
      final sides = <String, double>{};
      final probes = <String, List<double>>{
        'south': [x0, y0, x1, y0, 0, -off],
        'north': [x0, y1, x1, y1, 0, off],
        'west': [x0, y0, x0, y1, -off, 0],
        'east': [x1, y0, x1, y1, off, 0],
      };
      for (final e in probes.entries) {
        final v = e.value;
        var hit = 0;
        for (var i = 1; i < n; i++) {
          final f = i / n;
          final px = v[0] + (v[2] - v[0]) * f + v[4];
          final py = v[1] + (v[3] - v[1]) * f + v[5];
          for (final q in all) {
            if (q.index == p.index || q.index == 23) continue;
            if (inside(q.pts, px, py)) { hit++; break; }
          }
        }
        sides[e.key] = double.parse((hit / (n - 1)).toStringAsFixed(2));
      }
      final cov = sides.values.toList();
      final partial = cov.any((c) => c > 0.10 && c < 0.90);
      final cont = cov.where((c) => c >= 0.90).length;
      String cls;
      if (partial) {
        cls = 'ambiguous';
      } else if (cont == 4) {
        cls = 'interior';
      } else if (cont == 3) {
        cls = 'edge';
      } else if (cont == 2) {
        cls = 'corner';
      } else {
        cls = 'ambiguous';
      }
      out.add({'index': p.index, 't_mm': (p.thickness * 100).round(),
        'area': double.parse(p.area.toStringAsFixed(2)),
        'sides': sides, 'continuous': cont, 'cls': cls});
      print('P${p.index} t${(p.thickness * 100).round()} area ${p.area.toStringAsFixed(1)}  '
          'S ${sides['south']} N ${sides['north']} W ${sides['west']} E ${sides['east']}  '
          'continuous $cont  -> $cls');
    }
    File('/workspace/repo/docs/panel_edges.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
    for (final c in ['interior', 'edge', 'corner', 'ambiguous']) {
      print('$c: ${out.where((r) => r['cls'] == c).map((r) => 'P${r['index']}').join(' ')}');
    }
  });
}
