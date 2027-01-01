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
  test('the point loads the carrying beams never saw', () {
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
    // landings: which member ends sit on another member
    final landings = <int, List<List<dynamic>>>{}; // member index -> [carrierIndex, station, end]
    for (final r in rows) {
      final m = r.member;
      for (final e in [[m.x1, m.y1, 'start'], [m.x2, m.y2, 'end']]) {
        final x = e[0] as double, y = e[1] as double;
        if (columnAt(x, y)) continue;
        var bestD = double.infinity, bestK = -1, bestT = 0.0;
        for (var k = 0; k < members.length; k++) {
          if (k == r.index - 1) continue;
          final o = members[k];
          final d = segDist(x, y, o.x1, o.y1, o.x2, o.y2);
          if (d < bestD) {
            bestD = d; bestK = k;
            final ux = (o.x2 - o.x1) / o.length, uy = (o.y2 - o.y1) / o.length;
            bestT = (x - o.x1) * ux + (y - o.y1) * uy;
          }
        }
        if (bestK >= 0 && bestD <= 0.30) {
          landings.putIfAbsent(r.index, () => []).add([bestK + 1, bestT, e[2]]);
        }
      }
    }
    // reaction each landing member puts into the carrier it lands on
    final loadOn = <int, List<List<dynamic>>>{}; // carrier -> [P, station, fromMark]
    for (final e in landings.entries) {
      final r = rows.firstWhere((q) => q.index == e.key);
      final g = byIndex[e.key];
      final w = g?.wLine ?? (10.90 * tributaryWidth(members, r.member));
      final total = w * r.member.length;
      final supports = r.supportTs.length;
      for (final l in e.value) {
        final carrier = l[0] as int, station = l[1] as double;
        // one support only: the whole load lands on the one it leans on
        final P = supports <= 1 ? total : total / 2;
        loadOn.putIfAbsent(carrier, () => []).add([P, station, 'B${e.key}']);
      }
    }
    print('CARRIERS WITH POINT LOADS');
    var worstV = 0.0; var worstName = '';
    for (final e in (loadOn.keys.toList()..sort())) {
      final g = byIndex[e];
      if (g == null) {
        print('  B${e + 1}: no design of its own, carries ${loadOn[e]!.map((l) => "${(l[0] as double).toStringAsFixed(1)} kN@${(l[1] as double).toStringAsFixed(2)}").join(", ")}');
        continue;
      }
      final L = g.span, w = g.wLine;
      // envelope over the span
      var mMax = 0.0, vMax = 0.0;
      for (var k = 0; k <= 200; k++) {
        final x = L * k / 200;
        var mm = w * x * (L - x) / 2;
        var vv = w * (L / 2 - x);
        for (final l in loadOn[e]!) {
          final P = l[0] as double, a = (l[1] as double).clamp(0.0, L);
          if (x <= a) { mm += P * (L - a) * x / L; } else { mm += P * a * (L - x) / L; }
        }
        for (final l in loadOn[e]!) {
          final P = l[0] as double, a = (l[1] as double).clamp(0.0, L);
          if (x < a) { vv += P * (L - a) / L; } else { vv -= P * a / L; }
        }
        mMax = math.max(mMax, mm);
        vMax = math.max(vMax, vv.abs());
      }
      final mOwn = w * L * L / 8;
      final vOwn = w * L / 2;
      final d = g.h * 1000 - 40 - 8 - 8;
      final asReq = steelForMoment(mMax, d, 25, 350, b: g.width * 1000);
      final asGiven = asOf(g.barsBottom);
      final v = vMax * 1000 / (g.width * 1000 * d);
      final asMin = 0.0025 * g.width * 1000 * g.h * 1000;
      if (v > worstV) { worstV = v; worstName = 'B${e + 1}'; }
      print('  B${e + 1} span ${L.toStringAsFixed(2)} w ${w.toStringAsFixed(1)}  '
          'loads ${loadOn[e]!.map((l) => "${(l[0] as double).toStringAsFixed(1)}kN@${(l[1] as double).toStringAsFixed(2)}").join("+")}  '
          'M ${mOwn.toStringAsFixed(1)}->${mMax.toStringAsFixed(1)} kNm  V ${vOwn.toStringAsFixed(1)}->${vMax.toStringAsFixed(1)} kN  '
          'As ${asReq.isFinite ? asReq.toStringAsFixed(0) : "inf"} needed vs ${asGiven.toStringAsFixed(0)} given (min ${asMin.toStringAsFixed(0)})  '
          'v ${v.toStringAsFixed(2)} ${v > 0.653 ? "ABOVE vc" : ""}');
    }
    print('worst shear with the point loads: $worstName at ${worstV.toStringAsFixed(2)} N/mm2 against vc 0.653');
    // bearing: is the carrier deep and wide enough for what lands on it
    print('BEARING AT THE JUNCTIONS');
    for (final e in (loadOn.keys.toList()..sort())) {
      final carrier = byIndex[e];
      final carrierMember = members[e - 1];
      for (final l in loadOn[e]!) {
        final from = int.parse((l[2] as String).substring(1));
        final landing = byIndex[from];
        final lw = beamDrawnWidth(rep, members[from - 1], landing?.width ?? 0.25).width;
        final cw = beamDrawnWidth(rep, carrierMember, carrier?.width ?? 0.25).width;
        print('  B${from + 1} (${landing == null ? "no design" : "${(lw * 1000).round()}x${(landing.h * 1000).round()}"}) '
            'onto B${e + 1} (${(cw * 1000).round()} wide x ${carrier == null ? "no design" : "${(carrier.h * 1000).round()} deep"})  '
            '${landing != null && carrier != null && landing.h > carrier.h ? "LANDING BEAM DEEPER THAN THE CARRIER" : ""}');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
