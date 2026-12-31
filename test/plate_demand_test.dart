import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('demand map on test panels', () {
    for (final dims in [[4.0, 4.0], [6.0, 4.0], [7.0, 5.0]]) {
      final f = solvePlate(a: dims[0], b: dims[1], h: 0.5, q: 10.90);
      final d = demandMap(f);
      final ci = f.nx ~/ 2, cj = f.ny ~/ 2;
      // ignore: avoid_print
      print('panel ${dims[0]}x${dims[1]} h=${f.h}: base mesh ${d.baseDia}@${d.baseSpacing.toStringAsFixed(0)} '
          '= ${d.asBase.toStringAsFixed(0)} mm2/m, d=${d.dEff.toStringAsFixed(0)} mm, carries ${d.mCapBase.toStringAsFixed(2)} kNm/m');
      // ignore: avoid_print
      print('   centre Mx ${d.mx[f.idx(ci, cj)].toStringAsFixed(2)} My ${d.my[f.idx(ci, cj)].toStringAsFixed(2)} '
          'needs ${d.asReqX[f.idx(ci, cj)].toStringAsFixed(0)} mm2/m, extra ${d.extraX[f.idx(ci, cj)].toStringAsFixed(0)}');
      // ignore: avoid_print
      print('   nodes needing extra ${d.zonesNeedingExtra} of ${d.mx.length}, peak extra ${d.peakExtra.toStringAsFixed(0)} mm2/m');
      // report the extra as a bar schedule over the peak zones
      var peak = 0.0;
      for (final v in d.extraX) { if (v > peak) peak = v; }
      if (peak > 0) {
        final bars = extraBarChoice(peak);
        // ignore: avoid_print
        print('   extra steel over the peak zone: $bars');
      }
    }
  });
}
