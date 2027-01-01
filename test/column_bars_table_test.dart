import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('bars by area against bars by spacing, per group', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final plan = analysePlan(rep, slabT: 0.20, use: 'residential', floors: 10, storeyHeight: 3.0);
    final cols = designColumns(rep, plan);
    const cover = 40.0, tie = 10.0, maxSpacing = 200.0;
    final groups = <String, Map<String, dynamic>>{};
    for (var i = 0; i < cols.length; i++) {
      final c = cols[i];
      final key = '${c.b.round()}x${c.t.round()}';
      final g = groups.putIfAbsent(key, () => {
        'section': key, 'b': c.b, 't': c.t, 'marks': <String>[], 'asReq': 0.0,
        'asProv': 0.0, 'bars': c.bars?.label ?? '', 'util': 0.0, 'utilMark': ''});
      (g['marks'] as List).add('C${i + 1}');
      if (c.asRequired > (g['asReq'] as double)) g['asReq'] = c.asRequired;
      if (c.asProvided > (g['asProv'] as double)) g['asProv'] = c.asProvided;
      if (c.utilisation > (g['util'] as double)) { g['util'] = c.utilisation; g['utilMark'] = 'C${i + 1}'; }
    }
    final rows = <Map<String, dynamic>>[];
    for (final g in groups.values) {
      final b = g['b'] as double, t = g['t'] as double;
      final asReq = g['asReq'] as double;
      final m = RegExp(r'(\d+)\s*T(\d+)').firstMatch(g['bars'] as String);
      final n = m == null ? 0 : int.parse(m.group(1)!);
      final d = m == null ? 16 : int.parse(m.group(2)!);
      final a = kBarArea[d] ?? 201.0;
      final nArea = math.max(4, (asReq / a).ceil());
      final usableB = b - 2 * (cover + tie), usableT = t - 2 * (cover + tie);
      final nb = math.max(2, (usableB / maxSpacing).ceil() + 1);
      final nt = math.max(2, (usableT / maxSpacing).ceil() + 1);
      final nSpacing = 2 * nb + 2 * nt - 4;
      final governed = nSpacing >= nArea ? 'spacing' : 'area';
      rows.add({'section': g['section'], 'marks': (g['marks'] as List).join(', '),
        'asReq': asReq, 'dia': d, 'barsByArea': nArea, 'barsBySpacing': nSpacing,
        'governed': governed, 'final': n, 'asProv': g['asProv'],
        'util': g['util'], 'utilMark': g['utilMark']});
    }
    rows.sort((a, b) => (a['section'] as String).compareTo(b['section'] as String));
    File('/workspace/repo/docs/column_bars_table.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert(rows));
    print('section     marks              As req  T   byArea bySpacing governed final  AsProv  util');
    for (final r in rows) {
      print('${(r['section'] as String).padRight(11)} ${(r['marks'] as String).padRight(18)} '
          '${(r['asReq'] as double).toStringAsFixed(0).padLeft(6)}  T${r['dia']}  '
          '${r['barsByArea'].toString().padLeft(6)} ${r['barsBySpacing'].toString().padLeft(9)}  '
          '${(r['governed'] as String).padRight(8)} ${r['final'].toString().padLeft(5)}  '
          '${(r['asProv'] as double).toStringAsFixed(0).padLeft(6)}  ${(r['util'] as double).toStringAsFixed(2)} (${r['utilMark']})');
    }
    final over = rows.where((r) => (r['util'] as double) > 1.0).toList();
    print('over 1.0: ${over.map((r) => "${r['utilMark']} ${(r['util'] as double).toStringAsFixed(2)}").join(", ")}');
    print('governed by spacing: ${rows.where((r) => r['governed'] == 'spacing').length} of ${rows.length}');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
