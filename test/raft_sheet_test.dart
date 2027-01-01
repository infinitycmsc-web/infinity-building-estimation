import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('raft at the bearing capacity he gave', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    const floors = 10;
    const storeyH = 3.0;
    const qAllow = 156.9; // kPa, 1.6 kg/cm2
    const fcu = 25.0, gammaC = 1.5, fy = 400.0;
    final plan = analysePlan(rep, slabT: 0.20, use: 'residential', floors: floors, storeyHeight: storeyH);

    // --- the floor, line by line
    final slabLive = plan.bayArea * (plan.loads.dead + plan.loads.live);
    var beamSW = 0.0;
    for (final b in plan.beams) {
      final idx = b.index - 1;
      if (idx < 0 || idx >= rep.beams.length) continue;
      beamSW += rep.beams[idx].width * b.h * b.span * 25.0;
    }
    var colSW = 0.0;
    for (final c in rep.columns) {
      colSW += (c.maxX - c.minX) * (c.maxY - c.minY) * storeyH * 25.0;
    }
    final floorService = slabLive + beamSW + colSW;
    final totalService = floorService * floors;

    // --- the footprint the raft occupies
    final x0 = rep.columns.map((c) => c.minX).reduce(math.min), x1 = rep.columns.map((c) => c.maxX).reduce(math.max);
    final y0 = rep.columns.map((c) => c.minY).reduce(math.min), y1 = rep.columns.map((c) => c.maxY).reduce(math.max);
    final raftW = x1 - x0, raftL = y1 - y0;
    final raftArea = raftW * raftL;
    final pressure = totalService / raftArea;

    // --- the worst column, scaled from the tributary load to the whole floor
    final cols = designColumns(rep, plan);
    var tribSum = 0.0;
    double tribW(List<double> v, double x) {
      var lo = double.negativeInfinity, hi = double.infinity;
      for (final y in v) {
        if (y < x - 0.05 && y > lo) lo = y;
        if (y > x + 0.05 && y < hi) hi = y;
      }
      final near = hi.isFinite ? hi - x : (lo.isFinite ? x - lo : 0.0);
      final a = lo.isFinite ? (x - lo) / 2 : near / 2;
      final b = hi.isFinite ? (hi - x) / 2 : near / 2;
      return a + b;
    }
    for (final c in rep.columns) {
      tribSum += tribW(rep.xAxes, c.cx).clamp(0.0, 8.0) * tribW(rep.yAxes, c.cy).clamp(0.0, 8.0);
    }
    final scale = raftArea / tribSum;
    var worst = cols.first;
    for (final c in cols) {
      if (c.axialKN > worst.axialKN) worst = c;
    }
    final worstService = worst.axialKN / 1.5 * scale;
    final worstFactored = worstService * 1.5;

    // --- punching: the app's own rule, q_cu = 0.16 sqrt(fcu/gammaC)
    final qCu = 0.16 * math.sqrt(fcu / gammaC); // MPa
    var d = 0.20;
    for (var i = 0; i < 60; i++) {
      final b0 = 2 * ((worst.b + worst.t) / 1000 + 2 * d);
      final cap = qCu * b0 * d * 1000;
      if (cap >= worstFactored) break;
      d += 0.025;
      if (d > 1.5) break;
    }
    final punchCap = qCu * 2 * ((worst.b + worst.t) / 1000 + 2 * d) * d * 1000;

    // --- the edge: how far the raft runs past the columns, and the moment in it
    var edgeMin = double.infinity;
    for (final c in rep.columns) {
      edgeMin = math.min(edgeMin, math.min(math.min(c.cx - x0, x1 - c.cx), math.min(c.cy - y0, y1 - c.cy)));
    }
    final mEdge = pressure * edgeMin * edgeMin / 2; // kNm per m

    // --- strip method: a strip between column lines at uniform pressure
    final spans = <double>[];
    for (var i = 1; i < rep.xAxes.length; i++) {
      spans.add(rep.xAxes[i] - rep.xAxes[i - 1]);
    }
    for (var i = 1; i < rep.yAxes.length; i++) {
      spans.add(rep.yAxes[i] - rep.yAxes[i - 1]);
    }
    spans.sort();
    final bigSpan = spans.last;
    final mStrip = pressure * bigSpan * bigSpan / 8; // kNm per m
    final dStrip = d;
    final z = 0.9 * dStrip;
    final asStrip = mStrip * 1e6 / (0.87 * fy * z * 1000); // mm2 per m
    final h = ((dStrip + 0.05) / 0.05).ceil() * 0.05;

    // centre of load against centre of area, in each direction
    var sw = 0.0, sx = 0.0, sy = 0.0;
    for (final c in cols) {
      final wgt = c.axialKN;
      sw += wgt; sx += wgt * rep.columns[c.index - 1].cx; sy += wgt * rep.columns[c.index - 1].cy;
    }
    final loadCx = sx / sw, loadCy = sy / sw;
    final areaCx = (x0 + x1) / 2, areaCy = (y0 + y1) / 2;
    final eccX = loadCx - areaCx, eccY = loadCy - areaCy;
    final kernX = raftW / 6, kernY = raftL / 6;
    final pMax = pressure * (1 + (eccX / kernX).abs() + (eccY / kernY).abs());
    final pMin = pressure * (1 - (eccX / kernX).abs() - (eccY / kernY).abs());

    final out = {
      'loadCx': loadCx, 'loadCy': loadCy, 'areaCx': areaCx, 'areaCy': areaCy,
      'eccX': eccX, 'eccY': eccY, 'kernX': kernX, 'kernY': kernY,
      'pMax': pMax, 'pMin': pMin,
      'qAllow': qAllow,
      'floors': floors,
      'slabLivePerFloor': slabLive, 'beamSWPerFloor': beamSW, 'colSWPerFloor': colSW,
      'floorService': floorService, 'totalService': totalService,
      'raftW': raftW, 'raftL': raftL, 'raftArea': raftArea, 'footprint': 280.3,
      'pressure': pressure, 'utilisation': pressure / qAllow,
      'tribSum': tribSum, 'scale': scale,
      'worstColumn': {'mark': 'C${worst.index}', 'section': '${worst.b.round()}x${worst.t.round()}',
        'serviceTrib': worst.axialKN / 1.5, 'serviceScaled': worstService, 'factored': worstFactored},
      'punchD': d, 'punchCap': punchCap, 'h': h,
      'edgeMin': edgeMin, 'mEdge': mEdge,
      'bigSpan': bigSpan, 'mStrip': mStrip, 'asStrip': asStrip,
      'bayArea': plan.bayArea,
    };
    File('/workspace/repo/docs/raft.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert(out));
    print('floor service ${floorService.toStringAsFixed(0)} kN, total ${totalService.toStringAsFixed(0)} kN');
    print('raft ${raftW.toStringAsFixed(2)} x ${raftL.toStringAsFixed(2)} = ${raftArea.toStringAsFixed(1)} m2, pressure ${pressure.toStringAsFixed(1)} kPa of ${qAllow.toStringAsFixed(1)} = ${(pressure/qAllow).toStringAsFixed(2)}');
    print('tributary ${tribSum.toStringAsFixed(1)} m2, scale ${scale.toStringAsFixed(3)}');
    print('worst C${worst.index} ${worst.b.round()}x${worst.t.round()} service ${(worst.axialKN/1.5).toStringAsFixed(0)} -> scaled ${worstService.toStringAsFixed(0)} kN, factored ${worstFactored.toStringAsFixed(0)}');
    print('punching d ${d.toStringAsFixed(3)} m cap ${punchCap.toStringAsFixed(0)} kN, h ${h.toStringAsFixed(2)} m');
    print('load centre ${loadCx.toStringAsFixed(2)},${loadCy.toStringAsFixed(2)} vs area centre ${areaCx.toStringAsFixed(2)},${areaCy.toStringAsFixed(2)} -> ecc ${eccX.toStringAsFixed(3)},${eccY.toStringAsFixed(3)} m; kern ${kernX.toStringAsFixed(2)},${kernY.toStringAsFixed(2)}; p ${pMax.toStringAsFixed(1)}..${pMin.toStringAsFixed(1)} kPa');
    print('edge ${edgeMin.toStringAsFixed(2)} m, M ${mEdge.toStringAsFixed(1)} kNm/m; strip span ${bigSpan.toStringAsFixed(2)} m, M ${mStrip.toStringAsFixed(1)} kNm/m, As ${asStrip.toStringAsFixed(0)} mm2/m');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
