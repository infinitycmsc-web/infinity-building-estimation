import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('arabic room labels draw with the bundled Cairo font', (tester) async {
    final loader = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
    await loader.load();
    tester.view.physicalSize = const Size(900, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.white,
        body: RepaintBoundary(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('غرفة نوم رئيسية ٢٤٫٦ م٢',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 34, color: Colors.black)),
              Text('استقبال + سفرة',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 34, color: Colors.black)),
              Text('طرقة — حمام — مطبخ',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 34, color: Colors.black)),
            ]),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
    final img = await tester.runAsync(() => boundary.toImage());
    final data = await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
    await tester.runAsync(() => File('/tmp/arabic_check.png').writeAsBytes(data!.buffer.asUint8List()));
    var dark = 0;
    final raw = await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.rawRgba));
    for (var i = 0; i < raw!.lengthInBytes; i += 4) {
      if (raw.getUint8(i) < 100) dark++;
    }
    // ignore: avoid_print
    print('ARABIC INK $dark');
    expect(dark, greaterThan(2000));
  });
}
