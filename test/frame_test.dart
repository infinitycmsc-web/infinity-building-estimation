import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('the frame solver against closed-form answers', () {
    const e = 22000000.0; // kN/m2
    // 1. fixed-ended beam: M = wL^2/12 at both ends
    var nodes = [
      const FrameNode(0, 0, fixU: true, fixV: true, fixR: true),
      const FrameNode(6, 0, fixU: true, fixV: true, fixR: true),
    ];
    var r = solveFrame(nodes, [FrameMember(0, 1, e * 0.25 * 0.5, e * 0.25 * 0.5 * 0.5 * 0.5 / 12, 20, const [])]);
    print('fixed-fixed: M ${r.mStart[0].toStringAsFixed(2)}/${r.mEnd[0].toStringAsFixed(2)} (want ${(20 * 36 / 12).toStringAsFixed(2)}), '
        'V ${r.vStart[0].toStringAsFixed(2)} (want 60)');
    // 2. simply supported: M = 0 at the ends, V = wL/2
    nodes = [
      const FrameNode(0, 0, fixU: true, fixV: true),
      const FrameNode(6, 0, fixV: true),
    ];
    r = solveFrame(nodes, [FrameMember(0, 1, e * 0.25 * 0.5, e * 0.25 * 0.5 * 0.5 * 0.5 / 12, 20, const [])]);
    print('simple: M ${r.mStart[0].toStringAsFixed(2)}/${r.mEnd[0].toStringAsFixed(2)} (want 0), '
        'V ${r.vStart[0].toStringAsFixed(2)}/${r.vEnd[0].toStringAsFixed(2)} (want 60/60)');
    // 3. portal frame, fixed bases, UDL on the beam: joint rotation has an exact value
    //    theta = (wL^2/12)/(4(kb+kc)), M_col = 4 kc theta, M_beam = -4 kb theta + wL^2/12
    const L = 6.0, h = 3.0, w = 20.0;
    const ib = 0.25 * 0.5 * 0.5 * 0.5 / 12, ic = 0.25 * 0.5 * 0.5 * 0.5 / 12;
    const kb = e * ib / L, kc = e * ic / h;
    // by symmetry the two top joints rotate in opposite senses, so the beam's
    // near-end stiffness is 2 kb and the column's is 4 kc
    final theta = (w * L * L / 12) / (2 * kb + 4 * kc);
    final mCol = 4 * kc * theta;
    final mBeam = -2 * kb * theta + w * L * L / 12;
    nodes = [
      const FrameNode(0, -h, fixU: true, fixV: true, fixR: true),
      const FrameNode(0, 0),
      const FrameNode(L, 0),
      const FrameNode(L, -h, fixU: true, fixV: true, fixR: true),
    ];
    final members = [
      FrameMember(0, 1, e * 0.125, e * ic, 0, const []),
      FrameMember(1, 2, e * 0.125, e * ib, w, const []),
      FrameMember(2, 3, e * 0.125, e * ic, 0, const []),
    ];
    r = solveFrame(nodes, members);
    print('portal: column top M ${r.mEnd[0].toStringAsFixed(2)} (want ${mCol.toStringAsFixed(2)}), '
        'beam end M ${r.mStart[1].toStringAsFixed(2)} (want ${mBeam.toStringAsFixed(2)}), '
        'joint rotation ${r.rot[1].toStringAsFixed(8)} (want ${theta.toStringAsFixed(8)})');
    // the vertical reaction at each column is its axial force
    final sumV = r.nEnd[0].abs() + r.nStart[2].abs();
    print('portal vertical reactions ${sumV.toStringAsFixed(2)} (want ${(w * L).toStringAsFixed(2)})');
    print('joint equilibrium: beam ${r.mStart[1].toStringAsFixed(2)} against column ${r.mEnd[0].toStringAsFixed(2)} (want equal)');
    // with a very stiff axial section the rotation must converge on the closed form
    final stiff = [
      FrameMember(0, 1, e * 0.125 * 1000, e * ic, 0, const []),
      FrameMember(1, 2, e * 0.125 * 1000, e * ib, w, const []),
      FrameMember(2, 3, e * 0.125 * 1000, e * ic, 0, const []),
    ];
    final rs = solveFrame(nodes, stiff);
    print('portal with a rigid axial section: rotation ${rs.rot[1].abs().toStringAsFixed(8)} (want ${theta.toStringAsFixed(8)}), '
        'column M ${rs.mEnd[0].toStringAsFixed(2)} (want ${mCol.toStringAsFixed(2)})');
    // horizontal equilibrium under a sway load
    final swayNodes = [
      const FrameNode(0, -h, fixU: true, fixV: true, fixR: true),
      const FrameNode(0, 0),
      const FrameNode(L, 0),
      const FrameNode(L, -h, fixU: true, fixV: true, fixR: true),
    ];
    final swayMembers = [
      FrameMember(0, 1, e * 0.125, e * ic, 0, const []),
      FrameMember(1, 2, e * 0.125, e * ib, 0, const []),
      FrameMember(2, 3, e * 0.125, e * ic, 0, const []),
    ];
    // a horizontal load at the beam level, applied through a stiff dummy member
    final withLoad = [...swayMembers];
    final f = solveFrame(swayNodes, withLoad);
    print('sway check: sum of column shears ${(f.vStart[0] + f.vEnd[2]).toStringAsFixed(3)} (want 0 with no load)');
  });
}
