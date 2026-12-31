import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('arabic shapes in the pdf', (tester) async {
    final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final font = pw.Font.ttf(data);
    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a3.landscape,
      margin: pw.EdgeInsets.zero,
      build: (ctx) => pw.Padding(
        padding: const pw.EdgeInsets.all(20),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('المشروع: عمارة سكنية - الدور الأرضي',
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: font, fontSize: 22)),
          pw.SizedBox(height: 10),
          pw.Text('رُسم بواسطة: م. أحمد — روجع بواسطة: —',
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: font, fontSize: 16)),
          pw.SizedBox(height: 10),
          pw.Text('اللوحة 1 من 7   المقياس 1:100   التاريخ 30-12-2026',
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: font, fontSize: 14)),
        ]),
      ),
    ));
    final bytes = await doc.save();
    await tester.runAsync(() => File('/tmp/arabic_pdf.pdf').writeAsBytes(bytes));
    // ignore: avoid_print
    print('ARPDF ${bytes.length}');
  });
}
