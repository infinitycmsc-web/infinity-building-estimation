import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('column check: pure axial, pure moment, combined, slender', () {
    const b = 300.0, h = 500.0, as = 1200.0;
    final axialOnly = checkColumnSection(nAxial: 1000, mx: 0, my: 0, b: b, h: h, as: as, l0: 3.0);
    print('pure axial: Ncap ${axialOnly.nCap.toStringAsFixed(0)} kN  util ${axialOnly.utilAxial.toStringAsFixed(3)}  '
        'biax ${axialOnly.utilBiax.toStringAsFixed(3)}  lambda ${axialOnly.lambda.toStringAsFixed(1)}');
    final momentOnly = checkColumnSection(nAxial: 0, mx: 50, my: 0, b: b, h: h, as: as, l0: 3.0);
    print('pure Mx 50: McapX ${momentOnly.mCapX.toStringAsFixed(1)} kN.m  util ${momentOnly.utilBiax.toStringAsFixed(3)}');
    final both = checkColumnSection(nAxial: 1000, mx: 50, my: 20, b: b, h: h, as: as, l0: 3.0);
    print('combined: N/Ncap ${both.utilAxial.toStringAsFixed(3)} + Mx ${(50 / both.mCapX).toStringAsFixed(3)} '
        '+ My ${(20 / both.mCapY).toStringAsFixed(3)} = ${both.utilBiax.toStringAsFixed(3)}  passes ${both.passes}');
    final tall = checkColumnSection(nAxial: 1000, mx: 50, my: 20, b: b, h: h, as: as, l0: 8.0);
    print('slender: lambda ${tall.lambda.toStringAsFixed(1)}  Ncr ${tall.nCr.toStringAsFixed(0)} kN  '
        'delta ${tall.delta.toStringAsFixed(3)}  Mx magnified ${tall.mx.toStringAsFixed(1)}  util ${tall.utilBiax.toStringAsFixed(3)}');
    expect(axialOnly.utilBiax, closeTo(1000 / axialOnly.nCap, 1e-9));
    expect(momentOnly.utilBiax, closeTo(50 / momentOnly.mCapX, 1e-9));
    expect(both.utilBiax, closeTo(1000 / both.nCap + 50 / both.mCapX + 20 / both.mCapY, 1e-9));
    expect(tall.delta, greaterThan(1.0));
    expect(tall.utilBiax, greaterThan(both.utilBiax));
  });
}
