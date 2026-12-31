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
    for (final h in [1.0, 0.75]) {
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
      for (final c in inp.columns) {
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
        if (best >= 0) { fixed.add(best); } else { missed++; }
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
      final res = solveMesh(el, nd, nx, dx, dy, q, inp.thickness, e, nu, fixed, moments, inp.minX, inp.minY);
      final area = el.length * dx * dy;
      print('h $h  nodes $liveCount  elements ${el.length}  area ${area.toStringAsFixed(2)} m2  '
          'load ${(q * area / 1000).toStringAsFixed(0)} kN  reaction ${(res[1] / 1000).toStringAsFixed(0)} kN  '
          'ratio ${(res[1] / (q * area)).toStringAsFixed(4)}  wmax ${(res[0] * 1000).toStringAsFixed(2)} mm  '
          'it ${res[2].toInt()}  covered ${(el.length * dx * dy / (inp.width * inp.height) * 100).toStringAsFixed(0)} % of box  '
          'Mx max ${res[3].toStringAsFixed(2)}  My max ${res[4].toStringAsFixed(2)} kN.m/m  '
          '(coefficient check: q L^2/8 at L 3.2 m = ${(10.9 * 3.2 * 3.2 / 8).toStringAsFixed(2)})');
      // average each element moment over a fixed radius: half the column's larger
      // dimension plus one cell, printed so the averaging is reproducible
      for (final c in inp.columns.take(6)) {
        final cx = (c.minX + c.maxX) / 2, cy = (c.minY + c.maxY) / 2;
        final rad = (c.maxX - c.minX) > (c.maxY - c.minY)
            ? (c.maxX - c.minX) / 2 + math.max(dx, dy)
            : (c.maxY - c.minY) / 2 + math.max(dx, dy);
        final inside = moments.where((m) => (m[0] - cx).abs() <= rad && (m[1] - cy).abs() <= rad).toList();
        if (inside.isEmpty) continue;
        final ax = inside.map((m) => m[2]).reduce((p, q2) => p + q2) / inside.length;
        final ay = inside.map((m) => m[3]).reduce((p, q2) => p + q2) / inside.length;
        final peak = inside.map((m) => m[2] > m[3] ? m[2] : m[3]).reduce((p, q2) => p > q2 ? p : q2);
        final stable = inside.length >= 5 ? 'design value' : 'too few points, peak shown only';
        print('   column ${cx.toStringAsFixed(1)},${cy.toStringAsFixed(1)}  r ${rad.toStringAsFixed(2)} m  '
            'n ${inside.length}  avg Mx ${ax.toStringAsFixed(2)}  avg My ${ay.toStringAsFixed(2)}  '
            'peak ${peak.toStringAsFixed(2)}  -> $stable');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 8)));
}

/// returns [wmax, totalReaction(N), iterations]
List<double> solveMesh(List<List<int>> el, int nd, int nx, double a2, double b2,
    double q, double t, double eMod, double nu, Set<int> fixed,
    List<List<double>> momentOut, double x0, double y0) {
  final d = eMod * t * t * t / (12 * (1 - nu * nu));
  final a = a2 / 2, b = b2 / 2;
  final dof = nd * 3;
  final K = List<List<double>>.generate(dof, (_) => List<double>.filled(dof, 0.0));
  final f = List<double>.filled(dof, 0.0);
  final gp = [-1 / math.sqrt(3), 1 / math.sqrt(3)];
  final Db = [[1.0, nu, 0.0], [nu, 1.0, 0.0], [0.0, 0.0, (1 - nu) / 2]];
  final ke = List<List<double>>.generate(12, (_) => List<double>.filled(12, 0.0));
  final fe = List<double>.filled(12, 0.0);
  for (final g1 in gp) {
    for (final g2 in gp) {
      final Nv = acm(D2(g1, 1, 0), D2(g2, 0, 1), a, b);
      final B = [for (final n in Nv) [n.xx / (a * a), n.yy / (b * b), 2 * n.xy / (a * b)]];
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
        fe[i] += q * Nv[i].v * a * b;
      }
    }
  }
  for (final nodes in el) {
    final map = <int>[];
    for (final n in nodes) { map.addAll([n * 3, n * 3 + 1, n * 3 + 2]); }
    for (var i = 0; i < 12; i++) {
      f[map[i]] += fe[i];
      for (var j = 0; j < 12; j++) { K[map[i]][map[j]] += ke[i][j]; }
    }
  }
  final cons = <int>{};
  final savedRows = <int, List<double>>{};
  final savedF = <int, double>{};
  for (final n in fixed) {
    final r0 = n * 3;
    savedRows[r0] = List<double>.from(K[r0]);
    savedF[r0] = f[r0];
    for (var c = 0; c < dof; c++) { K[r0][c] = 0; }
    K[r0][r0] = 1;
    f[r0] = 0;
    cons.add(r0);
  }
  final u = List<double>.filled(dof, 0.0);
  double dot(List<double> x, List<double> y) {
    var s = 0.0;
    for (var i = 0; i < x.length; i++) { s += x[i] * y[i]; }
    return s;
  }
  List<double> mv(List<double> x) {
    final out = List<double>.filled(dof, 0.0);
    for (var i = 0; i < dof; i++) {
      if (cons.contains(i)) { out[i] = x[i]; continue; }
      var s = 0.0;
      final row = K[i];
      for (var j = 0; j < dof; j++) { if (row[j] != 0) s += row[j] * x[j]; }
      out[i] = s;
    }
    return out;
  }
  final r = List<double>.from(f), p = List<double>.from(r);
  var rs = dot(r, r);
  final rs0 = rs;
  var it = 0;
  for (it = 0; it < 5000 && rs > 1e-20 * rs0; it++) {
    final Ap = mv(p);
    final al = rs / dot(p, Ap);
    for (var i = 0; i < dof; i++) { u[i] += al * p[i]; r[i] -= al * Ap[i]; }
    final rsN = dot(r, r);
    final be = rsN / rs;
    for (var i = 0; i < dof; i++) { p[i] = r[i] + be * p[i]; }
    rs = rsN;
  }
  // reaction at a support = the load applied there minus the internal force the
  // plate delivers to it, using the original row and the original load
  var reaction = 0.0;
  for (final r0 in cons) {
    final row = savedRows[r0]!;
    var s = 0.0;
    for (var j = 0; j < dof; j++) { if (row[j] != 0) s += row[j] * u[j]; }
    reaction += savedF[r0]! - s;
  }
  var wm = 0.0;
  for (var n = 0; n < nd; n++) { if (u[n * 3].abs() > wm) wm = u[n * 3].abs(); }
  // reaction = load applied at the support minus the internal force delivered
  // there, so it is already positive upward and is returned as it is
  // moments at element centres: kappa = B u_e, M = Db kappa in N.m/m, /1000 for kN.m/m
  var mxMax = 0.0, myMax = 0.0;
  for (final nodes in el) {
    final map = <int>[];
    for (final n in nodes) { map.addAll([n * 3, n * 3 + 1, n * 3 + 2]); }
    final ue = [for (final m in map) u[m]];
    final Nv = acm(D2(0, 1, 0), D2(0, 0, 1), a, b);
    final B = [for (final n in Nv) [n.xx / (a * a), n.yy / (b * b), 2 * n.xy / (a * b)]];
    var kx = 0.0, ky = 0.0;
    for (var i = 0; i < 12; i++) { kx += B[i][0] * ue[i]; ky += B[i][1] * ue[i]; }
    final mx = (d * (kx + nu * ky)).abs() / 1000;
    final my = (d * (ky + nu * kx)).abs() / 1000;
    if (mx > mxMax) mxMax = mx;
    if (my > myMax) myMax = my;
    // remember where each element moment sits, so it can be averaged over a column
    final ci = nodes[0] % (nx + 1), cj = nodes[0] ~/ (nx + 1);
    momentOut.add([x0 + (ci + 0.5) * a2, y0 + (cj + 0.5) * b2, mx, my]);
  }
  return [wm, reaction, it.toDouble(), mxMax, myMax];
}
