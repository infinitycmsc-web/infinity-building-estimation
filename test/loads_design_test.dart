import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('design from the loads', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final chains = buildChains(rows, rep);
    final d = designFromLoads(rep, rows, chains);
    print('members designed: ${d.length}');
    var kg = 0.0;
    for (final x in d) { kg += x.kg; }
    print('steel ${(kg / 1000).toStringAsFixed(2)} t');
    for (final x in d.take(12)) {
      print('${x.mark} span ${x.span.toStringAsFixed(2)} tw ${x.tributary.toStringAsFixed(2)} w ${x.w.toStringAsFixed(1)} '
          'M+ ${x.mSag.toStringAsFixed(1)} M- ${x.mHogStart.toStringAsFixed(1)}/${x.mHogEnd.toStringAsFixed(1)} V ${x.vMax.toStringAsFixed(1)} '
          'hReq ${(x.hReq * 1000).round()} hFin ${(x.hFinal * 1000).round()} bot ${x.barsBottom} top ${x.barsTop}');
    }
    File('/workspace/repo/docs/loads_design.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert([
      for (final x in d)
        {'mark': x.mark, 'span': x.span, 'tributary': x.tributary, 'w': x.w, 'wSlab': x.wSlab,
         'wSelf': x.wSelf, 'mSag': x.mSag, 'mHogStart': x.mHogStart, 'mHogEnd': x.mHogEnd,
         'vMax': x.vMax, 'hGiven': x.hGiven, 'dReq': x.dReq, 'hReq': x.hReq, 'hFinal': x.hFinal,
         'asBottom': x.asBottom, 'asTop': x.asTop, 'barsBottom': x.barsBottom, 'barsTop': x.barsTop,
         'barsBottomGiven': x.barsBottomGiven, 'barsTopGiven': x.barsTopGiven, 'kg': x.kg,
         'pointLoads': x.pointLoads, 'note': x.note}
    ]));
  }, timeout: const Timeout(Duration(minutes: 6)));
}
