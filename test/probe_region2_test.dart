import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('region 2 end to end', () {
    final f = solvePlate(a: 6.10, b: 1.90, h: 0.5, q: 10.90);
    final d = demandMap(f);
    var peak = 0.0; var pi = 0, pj = 0;
    for (var j = 0; j <= f.ny; j++) {
      for (var i = 0; i <= f.nx; i++) {
        final k = f.idx(i, j);
        final m = d.mx[k].abs() > d.my[k].abs() ? d.mx[k].abs() : d.my[k].abs();
        if (m > peak) { peak = m; pi = i; pj = j; }
      }
    }
    final c = f.idx(f.nx ~/ 2, f.ny ~/ 2);
    final sh = f.shear(1, f.ny ~/ 2);
    // ignore: avoid_print
    print('mesh nx ${f.nx} ny ${f.ny} h ${f.h.toStringAsFixed(3)} iters ${f.iterations}');
    // ignore: avoid_print
    print('centre Mx ${d.mx[c].toStringAsFixed(2)} My ${d.my[c].toStringAsFixed(2)} peak ${peak.toStringAsFixed(2)} at ($pi,$pj)');
    // ignore: avoid_print
    print('shear at first interior node ${sh[0].toStringAsFixed(2)} kN/m (strip qL/2 = ${(10.90 * 1.90 / 2).toStringAsFixed(2)})');
    // ignore: avoid_print
    print('base carries ${d.mCapBase.toStringAsFixed(2)}, extra nodes ${d.zonesNeedingExtra} of ${d.mx.length}, peak extra ${d.peakExtra.toStringAsFixed(0)} -> ${extraBarChoice(d.peakExtra)}');
    // ignore: avoid_print
    print('asReq at centre ${d.asReqX[c].toStringAsFixed(0)} mm2/m');
  });
}
