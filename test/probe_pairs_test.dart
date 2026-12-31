import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('probe model', () async {
    final f = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final model = buildBeamMembers(rep);
    print('lines ${model.lines} directions ${model.directions} strays ${model.strayLines.length} ${model.strayLines}');
    print('runs ${model.runs} pairs ${model.pairs} singles ${model.singles} members ${model.members.length} bridged ${model.bridged}');
    for (final b in model.bridgeNotes) { print('BRIDGE $b'); }
    for (final ln in model.strayLines) {
      final b = rep.beams[ln - 1];
      final a = math.atan2(b.y2 - b.y1, b.x2 - b.x1) * 180 / math.pi;
      final L = math.sqrt(math.pow(b.x2 - b.x1, 2) + math.pow(b.y2 - b.y1, 2));
      print('STRAY line $ln (${b.x1.toStringAsFixed(2)},${b.y1.toStringAsFixed(2)})-(${b.x2.toStringAsFixed(2)},${b.y2.toStringAsFixed(2)}) len ${L.toStringAsFixed(2)} ang ${a.toStringAsFixed(1)}');
    }
    final rows = assignBeamCases(rep);
    final counts = <String, int>{};
    final kinds = <String, int>{};
    for (final r in rows) {
      final c = !r.settled ? 'open' : (r.supportKinds.contains('beam') ? 'onbeam' : r.caseName);
      counts[c] = (counts[c] ?? 0) + 1;
      kinds[r.endsKind] = (kinds[r.endsKind] ?? 0) + 1;
    }
    print('CASES $counts');
    print('ENDKINDS $kinds');
    for (final r in rows) {
      final m = r.member;
      final ang = math.atan2(m.y2 - m.y1, m.x2 - m.x1) * 180 / math.pi;
      print('M${r.index} len ${r.length.toStringAsFixed(2)} w ${m.width.toStringAsFixed(2)} '
          'ang ${ang.toStringAsFixed(1)} sup ${r.supportTs.map((t) => t.toStringAsFixed(1)).join(",")} '
          '${r.endsKind} ${r.caseName} | ${r.reason}');
    }
  });
}
