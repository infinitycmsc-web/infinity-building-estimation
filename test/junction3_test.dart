import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

double asOf(String bars) {
  final m = RegExp(r'(\d+)T(\d+)').firstMatch(bars);
  if (m == null) return 0;
  return int.parse(m.group(1)!) * 3.141592653589793 / 4 * math.pow(int.parse(m.group(2)!), 2);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('carriers: demand, steel, links', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final members = buildBeamMembers(rep).members;
    final frame = designBeamsFromCases(rep, rows);
    final byIndex = {for (final g in frame) g.index: g};
    double segDist(double px, double py, double ax, double ay, double bx, double by) {
      final dx = bx - ax, dy = by - ay;
      final l2 = dx * dx + dy * dy;
      if (l2 < 1e-12) return math.sqrt(math.pow(px - ax, 2) + math.pow(py - ay, 2));
      var t = ((px - ax) * dx + (py - ay) * dy) / l2;
      t = t.clamp(0.0, 1.0);
      return math.sqrt(math.pow(px - (ax + t * dx), 2) + math.pow(py - (ay + t * dy), 2));
    }
    bool columnAt(double x, double y) {
      for (final c in rep.columns) {
        if (math.sqrt(math.pow(c.cx - x, 2) + math.pow(c.cy - y, 2)) < 0.9) return true;
      }
      return false;
    }
    final loadOn = <int, List<List<dynamic>>>{};
    for (final r in rows) {
      final m = r.member;
      for (final e in [[m.x1, m.y1], [m.x2, m.y2]]) {
        if (columnAt(e[0], e[1])) continue;
        var bestD = double.infinity, bestK = -1, bestT = 0.0;
        for (var k = 0; k < members.length; k++) {
          if (k == r.index - 1) continue;
          final o = members[k];
          final d = segDist(e[0], e[1], o.x1, o.y1, o.x2, o.y2);
          if (d < bestD) {
            bestD = d; bestK = k;
            final ux = (o.x2 - o.x1) / o.length, uy = (o.y2 - o.y1) / o.length;
            bestT = (e[0] - o.x1) * ux + (e[1] - o.y1) * uy;
          }
        }
        if (bestK < 0 || bestD > 0.30) continue;
        final g = byIndex[r.index];
        final w = g?.wLine ?? (10.90 * tributaryWidth(members, r.member));
        final total = w * m.length;
        final P = r.supportTs.length <= 1 ? total : total / 2;
        loadOn.putIfAbsent(bestK + 1, () => []).add([P, bestT, r.index]);
      }
    }
    final out = <Map<String, dynamic>>[];
    for (final e in (loadOn.keys.toList()..sort())) {
      final g = byIndex[e];
      if (g == null) continue;
      final L = g.span, w = g.wLine;
      var mMax = 0.0, vMax = 0.0;
      for (var k = 0; k <= 400; k++) {
        final x = L * k / 400;
        var mm = w * x * (L - x) / 2;
        var vv = w * (L / 2 - x);
        for (final l in loadOn[e]!) {
          final P = l[0] as double, a = (l[1] as double).clamp(0.0, L);
          mm += x <= a ? P * (L - a) * x / L : P * a * (L - x) / L;
          vv += x < a ? P * (L - a) / L : -P * a / L;
        }
        mMax = math.max(mMax, mm);
        vMax = math.max(vMax, vv.abs());
      }
      final d = g.h * 1000 - 40 - 8 - 8;
      final asReq = steelForMoment(mMax, d, 25, 350, b: g.width * 1000);
      final asGiven = asOf(g.barsBottom);
      final v = vMax * 1000 / (g.width * 1000 * d);
      final vc = 0.16 * math.sqrt(25 / 1.5);
      final asv = 2 * math.pi / 4 * 8 * 8;
      final vCapNow = vc + asv * 350 / (g.width * 1000 * g.linkSpacing);
      var sNeeded = g.linkSpacing;
      if (v > vc) sNeeded = (asv * 350 / (g.width * 1000 * (v - vc)) / 25).floor() * 25.0;
      final fails = v > vCapNow + 1e-9;
      print('B${e + 1} ${(g.width * 1000).round()}x${(g.h * 1000).round()} span ${L.toStringAsFixed(2)}  '
          'As ${asReq.isFinite ? asReq.toStringAsFixed(0) : "inf"} vs ${asGiven.toStringAsFixed(0)} given  '
          '${asReq > asGiven + 1 ? "STEEL SHORT" : "ok"}  '
          'v ${v.toStringAsFixed(2)} vs ${vCapNow.toStringAsFixed(2)} available with T8@${g.linkSpacing.round()} '
          '${fails ? "SHEAR FAILS" : "ok"}${sNeeded < g.linkSpacing ? ", needs T8@${sNeeded.round()}" : ""}');
      out.add({'mark': 'B${e + 1}', 'width': g.width, 'h': g.h, 'span': L, 'w': w,
        'loads': [for (final l in loadOn[e]!) {'P': l[0], 'at': l[1], 'from': 'B${(l[2] as int) + 1}'}],
        'mOwn': w * L * L / 8, 'mWith': mMax, 'vOwn': w * L / 2, 'vWith': vMax,
        'asReq': asReq, 'asGiven': asGiven, 'v': v, 'vCap': vCapNow, 'fails': fails,
        'linkNeeded': sNeeded});
    }
    File('/workspace/repo/docs/junctions.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
  }, timeout: const Timeout(Duration(minutes: 6)));
}
