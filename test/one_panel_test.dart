import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('one panel, complete', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final set = panelsFromSlabLayers(rep);
    final p = set.panels.where((q) => q.analysable).reduce((a, b) => a.area >= b.area ? a : b);
    final a = analyseSlab(p, t: p.thickness);
    print('panel P${p.index} layer ${p.layer} t ${(p.thickness * 100).round()} cm  '
        '${p.width.toStringAsFixed(2)} x ${p.height.toStringAsFixed(2)} m  ratio ${p.ratio.toStringAsFixed(2)}  '
        'sides ${p.sides}  area ${p.area.toStringAsFixed(2)} m2');
    print('loads: own ${a.gOwn.toStringAsFixed(2)} + finishes ${a.gFin.toStringAsFixed(2)} + partitions ${a.gPart.toStringAsFixed(2)} '
        '+ live ${a.qLive.toStringAsFixed(2)}  ->  wu ${a.wu.toStringAsFixed(2)} kN/m2');
    print('two-way split: wx ${a.wx.toStringAsFixed(2)} wy ${a.wy.toStringAsFixed(2)}  (${a.method})');
    print('Mx+ ${a.mxPos.toStringAsFixed(2)}  Mx- ${a.mxNeg.toStringAsFixed(2)}  My+ ${a.myPos.toStringAsFixed(2)}  My- ${a.myNeg.toStringAsFixed(2)} kN.m/m');
    print('Vx ${a.vx.toStringAsFixed(2)}  Vy ${a.vy.toStringAsFixed(2)} kN/m');
    final d = p.thickness * 1000 - 20 - 6;
    for (final e in [['Mx+', a.mxPos], ['My+', a.myPos]]) {
      final as = steelForMoment(e[1] as double, d, 25, 350);
      final asMin = 0.0015 * 1000 * p.thickness * 1000;
      final req = as.isFinite ? (as < asMin ? asMin : as) : double.infinity;
      print('${e[0]}: M ${(e[1] as double).toStringAsFixed(2)}  As ${as.toStringAsFixed(0)} mm2/m  '
          'min ${asMin.toStringAsFixed(0)}  use ${req.toStringAsFixed(0)}');
      for (final dia in [10, 12, 16]) {
        final s = 3.14159 / 4 * dia * dia * 1000 / req;
        final buildable = (s / 25).floor() * 25.0;
        print('    T$dia: ${s.toStringAsFixed(0)} mm -> buildable ${buildable.round()} mm'
            '${buildable > 300 ? "  (over 300, not used)" : ""}');
      }
    }
    print('effective depth d = ${d.toStringAsFixed(0)} mm, span/d ${(p.shortSpan * 1000 / d).toStringAsFixed(1)}');
  });
}
