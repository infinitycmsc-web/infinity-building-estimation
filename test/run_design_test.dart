import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the continuous runs designed as continuous', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final frame = designBeamsFromCases(rep, rows);
    final chains = buildChains(rows, rep);
    final run = designRuns(rep, rows, frame, chains);
    print('members in a run: ${run.length} of ${frame.length} designed');
    var kgNew = 0.0, kgOld = 0.0, kgRunsOld = 0.0, kgRunsNew = 0.0;
    for (final m in run) { kgNew += m.kg; kgOld += m.kgBefore; kgRunsNew += m.kg; kgRunsOld += m.kgBefore; }
    final inRun = {for (final m in run) m.index};
    for (final g in frame) {
      if (inRun.contains(g.index)) continue;
      kgNew += kgOfF(g);
      kgOld += kgOfF(g);
    }
    print('steel in the runs ${(kgRunsOld / 1000).toStringAsFixed(2)} t -> ${(kgRunsNew / 1000).toStringAsFixed(2)} t');
    print('whole sheet ${(kgOld / 1000).toStringAsFixed(2)} t -> ${(kgNew / 1000).toStringAsFixed(2)} t');
    var grew = 0, shrank = 0, same = 0;
    final growList = <String>[];
    for (final m in run) {
      if (m.asTop > m.asTopBefore + 1) { grew++; growList.add('${m.mark} ${m.barsTopBefore}->${m.barsTop} (M- ${m.mNegStart.toStringAsFixed(0)}/${m.mNegEnd.toStringAsFixed(0)} kNm)'); }
      else if (m.kg < m.kgBefore - 0.05) { shrank++; } else { same++; }
    }
    print('top steel grows on $grew members, steel falls on $shrank, unchanged $same');
    print('top steel growth: ${growList.join(", ")}');
    for (final m in run) {
      print('${m.mark} chain ${m.chain} pos ${m.position + 1}/${m.runSpans} span ${m.span.toStringAsFixed(2)} w ${m.wLine.toStringAsFixed(1)}  '
          'M+ ${m.mPos.toStringAsFixed(1)} M- ${m.mNegStart.toStringAsFixed(1)}/${m.mNegEnd.toStringAsFixed(1)}  '
          'bot ${m.barsBottom} top ${m.barsTopBefore}->${m.barsTop}  kg ${m.kgBefore.toStringAsFixed(1)}->${m.kg.toStringAsFixed(1)}');
    }
    File('/workspace/repo/docs/runs.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert([
      for (final m in run)
        {'mark': m.mark, 'chain': m.chain, 'pos': m.position, 'spans': m.runSpans,
         'span': m.span, 'wLine': m.wLine, 'mPos': m.mPos, 'mNegStart': m.mNegStart,
         'mNegEnd': m.mNegEnd, 'asBottom': m.asBottom, 'asTop': m.asTop,
         'barsBottom': m.barsBottom, 'barsTopBefore': m.barsTopBefore, 'barsTop': m.barsTop,
         'kgBefore': m.kgBefore, 'kg': m.kg}
    ]));
  }, timeout: const Timeout(Duration(minutes: 6)));
}

double kgOfF(FrameBeam g) {
  double barKg(String bars) {
    final m = RegExp(r'(\d+)T(\d+)').firstMatch(bars);
    if (m == null) return 0;
    final n = int.parse(m.group(1)!), dia = int.parse(m.group(2)!);
    return n * (3.141592653589793 / 4 * dia * dia) * g.span * 7850 / 1e6;
  }
  final links = (g.span / (g.linkSpacing / 1000)).floor() + 1;
  final linkLen = 2 * ((g.width - 0.08) + (g.h - 0.08)) + 0.2;
  return barKg(g.barsBottom) + barKg(g.barsTop) +
      links * (3.141592653589793 / 4 * g.linkDia * g.linkDia) * linkLen * 7850 / 1e6;
}
