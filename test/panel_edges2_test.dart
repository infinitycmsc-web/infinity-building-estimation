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

List<List<double>> polyOf(DxfEnt e) {
  final p = <List<double>>[];
  for (var i = 0; i < e.xs.length; i++) {
    p.add([e.xs[i], e.ys[i]]);
  }
  return p;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('each side of each real panel: panel, opening, or nothing', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final all = panelsFromSlabLayers(rep).panels;
    final real = all.where((p) => p.area >= 5 && p.index != 23).toList();
    final voids = rep.voids.where((v) => v.pts.length >= 3).map((v) => v.pts).toList();
    print('void polys ${voids.length}');
    const n = 24;
    const off = 0.30;
    final out = <Map<String, dynamic>>[];
    for (final p in real) {
      final poly = p.pts;
      final sides = <Map<String, dynamic>>[];
      for (var i = 0; i < poly.length; i++) {
        final a = poly[i], b = poly[(i + 1) % poly.length];
        final dx = b[0] - a[0], dy = b[1] - a[1];
        final len = (dx * dx + dy * dy);
        if (len < 0.04) continue; // ignore sides under 20 cm
        final l = mathSqrt(len);
        final nx = -dy / l, ny = dx / l;
        var np = 0, nv = 0, nn = 0;
        for (var k = 1; k < n; k++) {
          final f = k / n;
          final bx = a[0] + dx * f, by = a[1] + dy * f;
          var hit = 'none';
          for (final q in all) {
            if (q.index == p.index || q.index == 23) continue;
            if (inside(q.pts, bx + nx * off, by + ny * off) || inside(q.pts, bx - nx * off, by - ny * off)) { hit = 'panel'; break; }
          }
          if (hit == 'none') {
            for (final v in voids) {
              if (inside(v, bx + nx * off, by + ny * off) || inside(v, bx - nx * off, by - ny * off)) { hit = 'opening'; break; }
            }
          }
          if (hit == 'panel') np++; else if (hit == 'opening') nv++; else nn++;
        }
        final tot = np + nv + nn;
        sides.add({'len': double.parse(l.toStringAsFixed(2)), 'panel': double.parse((np / tot).toStringAsFixed(2)),
          'opening': double.parse((nv / tot).toStringAsFixed(2)), 'nothing': double.parse((nn / tot).toStringAsFixed(2))});
      }
      var contSides = 0, openSides = 0, freeSides = 0;
      for (final s in sides) {
        final pa = s['panel'] as double, op = s['opening'] as double, no = s['nothing'] as double;
        if (pa >= 0.90) contSides++; else if (op >= 0.50) openSides++; else if (no >= 0.90) freeSides++;
      }
      out.add({'index': p.index, 'sides': sides, 'continuous': contSides, 'openings': openSides, 'free': freeSides});
      print('P${p.index}: continuous $contSides  facing opening $openSides  free $freeSides  of ${sides.length} sides  '
          '${sides.map((s) => '${s['len']}m p${s['panel']} o${s['opening']} n${s['nothing']}').join(' | ')}');
    }
    File('/workspace/repo/docs/panel_edges2.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
  });
}

double mathSqrt(double v) {
  var x = v;
  for (var i = 0; i < 30; i++) { x = 0.5 * (x + v / x); }
  return x;
}
