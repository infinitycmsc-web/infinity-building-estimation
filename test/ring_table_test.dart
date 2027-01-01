import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

double asOf(String bars) {
  final m = RegExp(r'(\d+)T(\d+)').firstMatch(bars);
  if (m == null) return 0;
  final n = int.parse(m.group(1)!), d = int.parse(m.group(2)!);
  return n * 3.141592653589793 / 4 * d * d;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the ring members: demand, steel, minimum', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final frame = designBeamsFromCases(rep, rows);
    final chains = buildChains(rows, rep);
    final run = designRuns(rep, rows, frame, chains);
    final byIndex = {for (final g in frame) g.index: g};
    final runByIndex = {for (final m in run) m.index: m};
    final members = buildBeamMembers(rep).members;
    final named = [5, 33, 15, 12, 24, 42, 13, 21, 44, 41, 22];
    print('mark span  w   M+   As+req | bot given As | M-  As-req | top given As | As-min | on minimum');
    final out = <Map<String, dynamic>>[];
    for (final i in named) {
      final r = rows.firstWhere((q) => q.index == i);
      final g = byIndex[i];
      final rm = runByIndex[i];
      final span = r.member.length;
      final w = g?.wLine ?? (10.90 * tributaryWidth(members, r.member));
      final double mPos, mNeg;
      if (rm != null) {
        mPos = rm.mPos;
        mNeg = rm.mNegStart > rm.mNegEnd ? rm.mNegStart : rm.mNegEnd;
      } else {
        // no case of its own: the moment a span of this length would carry
        mPos = w * span * span / 14;
        mNeg = w * span * span / 10;
      }
      final d = (g?.h ?? 0.40) * 1000 - 40 - 8 - 8;
      final b = (g?.width ?? 0.25) * 1000;
      final asReqP = steelForMoment(mPos, d, 25, 350, b: b);
      final asReqN = steelForMoment(mNeg, d, 25, 350, b: b);
      final asMin = 0.0025 * b * (g?.h ?? 0.40) * 1000;
      final bot = rm?.barsBottom ?? g?.barsBottom ?? '-';
      final top = rm?.barsTop ?? g?.barsTop ?? '-';
      final botAs = asOf(bot), topAs = asOf(top);
      print('B$i ${span.toStringAsFixed(2)} ${w.toStringAsFixed(1)}  '
          '${mPos.toStringAsFixed(1)} ${asReqP.isFinite ? asReqP.toStringAsFixed(0) : "inf"} | '
          '${g == null ? "no design" : bot} ${botAs.toStringAsFixed(0)} | '
          '${mNeg.toStringAsFixed(1)} ${asReqN.isFinite ? asReqN.toStringAsFixed(0) : "inf"} | '
          '${top} ${topAs.toStringAsFixed(0)} | ${asMin.toStringAsFixed(0)} | '
          '${g == null ? "none" : (botAs <= asMin + 1 ? "bottom on minimum" : "bottom on demand")}'
          '${g == null ? "" : (topAs <= asMin + 1 ? ", top on minimum" : ", top on demand")}');
      out.add({'mark': 'B$i', 'span': span, 'w': w, 'mPos': mPos, 'mNeg': mNeg,
        'asReqPos': asReqP, 'asReqNeg': asReqN, 'bottom': bot, 'top': top,
        'asBottom': botAs, 'asTop': topAs, 'asMin': asMin, 'designed': g != null,
        'chain': rm?.chain, 'pos': rm?.position, 'runSpans': rm?.runSpans});
    }
    // how the whole sheet sits against the minimum
    var botMin = 0, botDemand = 0, topMin = 0, topDemand = 0, topBelowMin = 0;
    for (final g in frame) {
      final asMin = 0.0025 * g.width * 1000 * g.h * 1000;
      final rm = runByIndex[g.index];
      final bot = asOf(rm?.barsBottom ?? g.barsBottom);
      final top = asOf(rm?.barsTop ?? g.barsTop);
      if (bot <= asMin + 1) { botMin++; } else { botDemand++; }
      if (top <= asMin + 1) { topMin++; } else { topDemand++; }
      if (top < asMin - 1) topBelowMin++;
    }
    print('all 40: bottom on minimum $botMin, on demand $botDemand; top on minimum $topMin, on demand $topDemand, top BELOW the minimum $topBelowMin');
    print('minimum used: 0.25 per cent of b x h. 250x400 -> ${(0.0025 * 250 * 400).toStringAsFixed(0)} mm2; '
        '2T12 = ${(2 * 3.141592653589793 / 4 * 144).toStringAsFixed(0)} mm2');
    File('/workspace/repo/docs/ring_table.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
  }, timeout: const Timeout(Duration(minutes: 6)));
}
