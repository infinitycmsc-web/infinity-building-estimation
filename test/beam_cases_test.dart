import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('beam members and cases', () async {
    final f = File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf');
    if (!f.existsSync()) { markTestSkipped('no fixture'); return; }
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final rows = assignBeamCases(rep);
    final counts = <String, int>{};
    final kinds = <String, int>{};
    for (final r in rows) {
      counts[r.caseName] = (counts[r.caseName] ?? 0) + 1;
      kinds[r.endsKind] = (kinds[r.endsKind] ?? 0) + 1;
    }
    print('members ${rows.length} CASES $counts');
    print('END KINDS $kinds');
    final buf = StringBuffer('member,length_m,segments,supports,ends,spans_m,cant_start_m,cant_end_m,case,reason\n');
    for (final r in rows) {
      buf.writeln('M${r.index},${r.length.toStringAsFixed(2)},${r.member.segments},${r.supportTs.length},'
          '${r.endsKind},"${r.spans.map((v) => v.toStringAsFixed(2)).join("+")}",'
          '${r.overhangStart.toStringAsFixed(2)},${r.overhangEnd.toStringAsFixed(2)},'
          '${r.caseName},"${r.reason}"');
    }
    File('/tmp/beam-cases.csv').writeAsStringSync(buf.toString());
    for (final r in rows.where((r) => !r.settled)) {
      print('OPEN M${r.index} len ${r.length.toStringAsFixed(2)} ${r.reason}');
    }
  });
}
