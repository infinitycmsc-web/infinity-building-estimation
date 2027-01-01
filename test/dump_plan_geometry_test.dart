import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('dump the plan geometry and the width sources', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final members = buildBeamMembers(rep).members;
    String mark(int idx) => 'B${idx + 1}'; // the sheet's mark for a 1-based row index
    final bySource = <String, int>{};
    final beams = <Map<String, dynamic>>[];
    for (final r in rows) {
      final m = r.member;
      final w = beamDrawnWidth(rep, m, 0.25);
      bySource[w.source] = (bySource[w.source] ?? 0) + 1;
      beams.add({
        'mark': mark(r.index), 'x1': m.x1, 'y1': m.y1, 'x2': m.x2, 'y2': m.y2,
        'memberWidth': m.width, 'drawnWidth': w.width, 'source': w.source,
        'layer': m.lines.isEmpty ? '' : rep.beams[m.lines.first - 1].layer,
      });
    }
    final cols = rep.columns.map((c) => {'cx': c.cx, 'cy': c.cy, 'w': c.maxX - c.minX, 'h': c.maxY - c.minY}).toList();
    final slabs = rep.slabs.map((s) => {'layer': s.layer, 'thickness': s.thickness, 'pts': s.pts}).toList();
    final out = {'beams': beams, 'columns': cols, 'slabs': slabs, 'widthSources': bySource};
    File('/workspace/repo/docs/plan_geometry.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert(out));
    print('width sources: $bySource');
    print('beams ${beams.length}, columns ${cols.length}, slabs ${slabs.length}');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
