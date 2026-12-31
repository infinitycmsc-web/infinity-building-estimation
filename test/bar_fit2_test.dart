import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('clear width, capacity and the width each member would need', () {
    print('CLEAR WIDTH (b - 2 cover - 2 links)');
    for (final w in [120.0, 150.0, 200.0, 250.0, 300.0]) {
      final row = <String>[];
      for (final cover in [25.0, 30.0, 40.0]) {
        for (final link in [6, 8]) {
          row.add('c${cover.round()}/L$link: ${beamClearWidth(w / 1000, cover: cover, linkDia: link).toStringAsFixed(0)}');
        }
      }
      print('  ${w.round()} mm  ${row.join("  ")}');
    }
    print('BARS PER LAYER, cover 40 / links 8');
    for (final w in [120.0, 150.0, 200.0, 250.0]) {
      print('  ${w.round()} mm  ' + [12, 16, 20, 25].map((d) =>
          'T$d:${barsInOneLayer(w / 1000, d)} (${asInOneLayer(w / 1000, d).toStringAsFixed(0)} mm2)').join('  '));
    }
    print('BARS PER LAYER, cover 25 / links 6');
    for (final w in [120.0, 150.0, 200.0, 250.0]) {
      print('  ${w.round()} mm  ' + [12, 16, 20, 25].map((d) =>
          'T$d:${barsInOneLayer(w / 1000, d, cover: 25, linkDia: 6)} (${asInOneLayer(w / 1000, d, cover: 25, linkDia: 6).toStringAsFixed(0)} mm2)').join('  '));
    }
    print('MAX DIAMETER leaving room for two bars: 120 mm -> T${maxBarDiaForWidth(0.12)}, '
        '150 -> T${maxBarDiaForWidth(0.15)}, 200 -> T${maxBarDiaForWidth(0.20)}, 250 -> T${maxBarDiaForWidth(0.25)}');
    print('MAX DIAMETER at cover 25 / links 6: 120 -> T${maxBarDiaForWidth(0.12, cover: 25, linkDia: 6)}, '
        '150 -> T${maxBarDiaForWidth(0.15, cover: 25, linkDia: 6)}');

    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final frame = designBeamsFromCases(rep, rows);
    final fit = beamBarFit(rep, rows, frame);
    var one = 0, two = 0, none = 0, none25 = 0;
    final needW = <double>[];
    final out = <Map<String, dynamic>>[];
    for (final f in fit) {
      final as = f.asBottom > f.asTop ? f.asBottom : f.asTop;
      final arr40 = barArrangement(as, f.width);
      final arr25 = barArrangement(as, f.width, cover: 25, linkDia: 6);
      final wNeeded = minWidthForSteel(as);
      if (arr40 == 'does not fit') {
        if (arr25 == 'does not fit') { none++; } else { two++; }
      } else { one++; }
      if (arr25 == 'does not fit') none25++;
      if (wNeeded > 0) needW.add(wNeeded);
      out.add({'mark': f.mark, 'width': f.width, 'h': f.h,
        'asBottom': f.asBottom, 'asTop': f.asTop,
        'oneLayer_40_8': arr40, 'oneLayer_25_6': arr25,
        'minWidth_40_8': wNeeded, 'sheet': '${f.designedBottom}/${f.designedTop}'});
      print('${f.mark} ${(f.width * 1000).round()}x${(f.h * 1000).round()} As ${as.toStringAsFixed(0)} mm2  '
          'cover40/links8: $arr40   cover25/links6: $arr25   needs ${wNeeded.toStringAsFixed(0)} mm wide for one layer at 40/8  (sheet ${f.designedBottom}/${f.designedTop})');
    }
    needW.sort();
    print('members ${fit.length}: one layer at 40/8 for $one, only two layers at 40/8 for $two, nothing at 40/8 for $none; '
        'nothing at 25/6 for $none25');
    print('width needed for one layer at 40/8: min ${needW.isEmpty ? "-" : needW.first.toStringAsFixed(0)} mm, '
        'median ${needW.isEmpty ? "-" : needW[needW.length ~/ 2].toStringAsFixed(0)} mm, max ${needW.isEmpty ? "-" : needW.last.toStringAsFixed(0)} mm');
    File('/workspace/repo/docs/bar_fit.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
  }, timeout: const Timeout(Duration(minutes: 6)));
}
