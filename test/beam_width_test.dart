import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('designing each beam at the width the file draws', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final old = designBeamsFromCases(rep, rows);
    final neu = designBeamsFromCases(rep, rows,
        widthOf: (m) => beamDrawnWidth(rep, m, 0.25).width);
    double barKg(String bars, double lengthM) {
      final m = RegExp(r'(\d+)T(\d+)').firstMatch(bars);
      if (m == null) return 0;
      final n = int.parse(m.group(1)!), dia = int.parse(m.group(2)!);
      final area = 3.141592653589793 / 4 * dia * dia;
      return n * area * lengthM * 7850 / 1e6;
    }
    double kgOf(FrameBeam f) {
      final bot = barKg(f.barsBottom, f.span), top = barKg(f.barsTop, f.span);
      final links = (f.span / (f.linkSpacing / 1000)).floor() + 1;
      final linkLen = 2 * ((f.width - 0.08) + (f.h - 0.08)) + 0.2;
      final linkKg = links * (3.141592653589793 / 4 * f.linkDia * f.linkDia) * linkLen * 7850 / 1e6;
      return bot + top + linkKg;
    }
    var to = 0.0, tn = 0.0;
    var changed = 0, deeper = 0, closerLinks = 0, barsChanged = 0;
    var worstV = 0.0, worstMark = '';
    final out = <Map<String, dynamic>>[];
    final oldByIndex = {for (final f in old) f.index: f};
    for (final f in neu) {
      final o = oldByIndex[f.index]!;
      to += kgOf(o);
      tn += kgOf(f);
      final mark = 'B${f.index + 1}';
      if ((f.h - o.h).abs() > 1e-9) deeper++;
      if (f.linkSpacing < o.linkSpacing - 1e-9) closerLinks++;
      if (f.barsBottom != o.barsBottom || f.barsTop != o.barsTop) barsChanged++;
      if (kgOf(f) > kgOf(o) + 0.05) changed++;
      if (f.vApplied > worstV) { worstV = f.vApplied; worstMark = mark; }
      out.add({'i': f.index, 'case': f.caseName, 'span': double.parse(f.span.toStringAsFixed(2)),
        'w': f.width, 'h': f.h, 'bot': f.barsBottom, 'top': f.barsTop,
        'linkDia': f.linkDia, 'linkSpacing': f.linkSpacing,
        'links': (f.span / (f.linkSpacing / 1000)).floor() + 1,
        'vApplied': double.parse(f.vApplied.toStringAsFixed(3)),
        'vConcrete': double.parse(f.vConcrete.toStringAsFixed(3)),
        'kg': double.parse(kgOf(f).toStringAsFixed(1)), 'ok': f.ok, 'note': f.note});
      if ((f.h - o.h).abs() > 1e-9 || f.linkSpacing != o.linkSpacing || f.barsBottom != o.barsBottom || f.barsTop != o.barsTop) {
        print('$mark  ${(o.width * 1000).round()}x${(o.h * 1000).round()} -> ${(f.width * 1000).round()}x${(f.h * 1000).round()}  '
            'bot ${o.barsBottom} -> ${f.barsBottom}  top ${o.barsTop} -> ${f.barsTop}  '
            'links T${o.linkDia}@${o.linkSpacing.round()} -> T${f.linkDia}@${f.linkSpacing.round()}  '
            'v ${o.vApplied.toStringAsFixed(3)} -> ${f.vApplied.toStringAsFixed(3)}  kg ${kgOf(o).toStringAsFixed(0)} -> ${kgOf(f).toStringAsFixed(0)}');
      }
    }
    print('members ${neu.length}: deeper $deeper, closer links $closerLinks, bars changed $barsChanged, heavier $changed');
    print('steel at 250 everywhere ${(to / 1000).toStringAsFixed(2)} t; at the drawn width ${(tn / 1000).toStringAsFixed(2)} t');
    print('worst v at the drawn width $worstMark ${worstV.toStringAsFixed(3)} against vc ${neu.first.vConcrete.toStringAsFixed(3)}');
    print('all ok ${neu.every((f) => f.ok)}');
    File('/tmp/beam_sheet_new.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
  }, timeout: const Timeout(Duration(minutes: 6)));
}
