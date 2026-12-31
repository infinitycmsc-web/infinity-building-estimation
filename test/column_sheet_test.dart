import 'dart:math' as math;
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

// Second-order automatic differentiation in two variables, so the element
// matrices come from one shape-function expression rather than from hand-derived
// second derivatives.
class D2 {
  final double v, x, y, xx, xy, yy;
  const D2(this.v, [this.x = 0, this.y = 0, this.xx = 0, this.xy = 0, this.yy = 0]);
  D2 operator +(D2 o) => D2(v + o.v, x + o.x, y + o.y, xx + o.xx, xy + o.xy, yy + o.yy);
  D2 operator -(D2 o) => D2(v - o.v, x - o.x, y - o.y, xx - o.xx, xy - o.xy, yy - o.yy);
  D2 operator *(D2 o) => D2(
        v * o.v,
        x * o.v + v * o.x,
        y * o.v + v * o.y,
        xx * o.v + 2 * x * o.x + v * o.xx,
        xy * o.v + x * o.y + y * o.x + v * o.xy,
        yy * o.v + 2 * y * o.y + v * o.yy,
      );
  D2 operator -() => D2(-v, -x, -y, -xx, -xy, -yy);
  D2 mul(double k) => D2(v * k, x * k, y * k, xx * k, xy * k, yy * k);
}

D2 cst(double c) => D2(c);

/// The ACM 12-DOF rectangle shape functions, in normalised coordinates.
/// DOF per corner: w, w_x, w_y. [a], [b] are the half-side lengths, so that
/// w_x and w_y are physical derivatives.
List<D2> acm(D2 xi, D2 eta, double a, double b) {
  final out = <D2>[];
  for (final s in const [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
    final si = cst(s[0].toDouble()), ei = cst(s[1].toDouble());
    final one = cst(1.0);
    final A = one + xi * si; // 1 + xi*si
    final B = one + eta * ei;
    // w: 1/8 (1+xi si)(1+eta ei)(2 + xi si + eta ei - xi^2 - eta^2)
    final Nw = (A * B * (cst(2.0) + xi * si + eta * ei - xi * xi - eta * eta)).mul(1 / 8);
    // w_x: (1/8) si (1+xi si)^2 (xi si - 1) (1+eta ei) * a
    final Nx = ((A * A) * (xi * si - cst(1.0)) * B).mul(s[0] / 8.0 * a);
    // w_y: (1/8) ei (1+eta ei)^2 (eta ei - 1) (1+xi si) * b
    final Ny = ((B * B) * (eta * ei - cst(1.0)) * A).mul(s[1] / 8.0 * b);
    out.addAll([Nw, Nx, Ny]);
  }
  return out;
}

/// Assemble and solve a plate on a structured grid of [nx] x [ny] cells over
/// lx x ly. [fixed] holds node indices whose w is zero (supports and edges).
class RectPlate {
  final int nx, ny;
  final List<double> w;
  final int iterations;
  final double residual;
  const RectPlate(this.nx, this.ny, this.w, this.iterations, this.residual);
}

RectPlate solveRectPlate(double lx, double ly, int nx, int ny, double q, double t,
    double eMod, double nu,
    {Set<int> fixed = const {}, int maxIter = 4000, double tol = 1e-10}) {
  final d = eMod * t * t * t / (12 * (1 - nu * nu));
  final nd = (nx + 1) * (ny + 1);
  final dof = nd * 3;
  final a = lx / nx / 2, b = ly / ny / 2;
  final K = List<List<double>>.generate(dof, (_) => List<double>.filled(dof, 0.0));
  final f = List<double>.filled(dof, 0.0);
  final gp = [-1 / math.sqrt(3), 1 / math.sqrt(3)];
  // element matrices
  final ke = List<List<double>>.generate(12, (_) => List<double>.filled(12, 0.0));
  final fe = List<double>.filled(12, 0.0);
  final Bs = <List<List<double>>>[];
  final Ns = <List<D2>>[];
  final wts = <double>[];
  for (final g1 in gp) {
    for (final g2 in gp) {
      final N = acm(const D2(0, 1, 0), const D2(0, 0, 1), a, b);
      // evaluate at (g1, g2): rebuild with the point carried in the value fields
      final xi = D2(g1, 1, 0), eta = D2(g2, 0, 1);
      final Nv = acm(xi, eta, a, b);
      final B = <List<double>>[];
      for (final n in Nv) {
        B.add([n.xx / (a * a), n.yy / (b * b), 2 * n.xy / (a * b)]);
      }
      Bs.add(B);
      Ns.add(N);
      wts.add(1.0);
    }
  }
  // bending matrix
  final Db = [
    [1.0, nu, 0.0],
    [nu, 1.0, 0.0],
    [0.0, 0.0, (1 - nu) / 2],
  ];
  for (var g = 0; g < Bs.length; g++) {
    final B = Bs[g];
    for (var i = 0; i < 12; i++) {
      for (var j = 0; j < 12; j++) {
        var s = 0.0;
        for (var r = 0; r < 3; r++) {
          for (var c = 0; c < 3; c++) {
            s += B[i][r] * Db[r][c] * B[j][c];
          }
        }
        ke[i][j] += s * d * a * b;
      }
    }
    // consistent load: q * N_i
    final xi = D2(gp[g % 2], 1, 0), eta = D2(gp[g ~/ 2], 0, 1);
    final Nv = acm(xi, eta, a, b);
    for (var i = 0; i < 12; i++) {
      fe[i] += q * Nv[i].v * a * b;
    }
  }
  for (var ey = 0; ey < ny; ey++) {
    for (var ex = 0; ex < nx; ex++) {
      final nodes = [
        ey * (nx + 1) + ex,
        ey * (nx + 1) + ex + 1,
        (ey + 1) * (nx + 1) + ex + 1,
        (ey + 1) * (nx + 1) + ex,
      ];
      final map = <int>[];
      for (final n in nodes) {
        map.addAll([n * 3, n * 3 + 1, n * 3 + 2]);
      }
      for (var i = 0; i < 12; i++) {
        f[map[i]] += fe[i];
        for (var j = 0; j < 12; j++) {
          K[map[i]][map[j]] += ke[i][j];
        }
      }
    }
  }
  // constrain w at fixed nodes: identity rows
  final constrained = <int>{};
  for (final n in fixed) {
    final r = n * 3;
    for (var c = 0; c < dof; c++) {
      K[r][c] = 0;
    }
    K[r][r] = 1;
    f[r] = 0;
    constrained.add(r);
  }
  // conjugate gradient on the free DOF
  final u = List<double>.filled(dof, 0.0);
  double dot(List<double> x, List<double> y) {
    var s = 0.0;
    for (var i = 0; i < x.length; i++) {
      s += x[i] * y[i];
    }
    return s;
  }

  List<double> mv(List<double> x) {
    final out = List<double>.filled(dof, 0.0);
    for (var i = 0; i < dof; i++) {
      if (constrained.contains(i)) { out[i] = x[i]; continue; }
      var s = 0.0;
      final row = K[i];
      for (var j = 0; j < dof; j++) {
        if (row[j] != 0.0) s += row[j] * x[j];
      }
      out[i] = s;
    }
    return out;
  }

  final r = List<double>.from(f);
  final p = List<double>.from(r);
  var rs = dot(r, r);
  final rs0 = rs;
  var it = 0;
  for (it = 0; it < maxIter && rs > tol * tol * rs0; it++) {
    final Ap = mv(p);
    final alpha = rs / dot(p, Ap);
    for (var i = 0; i < dof; i++) {
      u[i] += alpha * p[i];
      r[i] -= alpha * Ap[i];
    }
    final rsNew = dot(r, r);
    final beta = rsNew / rs;
    for (var i = 0; i < dof; i++) {
      p[i] = r[i] + beta * p[i];
    }
    rs = rsNew;
  }
  final wv = List<double>.filled(nd, 0.0);
  for (var n = 0; n < nd; n++) {
    wv[n] = u[n * 3];
  }
  return RectPlate(nx, ny, wv, it, math.sqrt(rs / rs0));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('check 3: his flat slab floor, equilibrium and deflection together', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final whole = analyseDxf(text);
    print('whole-file call now returns ${readFlatSlab(whole) == null ? "refused (more than one outline)" : "an input"}');
    final inp = readFlatSlab(analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35))!;
    print('window call: ${inp.width.toStringAsFixed(2)} x ${inp.height.toStringAsFixed(2)}  columns ${inp.columns.length}  openings ${inp.openings.length}');
    const q = 10900.0, e = 25e9, nu = 0.2;
    for (final h in [0.5, 0.4]) {
      final nx = (inp.width / h).round(), ny = (inp.height / h).round();
      final dx = inp.width / nx, dy = inp.height / ny;
      final nd = (nx + 1) * (ny + 1);
      final live = List<bool>.filled(nd, false);
      final fixed = <int>{};
      var liveCount = 0;
      for (var j = 0; j <= ny; j++) {
        for (var i = 0; i <= nx; i++) {
          final x = inp.minX + i * dx, y = inp.minY + j * dy;
          final k = j * (nx + 1) + i;
          if (!inp.inside(x, y)) continue;
          var cut = false;
          for (final o in inp.openings) {
            if (x > o.minX && x < o.maxX && y > o.minY && y < o.maxY) cut = true;
          }
          if (cut) continue;
          live[k] = true;
          liveCount++;

        }
      }
      // one constrained node per column, snapped to the nearest live node: a 0.3 m
      // column footprint often contains no grid node at all, and a missed support
      // is a mechanism, not a small error.
      var missed = 0;
      final colNode = <int, int>{};
      for (var ci2 = 0; ci2 < inp.columns.length; ci2++) {
        final c = inp.columns[ci2];
        final cx = (c.minX + c.maxX) / 2, cy = (c.minY + c.maxY) / 2;
        var best = -1;
        var bestD = double.infinity;
        for (var j = 0; j <= ny; j++) {
          for (var i = 0; i <= nx; i++) {
            final k = j * (nx + 1) + i;
            if (!live[k]) continue;
            final dxp = inp.minX + i * dx - cx, dyp = inp.minY + j * dy - cy;
            final dd = dxp * dxp + dyp * dyp;
            if (dd < bestD) { bestD = dd; best = k; }
          }
        }
        if (best >= 0) { fixed.add(best); colNode[ci2] = best; } else { missed++; }
      }
      print('   t ${inp.thickness} m, E 25e9 Pa, D ${(25e9 * inp.thickness * inp.thickness * inp.thickness / (12 * (1 - 0.04))).toStringAsExponential(3)}  '
          'columns ${inp.columns.length}  constrained ${fixed.length}  columns with no live node $missed');
      // elements with all four corners live
      final el = <List<int>>[];
      for (var j = 0; j < ny; j++) {
        for (var i = 0; i < nx; i++) {
          final a = j * (nx + 1) + i, b = a + 1, c = a + nx + 2, d2 = a + nx + 1;
          final cx = inp.minX + (i + 0.5) * dx, cy = inp.minY + (j + 0.5) * dy;
          if (!inp.inside(cx, cy)) continue;
          var cut = false;
          for (final o in inp.openings) {
            if (cx > o.minX && cx < o.maxX && cy > o.minY && cy < o.maxY) cut = true;
          }
          if (cut) continue;
          // an element counts when its centre is on the floor; its corners exist
          // whether or not they fall inside the outline, and the boundary is then
          // carried by the element rather than by dropping it
          for (final k in [a, b, c, d2]) { live[k] = true; }
          el.add([a, b, c, d2]);
        }
      }
      final moments = <List<double>>[];
      final reactions = <int, double>{};
      final res = solveMesh(el, nd, nx, dx, dy, q, inp.thickness, e, nu, fixed, moments, inp.minX, inp.minY, colReaction: reactions);
      final area = el.length * dx * dy;
      print('h $h  nodes $liveCount  elements ${el.length}  area ${area.toStringAsFixed(2)} m2  '
          'load ${(q * area / 1000).toStringAsFixed(0)} kN  reaction ${(res[1] / 1000).toStringAsFixed(0)} kN  '
          'ratio ${(res[1] / (q * area)).toStringAsFixed(4)}  wmax ${(res[0] * 1000).toStringAsFixed(2)} mm  '
          'it ${res[2].toInt()}  covered ${(el.length * dx * dy / (inp.width * inp.height) * 100).toStringAsFixed(0)} % of box  '
          'Mx max ${res[3].toStringAsFixed(2)}  My max ${res[4].toStringAsFixed(2)} kN.m/m  '
          '(coefficient check: q L^2/8 at L 3.2 m = ${(10.9 * 3.2 * 3.2 / 8).toStringAsFixed(2)})');
      // average each element moment over a fixed radius: half the column's larger
      // dimension plus one cell, printed so the averaging is reproducible
      var sumCols = 0.0;
      for (final c in inp.columns) {
        final ci2 = inp.columns.indexOf(c);
        sumCols += (reactions[colNode[ci2]] ?? 0.0).abs();
      }
      print('   per-column reaction sum ${sumCols.toStringAsFixed(0)} kN against total ${res[1].toStringAsFixed(0)} kN');
      for (final c in inp.columns.take(8)) {
        final cx = (c.minX + c.maxX) / 2, cy = (c.minY + c.maxY) / 2;
        // a fixed physical radius, identical at every mesh, so the two runs
        // average over the same area: half the column's larger side plus 0.50 m
        final rad = ((c.maxX - c.minX) > (c.maxY - c.minY) ? c.maxX - c.minX : c.maxY - c.minY) / 2 + 0.50;
        final inside = moments.where((m) => (m[0] - cx).abs() <= rad && (m[1] - cy).abs() <= rad).toList();
        if (inside.isEmpty) continue;
        final ax = inside.map((m) => m[2]).reduce((p, q2) => p + q2) / inside.length;
        final ay = inside.map((m) => m[3]).reduce((p, q2) => p + q2) / inside.length;
        final peak = inside.map((m) => m[2] > m[3] ? m[2] : m[3]).reduce((p, q2) => p > q2 ? p : q2);
        final stable = inside.length >= 5 ? 'design value' : 'too few points, peak shown only';
        // the full check: axial from the plate reaction, moment averaged under the rule
        final sec = columnSectionOf(DxfEnt('LWPOLYLINE', '0cols', [c.minX, c.maxX, c.maxX, c.minX], [c.minY, c.minY, c.maxY, c.maxY], true, ''));
        var rNode = -1;
        var rBest = double.infinity;
        for (var j2 = 0; j2 <= ny; j2++) {
          for (var i2 = 0; i2 <= nx; i2++) {
            final k2 = j2 * (nx + 1) + i2;
            final ddx = inp.minX + i2 * dx - cx, ddy = inp.minY + j2 * dy - cy;
            final dd = ddx * ddx + ddy * ddy;
            if (dd < rBest) { rBest = dd; rNode = k2; }
          }
        }
        final nAx = (reactions[colNode[inp.columns.indexOf(c)]] ?? 0.0) / 1000.0; // N -> kN
        // the ground group carries ten floors above it; the moment is ONE floor's
        // moment, because a column takes the joint above and below, not ten floors
        final chk = checkColumnSection(
            nAxial: nAx.abs() * 10,
            mx: ay, my: ax,
            b: sec.b * 1000, h: sec.h * 1000, as: 0.01 * sec.b * 1000 * sec.h * 1000,
            l0: 3.0);
        print('     CHECK col ${cx.toStringAsFixed(1)},${cy.toStringAsFixed(1)}  ${(sec.b * 1000).round()}x${(sec.h * 1000).round()}  '
            'N ${(nAx * 10).toStringAsFixed(0)} kN (10 floors)  Mx ${chk.mx.toStringAsFixed(1)}  My ${chk.my.toStringAsFixed(1)}  '
            'Ncap ${chk.nCap.toStringAsFixed(0)}  lambda ${chk.lambda.toStringAsFixed(1)}  delta ${chk.delta.toStringAsFixed(2)}  '
            'util ${chk.utilBiax.toStringAsFixed(2)}  ${chk.passes ? "passes" : "FAILS"}');
        print('   column ${cx.toStringAsFixed(1)},${cy.toStringAsFixed(1)}  r ${rad.toStringAsFixed(2)} m  '
            'n ${inside.length}  avg Mx ${ax.toStringAsFixed(2)}  avg My ${ay.toStringAsFixed(2)}  '
            'peak ${peak.toStringAsFixed(2)}  -> $stable');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 8)));
}

/// matrix-free: the element stiffness is built once and the matvec is a loop
/// over elements, so the mesh can be refined without a dense global matrix.
List<double> solveMesh(List<List<int>> el, int nd, int nx, double a2, double b2,
    double q, double t, double eMod, double nu, Set<int> fixed,
    List<List<double>> momentOut, double x0, double y0,
    {Map<int, double>? colReaction}) {
  final d = eMod * t * t * t / (12 * (1 - nu * nu));
  final a = a2 / 2, b = b2 / 2;
  final dof = nd * 3;
  final gp = [-1 / math.sqrt(3), 1 / math.sqrt(3)];
  final Db = [[1.0, nu, 0.0], [nu, 1.0, 0.0], [0.0, 0.0, (1 - nu) / 2]];
  final ke = List<List<double>>.generate(12, (_) => List<double>.filled(12, 0.0));
  final fe = List<double>.filled(12, 0.0);
  final Nc = acm(D2(0, 1, 0), D2(0, 0, 1), a, b);
  for (final g1 in gp) {
    for (final g2 in gp) {
      final Nv = acm(D2(g1, 1, 0), D2(g2, 0, 1), a, b);
      final B = [for (final n in Nv) [n.xx / (a * a), n.yy / (b * b), 2 * n.xy / (a * b)]];
      for (var i = 0; i < 12; i++) {
        for (var j = 0; j < 12; j++) {
          var sum = 0.0;
          for (var r = 0; r < 3; r++) {
            for (var c = 0; c < 3; c++) {
              sum += B[i][r] * Db[r][c] * B[j][c];
            }
          }
          ke[i][j] += sum * d * a * b;
        }
        fe[i] += q * Nv[i].v * a * b;
      }
    }
  }
  final maps = <List<int>>[];
  for (final nodes in el) {
    final map = <int>[];
    for (final n in nodes) { map.addAll([n * 3, n * 3 + 1, n * 3 + 2]); }
    maps.add(map);
  }
  final f = List<double>.filled(dof, 0.0);
  for (final map in maps) {
    for (var i = 0; i < 12; i++) { f[map[i]] += fe[i]; }
  }
  final cons = <int>{};
  final savedF = <int, double>{};
  for (final n in fixed) {
    final r0 = n * 3;
    cons.add(r0);
    savedF[r0] = f[r0];
    f[r0] = 0;
  }
  List<double> mv(List<double> x) {
    final out = List<double>.filled(dof, 0.0);
    for (final map in maps) {
      for (var i = 0; i < 12; i++) {
        var sum = 0.0;
        final row = ke[i];
        for (var j = 0; j < 12; j++) { sum += row[j] * x[map[j]]; }
        out[map[i]] += sum;
      }
    }
    for (final r0 in cons) { out[r0] = x[r0]; }
    return out;
  }
  List<double> mvRaw(List<double> x) {
    final out = List<double>.filled(dof, 0.0);
    for (final map in maps) {
      for (var i = 0; i < 12; i++) {
        var sum = 0.0;
        final row = ke[i];
        for (var j = 0; j < 12; j++) { sum += row[j] * x[map[j]]; }
        out[map[i]] += sum;
      }
    }
    return out;
  }
  double dot(List<double> p1, List<double> p2) {
    var sum = 0.0;
    for (var i = 0; i < p1.length; i++) { sum += p1[i] * p2[i]; }
    return sum;
  }
  final u = List<double>.filled(dof, 0.0);
  final r = List<double>.from(f), p = List<double>.from(r);
  var rs = dot(r, r);
  final rs0 = rs;
  var it = 0;
  for (it = 0; it < 5000 && rs > 1e-18 * rs0; it++) {
    final Ap = mv(p);
    final al = rs / dot(p, Ap);
    for (var i = 0; i < dof; i++) { u[i] += al * p[i]; r[i] -= al * Ap[i]; }
    final rsN = dot(r, r);
    final be = rsN / rs;
    for (var i = 0; i < dof; i++) { p[i] = r[i] + be * p[i]; }
    rs = rsN;
  }
  // reactions: load applied at the support minus the internal force delivered there
  final ku = mvRaw(u);
  var reaction = 0.0;
  for (final r0 in cons) {
    final rr = savedF[r0]! - ku[r0];
    reaction += rr;
    colReaction?[r0 ~/ 3] = rr;
  }
  var wm = 0.0;
  for (var n = 0; n < nd; n++) { if (u[n * 3].abs() > wm) wm = u[n * 3].abs(); }
  var mxMax = 0.0, myMax = 0.0;
  for (var e = 0; e < maps.length; e++) {
    final ue = [for (final m in maps[e]) u[m]];
    final B = [for (final n in Nc) [n.xx / (a * a), n.yy / (b * b), 2 * n.xy / (a * b)]];
    var kx = 0.0, ky = 0.0;
    for (var i = 0; i < 12; i++) { kx += B[i][0] * ue[i]; ky += B[i][1] * ue[i]; }
    final mx = (d * (kx + nu * ky)).abs() / 1000;
    final my = (d * (ky + nu * kx)).abs() / 1000;
    if (mx > mxMax) mxMax = mx;
    if (my > myMax) myMax = my;
    final ci = el[e][0] % (nx + 1), cj = el[e][0] ~/ (nx + 1);
    momentOut.add([x0 + (ci + 0.5) * a2, y0 + (cj + 0.5) * b2, mx, my]);
  }
  return [wm, reaction, it.toDouble(), mxMax, myMax];
}
