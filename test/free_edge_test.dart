import 'package:flutter_test/flutter_test.dart';

// A stand-alone plate solver on a rectangle, so the free-edge work cannot touch
// the validated floor solver until it passes its own check.
// Domain 0..Lx, 0..Ly on a grid h. Edge types per side: 'S' supported, 'F' free.
class PlateOut {
  final double wMax, mMax, h;
  final int iterations;
  final double residual;
  const PlateOut(this.wMax, this.mMax, this.h, this.iterations, this.residual);
}

PlateOut solveRect(double lx, double ly, double h, double q, double d, double nu,
    {String south = 'S', String north = 'S', String west = 'S', String east = 'S',
    int maxIter = 200000}) {
  final nx = (lx / h).round(), ny = (ly / h).round();
  // ghost ring of 2 on each side
  const g = 2;
  final NX = nx + 1 + 2 * g, NY = ny + 1 + 2 * g;
  double w(int i, int j) => 0.0; // placeholder, replaced below
  final W = List<double>.filled(NX * NY, 0.0);
  int id(int i, int j) => (j + g) * NX + (i + g);
  bool isB(int i, int j) => i == 0 || j == 0 || i == nx || j == ny;
  bool inD(int i, int j) => i >= 0 && j >= 0 && i <= nx && j <= ny;
  String sideOf(int i, int j) {
    if (j == 0) return south;
    if (j == ny) return north;
    if (i == 0) return west;
    if (i == nx) return east;
    return 'I';
  }

  // ghost value from the two free-edge conditions, applied at a boundary node.
  // condition 1: w_nn + nu w_tt = 0
  // condition 2: w_nnn + (2 - nu) w_ntt = 0
  double ghost1(int i, int j, int ni, int nj) {
    // node (i,j) is the boundary, (ni,nj) the inward normal direction step
    final wb = W[id(i, j)];
    final wi = W[id(i + ni, j + nj)];
    // tangential second difference along the edge
    final ti = nj.abs(), tj = ni.abs(); // tangent is perpendicular to normal
    final wp = inD(i + ti, j + tj) ? W[id(i + ti, j + tj)] : wb;
    final wm = inD(i - ti, j - tj) ? W[id(i - ti, j - tj)] : wb;
    final wtt = wp - 2 * wb + wm;
    return 2 * wb - wi - nu * wtt;
  }

  var iter = 0;
  var res = 1.0;
  for (iter = 0; iter < maxIter; iter++) {
    res = 0;
    for (var j = 0; j <= ny; j++) {
      for (var i = 0; i <= nx; i++) {
        final s = sideOf(i, j);
        if (s == 'S') { W[id(i, j)] = 0; continue; }
        final k = id(i, j);
        // neighbours with ghost substitution on free sides
        double G(int ii, int jj) {
          if (inD(ii, jj)) return W[id(ii, jj)];
          // outside the domain: what happens here depends on which edge was crossed.
          final bi = ii < 0 ? 0 : (ii > nx ? nx : ii);
          final bj = jj < 0 ? 0 : (jj > ny ? ny : jj);
          final side = ii < 0 ? west : (ii > nx ? east : (jj < 0 ? south : north));
          if (side == 'S') {
            // simply supported: w = 0 on the edge and zero normal moment there,
            // w_nn + nu w_tt = 0, which with w_b = 0 gives w_ghost = -w_inner - nu h^2 w_tt
            final wb = W[id(bi, bj)];
            final wi = W[id(bi - (ii - bi), bj - (jj - bj))];
            final ti = (jj - bj).abs(), tj = (ii - bi).abs();
            final wp = inD(bi + ti, bj + tj) ? W[id(bi + ti, bj + tj)] : wb;
            final wm = inD(bi - ti, bj - tj) ? W[id(bi - ti, bj - tj)] : wb;
            return -wi - nu * (wp - 2 * wb + wm);
          }
          final ni = (ii - bi).sign.toInt(), nj = (jj - bj).sign.toInt();
          return ghost1(bi, bj, -ni, -nj); // free: the ghost value from the edge conditions
        }
        final target = (q * h * h * h * h / d +
                8 * (G(i - 1, j) + G(i + 1, j) + G(i, j - 1) + G(i, j + 1)) -
                2 * (G(i - 1, j - 1) + G(i + 1, j - 1) + G(i - 1, j + 1) + G(i + 1, j + 1)) -
                (G(i - 2, j) + G(i + 2, j) + G(i, j - 2) + G(i, j + 2))) /
            20;
        final nw = W[k] + 1.7 * (target - W[k]);
        final diff = (nw - W[k]).abs();
        if (diff > res) res = diff;
        W[k] = nw;
      }
    }
    if (res < 1e-13) break;
  }
  var wm = 0.0, mm = 0.0;
  for (var j = 0; j <= ny; j++) {
    for (var i = 0; i <= nx; i++) {
      final v = W[id(i, j)];
      if (v.abs() > wm) wm = v.abs();
      if (i > 0 && i < nx && j > 0 && j < ny) {
        final wxx = (W[id(i + 1, j)] - 2 * v + W[id(i - 1, j)]) / (h * h);
        final wyy = (W[id(i, j + 1)] - 2 * v + W[id(i, j - 1)]) / (h * h);
        final m = (-d * (wxx + nu * wyy)).abs();
        if (m > mm) mm = m;
      }
    }
  }
  return PlateOut(wm, mm, h, iter, res);
}

void main() {
  test('one free edge against three supported, converging with h', () {
    const q = 10900.0, e = 25e9, t = 0.20, nu = 0.2; // q in N/m2 with E in Pa, one convention
    final d = e * t * t * t / (12 * (1 - nu * nu));
    for (final h in [0.40, 0.20]) {
      final sup = solveRect(6.0, 6.0, h, q, d, nu, maxIter: 60000);
      final one = solveRect(6.0, 6.0, h, q, d, nu, south: 'F', maxIter: 60000);
      print('closed form: w ${(0.00406 * q * 36 * 36 / d * 1000).toStringAsFixed(3)} mm   M ${(0.0479 * q * 36 / 1000).toStringAsFixed(2)} kN.m/m');
      print('h $h  supported: w ${(sup.wMax * 1000).toStringAsFixed(3)} mm  M ${sup.mMax.toStringAsFixed(2)}  it ${sup.iterations} res ${sup.residual.toStringAsExponential(1)}');
      print('h $h  one free:  w ${(one.wMax * 1000).toStringAsFixed(3)} mm  M ${one.mMax.toStringAsFixed(2)}  it ${one.iterations} res ${one.residual.toStringAsExponential(1)}');
      print('h $h  ratio free/supported ${(one.wMax / sup.wMax).toStringAsFixed(3)}');
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
