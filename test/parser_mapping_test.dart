import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

/// Every beam line on his drawing, mapped to a member or named as unaccounted.
/// The rule this proves: no line of his disappears without being named.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('every beam line maps to a member', () async {
    final f = File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf');
    if (!f.existsSync()) { markTestSkipped('no fixture'); return; }
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final model = buildBeamMembers(rep);
    final members = model.members;
    print('BEAM LINES DRAWN ${rep.beams.length}');
    print('MEMBERS ${members.length}');
    print('DIRECTIONS ${model.directions}');
    print('STRAY LINES ${model.strayLines}');

    double dist(double px, double py, double ax, double ay, double bx, double by) {
      final dx = bx - ax, dy = by - ay;
      final l2 = dx * dx + dy * dy;
      var t = l2 < 1e-12 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / l2;
      t = t.clamp(0.0, 1.0);
      return math.sqrt(math.pow(px - (ax + t * dx), 2) + math.pow(py - (ay + t * dy), 2));
    }

    final lines = <String>[];
    var unaccounted = 0;
    for (var i = 0; i < rep.beams.length; i++) {
      final b = rep.beams[i];
      final mx = (b.x1 + b.x2) / 2, my = (b.y1 + b.y2) / 2;
      var hit = -1;
      var best = 0.05;
      for (var j = 0; j < members.length; j++) {
        final m = members[j];
        final worst = [dist(b.x1, b.y1, m.x1, m.y1, m.x2, m.y2),
                       dist(b.x2, b.y2, m.x1, m.y1, m.x2, m.y2),
                       dist(mx, my, m.x1, m.y1, m.x2, m.y2)]
            .reduce((a, c) => a > c ? a : c);
        if (worst < best) { best = worst; hit = j; }
      }
      if (hit < 0) {
        unaccounted++;
        lines.add('line ${i + 1} ${b.layer} '
            '(${b.x1.toStringAsFixed(3)},${b.y1.toStringAsFixed(3)})'
            '->(${b.x2.toStringAsFixed(3)},${b.y2.toStringAsFixed(3)}) UNACCOUNTED');
      } else {
        final m = members[hit];
        lines.add('line ${i + 1} ${b.layer} -> member ${hit + 1} '
            '(${m.x1.toStringAsFixed(3)},${m.y1.toStringAsFixed(3)})'
            '->(${m.x2.toStringAsFixed(3)},${m.y2.toStringAsFixed(3)}) '
            'len ${m.length.toStringAsFixed(2)}');
      }
    }
    for (final l in lines) {
      print(l);
    }
    for (final b in model.bridgeNotes) {
      print('BRIDGE $b');
    }
    print('UNACCOUNTED LINES $unaccounted');
    final skew = members.where((m) {
      final a = (m.y2 - m.y1).abs() / (m.length < 1e-9 ? 1e-9 : m.length);
      return a > 0.02 && a < 0.98;
    }).toList();
    print('SKEWED MEMBERS ${skew.length}');
    for (final m in skew) {
      print('  skew (${m.x1.toStringAsFixed(3)},${m.y1.toStringAsFixed(3)})'
          '->(${m.x2.toStringAsFixed(3)},${m.y2.toStringAsFixed(3)}) '
          'len ${m.length.toStringAsFixed(2)}');
    }
    File('/tmp/parser_mapping.txt').writeAsStringSync(lines.join('\n'));
    expect(unaccounted, 0, reason: 'a beam line of his is not in the model');
  });
}
