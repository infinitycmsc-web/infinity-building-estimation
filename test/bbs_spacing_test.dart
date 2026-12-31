import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('the stirrup rows follow the spacing that was designed', () {
    const code = kEcp;
    final tight = buildBbs(
      code: code, solidSlab: true, length: 6.0, width: 4.0, floors: 1, columns: 4,
      nxStations: 3, nyStations: 4, footL: 1.8, footW: 1.8, footH: 0.4,
      colB: 0.3, colD: 0.5, storyH: 3.0, slabT: 0.14, beamB: 0.25, beamH: 0.6,
      beamStirrupSpacing: 0.125,
    );
    final loose = buildBbs(
      code: code, solidSlab: true, length: 6.0, width: 4.0, floors: 1, columns: 4,
      nxStations: 3, nyStations: 4, footL: 1.8, footW: 1.8, footH: 0.4,
      colB: 0.3, colD: 0.5, storyH: 3.0, slabT: 0.14, beamB: 0.25, beamH: 0.6,
      beamStirrupSpacing: 0.30,
    );
    int countOf(Bbs b, String mark) => b.rows.firstWhere((r) => r.mark == mark).count;
    print('length 6 m at 125 mm: ${countOf(tight, "B1-03")} stirrups');
    print('length 6 m at 300 mm: ${countOf(loose, "B1-03")} stirrups');
    expect(countOf(tight, 'B1-03'), 49);
    expect(countOf(loose, 'B1-03'), 21);
    expect(countOf(tight, 'B1-03'), greaterThan(countOf(loose, 'B1-03')));
  });
}
