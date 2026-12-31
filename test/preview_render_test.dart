import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

void main() {
  testWidgets('the preview page paints ink on a phone-sized screen', (tester) async {
    tester.view.physicalSize = const Size(1080, 2000);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final rep = analyseDxf(File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsStringSync());
    await tester.pumpWidget(MaterialApp(home: SheetsPreviewPage(rep: rep)));
    await tester.pumpAndSettle();

    final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary).first);
    final img = await tester.runAsync(() => boundary.toImage());
    final data = await tester.runAsync(
        () => img!.toByteData(format: ui.ImageByteFormat.rawRgba));
    var dark = 0;
    for (var i = 0; i < data!.lengthInBytes; i += 4) {
      if (data.getUint8(i) < 120) dark++;
    }
    // ignore: avoid_print
    print('PREVIEW INK $dark of ${data.lengthInBytes ~/ 4}');
    expect(dark, greaterThan(1000));
  });
}
