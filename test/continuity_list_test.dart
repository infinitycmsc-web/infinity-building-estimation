import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('every support on every member, and what continues past it', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final members = buildBeamMembers(rep).members;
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
    // does a collinear member continue past this point
    String continues(int self, double x, double y, double ux, double uy) {
      for (var k = 0; k < members.length; k++) {
        if (k == self - 1) continue;
        final o = members[k];
        final vx = (o.x2 - o.x1) / o.length, vy = (o.y2 - o.y1) / o.length;
        final dot = (ux * vx + uy * vy).abs();
        if (dot < 0.9986) continue; // 3 degrees
        final nx = -uy, ny = ux;
        final off1 = ((o.x1 - x) * nx + (o.y1 - y) * ny).abs();
        final off2 = ((o.x2 - x) * nx + (o.y2 - y) * ny).abs();
        if (off1 > 0.15 || off2 > 0.15) continue;
        // his beams stop at the face of the column they meet, so the two ends of a
        // continuous run sit a column width apart: 1.5 m is the tolerance
        final d1 = math.sqrt(math.pow(o.x1 - x, 2) + math.pow(o.y1 - y, 2));
        final d2 = math.sqrt(math.pow(o.x2 - x, 2) + math.pow(o.y2 - y, 2));
        if (math.min(d1, d2) < 1.5) return 'B${k + 2}'; // members[k] is the sheet's B${k+2}
      }
      return '';
    }
    final out = <Map<String, dynamic>>[];
    var cont = 0, simple = 0, unres = 0;
    for (final r in rows) {
      final m = r.member;
      final ux = (m.x2 - m.x1) / m.length, uy = (m.y2 - m.y1) / m.length;
      final stations = <double>{0.0, m.length};
      for (final t in r.supportTs) {
        // a support station beyond the drawn end is not a support on this member
        stations.add(t.clamp(0.0, m.length));
      }
      final sorted = stations.toList()..sort();
      for (final t in sorted) {
        final x = m.x1 + ux * t, y = m.y1 + uy * t;
        final atEnd = t < 0.05 || t > m.length - 0.05;
        final col = columnAt(x, y);
        var kind = col ? 'column' : 'beam or nothing';
        if (!col) {
          var bestD = double.infinity;
          for (var k = 0; k < members.length; k++) {
            if (k == r.index - 1) continue;
            final d = segDist(x, y, members[k].x1, members[k].y1, members[k].x2, members[k].y2);
            // his beams stop at the face of the member they meet, so a support on a
            // beam is its centreline distance minus that member's half width
            final face = d - members[k].width / 2;
            bestD = math.min(bestD, face);
          }
          if (bestD <= 0.30) {
            kind = 'beam';
          } else {
            // a beam that stops on a wall is carried by it; the 0wall layer is
            // what the column-and-beam test could not see
            final dw = wallDistance(rep, x, y);
            kind = dw <= 0.30 ? 'wall' : 'nothing within 0.30 m of its face';
          }
        }
        final cont2 = continues(r.index, x, y, ux, uy);
        final String state;
        if (!atEnd) {
          state = 'continuous'; // the member itself runs past this support
        } else if (cont2.isNotEmpty) {
          state = 'continuous';
        } else if (kind.startsWith('nothing')) {
          state = 'free'; // nothing reaches it: report it, do not guess a support
        } else {
          state = 'simple';
        }
        if (state == 'continuous') { cont++; } else if (state == 'simple') { simple++; } else { unres++; }
        out.add({'member': 'B${r.index + 1}', 'station': double.parse(t.toStringAsFixed(3)),
          'atEnd': atEnd, 'support': kind, 'continuesWith': cont2, 'state': state,
          });
        print('B${r.index + 1} at ${t.toStringAsFixed(2)} m${atEnd ? " (end)" : " (inside)"}  support: $kind  '
            'continues: ${cont2.isEmpty ? "no" : cont2}  -> $state');
      }
    }
    print('SUPPORT POINTS: continuous $cont, simple $simple, free $unres');
    File('/workspace/repo/docs/continuity_list.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
    // B30 and B35
    for (final i in [29, 34]) {
      final r = rows.firstWhere((q) => q.index == i);
      final m = r.member;
      print('B${i + 1}: ${m.x1.toStringAsFixed(3)},${m.y1.toStringAsFixed(3)} -> ${m.x2.toStringAsFixed(3)},${m.y2.toStringAsFixed(3)} '
          'length ${m.length.toStringAsFixed(3)}, lines ${m.lines}, width ${m.width.toStringAsFixed(3)}, case ${r.caseName}');
    }
    final b30 = rows.firstWhere((q) => q.index == 29).member;
    final b35 = rows.firstWhere((q) => q.index == 34).member;
    final d = segDist((b30.x1 + b30.x2) / 2, (b30.y1 + b30.y2) / 2, b35.x1, b35.y1, b35.x2, b35.y2);
    print('distance from B30 centre to the B35 line: ${d.toStringAsFixed(3)} m');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
