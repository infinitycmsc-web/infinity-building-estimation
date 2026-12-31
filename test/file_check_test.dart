import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('file check on every file we hold', () async {
    final files = {
      'plan3 (his real plan)': '/workspace/fixtures/plan3-33487b67-d51fa36d.dxf',
      'structural (1) (stripped copy)': '/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf',
      'plan-details (detailing sheets)': '/downloads/plan-details-a8aac82b.dxf',
      'plan-slabs (slab sheets)': '/downloads/plan-slabs-e9820fc3.dxf',
    };
    for (final e in files.entries) {
      final rep = analyseDxf(latin1.decode(File(e.value).readAsBytesSync()));
      final r = inspectDxf(rep);
      // ignore: avoid_print
      print('${e.key}: ${r.verdict.toUpperCase()} | drawings ${r.drawings.length} withPlan ${r.planDrawings} '
          '| cols ${rep.columns.length} beams ${rep.beams.length} slabs ${rep.slabs.length} '
          '| extent ${r.minX.toStringAsFixed(1)}..${r.maxX.toStringAsFixed(1)} x ${r.minY.toStringAsFixed(1)}..${r.maxY.toStringAsFixed(1)} '
          '| analysable ${r.analysable}');
      for (final d in r.drawings) {
        // ignore: avoid_print
        print('    D${d.index} ${d.width.toStringAsFixed(2)} x ${d.height.toStringAsFixed(2)} m  cols ${d.columns} beams ${d.beams} slabs ${d.slabs} plan ${d.hasPlan}');
      }
    }
  });
}
