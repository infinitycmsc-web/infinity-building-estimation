// The delivered sheet set, inside the app.
//
// These are the sheets as they stand in this build: rendered from the design
// files, not from typed numbers. Each entry names the sheet, and the list says
// what is not in it, so a sheet that does not exist cannot be read as missing
// work that was done.
import 'package:flutter/material.dart';

const Color _navy = Color(0xFF0B1B33);
const Color _gold = Color(0xFFD4A548);

class SheetEntry {
  final String asset;
  final String title;
  final String group;
  const SheetEntry(this.asset, this.title, this.group);
}

const List<SheetEntry> kDeliveredSheets = [
  SheetEntry('assets/sheets/00_set_A_cover.png', 'المجموعة A — الغلاف', 'A'),
  SheetEntry('assets/sheets/01_A25.png', 'A25 — البلاطة المسطحة، الحساب كامل', 'A'),
  SheetEntry('assets/sheets/02_A25_compare.png', 'A25 — مقارنة الطريقة القديمة بالجديدة', 'A'),
  SheetEntry('assets/sheets/03_A25a_comb.png', 'A25a — تسليح الشوكة عند الحد الحر للبروز', 'A'),
  SheetEntry('assets/sheets/04_A1.png', 'A1 — لوحة', 'A'),
  SheetEntry('assets/sheets/05_A2.png', 'A2 — لوحة', 'A'),
  SheetEntry('assets/sheets/06_A3.png', 'A3 — لوحة', 'A'),
  SheetEntry('assets/sheets/07_A4.png', 'A4 — لوحة', 'A'),
  SheetEntry('assets/sheets/08_A5.png', 'A5 — لوحة', 'A'),
  SheetEntry('assets/sheets/09_A6.png', 'A6 — لوحة', 'A'),
  SheetEntry('assets/sheets/10_A7.png', 'A7 — لوحة', 'A'),
  SheetEntry('assets/sheets/11_A8.png', 'A8 — لوحة', 'A'),
  SheetEntry('assets/sheets/12_A9.png', 'A9 — لوحة', 'A'),
  SheetEntry('assets/sheets/13_A10.png', 'A10 — لوحة', 'A'),
  SheetEntry('assets/sheets/14_A11.png', 'A11 — لوحة', 'A'),
  SheetEntry('assets/sheets/15_A12.png', 'A12 — لوحة', 'A'),
  SheetEntry('assets/sheets/16_A13.png', 'A13 — لوحة', 'A'),
  SheetEntry('assets/sheets/17_A14.png', 'A14 — لوحة', 'A'),
  SheetEntry('assets/sheets/18_A15.png', 'A15 — لوحة', 'A'),
  SheetEntry('assets/sheets/19_A16.png', 'A16 — لوحة', 'A'),
  SheetEntry('assets/sheets/20_A17.png', 'A17 — لوحة', 'A'),
  SheetEntry('assets/sheets/21_A18.png', 'A18 — لوحة', 'A'),
  SheetEntry('assets/sheets/22_A19.png', 'A19 — لوحة', 'A'),
  SheetEntry('assets/sheets/23_A20.png', 'A20 — لوحة', 'A'),
  SheetEntry('assets/sheets/24_A21.png', 'A21 — لوحة', 'A'),
  SheetEntry('assets/sheets/25_A22.png', 'A22 — لوحة', 'A'),
  SheetEntry('assets/sheets/26_A23.png', 'A23 — لوحة', 'A'),
  SheetEntry('assets/sheets/27_A24.png', 'A24 — خط 0s14 ارتفاعه صفر، مش لوحة', 'A'),
  SheetEntry('assets/sheets/28_set_B_cover.png', 'المجموعة B — الغلاف', 'B'),
  SheetEntry('assets/sheets/29_B1.png', 'B1 — البلاطة اليمنى', 'B'),
  SheetEntry('assets/sheets/30_beam_list.png', 'قائمة الكمرات — وفيها السؤال', 'B'),
  SheetEntry('assets/sheets/31_top_steel.png', 'الحديد العلوي فوق الأعمدة', 'B'),
];

class SheetsGalleryPage extends StatelessWidget {
  const SheetsGalleryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F6F8),
        appBar: AppBar(
          backgroundColor: _navy,
          title: const Text('اللوحات',
              style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
          centerTitle: true,
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE0E4EA))),
              child: const Text(
                'اللوحات دي هي المجموعة A و B زي ما هي دلوقتي، مرسومة من ملفات التصميم مش من أرقام مكتوبة في الكود. '
                'اضغط على أي لوحة تكبّرها بإصبعين.\n'
                'اللي مش هنا: جدول الكمرات (مستني جواب الست نقط)، والتفاصيل اللي لسه مش محلولة — مش ناقصة من اللوحة، هي لسه ما اتعملتش.',
                style: TextStyle(fontSize: 12.5, height: 1.6, color: Color(0xFF37474F)),
              ),
            ),
            const SizedBox(height: 12),
            ...kDeliveredSheets.map((s) => _card(context, s)),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, SheetEntry s) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _SheetView(s))),
        child: Container(
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE0E4EA))),
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.asset(s.asset,
                    width: 108, height: 76, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                        width: 108,
                        height: 76,
                        color: const Color(0xFFEDEFF3),
                        child: const Icon(Icons.broken_image_outlined, color: Colors.black38))),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.title,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _navy)),
                    const SizedBox(height: 4),
                    Text('المجموعة ${s.group}',
                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF78909C))),
                  ],
                ),
              ),
              const Icon(Icons.zoom_in, color: _gold, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetView extends StatelessWidget {
  final SheetEntry s;
  const _SheetView(this.s);

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: _navy,
          title: Text(s.title, style: const TextStyle(color: Colors.white, fontSize: 14)),
          actions: [
            IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(context).pop()),
          ],
        ),
        body: InteractiveViewer(
          minScale: 0.5,
          maxScale: 6.0,
          child: Center(
            child: Image.asset(s.asset,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Text('الصورة مش موجودة في البيلد ده',
                    style: TextStyle(color: Colors.white70))),
          ),
        ),
      ),
    );
  }
}
