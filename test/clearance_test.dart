import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('beam depths against the floor to floor', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final frame = designBeamsFromCases(rep, rows);
    final depths = [for (final f in frame) f.h];
    final deep = depths.reduce((a, b) => a > b ? a : b);
    final shallow = depths.reduce((a, b) => a < b ? a : b);
    print('depths: ${shallow.toStringAsFixed(2)} to ${deep.toStringAsFixed(2)} m over ${depths.length} members');
    for (final ftf in [2.80, 3.00, 3.20]) {
      final c = beamClearance(depths, ftf);
      final bad = c.where((x) => !x.ok).length;
      print('floor to floor ${ftf.toStringAsFixed(2)}: clear ${(ftf - deep).toStringAsFixed(2)} to '
          '${(ftf - shallow).toStringAsFixed(2)} m, $bad members under 2.20 m clear, '
          'deepest beam that keeps 2.20 m is ${(maxBeamDepth(ftf) * 1000).round()} mm');
    }
    // the 120 case, where B6 goes to 450
    final f40 = designBeamsInWidth(rep, rows, frame);
    final b6 = f40.firstWhere((b) => b.mark == 'B6');
    print('120 case: B6 at ${(b6.h * 1000).round()} mm deep, clear '
        '${(3.00 - b6.h).toStringAsFixed(2)} m at 3.00 floor to floor');
    final worst = f40.map((b) => b.h).reduce((a, b) => a > b ? a : b);
    print('120 case deepest ${(worst * 1000).round()} mm');
    File('/workspace/repo/docs/clearance.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert({
      'depths_mm': [for (final d in depths) (d * 1000).round()],
      'deepest_mm': (deep * 1000).round(),
      'table': [
        for (final ftf in [2.80, 3.00, 3.20])
          {'floor_to_floor': ftf, 'clear_at_deepest': double.parse((ftf - deep).toStringAsFixed(2)),
           'max_depth_for_2200': (maxBeamDepth(ftf) * 1000).round()}
      ],
      'b6_at_120_mm': {'depth_mm': (b6.h * 1000).round(), 'clear_at_3000': double.parse((3.0 - b6.h).toStringAsFixed(2))}
    }));
  }, timeout: const Timeout(Duration(minutes: 6)));
}
