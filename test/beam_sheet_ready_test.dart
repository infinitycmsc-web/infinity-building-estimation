import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the beam rows, with the width folded in', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final frame = designBeamsFromCases(rep, rows);
    final out = beamSheetRows(rep, rows, frame);
    final before = jsonDecode(File('/workspace/repo/docs/beam_sheet.json').readAsStringSync()) as List;
    final old = {for (final r in before) r['i']: r};
    var changed = 0, pending = 0;
    var kg = 0.0, kgOld = 0.0;
    for (final r in out) {
      kg += (r['kg'] as num).toDouble();
      kgOld += ((old[r['i']]?['kg'] ?? 0) as num).toDouble();
      if (r['widthPending'] == true) pending++;
      final o = old[r['i']];
      if (o == null || o['bot'] != r['bot'] || o['top'] != r['top'] || (o['kg'] as num).toDouble() != (r['kg'] as num).toDouble()) {
        changed++;
        print('B${(r['i'] as int) + 1} ${(r['wDrawn'] as num) * 1000} mm: ${o?['bot']}/${o?['top']} ${o?['kg']} kg -> ${r['bot']}/${r['top']} ${r['kg']} kg  ${r['note']}');
      }
    }
    print('rows ${out.length}: changed $changed, still pending the width answer $pending');
    print('steel ${(kgOld / 1000).toStringAsFixed(2)} t -> ${(kg / 1000).toStringAsFixed(2)} t');
    File('/workspace/repo/docs/beam_sheet_ready.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
  }, timeout: const Timeout(Duration(minutes: 6)));
}
