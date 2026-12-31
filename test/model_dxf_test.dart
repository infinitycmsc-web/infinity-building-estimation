import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the floor as a drawing, and the check that reads it back', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxf(text);
    final rows = assignBeamCases(rep);
    final frame = designBeamsFromCases(rep, rows);
    final m = buildModelDxf(rep, rows, frame, sourceFile: 'plan3.dxf');
    final dxf = m.dxf;
    File('/tmp/infinity-floor.dxf').writeAsStringSync(dxf);
    print('crowded ${m.crowded}  widths ${m.widths}');
    final c = checkModelDxf(dxf, rep, rows, frame);
    print('byLayer ${c.byLayer}');
    print('columns ${c.columnsDrawn} beams ${c.beamsDrawn} slabs ${c.slabsDrawn} undesigned ${c.undesigned}');
    print('units ${c.unitsCode}  colDev ${(c.columnDeviation * 1000).toStringAsFixed(4)} mm  beamDev ${(c.beamDeviation * 1000).toStringAsFixed(4)} mm');
    print('station ${c.stationMark}: drawn ${c.spanMeasured.toStringAsFixed(3)} m, designed ${c.spanDesign.toStringAsFixed(3)} m, '
        'end to nearest column centre ${c.stationGap.toStringAsFixed(3)} m, to that column face ${c.stationGapToFace.toStringAsFixed(3)} m');
    print('extents ${c.extentW.toStringAsFixed(2)} x ${c.extentH.toStringAsFixed(2)} vs file ${c.srcExtentW.toStringAsFixed(2)} x ${c.srcExtentH.toStringAsFixed(2)}');
    print('ok ${c.ok}  ${c.summary}');
    print('dxf ${dxf.length} bytes');
    File('/workspace/repo/docs/model_dxf_check.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert({
      'file': 'infinity-floor.dxf',
      'dxf_version': 'AC1009 (R12)',
      'units_code': c.unitsCode,
      'layers': c.byLayer.keys.toList(),
      'columns_drawn': c.columnsDrawn,
      'beams_drawn': c.beamsDrawn,
      'slabs_drawn': c.slabsDrawn,
      'designed_marks': frame.length,
      'undesigned': c.undesigned,
      'column_deviation_mm': double.parse((c.columnDeviation * 1000).toStringAsFixed(4)),
      'beam_deviation_mm': double.parse((c.beamDeviation * 1000).toStringAsFixed(4)),
      'station_beam': c.stationMark,
      'span_measured_m': double.parse(c.spanMeasured.toStringAsFixed(4)),
      'span_design_m': double.parse(c.spanDesign.toStringAsFixed(4)),
      'station_gap_to_column_centre_m': double.parse(c.stationGap.toStringAsFixed(4)),
      'station_gap_to_column_face_m': double.parse(c.stationGapToFace.toStringAsFixed(4)),
      'extent_w_m': double.parse(c.extentW.toStringAsFixed(2)),
      'extent_h_m': double.parse(c.extentH.toStringAsFixed(2)),
      'source_extent_w_m': double.parse(c.srcExtentW.toStringAsFixed(2)),
      'source_extent_h_m': double.parse(c.srcExtentH.toStringAsFixed(2)),
      'marks_crowded': m.crowded,
      'band_widths': m.widths,
      'ok': c.ok,
      'failures': c.failures,
    }));
    expect(c.ok, isTrue, reason: c.failures.join('; '));
    // the widths the beams are drawn at, and what the design assumed
    final src = <String, int>{};
    for (final r in rows) {
      if (r.member.length < 0.30) continue;
      final bw = beamDrawnWidth(rep, r.member, 0.25);
      src[bw.source] = (src[bw.source] ?? 0) + 1;
    }
    print('drawn widths by source $src');
    var narrow = 0, narrowDesigned = 0;
    var worstV = 0.0, worstMark = 0;
    final designed = <int, FrameBeam>{for (final g in frame) g.index: g};
    for (final r in rows) {
      final bw = beamDrawnWidth(rep, r.member, 0.25);
      if (bw.width < 0.24) {
        narrow++;
        final g = designed[r.index];
        if (g != null) {
          narrowDesigned++;
          // v at the width the file draws, everything else as designed
          final dEff = g.h * 1000 - 40 - g.linkDia - 8;
          final v = g.shear * 1000 / (bw.width * 1000 * dEff);
          if (v > worstV) { worstV = v; worstMark = r.index + 1; }
        }
      }
    }
    print('drawn narrower than 240 mm: $narrow members, of which designed: $narrowDesigned');
    print('worst shear at the drawn width: B$worstMark v ${worstV.toStringAsFixed(3)} N/mm2 against vc 0.653');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
