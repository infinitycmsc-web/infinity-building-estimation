import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';
import 'package:infinity_estimation/plan_inputs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('dump all five', () async {
    final f = File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf');
    if (!f.existsSync()) { markTestSkipped('no fixture'); return; }
    final out = Directory('/tmp/parse_all');
    if (!out.existsSync()) out.createSync(recursive: true);
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    final old = jsonDecode(File('/tmp/w2/raft_columns.json').readAsStringSync()) as Map<String, dynamic>;
    final raft = (old['raft'] as Map).cast<String, dynamic>();
    final files = planInputs(rep, raft: raft, floors: 10);
    for (final e in files.entries) {
      File('/tmp/parse_all/${e.key}').writeAsStringSync(e.value);
    }
    print('columns ${rep.columns.length} blocks ${rep.blocks}');
    final rc = jsonDecode(files['raft_columns.json']!) as Map<String, dynamic>;
    final cols = (rc['columns'] as List).cast<Map<String, dynamic>>();
    print('raft columns ${cols.length}');
    print('C1 ${cols.first['cx']} ${cols.first['cy']}  C29 ${cols[28]['cx']} ${cols[28]['cy']}  C30 ${cols[29]['cx']} ${cols[29]['cy']}');
    print('dumped to /tmp/parse_all');
  });
}
