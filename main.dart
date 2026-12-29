import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

const String kPricesUrl =
    'https://infinitycmsc-web.github.io/infinity-building-estimation/pricing.json';

const Map<String, double> kDefaultPrices = {
  'concrete': 4050,
  'steel': 41,
  'cement': 210,
  'sand': 440,
  'aggregate': 450,
  'labor': 450,
  'finishing_per_m2': 4750,
  'facade_per_m2': 250,
};

const Map<String, double> kCoefficients = {
  'concrete_m3_per_m2': 0.32,
  'steel_kg_per_m2': 45,
  'cement_bag_per_m2': 2.5,
  'sand_m3_per_m2': 0.12,
  'aggregate_m3_per_m2': 0.18,
};

const Map<String, double> kFinishingMultiplier = {
  'اقتصادي': 0.80,
  'متوسط': 1.00,
  'سوبر لوكس': 1.35,
  'ألترا لوكس': 1.70,
};

const String kDefaultPriceDate = '2026-12-29';

const Map<String, String> kPriceLabels = {
  'concrete': 'خرسانة جاهزة (م³)',
  'steel': 'حديد تسليح (كجم)',
  'cement': 'أسمنت (شيكارة 50 كجم)',
  'sand': 'رمل (م³)',
  'aggregate': 'زلط / سن (م³)',
  'labor': 'مصنعية (م²)',
  'finishing_per_m2': 'تشطيب (م²)',
  'facade_per_m2': 'واجهات (م²)',
};


TextStyle _cairo({
  double? fontSize,
  FontWeight? fontWeight,
  Color? color,
  double? height,
  double? letterSpacing,
}) =>
    TextStyle(
      fontFamily: 'Cairo',
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );

final NumberFormat kNum = NumberFormat('#,##0', 'ar_EG');
final NumberFormat kNum2 = NumberFormat('#,##0.##', 'ar_EG');

String money(num v) => '${kNum.format(v.round())} ج.م';

class Estimate {
  final double area;
  final int floors;
  final double totalArea;
  final String finishing;
  final String buildingType;
  final String governorate;
  final Map<String, double> quantities;
  final Map<String, double> costs;
  final double direct;
  final double admin;
  final double contingency;
  final double total;
  final double adminPercent;
  final double contingencyPercent;

  Estimate({
    required this.area,
    required this.floors,
    required this.totalArea,
    required this.finishing,
    required this.buildingType,
    required this.governorate,
    required this.quantities,
    required this.costs,
    required this.direct,
    required this.admin,
    required this.contingency,
    required this.total,
    required this.adminPercent,
    required this.contingencyPercent,
  });

  double get perM2 => totalArea == 0 ? 0 : total / totalArea;
}

Estimate computeEstimate({
  required double area,
  required int floors,
  required String finishing,
  required String buildingType,
  required String governorate,
  required double adminPercent,
  required double contingencyPercent,
  required Map<String, double> prices,
}) {
  final total = area * floors;
  final q = <String, double>{
    'concrete_m3': total * kCoefficients['concrete_m3_per_m2']!,
    'steel_kg': total * kCoefficients['steel_kg_per_m2']!,
    'cement_bag': total * kCoefficients['cement_bag_per_m2']!,
    'sand_m3': total * kCoefficients['sand_m3_per_m2']!,
    'aggregate_m3': total * kCoefficients['aggregate_m3_per_m2']!,
  };
  final multiplier = kFinishingMultiplier[finishing] ?? 1.0;
  final c = <String, double>{
    'concrete': q['concrete_m3']! * prices['concrete']!,
    'steel': q['steel_kg']! * prices['steel']!,
    'cement': q['cement_bag']! * prices['cement']!,
    'sand': q['sand_m3']! * prices['sand']!,
    'aggregate': q['aggregate_m3']! * prices['aggregate']!,
    'labor': total * prices['labor']!,
    'finishing': total * prices['finishing_per_m2']! * multiplier,
    'facade': total * prices['facade_per_m2']!,
  };
  final direct = c.values.fold<double>(0, (a, b) => a + b);
  final admin = direct * adminPercent / 100;
  final contingency = (direct + admin) * contingencyPercent / 100;
  return Estimate(
    area: area,
    floors: floors,
    totalArea: total,
    finishing: finishing,
    buildingType: buildingType,
    governorate: governorate,
    quantities: q,
    costs: c,
    direct: direct,
    admin: admin,
    contingency: contingency,
    total: direct + admin + contingency,
    adminPercent: adminPercent,
    contingencyPercent: contingencyPercent,
  );
}

const Color kNavy = Color(0xFF101C32);
const Color kNavy2 = Color(0xFF182A48);
const Color kGold = Color(0xFFC6A15B);
const Color kBg = Color(0xFFF3F5F8);
const Color kInk = Color(0xFF172235);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const InfinityApp());
}

class InfinityApp extends StatelessWidget {
  const InfinityApp({super.key});

  @override
  Widget build(BuildContext context) {
    final base = ThemeData.light(useMaterial3: true);
    return MaterialApp(
      title: 'INFINITY',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        scaffoldBackgroundColor: kBg,
        textTheme: base.textTheme.apply(fontFamily: 'Cairo'),
        colorScheme: base.colorScheme.copyWith(
          primary: kNavy,
          secondary: kGold,
          surface: Colors.white,
        ),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _areaCtrl = TextEditingController(text: '150');
  final _floorsCtrl = TextEditingController(text: '4');
  final _adminCtrl = TextEditingController(text: '5');
  final _reserveCtrl = TextEditingController(text: '7');

  String _type = 'سكني';
  String _finishing = 'متوسط';
  String _governorate = 'القاهرة';

  Map<String, double> _prices = Map<String, double>.from(kDefaultPrices);
  String _priceDate = kDefaultPriceDate;
  String _priceOrigin = 'أسعار مدمجة في التطبيق';
  bool _loadingPrices = false;

  Estimate? _result;

  @override
  void initState() {
    super.initState();
    _loadCachedPrices();
    _refreshPrices(silent: true);
  }

  @override
  void dispose() {
    _areaCtrl.dispose();
    _floorsCtrl.dispose();
    _adminCtrl.dispose();
    _reserveCtrl.dispose();
    super.dispose();
  }

  Future<File> _cacheFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/infinity_prices.json');
  }

  Future<void> _loadCachedPrices() async {
    try {
      final f = await _cacheFile();
      if (!await f.exists()) return;
      final data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final prices = (data['unit_prices'] as Map).map(
        (k, v) => MapEntry(k.toString(), (v as num).toDouble()),
      );
      if (!mounted) return;
      setState(() {
        _prices = Map<String, double>.from(kDefaultPrices)..addAll(prices);
        _priceDate = (data['last_updated'] ?? _priceDate).toString();
        _priceOrigin = 'أسعار محفوظة على الجهاز';
      });
    } catch (_) {}
  }

  Future<void> _refreshPrices({bool silent = false}) async {
    setState(() => _loadingPrices = true);
    try {
      final res = await http
          .get(Uri.parse(kPricesUrl))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final prices = (data['unit_prices'] as Map).map(
          (k, v) => MapEntry(k.toString(), (v as num).toDouble()),
        );
        final f = await _cacheFile();
        await f.writeAsString(jsonEncode(data));
        if (!mounted) return;
        setState(() {
          _prices = Map<String, double>.from(kDefaultPrices)..addAll(prices);
          _priceDate = (data['last_updated'] ?? _priceDate).toString();
          _priceOrigin = 'أسعار محدثة من الإنترنت';
        });
      }
    } catch (_) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا يوجد اتصال — يتم استخدام آخر أسعار محفوظة')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingPrices = false);
    }
  }

  void _calculate() {
    final area = double.tryParse(_areaCtrl.text.trim()) ?? 0;
    final floors = int.tryParse(_floorsCtrl.text.trim()) ?? 0;
    if (area <= 0 || floors <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل مسطحًا وعدد أدوار صحيحين')),
      );
      return;
    }
    final admin = double.tryParse(_adminCtrl.text.trim()) ?? 0;
    final reserve = double.tryParse(_reserveCtrl.text.trim()) ?? 0;
    setState(() {
      _result = computeEstimate(
        area: area,
        floors: floors,
        finishing: _finishing,
        buildingType: _type,
        governorate: _governorate,
        adminPercent: admin.clamp(0, 100),
        contingencyPercent: reserve.clamp(0, 100),
        prices: _prices,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              _header(),
              const SizedBox(height: 18),
              _formCard(),
              if (_result != null) ...[
                const SizedBox(height: 18),
                _resultCard(_result!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [kNavy, kNavy2]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: 'INFINITY',
                        style: _cairo(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 2)),
                    TextSpan(
                        text: '.',
                        style: _cairo(
                            fontSize: 24, fontWeight: FontWeight.w800, color: kGold)),
                  ]),
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: _loadingPrices ? null : () => _refreshPrices(),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Row(children: [
                    if (_loadingPrices)
                      const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2, color: kGold))
                    else
                      const Icon(Icons.refresh, size: 14, color: kGold),
                    const SizedBox(width: 6),
                    Text(_priceDate,
                        style: _cairo(fontSize: 11.5, color: Colors.white)),
                  ]),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('حصر كميات وتقدير تكلفة المباني — مصر',
              style: _cairo(fontSize: 12.5, color: const Color(0xFFCBD5E1))),
          const SizedBox(height: 2),
          Text(_priceOrigin,
              style: _cairo(fontSize: 11, color: kGold)),
        ],
      ),
    );
  }

  Widget _formCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE3E8EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('بيانات المشروع',
              style: _cairo(fontSize: 16, fontWeight: FontWeight.w700, color: kInk)),
          const SizedBox(height: 14),
          _label('نوع المبنى'),
          _dropdown(['سكني', 'تجاري', 'إداري', 'صناعي'], _type, (v) => setState(() => _type = v)),
          _label('مسطح الدور (م²)'),
          _textField(_areaCtrl, 'مثال: 150'),
          _label('عدد الأدوار'),
          _textField(_floorsCtrl, 'مثال: 4'),
          _label('مستوى التشطيب'),
          _dropdown(kFinishingMultiplier.keys.toList(), _finishing,
              (v) => setState(() => _finishing = v)),
          _label('المحافظة'),
          _dropdown(['القاهرة', 'الجيزة', 'الإسكندرية', 'القليوبية', 'الدقهلية', 'أخرى'],
              _governorate, (v) => setState(() => _governorate = v)),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('مصروفات إدارية (%)'),
              _textField(_adminCtrl, '5'),
            ])),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('احتياطي (%)'),
              _textField(_reserveCtrl, '7'),
            ])),
          ]),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _calculate,
              style: ElevatedButton.styleFrom(
                backgroundColor: kGold,
                foregroundColor: kInk,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text('احسب التقدير',
                  style: _cairo(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 10),
        child: Text(t,
            style: _cairo(
                fontSize: 12.5, fontWeight: FontWeight.w700, color: kInk)),
      );

  Widget _textField(TextEditingController c, String hint) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textDirection: TextDirection.rtl,
        decoration: InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFFD5DCE6)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFFD5DCE6)),
          ),
        ),
      );

  Widget _dropdown(List<String> items, String value, ValueChanged<String> onChanged) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFD5DCE6)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            value: value,
            items: items
                .map((e) => DropdownMenuItem(
                    value: e,
                    child: Text(e, style: _cairo(fontSize: 14))))
                .toList(),
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      );

  Widget _resultCard(Estimate r) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE3E8EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ملخص التقدير',
              style: _cairo(fontSize: 16, fontWeight: FontWeight.w700, color: kInk)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _stat('إجمالي المسطح', '${kNum.format(r.totalArea)} م²')),
            const SizedBox(width: 10),
            Expanded(child: _stat('تكلفة المتر', money(r.perM2))),
          ]),
          const SizedBox(height: 10),
          _stat('التكلفة التقديرية', money(r.total), highlight: true),
          const SizedBox(height: 18),
          Text('حصر الكميات التقريبي',
              style: _cairo(fontSize: 14, fontWeight: FontWeight.w700, color: kNavy)),
          const SizedBox(height: 8),
          _row('خرسانة', '${kNum2.format(r.quantities['concrete_m3'])} م³'),
          _row('حديد تسليح', '${kNum.format(r.quantities['steel_kg'])} كجم'),
          _row('أسمنت', '${kNum.format(r.quantities['cement_bag'])} شيكارة'),
          _row('رمل', '${kNum2.format(r.quantities['sand_m3'])} م³'),
          _row('زلط / سن', '${kNum2.format(r.quantities['aggregate_m3'])} م³'),
          const SizedBox(height: 18),
          Text('تفصيل التكلفة',
              style: _cairo(fontSize: 14, fontWeight: FontWeight.w700, color: kNavy)),
          const SizedBox(height: 8),
          _row('خرسانة جاهزة', money(r.costs['concrete']!)),
          _row('حديد تسليح', money(r.costs['steel']!)),
          _row('أسمنت', money(r.costs['cement']!)),
          _row('رمل', money(r.costs['sand']!)),
          _row('زلط / سن', money(r.costs['aggregate']!)),
          _row('مصنعية', money(r.costs['labor']!)),
          _row('تشطيب — ${r.finishing}', money(r.costs['finishing']!)),
          _row('واجهات', money(r.costs['facade']!)),
          const Divider(height: 22),
          _row('التكلفة المباشرة', money(r.direct), bold: true),
          _row('مصروفات إدارية (${kNum.format(r.adminPercent)}%)', money(r.admin)),
          _row('احتياطي (${kNum.format(r.contingencyPercent)}%)', money(r.contingency)),
          _row('الإجمالي التقديري', money(r.total), bold: true, big: true),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFF0DFB7)),
            ),
            child: Text(
              'تنبيه: هذا تقدير مبدئي بمعاملات حصر افتراضية، وليس حصرًا تنفيذيًا ولا مقايسة معتمدة. '
              'الأسعار المستخدمة بتاريخ $_priceDate، وأي تغير في السوق بعدها غير مشمول.',
              style: _cairo(fontSize: 11.5, color: const Color(0xFF70551E), height: 1.7),
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => _sharePdf(r),
                icon: const Icon(Icons.picture_as_pdf, size: 18),
                label: Text('مشاركة PDF', style: _cairo(fontSize: 14)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kNavy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _shareText(r),
                icon: const Icon(Icons.share, size: 18),
                label: Text('مشاركة نص', style: _cairo(fontSize: 14)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kNavy,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: const BorderSide(color: Color(0xFFD5DCE6)),
                ),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, {bool highlight = false}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE3E8EF)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: _cairo(fontSize: 11.5, color: const Color(0xFF718096))),
          const SizedBox(height: 6),
          Text(value,
              style: _cairo(
                  fontSize: highlight ? 20 : 17,
                  fontWeight: FontWeight.w700,
                  color: highlight ? const Color(0xFF1F7A4D) : kNavy)),
        ]),
      );

  Widget _row(String label, String value, {bool bold = false, bool big = false}) => Table(
        columnWidths: const {0: FlexColumnWidth(3), 1: IntrinsicColumnWidth()},
        children: [
          TableRow(children: [
            Padding(
              padding: const EdgeInsets.only(left: 10, top: 6, bottom: 6),
              child: Text(label,
                  softWrap: true,
                  style: _cairo(
                      fontSize: big ? 15 : 13,
                      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                      color: kInk)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(value,
                  textAlign: TextAlign.left,
                  softWrap: false,
                  style: _cairo(
                      fontSize: big ? 15 : 13,
                      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                      color: bold ? kNavy : kInk)),
            ),
          ]),
        ],
      );

  String _textReport(Estimate r) {
    final b = StringBuffer()
      ..writeln('INFINITY — تقدير تكلفة مبنى')
      ..writeln('التاريخ: ${DateFormat('d/M/y').format(DateTime.now())}')
      ..writeln('أسعار السوق: $_priceDate')
      ..writeln('———————————————')
      ..writeln('نوع المبنى: ${r.buildingType}')
      ..writeln('المحافظة: ${r.governorate}')
      ..writeln('مسطح الدور: ${kNum.format(r.area)} م² × ${kNum.format(r.floors)} أدوار')
      ..writeln('إجمالي المسطح: ${kNum.format(r.totalArea)} م²')
      ..writeln('مستوى التشطيب: ${r.finishing}')
      ..writeln('———————————————')
      ..writeln('الكميات:')
      ..writeln('خرسانة: ${kNum2.format(r.quantities['concrete_m3'])} م³')
      ..writeln('حديد: ${kNum.format(r.quantities['steel_kg'])} كجم')
      ..writeln('أسمنت: ${kNum.format(r.quantities['cement_bag'])} شيكارة')
      ..writeln('رمل: ${kNum2.format(r.quantities['sand_m3'])} م³')
      ..writeln('زلط: ${kNum2.format(r.quantities['aggregate_m3'])} م³')
      ..writeln('———————————————')
      ..writeln('التكلفة المباشرة: ${money(r.direct)}')
      ..writeln('مصروفات إدارية (${kNum.format(r.adminPercent)}%): ${money(r.admin)}')
      ..writeln('احتياطي (${kNum.format(r.contingencyPercent)}%): ${money(r.contingency)}')
      ..writeln('الإجمالي التقديري: ${money(r.total)}')
      ..writeln('تكلفة المتر: ${money(r.perM2)}')
      ..writeln('———————————————')
      ..writeln('تقدير مبدئي بمعاملات افتراضية، وليس حصرًا تنفيذيًا أو مقايسة معتمدة.');
    return b.toString();
  }

  Future<void> _shareText(Estimate r) async {
    await Share.share(_textReport(r), subject: 'INFINITY — تقدير تكلفة');
  }

  Future<void> _sharePdf(Estimate r) async {
    try {
      final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
      final font = pw.Font.ttf(data);
      final bold = pw.Font.ttf(data);
      final doc = pw.Document();
      final base = pw.TextStyle(font: font, fontSize: 11, color: PdfColors.black);
      final head = pw.TextStyle(font: bold, fontSize: 13, fontWeight: pw.FontWeight.bold);
      final title = pw.TextStyle(font: bold, fontSize: 20, fontWeight: pw.FontWeight.bold);

      pw.Widget kv(String k, String v) => pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [pw.Text(k, style: base), pw.Text(v, style: head)],
            ),
          );

      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          textDirection: pw.TextDirection.rtl,
          margin: const pw.EdgeInsets.all(28),
          build: (ctx) => [
            pw.Text('INFINITY', style: title),
            pw.Text('حصر كميات وتقدير تكلفة المباني — مصر', style: base),
            pw.SizedBox(height: 6),
            pw.Text('أسعار السوق: $_priceDate', style: head),
            pw.Divider(),
            kv('نوع المبنى', r.buildingType),
            kv('المحافظة', r.governorate),
            kv('مسطح الدور', '${kNum.format(r.area)} م²'),
            kv('عدد الأدوار', kNum.format(r.floors)),
            kv('إجمالي المسطح', '${kNum.format(r.totalArea)} م²'),
            kv('مستوى التشطيب', r.finishing),
            pw.Divider(),
            pw.Text('حصر الكميات التقريبي', style: head),
            pw.SizedBox(height: 4),
            kv('خرسانة', '${kNum2.format(r.quantities['concrete_m3'])} م³'),
            kv('حديد تسليح', '${kNum.format(r.quantities['steel_kg'])} كجم'),
            kv('أسمنت', '${kNum.format(r.quantities['cement_bag'])} شيكارة'),
            kv('رمل', '${kNum2.format(r.quantities['sand_m3'])} م³'),
            kv('زلط / سن', '${kNum2.format(r.quantities['aggregate_m3'])} م³'),
            pw.Divider(),
            pw.Text('تفصيل التكلفة', style: head),
            pw.SizedBox(height: 4),
            kv('خرسانة جاهزة', money(r.costs['concrete']!)),
            kv('حديد تسليح', money(r.costs['steel']!)),
            kv('أسمنت', money(r.costs['cement']!)),
            kv('رمل', money(r.costs['sand']!)),
            kv('زلط / سن', money(r.costs['aggregate']!)),
            kv('مصنعية', money(r.costs['labor']!)),
            kv('تشطيب — ${r.finishing}', money(r.costs['finishing']!)),
            kv('واجهات', money(r.costs['facade']!)),
            pw.Divider(),
            kv('التكلفة المباشرة', money(r.direct)),
            kv('مصروفات إدارية (${kNum.format(r.adminPercent)}%)', money(r.admin)),
            kv('احتياطي (${kNum.format(r.contingencyPercent)}%)', money(r.contingency)),
            kv('الإجمالي التقديري', money(r.total)),
            kv('تكلفة المتر', money(r.perM2)),
            pw.SizedBox(height: 10),
            pw.Text(
              'تنبيه: هذا تقدير مبدئي بمعاملات حصر افتراضية، وليس حصرًا تنفيذيًا ولا مقايسة معتمدة. '
              'الأسعار بتاريخ $_priceDate، وأي تغير في السوق بعدها غير مشمول.',
              style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey800),
            ),
          ],
        ),
      );
      final bytes = await doc.save();
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/INFINITY-estimate-$_priceDate.pdf');
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(file.path)],
          subject: 'INFINITY — تقدير تكلفة', text: _textReport(r));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر إنشاء PDF — تم إرسال الملخص النصي')),
      );
      await _shareText(r);
    }
  }
}
