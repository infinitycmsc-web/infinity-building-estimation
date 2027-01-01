import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('who runs continuously, from the geometry alone', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final chains = buildChains(rows, rep);
    print('members ${rows.length}, chains ${chains.length}');
    for (final c in chains.where((c) => c.rows.length > 1)) {
      print('  chain ${c.index}: ${c.rows.length} members ${c.rows}, length ${c.length.toStringAsFixed(2)}');
    }
    // columns strictly inside a member, and ends that meet a collinear neighbour at a column
    final byIndex = {for (final r in rows) r.index: r};
    final joinedAt = <int, List<String>>{};
    for (final c in chains.where((c) => c.rows.length > 1)) {
      for (final i in c.rows) {
        joinedAt.putIfAbsent(i, () => []).add('chain ${c.index}');
      }
    }
    var over = 0, joined = 0, simple = 0;
    final overList = <int>[];
    final joinedList = <int>[];
    final simpleList = <int>[];
    for (final r in rows) {
      final m = r.member;
      final ux = (m.x2 - m.x1) / m.length, uy = (m.y2 - m.y1) / m.length;
      final nx = -uy, ny = ux;
      var inside = 0;
      for (final col in rep.columns) {
        final px = col.cx - m.x1, py = col.cy - m.y1;
        final t = px * ux + py * uy;
        final perp = (px * nx + py * ny).abs();
        final halfPerp = (col.w * nx.abs() + col.h * ny.abs()) / 2;
        if (perp <= math.max(0.25, halfPerp + 0.10) && t > 0.30 && t < m.length - 0.30) inside++;
      }
      final inChain = (joinedAt[r.index] ?? const []).isNotEmpty;
      if (inside > 0) { over++; overList.add(r.index); }
      if (inChain) { joined++; joinedList.add(r.index); }
      if (inside == 0 && !inChain) { simple++; simpleList.add(r.index); }
    }
    String mk(List<int> l) => l.map((i) => 'B${i + 1}').join(' ');
    print('pass over an intermediate column: $over -> ${mk(overList)}');
    print('join a collinear neighbour at a shared column: $joined -> ${mk(joinedList)}');
    print('neither: $simple -> ${mk(simpleList)}');
    final contin = rows.where((r) => r.caseName.startsWith('continuous')).map((r) => r.index).toList();
    print('the sheet says continuous: ${contin.length} -> ${mk(contin)}');
    final named = [5, 33, 15, 12, 24, 42, 13, 21, 44, 41, 22];
    for (final i in named) {
      final r = byIndex[i];
      if (r == null) { print('B$i not a member'); continue; }
      final m = r.member;
      final ux = (m.x2 - m.x1) / m.length, uy = (m.y2 - m.y1) / m.length;
      final nx = -uy, ny = ux;
      var inside = 0;
      for (final col in rep.columns) {
        final px = col.cx - m.x1, py = col.cy - m.y1;
        final t = px * ux + py * uy;
        final perp = (px * nx + py * ny).abs();
        final halfPerp = (col.w * nx.abs() + col.h * ny.abs()) / 2;
        if (perp <= math.max(0.25, halfPerp + 0.10) && t > 0.30 && t < m.length - 0.30) inside++;
      }
      print('  B$i: sheet case ${r.caseName}, supports ${r.supportTs.length}, columns inside $inside, chain ${(joinedAt[i] ?? ["-"]).join(",")}, '
          'ends ${r.endsKind}, span ${r.length.toStringAsFixed(2)} at ${m.x1.toStringAsFixed(2)},${m.y1.toStringAsFixed(2)} -> ${m.x2.toStringAsFixed(2)},${m.y2.toStringAsFixed(2)}');
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
