import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('beam design from the analysis', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final chains = buildChains(rows, rep);
    final cols = designColumnsFromFrames(rep, rows, chains: chains);
    final beams = designBeamsFromCases(rep, rows, chains: chains);
    print('settled rows ${rows.where((r) => r.settled).length} beams ${beams.length}');
    for (final b in beams) {
      print('M${b.index} ${b.caseName} L=${b.span.toStringAsFixed(2)} b=${(b.width * 1000).round()} h=${(b.h * 1000).round()} '
          'tw=${b.tributary.toStringAsFixed(2)} w=${b.wLine.toStringAsFixed(1)} '
          'M+=${b.mPos.toStringAsFixed(1)} M-=${b.mNeg.toStringAsFixed(1)} V=${b.shear.toStringAsFixed(1)} '
          'As+${b.asBottom.toStringAsFixed(0)} ${b.barsBottom} As-${b.asTop.toStringAsFixed(0)} ${b.barsTop} '
          'T${b.linkDia}@${b.linkSpacing.round()} v=${b.vApplied.toStringAsFixed(2)} ok=${b.ok}');
    }
    print('--- not designed ---');
    for (final r in rows.where((r) => !r.settled)) {
      print('M${r.index} (${r.member.x1.toStringAsFixed(2)},${r.member.y1.toStringAsFixed(2)})->(${r.member.x2.toStringAsFixed(2)},${r.member.y2.toStringAsFixed(2)}) ${r.reason}');
    }
    // agreement check: a column's moment is the sum of the beam support
    // moments at it, member by member, on the printed marks
    print('--- column vs beam ---');
    var worst = 0.0;
    var checked = 0;
    for (final c in cols.where((c) => c.settled && c.mx > 0)) {
      var sum = 0.0;
      for (final k in c.momentMembers) {
        final b = beams.firstWhere((b) => b.index == k, orElse: () => beams.first);
        if (b.index != k) continue;
        sum += b.mNeg;
      }
      checked++;
      final share = c.stiffnessRatio <= 0 ? 0.0 : c.stiffnessRatio / (1 + c.stiffnessRatio);
      final d = (sum * share - c.mx).abs();
      if (d > worst) worst = d;
      if (d > 0.05) print('  C${c.index} mx=${c.mx.toStringAsFixed(2)} beams ${c.momentMembers} sum=${sum.toStringAsFixed(2)} share=${share.toStringAsFixed(3)}');
    }
    print('$checked columns with a moment, largest gap ${worst.toStringAsFixed(3)} kN.m');
    print('continuous members with a support moment: ${beams.where((b) => b.mNeg > 0).map((b) => b.index).toList()}');
  });
}
