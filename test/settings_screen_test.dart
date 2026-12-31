import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';

Future<void> _loadFonts() async {
  for (final f in [['Cairo', 'assets/fonts/Cairo.ttf'], ['Amiri', 'assets/fonts/Amiri-Regular.ttf']]) {
    final file = File(f[1]);
    if (!file.existsSync()) continue;
    final bytes = file.readAsBytesSync();
    final loader = FontLoader(f[0])..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }
}

void main() {
  testWidgets('settings and structural selector', (tester) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(900, 2500);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pumpAndSettle();
    await expectLater(find.byType(SettingsPage),
        matchesGoldenFile('/tmp/settings-screen.png'));
  });

  testWidgets('prestressed gate shows', (tester) async {
    await _loadFonts();
    app.structuralType = 3;
    tester.view.physicalSize = const Size(900, 2500);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pumpAndSettle();
    expect(find.textContaining('غير جاهزة بعد'), findsOneWidget);
    await expectLater(find.byType(SettingsPage),
        matchesGoldenFile('/tmp/settings-screen-prestressed.png'));
    app.structuralType = 0;
  });
}
