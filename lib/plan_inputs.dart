import 'dart:convert';
import 'dart:math' as math;

import 'main.dart';

/// The five files the analysis chain needs, built from the drawing the user
/// picked. Until now this assembly lived only in the tests that dumped the
/// fixture, so the app could not produce it for a real file; it lives here so
/// the DXF button can.
///
/// Nothing here designs anything. Every number comes from the app's own reader
/// and its own design pass - the same calls the dump tests make - so the chain
/// sees exactly what it saw when the sheets were made.
Map<String, String> planInputs(
  DxfReport rep, {
  double slabT = 0.20,
  String use = 'residential',
  required int floors,
  double storeyHeight = 3.0,
  required Map<String, dynamic> raft,
}) {
  // the steel each beam needs, so the geometry can carry the width it is drawn at
  // and the width the steel needs when the drawn one cannot hold it
  final loads = loadsDesignJson(rep);
  final asReq = <String, double>{};
  for (final r in (jsonDecode(loads) as List)) {
    final a = (r['asBottom'] as num).toDouble();
    final b = (r['asTop'] as num).toDouble();
    asReq[r['mark'] as String] = math.max(a, b);
  }
  return {
    'plan_geometry.json': planGeometryJson(rep, asReq: asReq),
    'continuity_list.json': continuityListJson(rep),
    'loads_design.json': loadsDesignJson(rep),
    'column_bars_table.json': columnBarsTableJson(rep, slabT: slabT, use: use, floors: floors, storeyHeight: storeyHeight),
    'raft_columns.json': raftColumnsJson(rep, raft, slabT: slabT, use: use, floors: floors, storeyHeight: storeyHeight),
  };
}

String _j(Object o) => const JsonEncoder.withIndent(' ').convert(o);

/// The narrowest of the widths this repo will build at that holds [asReq] in one
/// layer: the drawn width when it can, otherwise 200 mm.
double _designedWidth(double asReq, double drawn) {
  if (asReq <= 0) return drawn;
  if (barArrangement(asReq, drawn) != 'does not fit') return drawn;
  return 0.20;
}

String _barsAt(double asReq, double width) =>
    asReq <= 0 ? '' : barArrangement(asReq, width);


// --------------------------------------------------------------- plan geometry
String planGeometryJson(DxfReport rep, {Map<String, double> asReq = const {}}) {
  final rows = assignBeamCases(rep);
  final bySource = <String, int>{};
  final beams = <Map<String, dynamic>>[];
  for (final r in rows) {
    final m = r.member;
    final w = beamDrawnWidth(rep, m, 0.25);
    bySource[w.source] = (bySource[w.source] ?? 0) + 1;
    beams.add({
      'mark': 'B${r.index + 1}',
      'x1': m.x1, 'y1': m.y1, 'x2': m.x2, 'y2': m.y2,
      'memberWidth': m.width, 'drawnWidth': w.width, 'source': w.source,
      // The width the drawing gives, and the width the steel needs. They differ
      // only where the drawn width cannot hold the required bars in one layer:
      // 120 mm leaves 24 mm between the links, which is one bar. Nothing is
      // widened silently - both numbers go on the sheet with the reason.
      'asRequired': asReq['B${r.index + 1}'] ?? 0.0,
      'designedWidth': _designedWidth(asReq['B${r.index + 1}'] ?? 0.0, w.width),
      'barsAtDesigned': _barsAt(asReq['B${r.index + 1}'] ?? 0.0, _designedWidth(asReq['B${r.index + 1}'] ?? 0.0, w.width)),
      'layer': m.lines.isEmpty ? '' : rep.beams[m.lines.first - 1].layer,
    });
  }
  final cols = rep.columns
      .map((c) => {'cx': c.cx, 'cy': c.cy, 'w': c.maxX - c.minX, 'h': c.maxY - c.minY})
      .toList();
  final slabs = rep.slabs.map((s) => {'layer': s.layer, 'thickness': s.thickness, 'pts': s.pts}).toList();
  return _j({'beams': beams, 'columns': cols, 'slabs': slabs, 'widthSources': bySource});
}

// ------------------------------------------------------------ continuity list
// Every support on every member, and what continues past it. This is the same
// body the dump test used; it lives here so the button assembles the same file.
String continuityListJson(DxfReport rep) {
  final rows = assignBeamCases(rep);
  final members = buildBeamMembers(rep).members;
  double segDist(double px, double py, double ax, double ay, double bx, double by) {
    final dx = bx - ax, dy = by - ay;
    final l2 = dx * dx + dy * dy;
    if (l2 < 1e-12) return math.sqrt(math.pow(px - ax, 2) + math.pow(py - ay, 2));
    var t = ((px - ax) * dx + (py - ay) * dy) / l2;
    t = t.clamp(0.0, 1.0);
    return math.sqrt(math.pow(px - (ax + t * dx), 2) + math.pow(py - (ay + t * dy), 2));
  }
  // A point is on a column only if it is on the column's own face or inside it.
  // This used to be a 0.9 m radius from the centre, which called B30's end a
  // column support for C14 - 0.66 m away, with its face 0.23 m short of the point.
  // The frame then refused to solve, correctly, because there is no column there.
  // B30 frames onto B23, and with the face test the beam test below sees it.
  bool columnAt(double x, double y) {
    const tol = 0.05;
    for (final c in rep.columns) {
      final dx = (x - c.cx).abs() - (c.maxX - c.minX) / 2;
      final dy = (y - c.cy).abs() - (c.maxY - c.minY) / 2;
      final ox = dx > 0 ? dx : 0.0, oy = dy > 0 ? dy : 0.0;
      if (math.sqrt(ox * ox + oy * oy) <= tol) return true;
    }
    return false;
  }
  // does a collinear member continue past this point
  String continues(int self, double x, double y, double ux, double uy) {
    for (var k = 0; k < members.length; k++) {
      if (k == self - 1) continue;
      final o = members[k];
      final vx = (o.x2 - o.x1) / o.length, vy = (o.y2 - o.y1) / o.length;
      final dot = (ux * vx + uy * vy).abs();
      if (dot < 0.9986) continue; // 3 degrees
      final nx = -uy, ny = ux;
      final off1 = ((o.x1 - x) * nx + (o.y1 - y) * ny).abs();
      final off2 = ((o.x2 - x) * nx + (o.y2 - y) * ny).abs();
      if (off1 > 0.15 || off2 > 0.15) continue;
      // his beams stop at the face of the column they meet, so the two ends of a
      // continuous run sit a column width apart: 1.5 m is the tolerance
      final d1 = math.sqrt(math.pow(o.x1 - x, 2) + math.pow(o.y1 - y, 2));
      final d2 = math.sqrt(math.pow(o.x2 - x, 2) + math.pow(o.y2 - y, 2));
      if (math.min(d1, d2) < 1.5) return 'B${k + 2}'; // members[k] is the sheet's B${k+2}
    }
    return '';
  }
  final out = <Map<String, dynamic>>[];
  for (final r in rows) {
    final m = r.member;
    final ux = (m.x2 - m.x1) / m.length, uy = (m.y2 - m.y1) / m.length;
    final stations = <double>{0.0, m.length};
    for (final t in r.supportTs) {
      // a support station beyond the drawn end is not a support on this member
      stations.add(t.clamp(0.0, m.length));
    }
    final sorted = stations.toList()..sort();
    for (final t in sorted) {
      final x = m.x1 + ux * t, y = m.y1 + uy * t;
      final atEnd = t < 0.05 || t > m.length - 0.05;
      // Order matters. A point that lies on another member's face is a beam
      // support, whatever columns happen to be within reach: the column test was
      // a 0.9 m radius and ran first, so B30's end - 0.070 m from B17's
      // centreline, inside its 120 mm width - was called a column support and
      // sent the frame looking for a column that was 0.61 m away and not there.
      final col = columnAt(x, y);
      var kind = col ? 'column' : 'beam or nothing';
      if (!col) {
        var bestD = double.infinity;
        for (var k = 0; k < members.length; k++) {
          if (k == r.index - 1) continue;
          final d = segDist(x, y, members[k].x1, members[k].y1, members[k].x2, members[k].y2);
          // his beams stop at the face of the member they meet, so a support on a
          // beam is its centreline distance minus that member's half width
          final face = d - members[k].width / 2;
          bestD = math.min(bestD, face);
        }
        if (bestD <= 0.30) {
          kind = 'beam';
        } else {
          // a beam that stops on a wall is carried by it; the 0wall layer is
          // what the column-and-beam test could not see
          final dw = wallDistance(rep, x, y);
          kind = dw <= 0.30 ? 'wall' : 'nothing within 0.30 m of its face';
        }
      }
      final cont2 = continues(r.index, x, y, ux, uy);
      final String state;
      if (!atEnd) {
        state = 'continuous'; // the member itself runs past this support
      } else if (cont2.isNotEmpty) {
        state = 'continuous';
      } else if (kind.startsWith('nothing')) {
        state = 'free'; // nothing reaches it: report it, do not guess a support
      } else {
        state = 'simple';
      }
      out.add({'member': 'B${r.index + 1}', 'station': double.parse(t.toStringAsFixed(3)),
        'atEnd': atEnd, 'support': kind, 'continuesWith': cont2, 'state': state,
        });
    }
  }
  return _j(out);
}

// ---------------------------------------------------------------- loads design
String loadsDesignJson(DxfReport rep) {
  final rows = assignBeamCases(rep);
  final chains = buildChains(rows, rep);
  final d = designFromLoads(rep, rows, chains);
  return _j([
    for (final x in d)
      {'mark': x.mark, 'span': x.span, 'tributary': x.tributary, 'w': x.w, 'wSlab': x.wSlab,
       'wSelf': x.wSelf, 'mSag': x.mSag, 'mHogStart': x.mHogStart, 'mHogEnd': x.mHogEnd,
       'vMax': x.vMax, 'hGiven': x.hGiven, 'dReq': x.dReq, 'hReq': x.hReq, 'hFinal': x.hFinal,
       'asBottom': x.asBottom, 'asTop': x.asTop, 'barsBottom': x.barsBottom, 'barsTop': x.barsTop,
       'barsBottomGiven': x.barsBottomGiven, 'barsTopGiven': x.barsTopGiven, 'kg': x.kg,
       'pointLoads': x.pointLoads, 'note': x.note}
  ]);
}

// ------------------------------------------------------------ column bar table
String columnBarsTableJson(DxfReport rep,
    {double slabT = 0.20, String use = 'residential', int floors = 10, double storeyHeight = 3.0}) {
  final plan = analysePlan(rep, slabT: slabT, use: use, floors: floors, storeyHeight: storeyHeight);
  final cols = designColumns(rep, plan);
  const cover = 40.0, tie = 10.0, maxSpacing = 200.0;
  final groups = <String, Map<String, dynamic>>{};
  for (var i = 0; i < cols.length; i++) {
    final c = cols[i];
    final key = '${c.b.round()}x${c.t.round()}';
    final g = groups.putIfAbsent(key, () => {
      'section': key, 'b': c.b, 't': c.t, 'marks': <String>[], 'asReq': 0.0,
      'asProv': 0.0, 'bars': c.bars?.label ?? '', 'util': 0.0, 'utilMark': ''});
    (g['marks'] as List).add('C${i + 1}');
    if (c.asRequired > (g['asReq'] as double)) g['asReq'] = c.asRequired;
    if (c.asProvided > (g['asProv'] as double)) g['asProv'] = c.asProvided;
    if (c.utilisation > (g['util'] as double)) { g['util'] = c.utilisation; g['utilMark'] = 'C${i + 1}'; }
  }
  final rows = <Map<String, dynamic>>[];
  for (final g in groups.values) {
    final b = g['b'] as double, t = g['t'] as double;
    final asReq = g['asReq'] as double;
    final m = RegExp(r'(\d+)\s*T(\d+)').firstMatch(g['bars'] as String);
    final n = m == null ? 0 : int.parse(m.group(1)!);
    final d = m == null ? 16 : int.parse(m.group(2)!);
    final a = kBarArea[d] ?? 201.0;
    final nArea = math.max(4, (asReq / a).ceil());
    final usableB = b - 2 * (cover + tie), usableT = t - 2 * (cover + tie);
    final nb = math.max(2, (usableB / maxSpacing).ceil() + 1);
    final nt = math.max(2, (usableT / maxSpacing).ceil() + 1);
    final nSpacing = 2 * nb + 2 * nt - 4;
    final governed = nSpacing >= nArea ? 'spacing' : 'area';
    rows.add({'section': g['section'], 'marks': (g['marks'] as List).join(', '),
      'asReq': asReq, 'dia': d, 'barsByArea': nArea, 'barsBySpacing': nSpacing,
      'governed': governed, 'final': n, 'asProv': g['asProv'],
      'util': g['util'], 'utilMark': g['utilMark']});
  }
  rows.sort((a, b) => (a['section'] as String).compareTo(b['section'] as String));
  return _j(rows);
}

// --------------------------------------------------------------- raft columns
String raftColumnsJson(DxfReport rep, Map<String, dynamic> raft,
    {double slabT = 0.20, String use = 'residential', int floors = 10, double storeyHeight = 3.0}) {
  final plan = analysePlan(rep, slabT: slabT, use: use, floors: floors, storeyHeight: storeyHeight);
  final cols = designColumns(rep, plan);
  final list = <Map<String, dynamic>>[];
  final groups = <String, Map<String, dynamic>>{};
  for (var i = 0; i < cols.length; i++) {
    final c = cols[i];
    final e = rep.columns[i];
    final w = e.maxX - e.minX, h = e.maxY - e.minY;
    final rot = h > w ? 90 : 0;
    final key = '${c.b.round()}x${c.t.round()}';
    list.add({'mark': 'C${i + 1}', 'cx': e.cx, 'cy': e.cy,
      'w': w, 'h': h, 'rot': rot, 'b': c.b, 't': c.t,
      'section': key, 'asReq': c.asRequired, 'asProv': c.asProvided,
      'nService': c.axialKN / 1.5, 'util': c.utilisation,
      'tieDia': c.ties.dia, 'tieSpacing': c.ties.spacing});
    final g = groups.putIfAbsent(key, () => {'section': key, 'b': c.b, 't': c.t,
      'marks': <String>[], 'count': 0, 'asReq': 0.0, 'asProv': c.asProvided, 'bars': c.bars?.label ?? ''});
    (g['marks'] as List).add('C${i + 1}');
    g['count'] = (g['count'] as int) + 1;
    if (c.asRequired > (g['asReq'] as double)) g['asReq'] = c.asRequired;
    if (c.asProvided > (g['asProv'] as double)) g['asProv'] = c.asProvided;
  }
  return _j({
    'columns': list,
    'groups': groups.values.toList(),
    'raft': raft,
    'colMinX': rep.columns.map((c) => c.minX).reduce(math.min),
    'colMaxX': rep.columns.map((c) => c.maxX).reduce(math.max),
    'colMinY': rep.columns.map((c) => c.minY).reduce(math.min),
    'colMaxY': rep.columns.map((c) => c.maxY).reduce(math.max),
  });
}
