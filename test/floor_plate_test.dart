import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('whole floor plate, equilibrium gate', () {
    final text = latin1.decode(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxfWindow(text, minX: 45, maxX: 70, minY: -5, maxY: 35);
    final inp = readFlatSlab(rep)!;
    for (final h in [0.40, 0.30]) {
      final f = solveFloorPlate(inp, h: h);
      print('h ${h}: live nodes ${f.liveNodes}, supports ${f.supportNodes}, iterations ${f.iterations}, '
          'residual ${f.residual.toStringAsExponential(2)}');
      print('   load ${f.totalLoad.toStringAsFixed(0)} kN, reaction ${f.totalReaction.toStringAsFixed(0)} kN, '
          'ratio ${(f.totalReaction / f.totalLoad).toStringAsFixed(4)}');
      print('   w max ${(f.wMax() * 1000).toStringAsFixed(2)} mm');
    }
  });
}
