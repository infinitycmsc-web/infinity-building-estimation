import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('his 26 beams: designs, specs and steel', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final frame = designBeamsFromCases(rep, rows);
    print('cases ${rows.length}, designed members ${frame.length}');
    double barKg(String bars, double lengthM) {
      final m = RegExp(r'(\d+)T(\d+)').firstMatch(bars);
      if (m == null) return 0;
      final n = int.parse(m.group(1)!), dia = int.parse(m.group(2)!);
      final area = 3.141592653589793 / 4 * dia * dia; // mm2
      return n * area * lengthM * 7850 / 1e6;
    }
    var total = 0.0;
    final out = <Map<String, dynamic>>[];
    for (final f in frame) {
      final bot = barKg(f.barsBottom, f.span);
      final top = barKg(f.barsTop, f.span);
      final links = (f.span / (f.linkSpacing / 1000)).floor() + 1;
      final linkLen = 2 * ((f.width - 0.08) + (f.h - 0.08)) + 0.2;
      final linkKg = links * (3.141592653589793 / 4 * f.linkDia * f.linkDia) * linkLen * 7850 / 1e6;
      final kg = bot + top + linkKg;
      total += kg;
      out.add({'i': f.index, 'case': f.caseName, 'span': double.parse(f.span.toStringAsFixed(2)),
        'w': f.width, 'h': f.h, 'bot': f.barsBottom, 'top': f.barsTop,
        'linkDia': f.linkDia, 'linkSpacing': f.linkSpacing, 'links': links,
        'vApplied': double.parse(f.vApplied.toStringAsFixed(3)),
        'vConcrete': double.parse(f.vConcrete.toStringAsFixed(3)), 'kg': double.parse(kg.toStringAsFixed(1)),
        'ok': f.ok, 'note': f.note});
      print('B${f.index + 1} ${f.caseName} span ${f.span.toStringAsFixed(2)} ${(f.width * 1000).round()}x${(f.h * 1000).round()}  '
          'bot ${f.barsBottom} top ${f.barsTop}  links T${f.linkDia}@${f.linkSpacing.round()} (${links})  '
          'v ${f.vApplied.toStringAsFixed(3)} vs vc ${f.vConcrete.toStringAsFixed(3)}  ${kg.toStringAsFixed(0)} kg');
    }
    print('beams ${frame.length}, steel ${(total / 1000).toStringAsFixed(2)} t');
    File('/workspace/repo/docs/beam_sheet.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
  }, timeout: const Timeout(Duration(minutes: 6)));
}
