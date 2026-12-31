import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('plate solver against the closed form', () {
    for (final h in [0.5, 0.25, 0.125]) {
      final a = 4.0;
      final b = a;
      final f = solvePlate(a: a, b: b, h: h, q: 10.90);
      final cx = (f.nx ~/ 2) * f.h, cy = (f.ny ~/ 2) * f.h;
      final ref = navierSimplySupported(a: a, b: b, t: f.t, eMod: f.eMod, nu: f.nu, q: f.q, x: cx, y: cy);
      final mom = f.moments(f.nx ~/ 2, f.ny ~/ 2);
      final wFd = f.w[f.idx(f.nx ~/ 2, f.ny ~/ 2)];
      // ignore: avoid_print
      print('a=$a h=${f.h} D=${f.d.toStringAsFixed(1)} iters ${f.iterations} res ${f.residual.toStringAsExponential(2)}');
      // ignore: avoid_print
      print('  w  fd ${(wFd * 1000).toStringAsFixed(3)} mm  ref ${(ref[0] * 1000).toStringAsFixed(3)} mm  diff ${(100 * (wFd - ref[0]) / ref[0]).toStringAsFixed(2)} %');
      // ignore: avoid_print
      print('  Mx fd ${mom[0].toStringAsFixed(3)}  ref ${ref[1].toStringAsFixed(3)}  diff ${(100 * (mom[0] - ref[1]) / ref[1]).toStringAsFixed(2)} %');
      // ignore: avoid_print
      print('  My fd ${mom[1].toStringAsFixed(3)}  ref ${ref[2].toStringAsFixed(3)}  diff ${(100 * (mom[1] - ref[2]) / ref[2]).toStringAsFixed(2)} %');
    }
  });
}
