import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('slab to beams by nearest beam, clipped by the panels and the openings', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final panels = panelsFromSlabLayers(rep).panels.where((p) => p.index != 23).toList();
    final voids = rep.voids.where((v) => v.pts.length >= 3).map((v) => v.pts).toList();
    final beams = rep.beams.where((b) => b.length > 0.5).toList();
    double minX = panels.map((p) => p.minX).reduce((a, b) => a < b ? a : b);
    double maxX = panels.map((p) => p.maxX).reduce((a, b) => a > b ? a : b);
    double minY = panels.map((p) => p.minY).reduce((a, b) => a < b ? a : b);
    double maxY = panels.map((p) => p.maxY).reduce((a, b) => a > b ? a : b);
    const step = 0.05;
    final area = List<double>.filled(beams.length, 0);
    var inside = 0, inVoid = 0, overlaps = 0;
    for (var x = minX; x <= maxX; x += step) {
      for (var y = minY; y <= maxY; y += step) {
        var hits = 0;
        for (final p in panels) { if (_in(p.pts, x, y)) hits++; }
        if (hits == 0) continue;
        if (hits > 1) overlaps++;
        inside++;
        var cut = false;
        for (final v in voids) { if (_in(v, x, y)) { cut = true; break; } }
        if (cut) { inVoid++; continue; }
        var best = 0; var bestD = double.infinity;
        for (var i = 0; i < beams.length; i++) {
          final d = _segDist(x, y, beams[i]);
          if (d < bestD) { bestD = d; best = i; }
        }
        area[best] += step * step;
      }
    }
    final total = area.reduce((a, b) => a + b);
    final floorArea = panels.fold<double>(0, (a, p) => a + p.area);
    final voidArea = voids.fold<double>(0, (a, v) => a + _polyArea(v));
    print('beams ${beams.length}  grid area inside panels ${(inside * step * step).toStringAsFixed(2)}  '
        'panels sum ${floorArea.toStringAsFixed(2)}  void cells ${(inVoid * step * step).toStringAsFixed(2)}  voids ${voidArea.toStringAsFixed(2)}');
    print('assigned to beams ${total.toStringAsFixed(2)} m2  of ${(floorArea - voidArea).toStringAsFixed(2)} m2 net  ratio ${(total / (floorArea - voidArea)).toStringAsFixed(4)}');
    const w = 10.90;
    print('load to beams ${(total * w).toStringAsFixed(0)} kN  against ${((floorArea - voidArea) * w).toStringAsFixed(0)} kN  ratio ${(total / (floorArea - voidArea)).toStringAsFixed(3)}');
    final sorted = List.generate(beams.length, (i) => MapEntry(i, area[i]))..sort((a, b) => b.value.compareTo(a.value));
    print('largest 5: ${sorted.take(5).map((e) => 'B${e.key} ${e.value.toStringAsFixed(1)} m2').join(', ')}');
    print('zero-area beams: ${area.where((a) => a < 0.05).length}');
    print('grid cells inside two or more panels: $overlaps of $inside  (${(overlaps * step * step).toStringAsFixed(2)} m2 double counted)');
    final rows = <Map<String, dynamic>>[];
    for (var i = 0; i < beams.length; i++) {
      rows.add({'i': i, 'w': beams[i].width, 'L': double.parse(beams[i].length.toStringAsFixed(2)),
        'area': double.parse(area[i].toStringAsFixed(2)), 'load': double.parse((area[i] * w).toStringAsFixed(1))});
    }
    File('/workspace/repo/docs/beam_dist.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(rows));
  });
}

bool _in(List<List<double>> poly, double x, double y) {
  var c = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final xi = poly[i][0], yi = poly[i][1], xj = poly[j][0], yj = poly[j][1];
    if (((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)) c = !c;
  }
  return c;
}

double _polyArea(List<List<double>> p) {
  var a = 0.0;
  for (var i = 0, j = p.length - 1; i < p.length; j = i++) {
    a += (p[j][0] * p[i][1] - p[i][0] * p[j][1]);
  }
  return (a / 2).abs();
}

double _segDist(double x, double y, DxfBeamInfo b) {
  final dx = b.x2 - b.x1, dy = b.y2 - b.y1;
  final l2 = dx * dx + dy * dy;
  if (l2 == 0) return 999;
  var t = ((x - b.x1) * dx + (y - b.y1) * dy) / l2;
  t = t < 0 ? 0 : (t > 1 ? 1 : t);
  final px = b.x1 + t * dx, py = b.y1 + t * dy;
  final ex = x - px, ey = y - py;
  return (ex * ex + ey * ey);
}
