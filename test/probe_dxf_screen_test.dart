// Renders the app's own DXF screen for the 157-entity plan3.dxf, with the app's
// own Cairo font, so the picture shows what he would see and not a claim.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/main.dart';

Future<void> _loadFont(String family, String path) async {
  final bytes = File(path).readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
  await loader.load();
}

void main() {
  testWidgets('the DXF screen, rendered', (tester) async {
    await _loadFont('Cairo', 'assets/fonts/Cairo.ttf');
    await _loadFont('Amiri', 'assets/fonts/Amiri-Regular.ttf');
    final raw = String.fromCharCodes(
        File('/workspace/fixtures/plan3-33487b67-d51fa36d.dxf').readAsBytesSync());
    final rep = analyseDxf(raw);

    await tester.binding.setSurfaceSize(const Size(1100, 2400));
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Cairo'),
        home: DxfPage(initial: rep, initialName: 'plan3.dxf', showServer: false),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await boundary.toImage(pixelRatio: 2.0);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    final out = File('/downloads/dxf_screen.png');
    out.writeAsBytesSync(data!.buffer.asUint8List());
    // ignore: avoid_print
    print('PROBE wrote ${out.path} ${out.lengthSync()} bytes');
  }, timeout: const Timeout(Duration(seconds: 90)));
}
