import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('one mark per beam type, each with its own bars and spacing', () {
    final specs = [
      const BeamBbsSpec('B1', 16, 3, 12, 2, 0.125, 6.0),
      const BeamBbsSpec('B2', 20, 4, 16, 2, 0.200, 4.5),
      const BeamBbsSpec('B3', 16, 2, 12, 2, 0.300, 3.0),
    ];
    final bbs = buildBbs(
      code: kEcp, solidSlab: true, length: 6.0, width: 4.0, floors: 1, columns: 4,
      nxStations: 3, nyStations: 4, footL: 1.8, footW: 1.8, footH: 0.4,
      colB: 0.3, colD: 0.5, storyH: 3.0, slabT: 0.14, beamB: 0.25, beamH: 0.6,
      beamStirrupSpacing: 0.20, beamSpecs: specs,
    );
    for (final s in specs) {
      final bot = bbs.rows.firstWhere((r) => r.mark == '${s.mark}-01');
      final top = bbs.rows.firstWhere((r) => r.mark == '${s.mark}-02');
      final st = bbs.rows.firstWhere((r) => r.mark == '${s.mark}-03');
      print('${s.mark}: bottom ${s.bottomCount}T${s.bottomDia}  top ${s.topCount}T${s.topDia}  '
          'stirrups ${st.count} at ${(s.stirrupSpacing * 1000).round()} mm over ${s.lengthM} m');
      expect(bot.dia, s.bottomDia);
      expect(bot.count, s.bottomCount);
      expect(top.dia, s.topDia);
      expect(st.count, (s.lengthM / s.stirrupSpacing).floor() + 1);
    }
    expect(bbs.rows.where((r) => r.mark.startsWith('B') && r.mark.endsWith('-01')).length, 3);
    expect(bbs.rows.where((r) => r.mark == 'B1-03').length, 1);
  });
}
