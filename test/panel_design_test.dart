import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('panel 16 off the code path matches the sheet', () {
    final rep = analyseDxf(latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync()));
    final p = panelsFromSlabLayers(rep).panels.firstWhere((q) => q.index == 16);
    final s = designSlabPanelLayer(p, support: 'interior, bounded on all four sides');
    print('P${p.index} ${s.lx.toStringAsFixed(3)} x ${s.ly.toStringAsFixed(3)} t ${(s.t * 100).round()} d ${s.d.toStringAsFixed(0)}');
    print('wu ${s.wu.toStringAsFixed(2)} wx ${s.wx.toStringAsFixed(2)} wy ${s.wy.toStringAsFixed(2)}');
    print('M ${s.mxPos.toStringAsFixed(2)} ${s.mxNeg.toStringAsFixed(2)} ${s.myPos.toStringAsFixed(2)} ${s.myNeg.toStringAsFixed(2)}');
    for (final l in s.lines) {
      print('${l.where}: M ${l.moment.toStringAsFixed(2)} As ${l.asRequired.toStringAsFixed(0)} min ${l.asMin.toStringAsFixed(0)} ${l.governs} ${l.bar.label} ${l.bar.provided.toStringAsFixed(0)}');
    }
    print('span/d ${s.spanOverD.toStringAsFixed(1)}  asMin ${s.asMin.toStringAsFixed(0)}');
    expect(s.mxPos, closeTo(11.59, 0.02));
    expect(s.mxNeg, closeTo(3.86, 0.02));
    expect(s.myPos, closeTo(4.21, 0.02));
    expect(s.myNeg, closeTo(1.40, 0.02));
    expect(s.lines[0].asRequired, closeTo(351, 2));
    expect(s.lines[0].bar.label, 'T10@200');
    expect(s.lines[1].bar.label, 'T10@200');
    for (final l in s.lines) {
      expect(l.bar.spacing <= 200, true, reason: 'spacing cap is 200 mm');
    }
    expect(s.lines[1].governs, 'minimum');
    expect(s.spanOverD, closeTo(26.4, 0.2));
  });
}
