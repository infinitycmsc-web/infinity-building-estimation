import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';
import 'package:infinity_estimation/plan_inputs.dart';

/// Parse a DXF named by PLAN_DXF and write the chain's files to PLAN_DUMP_OUT.
/// Same calls as parser_dump_test.dart; the path comes from the environment so
/// a derived drawing can be run through the app's own reader unchanged.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('dump parse from env', () async {
    final path = Platform.environment['PLAN_DXF'] ?? '';
    final outDir = Platform.environment['PLAN_DUMP_OUT'] ?? '';
    if (path.isEmpty || outDir.isEmpty) { markTestSkipped('PLAN_DXF not set'); return; }
    final f = File(path);
    if (!f.existsSync()) { markTestSkipped('no file'); return; }
    final out = Directory(outDir);
    if (!out.existsSync()) out.createSync(recursive: true);
    final rep = analyseDxf(latin1.decode(f.readAsBytesSync()));
    File('$outDir/plan_geometry.json').writeAsStringSync(planGeometryJson(rep));
    File('$outDir/continuity_list.json').writeAsStringSync(continuityListJson(rep));
    File('$outDir/loads_design.json').writeAsStringSync(loadsDesignJson(rep));
    print('BEAMS ${rep.beams.length} COLUMNS ${rep.columns.length} SLABS ${rep.slabs.length} BLOCKS ${rep.blocks}');
    print('dumped to $outDir');
  });
}
