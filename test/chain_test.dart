import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('chains', () async {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final chains = buildChains(rows, rep);
    final cont = chains.where((c) => c.continuous).toList();
    // ignore: avoid_print
    print('members ${rows.length} chains ${chains.length} continuous ${cont.length} '
        'longest ${cont.isEmpty ? 0 : cont.map((c) => c.rows.length).reduce((a, b) => a > b ? a : b)} spans');
    for (final c in cont.take(6)) {
      // ignore: avoid_print
      print('  chain ${c.index}: members ${c.rows} spans ${c.rows.length} length ${c.length.toStringAsFixed(2)} m');
    }
  });
}
