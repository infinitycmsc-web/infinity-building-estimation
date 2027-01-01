import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('data for the raft plan and the column sections', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final plan = analysePlan(rep, slabT: 0.20, use: 'residential', floors: 10, storeyHeight: 3.0);
    final cols = designColumns(rep, plan);
    final raft = jsonDecode(File('/workspace/repo/docs/raft.json').readAsStringSync()) as Map<String, dynamic>;

    final list = <Map<String, dynamic>>[];
    final groups = <String, Map<String, dynamic>>{};
    for (var i = 0; i < cols.length; i++) {
      final c = cols[i];
      final e = rep.columns[i];
      final w = e.maxX - e.minX, h = e.maxY - e.minY;
      final rot = h > w ? 90 : 0;
      final key = '${c.b.round()}x${c.t.round()}';
      list.add({'mark': 'C${i + 1}', 'cx': e.cx, 'cy': e.cy,
        'w': w, 'h': h, 'rot': rot, 'b': c.b, 't': c.t,
        'section': key, 'asReq': c.asRequired, 'asProv': c.asProvided,
        'nService': c.axialKN / 1.5, 'util': c.utilisation,
        'tieDia': c.ties.dia, 'tieSpacing': c.ties.spacing});
      final g = groups.putIfAbsent(key, () => {'section': key, 'b': c.b, 't': c.t,
        'marks': <String>[], 'count': 0, 'asReq': 0.0, 'asProv': c.asProvided, 'bars': c.bars?.label ?? ''});
      (g['marks'] as List).add('C${i + 1}');
      g['count'] = (g['count'] as int) + 1;
      if (c.asRequired > (g['asReq'] as double)) g['asReq'] = c.asRequired;
      if (c.asProvided > (g['asProv'] as double)) g['asProv'] = c.asProvided;
    }
    final out = {
      'columns': list,
      'groups': groups.values.toList(),
      'raft': raft,
      'colMinX': rep.columns.map((c) => c.minX).reduce(math.min),
      'colMaxX': rep.columns.map((c) => c.maxX).reduce(math.max),
      'colMinY': rep.columns.map((c) => c.minY).reduce(math.min),
      'colMaxY': rep.columns.map((c) => c.maxY).reduce(math.max),
    };
    File('/workspace/repo/docs/raft_columns.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert(out));
    print('columns ${list.length}, groups ${groups.length}');
    for (final g in groups.values) {
      print('  ${g['section']}  x${g['count']}  As req ${(g['asReq'] as double).toStringAsFixed(0)} prov ${(g['asProv'] as double).toStringAsFixed(0)}  bars ${g['bars']}');
    }
  }, timeout: const Timeout(Duration(minutes: 8)));
}
