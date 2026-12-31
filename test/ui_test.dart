import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinity_estimation/main.dart';
import 'sheets_test.dart' as f;

void main() {
  testWidgets('structural tab runs on the loaded file', (tester) async {
    app.setDxf(analyseDxf(f.fixtureDxf()), 'test.dxf');
    await tester.pumpWidget(const MaterialApp(home: StructuralPage()));
    await tester.pump();
    expect(find.textContaining('النموذج المقروء من ملفك'), findsOneWidget);
    expect(find.textContaining('من الملف'), findsWidgets);
    expect(find.textContaining('معاينة الشيتات السبعة'), findsOneWidget);
  });

  testWidgets('preview pages through the seven sheets', (tester) async {
    final rep = analyseDxf(f.fixtureDxf());
    await tester.pumpWidget(MaterialApp(home: SheetsPreviewPage(rep: rep)));
    await tester.pump();
    expect(find.textContaining('معاينة الشيتات'), findsOneWidget);
    expect(find.textContaining('شيت 1'), findsOneWidget);
    expect(find.textContaining('حفظ DXF'), findsOneWidget);
    expect(find.textContaining('حفظ PDF'), findsOneWidget);
  });
}
