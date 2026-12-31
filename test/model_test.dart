import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  test('estimate on his file uses his columns', () {
    final rep = analyseDxf(File('/workspace/fixtures/structural (1)-5df7a63a-b0cedb6f.dxf').readAsStringSync());
    app.setDxf(rep, 'structural (1).dxf');
    final r = app.result!;
    // ignore: avoid_print
    print('EST cols=${r.cols} stations=${r.plan.stations.length} '
        'area=${r.area.toStringAsFixed(1)} concrete=${r.concreteM3.toStringAsFixed(1)}m3 '
        'perM2=${r.concPerM2.toStringAsFixed(3)} steel=${(r.steelKg / 1000).toStringAsFixed(1)}t '
        'notes=${r.plan.notes.take(2).join(" | ")}');
    expect(r.cols, 29);
  });
}
