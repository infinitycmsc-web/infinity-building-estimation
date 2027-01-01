import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('footing area as a function of allowable bearing', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    const floors = 10;
    final plan = analysePlan(rep, slabT: 0.20, use: 'residential', floors: floors, storeyHeight: 3.0);
    final cols = designColumns(rep, plan);
    const qs = [100.0, 150.0, 200.0, 250.0, 300.0];
    const loadFactor = 1.5;
    const minSteelPct = 0.0015; // of the section, each direction; clause not verified

    final rows = <Map<String, dynamic>>[];
    final perQ = <Map<String, dynamic>>[];
    // footing geometry per q, kept for the overlap test
    final geom = <double, List<List<double>>>{for (final q in qs) q: []};

    for (var i = 0; i < cols.length; i++) {
      final c = cols[i];
      final col = rep.columns[i];
      final ns = serviceAxial(c, loadFactor);
      final sides = <String, double>{};
      final heights = <String, double>{};
      for (final q in qs) {
        // the app's own punching depth for this column at this bearing value
        final f = designFootings([c], qAllow: q).first;
        var side = math.sqrt(ns / q);
        // one iteration for the footing's own weight, then the column's own face
        side = math.sqrt((ns + 25 * side * side * f.h) / q);
        var s = (side / 0.05).ceil() * 0.05;
        final minSide = math.max(c.b, c.t) / 1000 + 0.6;
        if (s < minSide) s = (minSide / 0.05).ceil() * 0.05;
        sides[q.toStringAsFixed(0)] = s;
        heights[q.toStringAsFixed(0)] = f.h;
        geom[q]!.add([col.cx, col.cy, s, s]);
      }
      rows.add({
        'mark': 'C${i + 1}', 'cx': col.cx, 'cy': col.cy,
        'section': '${c.b.round()}x${c.t.round()}',
        'nService': ns, 'nDesign': c.axialKN,
        'sides': sides, 'heights': heights,
      });
    }

    for (final q in qs) {
      final g = geom[q]!;
      final pairs = <String>[];
      var conc = 0.0, steel = 0.0;
      for (var a = 0; a < g.length; a++) {
        final s = g[a][2], h = g[a][3];
        conc += s * s * h;
        final as = minSteelPct * (s * 1000) * (h * 1000); // mm2 each direction
        steel += 7850 * 2 * as * (s * 1000) / 1e9; // kg
      }
      for (var a = 0; a < g.length; a++) {
        for (var b = a + 1; b < g.length; b++) {
          final dx = (g[a][0] - g[b][0]).abs(), dy = (g[a][1] - g[b][1]).abs();
          final needX = (g[a][2] + g[b][2]) / 2, needY = (g[a][3] + g[b][3]) / 2;
          if (dx < needX - 1e-9 && dy < needY - 1e-9) {
            pairs.add('C${a + 1}/C${b + 1}');
          }
        }
      }
      perQ.add({'q': q, 'concreteM3': conc, 'steelKg': steel, 'overlapPairs': pairs});
    }

    final out = {
      'floors': floors,
      'loadFactor': loadFactor,
      'minSteelPct': minSteelPct,
      'qValues': qs,
      'columns': rows,
      'perQ': perQ,
    };
    File('/workspace/repo/docs/footing_table.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert(out));
    print('columns ${rows.length}');
    for (final p in perQ) {
      print('q ${p['q']}: concrete ${(p['concreteM3'] as double).toStringAsFixed(2)} m3, steel ${(p['steelKg'] as double).toStringAsFixed(0)} kg, overlaps ${(p['overlapPairs'] as List).length}');
    }
    final first = rows.first;
    print('C1 section ${first['section']} Nservice ${(first['nService'] as double).toStringAsFixed(0)} kN sides ${first['sides']}');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
