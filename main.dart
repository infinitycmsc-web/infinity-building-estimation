import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

// ---------------------------------------------------------------- palette
const Color kNavy = Color(0xFF0B1B33);
const Color kNavy2 = Color(0xFF16304F);
const Color kGold = Color(0xFFD4A548);
const Color kGoldSoft = Color(0xFFF3E3BE);
const Color kCream = Color(0xFFF7F4EC);
const Color kBg = Color(0xFFF2F4F7);
const Color kInk = Color(0xFF16233A);
const Color kMuted = Color(0xFF7A869A);
const Color kLine = Color(0xFFE2E7EE);
const Color kGreen = Color(0xFF1E8E5A);
const Color kBlue = Color(0xFF2F6FD0);

// ---------------------------------------------------------------- numbers
final NumberFormat _nf0 = NumberFormat('#,##0', 'en');
final NumberFormat _nf2 = NumberFormat('#,##0.##', 'en');

String n(num v) => _nf0.format(v.round());
String dec(num v) => _nf2.format(v);
String money(num v) => '${n(v)} ج.م';
String qty(num v) => _nf0.format(v.round());
String qty2(num v) => _nf2.format(v);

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

// ---------------------------------------------------------------- settings
class Spec {
  final String key;
  final String label;
  final String unit;
  final double def;
  final String group;
  final String? note;
  const Spec(this.key, this.label, this.unit, this.def, this.group, [this.note]);
}

const String gPrices = 'الأسعار';
const String gConcrete = 'معاملات الخرسانة';
const String gSteel = 'معاملات الحديد';
const String gElements = 'افتراضات العناصر';
const String gProd = 'الإنتاجية والربح';

const List<Spec> kSpecs = [
  Spec('p_concrete', 'خرسانة جاهزة (سعري)', 'ج.م/م³', 2600, gPrices,
      'سعرك أنت — 29 ديسمبر 2026'),
  Spec('p_concrete_pub', 'خرسانة جاهزة (السعر المنشور)', 'ج.م/م³', 4050, gPrices,
      'وزارة الإسكان — نشرة 27 نوفمبر 2026'),
  Spec('p_steel', 'حديد تسليح', 'ج.م/كجم', 41, gPrices, 'اليوم السابع — 29 ديسمبر 2026'),
  Spec('p_cement', 'أسمنت (شيكارة 50 كجم)', 'ج.م', 210, gPrices, 'اليوم السابع — 29 ديسمبر 2026'),
  Spec('p_sand', 'رمل', 'ج.م/م³', 440, gPrices, 'تشطيبي — 28 ديسمبر 2026'),
  Spec('p_aggregate', 'زلط / سن', 'ج.م/م³', 450, gPrices, 'بورصة مصر — 29 ديسمبر 2026'),
  Spec('p_labor', 'مصنعية', 'ج.م/م²', 450, gPrices, 'مشتقة من 900–1100 ج.م/م³ ÷ 0.32'),
  Spec('p_finishing', 'تشطيب (أساس متوسط)', 'ج.م/م²', 4750, gPrices, 'كايا / شلبي — ديسمبر 2026'),
  Spec('p_facade', 'واجهات', 'ج.م/م²', 250, gPrices, 'العلمانية / سعدي — نوفمبر 2026'),
  Spec('cement_kg', 'أسمنت', 'كجم/م³ خرسانة', 350, gConcrete, 'معادلتك'),
  Spec('sand_m3', 'رمل', 'م³/م³ خرسانة', 0.4, gConcrete, 'معادلتك'),
  Spec('agg_m3', 'سن', 'م³/م³ خرسانة', 0.8, gConcrete, 'معادلتك'),
  Spec('steel_foot', 'حديد القواعد', 'كجم/م³', 45, gSteel, 'معادلتك'),
  Spec('steel_col', 'حديد الأعمدة', 'كجم/م³', 120, gSteel, 'معادلتك'),
  Spec('steel_flat', 'حديد الفلات سلاب', 'كجم/م³', 120, gSteel, 'معادلتك'),
  Spec('steel_solid', 'حديد السوليد سلاب', 'كجم/م³', 75, gSteel, 'معادلتك'),
  Spec('bed_rooms', 'عدد غرف النوم', 'غرفة', 3, gElements, 'يولّد المسقط الأفقي'),
  Spec('bath_rooms', 'عدد الحمامات', 'حمام', 2, gElements, 'يولّد المسقط الأفقي'),
  Spec('grid_nx', 'أعمدة في اتجاه الطول', 'عمود', 3, gElements, 'احتياطي — الأعمدة تُوضع من المسقط'),
  Spec('grid_ny', 'أعمدة في اتجاه العرض', 'عمود', 4, gElements, 'احتياطي — الأعمدة تُوضع من المسقط'),
  Spec('foot_l', 'طول القاعدة', 'م', 1.8, gElements, 'افتراض — عدّله'),
  Spec('foot_w', 'عرض القاعدة', 'م', 1.8, gElements, 'افتراض — عدّله'),
  Spec('foot_h', 'سمك القاعدة', 'م', 0.45, gElements, 'افتراض — عدّله'),
  Spec('col_b', 'عرض العمود', 'م', 0.30, gElements, 'افتراض — عدّله'),
  Spec('col_d', 'عمق العمود', 'م', 0.60, gElements, 'افتراض — عدّله'),
  Spec('slab_t', 'سمك البلاطة', 'م', 0.20, gElements, 'افتراض — عدّله'),
  Spec('col_h', 'ارتفاع الدور', 'م', 3.0, gElements, 'افتراض — عدّله'),
  Spec('beam_m3', 'كمرات (سوليد فقط)', 'م³/م²', 0.07, gElements, 'افتراض — عدّله'),
  Spec('open_pct', 'نسبة الفتحات بالواجهة', '%', 15, gElements, 'افتراض — عدّله'),
  Spec('profit_pct', 'هامش الربح', '%', 30, gProd, 'افتراض — عدّله'),
  Spec('prod_day', 'الإنتاجية اليومية', 'م²/يوم', 250, gProd, 'افتراض — عدّله'),
  Spec('days_floor', 'مدة تنفيذ الدور', 'يوم/دور', 45, gProd, 'افتراض — عدّله'),
  Spec('workers', 'عمال لكل 1000 م²', 'عامل', 58, gProd, 'افتراض — عدّله'),
  Spec('techs', 'فنيين لكل 1000 م²', 'فني', 13, gProd, 'افتراض — عدّله'),
];

Map<String, double> defaultSettings() =>
    {for (final s in kSpecs) s.key: s.def};

class AppModel extends ChangeNotifier {
  Map<String, double> v = defaultSettings();
  double get price => v['p_concrete']!;
  bool readyMix = true;
  bool solidSlab = false;
  String buildingType = 'سكني';
  String finishing = 'متوسط';
  String governorate = 'القاهرة';
  double length = 15;
  double width = 10;
  int floors = 4;
  double adminPct = 5;
  double contPct = 7;
  Estimate? result;
  String priceDate = '2026-12-29';
  String priceOrigin = 'أسعار مدمجة في التطبيق';
  String projectNotes = '';
  String qtyNotes = '';
  String costNotes = '';
  String resultNotes = '';

  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/infinity_settings.json');
  }

  Future<void> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final s = m['settings'] as Map<String, dynamic>?;
      if (s != null) {
        for (final e in s.entries) {
          v[e.key] = (e.value as num).toDouble();
        }
      }
      readyMix = (m['ready_mix'] as bool?) ?? readyMix;
      solidSlab = (m['solid_slab'] as bool?) ?? solidSlab;
      buildingType = (m['type'] as String?) ?? buildingType;
      finishing = (m['finishing'] as String?) ?? finishing;
      governorate = (m['gov'] as String?) ?? governorate;
      length = (m['length'] as num?)?.toDouble() ?? length;
      width = (m['width'] as num?)?.toDouble() ?? width;
      floors = (m['floors'] as num?)?.toInt() ?? floors;
      adminPct = (m['admin'] as num?)?.toDouble() ?? adminPct;
      contPct = (m['cont'] as num?)?.toDouble() ?? contPct;
      projectNotes = (m['n1'] as String?) ?? '';
      qtyNotes = (m['n2'] as String?) ?? '';
      costNotes = (m['n3'] as String?) ?? '';
      resultNotes = (m['n4'] as String?) ?? '';
      notifyListeners();
    } catch (_) {}
  }

  Future<void> save() async {
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode({
        'settings': v,
        'ready_mix': readyMix,
        'solid_slab': solidSlab,
        'type': buildingType,
        'finishing': finishing,
        'gov': governorate,
        'length': length,
        'width': width,
        'floors': floors,
        'admin': adminPct,
        'cont': contPct,
        'n1': projectNotes,
        'n2': qtyNotes,
        'n3': costNotes,
        'n4': resultNotes,
      }));
    } catch (_) {}
  }

  void resetPrices() {
    for (final s in kSpecs) {
      if (s.group == gPrices) v[s.key] = s.def;
    }
    save();
    notifyListeners();
  }

  void set(String k, double x) {
    v[k] = x;
    save();
    notifyListeners();
  }

  void calculate() {
    result = computeEstimate(this);
    save();
    notifyListeners();
  }

  double get area => length * width;
  double get totalArea => area * floors;
}

final AppModel app = AppModel();

// ---------------------------------------------------------------- model
class Elem {
  final String label;
  final double volume;
  final double steelKg;
  final String assumption;
  const Elem(this.label, this.volume, this.steelKg, this.assumption);
}

class Line {
  final String label;
  final String group;
  final double qty;
  final String unit;
  final double price;
  final double cost;
  final bool included;
  final String note;
  const Line(this.label, this.group, this.qty, this.unit, this.price, this.cost,
      this.included, this.note);
}

class Estimate {
  final double length, width, area, floors, totalArea, perimeter;
  final double wallArea, facadeArea;
  final List<Elem> elements;
  final List<Line> lines;
  final double direct, admin, contingency, cost, profit, profitPct;
  final double total, perM2;
  final double adminPct, contPct;
  final String finishing, buildingType, governorate, slabLabel;
  final double concreteM3, steelKg, cementKg, sandM3, aggM3;
  final int cols;
  final FloorPlan plan;
  final double concPerM2, steelPerM2;
  final List<String> warnings;
  final double durationMonths, workers, techs;

  Estimate({
    required this.length,
    required this.width,
    required this.area,
    required this.floors,
    required this.totalArea,
    required this.perimeter,
    required this.wallArea,
    required this.facadeArea,
    required this.elements,
    required this.lines,
    required this.direct,
    required this.admin,
    required this.contingency,
    required this.cost,
    required this.profit,
    required this.profitPct,
    required this.total,
    required this.perM2,
    required this.adminPct,
    required this.contPct,
    required this.finishing,
    required this.buildingType,
    required this.governorate,
    required this.slabLabel,
    required this.cols,
    required this.plan,
    required this.concPerM2,
    required this.steelPerM2,
    required this.warnings,
    required this.concreteM3,
    required this.steelKg,
    required this.cementKg,
    required this.sandM3,
    required this.aggM3,
    required this.durationMonths,
    required this.workers,
    required this.techs,
  });

  double cat(String g) =>
      lines.where((l) => l.group == g).fold<double>(0, (a, b) => a + b.cost);
}

double _finishingMultiplier(String level) {
  switch (level) {
    case 'اقتصادي':
      return 0.80;
    case 'متوسط':
      return 1.0;
    case 'سوبر لوكس':
      return 1.35;
    case 'ألترا لوكس':
      return 1.70;
  }
  return 1.0;
}

Estimate computeEstimate(AppModel m) {
  final v = m.v;
  final area = m.length * m.width;
  final totalArea = area * m.floors;
  final perimeter = 2 * (m.length + m.width);
  final wallArea = perimeter * v['col_h']! * m.floors;
  final facadeArea = wallArea * (1 - v['open_pct']! / 100);

  final plan = buildFloorPlan(m.length, m.width, v['bed_rooms']!.round(),
      v['bath_rooms']!.round());
  final cols = plan.cols.length;
  final footEach = v['foot_l']! * v['foot_w']! * v['foot_h']!;
  final colSec = v['col_b']! * v['col_d']!;
  final slabT = v['slab_t']!;
  final beams = m.solidSlab ? totalArea * v['beam_m3']! : 0.0;
  final vSlab = totalArea * slabT + beams;
  final vCol = cols * colSec * v['col_h']! * m.floors;
  final vFoot = cols * footEach;
  final vTot = vSlab + vCol + vFoot;

  final slabRatio = m.solidSlab ? v['steel_solid']! : v['steel_flat']!;
  final sFoot = vFoot * v['steel_foot']!;
  final sCol = vCol * v['steel_col']!;
  final sSlab = vSlab * slabRatio;
  final steelKg = sFoot + sCol + sSlab;

  final cementKg = vTot * v['cement_kg']!;
  final sandM3 = vTot * v['sand_m3']!;
  final aggM3 = vTot * v['agg_m3']!;

  final elements = [
    Elem('قواعد', vFoot, sFoot,
        '${n(cols)} قاعدة × ${dec(v['foot_l']!)}×${dec(v['foot_w']!)}×${dec(v['foot_h']!)} م = ${dec(vFoot)} م³ — حديد ${n(v['steel_foot']!)} كجم/م³'),
    Elem('أعمدة', vCol, sCol,
        '${n(cols)} عمود × ${dec(v['col_b']!)}×${dec(v['col_d']!)} م × ${dec(v['col_h']!)} م × ${n(m.floors)} دور = ${dec(vCol)} م³ — حديد ${n(v['steel_col']!)} كجم/م³'),
    Elem(m.solidSlab ? 'أسقف سوليد سلاب' : 'أسقف فلات سلاب', vSlab, sSlab,
        '${n(totalArea)} م² × ${dec(slabT)} م${m.solidSlab ? ' + كمرات ${dec(v['beam_m3']!)} م³/م²' : ''} = ${dec(vSlab)} م³ — حديد ${n(slabRatio)} كجم/م³'),
  ];

  final lines = <Line>[];
  final concreteCost = m.readyMix ? vTot * v['p_concrete']! : 0.0;
  final materialCost = m.readyMix
      ? 0.0
      : cementKg / 50 * v['p_cement']! + sandM3 * v['p_sand']! + aggM3 * v['p_aggregate']!;

  lines.add(Line(
      m.readyMix ? 'خرسانة جاهزة' : 'مواد خرسانة موقع',
      'هيكل',
      vTot,
      'م³',
      m.readyMix ? v['p_concrete']! : 0,
      concreteCost,
      false,
      m.readyMix
          ? 'يشمل الأسمنت والرمل والزلط — لا تُحسب مرة ثانية'
          : 'أسمنت + رمل + سن محسوبة بالبنود التالية'));

  lines.add(Line('أسمنت', 'هيكل', cementKg / 50, 'شيكارة', v['p_cement']!,
      m.readyMix ? 0 : cementKg / 50 * v['p_cement']!, m.readyMix,
      '${n(cementKg)} كجم ÷ 50 كجم'));

  lines.add(Line('رمل', 'هيكل', sandM3, 'م³', v['p_sand']!,
      m.readyMix ? 0 : sandM3 * v['p_sand']!, m.readyMix,
      '${dec(v['sand_m3']!)} م³ لكل م³ خرسانة'));

  lines.add(Line('زلط / سن', 'هيكل', aggM3, 'م³', v['p_aggregate']!,
      m.readyMix ? 0 : aggM3 * v['p_aggregate']!, m.readyMix,
      '${dec(v['agg_m3']!)} م³ لكل م³ خرسانة'));

  lines.add(Line('حديد تسليح', 'هيكل', steelKg, 'كجم', v['p_steel']!,
      steelKg * v['p_steel']!, false, 'قواعد ${n(sFoot)} + أعمدة ${n(sCol)} + أسقف ${n(sSlab)} كجم'));

  final mult = _finishingMultiplier(m.finishing);
  final finishingCost = totalArea * v['p_finishing']! * mult;
  lines.add(Line('تشطيب — ${m.finishing}', 'تشطيبات', totalArea, 'م²',
      v['p_finishing']! * mult, finishingCost, false,
      'السعر بعد معامل المستوى (${dec(mult)}×)'));

  final laborCost = totalArea * v['p_labor']!;
  lines.add(Line('مصنعية', 'تشطيبات', totalArea, 'م²', v['p_labor']!, laborCost,
      false, 'المصنعية × إجمالي المسطح'));

  final facadeCost = facadeArea * v['p_facade']!;
  lines.add(Line('واجهات', 'واجهات', facadeArea, 'م²', v['p_facade']!,
      facadeCost, false,
      'محيط ${n(perimeter)} م × ${dec(v['col_h']!)} م × ${n(m.floors)} دور − ${n(v['open_pct']!)}٪ فتحات'));

  final direct = concreteCost + materialCost + steelKg * v['p_steel']! + finishingCost + laborCost + facadeCost;
  final admin = direct * m.adminPct / 100;
  final contingency = (direct + admin) * m.contPct / 100;
  final cost = direct + admin + contingency;
  final profit = cost * v['profit_pct']! / 100;
  final total = cost + profit;

  final months = m.floors * v['days_floor']! / 26;

  final concPerM2 = vTot / totalArea;
  final steelPerM2 = steelKg / totalArea;
  final warnings = <String>[];
  if (concPerM2 < 0.25 || concPerM2 > 0.40) {
    warnings.add(
        'الخرسانة ${dec(concPerM2)} م³/م² خارج المدى المعتاد 0.25–0.40 — راجع سمك البلاطة أو مقاسات القواعد والأعمدة.');
  }
  if (steelPerM2 < 45 || steelPerM2 > 65) {
    warnings.add(
        'الحديد ${dec(steelPerM2)} كجم/م² خارج المدى المعتاد للمسكن 45–65 — راجع معاملات الحديد لكل م³ أو سمك البلاطة.');
  }

  return Estimate(
    length: m.length,
    width: m.width,
    area: area,
    floors: m.floors.toDouble(),
    totalArea: totalArea,
    perimeter: perimeter,
    wallArea: wallArea,
    facadeArea: facadeArea,
    elements: elements,
    lines: lines,
    direct: direct,
    admin: admin,
    contingency: contingency,
    cost: cost,
    profit: profit,
    profitPct: v['profit_pct']!,
    total: total,
    perM2: totalArea == 0 ? 0 : total / totalArea,
    adminPct: m.adminPct,
    contPct: m.contPct,
    finishing: m.finishing,
    buildingType: m.buildingType,
    governorate: m.governorate,
    slabLabel: m.solidSlab ? 'سوليد سلاب' : 'فلات سلاب',
    cols: cols,
    plan: plan,
    concPerM2: concPerM2,
    steelPerM2: steelPerM2,
    warnings: warnings,
    concreteM3: vTot,
    steelKg: steelKg,
    cementKg: cementKg,
    sandM3: sandM3,
    aggM3: aggM3,
    durationMonths: months,
    workers: totalArea / 1000 * v['workers']!,
    techs: totalArea / 1000 * v['techs']!,
  );
}


// ---------------------------------------------------------------- app shell
void main() {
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
      home: const SplashPage(),
    );
  }
}

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});
  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  @override
  void initState() {
    super.initState();
    app.load().then((_) {
      app.calculate();
      if (!mounted) return;
      Future.delayed(const Duration(milliseconds: 1400), () {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const RootPage()));
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kNavy,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const CustomPaint(painter: SkylinePainter()),
            SafeArea(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 150,
                    height: 90,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [Color(0xFFF0D38A), kGold, Color(0xFF9C7420)]),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Center(
                      child: Text('∞',
                          style: _cairo(
                              fontSize: 64,
                              fontWeight: FontWeight.w700,
                              color: kNavy)),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text('INFINITY',
                      style: _cairo(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 3)),
                  const SizedBox(height: 8),
                  Text('Building Cost & Quantity Estimation',
                      style: _cairo(fontSize: 13, color: kGoldSoft)),
                  const SizedBox(height: 6),
                  Text('حاسبة تكلفة وحصر المباني باحترافية',
                      style: _cairo(fontSize: 13, color: Colors.white70)),
                  const SizedBox(height: 40),
                  SizedBox(
                    width: 200,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: const LinearProgressIndicator(
                        minHeight: 7,
                        backgroundColor: Color(0xFF22375A),
                        valueColor: AlwaysStoppedAnimation<Color>(kGold),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('جاري التحميل...',
                      style: _cairo(fontSize: 12, color: Colors.white54)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SkylinePainter extends CustomPainter {
  const SkylinePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0xFF14294A);
    final g = Paint()
      ..shader = const LinearGradient(
              colors: [Color(0xFF0B1B33), Color(0xFF17365C)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter)
          .createShader(Rect.fromLTWH(0, size.height * 0.55, size.width,
              size.height * 0.45));
    canvas.drawRect(Rect.fromLTWH(0, size.height * 0.55, size.width,
        size.height * 0.45), g);
    final rnd = math.Random(7);
    var x = 0.0;
    while (x < size.width) {
      final w = 18 + rnd.nextDouble() * 26;
      final h = 30 + rnd.nextDouble() * 150;
      final top = size.height * 0.9 - h;
      canvas.drawRect(Rect.fromLTWH(x, top, w, h), p);
      final win = Paint()..color = kGold.withValues(alpha: 0.35);
      for (var wy = top + 8; wy < size.height * 0.9 - 6; wy += 14) {
        for (var wx = x + 4; wx < x + w - 4; wx += 9) {
          if (rnd.nextDouble() > 0.55) {
            canvas.drawRect(Rect.fromLTWH(wx, wy, 3, 5), win);
          }
        }
      }
      x += w + 6;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class RootPage extends StatefulWidget {
  const RootPage({super.key});
  @override
  State<RootPage> createState() => _RootPageState();
}

class _RootPageState extends State<RootPage> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: IndexedStack(
            index: _i,
            children: const [CalcPage(), DesignPage(), StructuralPage()]),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: kNavy,
            boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 10)],
          ),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                _navItem(0, Icons.calculate_outlined, 'الحساب'),
                _navItem(1, Icons.architecture, 'المعماري'),
                _navItem(2, Icons.grid_on, 'الإنشائي'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(int i, IconData icon, String label) {
    final active = _i == i;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _i = i),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24, color: active ? kGold : Colors.white54),
              const SizedBox(height: 4),
              Text(label,
                  style: _cairo(
                      fontSize: 12,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                      color: active ? kGold : Colors.white54)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- calc page
class CalcPage extends StatefulWidget {
  const CalcPage({super.key});
  @override
  State<CalcPage> createState() => _CalcPageState();
}

class _CalcPageState extends State<CalcPage> {
  late final TextEditingController _len =
      TextEditingController(text: dec(app.length));
  late final TextEditingController _wid =
      TextEditingController(text: dec(app.width));
  late final TextEditingController _flr =
      TextEditingController(text: n(app.floors));
  late final TextEditingController _admin =
      TextEditingController(text: dec(app.adminPct));
  late final TextEditingController _cont =
      TextEditingController(text: dec(app.contPct));
  late final TextEditingController _n1 = TextEditingController(text: app.projectNotes);
  late final TextEditingController _n2 = TextEditingController(text: app.qtyNotes);
  late final TextEditingController _n3 = TextEditingController(text: app.costNotes);
  late final TextEditingController _n4 = TextEditingController(text: app.resultNotes);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final r = app.result;
        return Scaffold(
          backgroundColor: kBg,
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 26),
              children: [
                _header(),
                const SizedBox(height: 14),
                _formCard(),
                if (r != null) ...[
                  const SizedBox(height: 16),
                  _resultCard(r),
                  const SizedBox(height: 16),
                  _qtyCard(r),
                  const SizedBox(height: 16),
                  _timelineCard(r),
                  const SizedBox(height: 16),
                  _reportCard(r),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _header() => Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('INFINITY',
                  style: _cairo(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: kNavy,
                      letterSpacing: 1)),
              Text('حصر كميات وتقدير تكلفة المباني — مصر',
                  style: _cairo(fontSize: 11, color: kMuted)),
            ],
          ),
          const Spacer(),
          InkWell(
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsPage())),
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kLine),
              ),
              child: const Icon(Icons.tune, size: 20, color: kNavy),
            ),
          ),
        ],
      );

  Widget _field(String label, IconData icon, TextEditingController c,
          {String? hint}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: kGold),
                const SizedBox(width: 6),
                Text(label,
                    style: _cairo(
                        fontSize: 12.5, fontWeight: FontWeight.w700, color: kInk)),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: c,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              style: _cairo(fontSize: 14, color: kInk),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: const Color(0xFFFBFCFE),
                hintText: hint,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: kLine)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: kLine)),
              ),
            ),
          ],
        ),
      );

  Widget _picker(String label, IconData icon, List<String> items, String value,
          ValueChanged<String> onChanged) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: kGold),
                const SizedBox(width: 6),
                Text(label,
                    style: _cairo(
                        fontSize: 12.5, fontWeight: FontWeight.w700, color: kInk)),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFBFCFE),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kLine),
              ),
              child: DropdownButton<String>(
                value: value,
                isExpanded: true,
                underline: const SizedBox(),
                icon: const Icon(Icons.expand_more, color: kMuted, size: 20),
                style: _cairo(fontSize: 14, color: kInk),
                items: items
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  onChanged(v);
                  setState(() {});
                },
              ),
            ),
          ],
        ),
      );

  Widget _formCard() {
    final area = (double.tryParse(_len.text) ?? 0) *
        (double.tryParse(_wid.text) ?? 0);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('بيانات المشروع',
              style: _cairo(
                  fontSize: 16, fontWeight: FontWeight.w800, color: kNavy)),
          const SizedBox(height: 14),
          _picker('نوع المبنى', Icons.home_outlined,
              ['سكني', 'تجاري', 'إداري'], app.buildingType, (v) {
            app.buildingType = v;
            app.save();
          }),
          Row(
            children: [
              Expanded(
                  child: _field('الطول (م)', Icons.straighten, _len,
                      hint: '15')),
              const SizedBox(width: 10),
              Expanded(
                  child: _field('العرض (م)', Icons.straighten, _wid, hint: '10')),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: kCream,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(Icons.crop_free, size: 16, color: kGold),
                const SizedBox(width: 6),
                Text('مساحة الدور',
                    style: _cairo(fontSize: 12.5, color: kInk)),
                const Spacer(),
                Text('${dec(area)} م²',
                    style: _cairo(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: kNavy)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _field('عدد الأدوار', Icons.apartment, _flr, hint: '4'),
          _picker('مستوى التشطيب', Icons.star_border,
              ['اقتصادي', 'متوسط', 'سوبر لوكس', 'ألترا لوكس'], app.finishing,
              (v) {
            app.finishing = v;
            app.save();
          }),
          _picker('المحافظة', Icons.place_outlined,
              ['القاهرة', 'الجيزة', 'الإسكندرية', 'القليوبية', 'الدقهلية', 'أخرى'],
              app.governorate, (v) {
            app.governorate = v;
            app.save();
          }),
          Row(
            children: [
              Expanded(
                  child: _field('مصروفات إدارية (%)', Icons.percent, _admin,
                      hint: '5')),
              const SizedBox(width: 10),
              Expanded(
                  child: _field('احتياطي (%)', Icons.shield_outlined, _cont,
                      hint: '7')),
            ],
          ),
          _notesField(_n1, 'ملاحظات على بيانات المشروع'),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _calc,
              icon: const Icon(Icons.calculate_outlined, size: 20),
              label: Text('احسب التكلفة الآن',
                  style: _cairo(fontSize: 16, fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(
                backgroundColor: kGold,
                foregroundColor: kNavy,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _notesField(TextEditingController c, String hint) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: TextField(
          controller: c,
          minLines: 1,
          maxLines: null,
          style: _cairo(fontSize: 12.5, color: kInk),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: const Color(0xFFFBFCFE),
            hintText: hint,
            hintStyle: _cairo(fontSize: 12, color: kMuted),
            prefixIcon: const Icon(Icons.edit_note, size: 18, color: kGold),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: kLine)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: kLine)),
          ),
        ),
      );

  void _calc() {
    final l = double.tryParse(_len.text.trim()) ?? 0;
    final w = double.tryParse(_wid.text.trim()) ?? 0;
    final f = int.tryParse(_flr.text.trim()) ?? 0;
    if (l <= 0 || w <= 0 || f <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('أدخل الطول والعرض وعدد أدوار صحيحين')));
      return;
    }
    app.length = l;
    app.width = w;
    app.floors = f;
    app.adminPct = double.tryParse(_admin.text.trim()) ?? 5;
    app.contPct = double.tryParse(_cont.text.trim()) ?? 7;
    app.projectNotes = _n1.text;
    app.qtyNotes = _n2.text;
    app.costNotes = _n3.text;
    app.resultNotes = _n4.text;
    app.calculate();
    setState(() {});
  }


  Widget _card({required Widget child, EdgeInsets? pad}) => Container(
        padding: pad ?? const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kLine),
        ),
        child: child,
      );

  Widget _statBox(String label, String value, String sub, IconData icon,
          Color tint) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kLine),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: tint),
            const SizedBox(height: 8),
            Text(label, style: _cairo(fontSize: 11.5, color: kMuted)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(value,
                  style: _cairo(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: kNavy)),
            ),
            if (sub.isNotEmpty)
              Text(sub, style: _cairo(fontSize: 11, color: tint)),
          ],
        ),
      );

  Widget _resultCard(Estimate r) {
    final catStruct = r.cat('هيكل');
    final catFinish = r.cat('تشطيبات');
    final catFacade = r.cat('واجهات');
    final catOther = math.max(0.0, r.total - catStruct - catFinish - catFacade);
    final sum = catStruct + catFinish + catFacade + catOther;
    double pc(double x) => sum == 0 ? 0 : x / sum * 100;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('إجمالي تكلفة المشروع',
                        style: _cairo(fontSize: 12.5, color: kMuted)),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(n(r.total),
                          style: _cairo(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: kNavy)),
                    ),
                    Text('ج.م',
                        style: _cairo(fontSize: 12, color: kMuted)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 86,
                height: 86,
                decoration: BoxDecoration(
                  color: kCream,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.apartment, size: 52, color: kNavy),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _statBox(
                    'صافي الربح المتوقع',
                    n(r.profit),
                    '${dec(r.profitPct)}%',
                    Icons.trending_up,
                    kGreen),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _statBox('تكلفة المتر المسطح', n(r.perM2), 'ج.م/م²',
                    Icons.straighten, kGold),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: kNavy,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text('تفاصيل التكلفة الرئيسية',
                textAlign: TextAlign.center,
                style: _cairo(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 120,
                height: 120,
                child: CustomPaint(
                  painter: DonutPainter(
                    values: [catStruct, catFinish, catFacade, catOther],
                    colors: const [kBlue, kGold, kGreen, Color(0xFF8E6BD6)],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    _legend('الهيكل الخرساني', pc(catStruct), kBlue),
                    _legend('التشطيبات', pc(catFinish), kGold),
                    _legend('الواجهات', pc(catFacade), kGreen),
                    _legend('أخرى (إدارة واحتياطي وربح)', pc(catOther),
                        const Color(0xFF8E6BD6)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text('الخرسانة ${dec(r.concPerM2)} م³/م²',
                    style: _cairo(fontSize: 11, color: kInk)),
              ),
              Expanded(
                child: Text('الحديد ${dec(r.steelPerM2)} كجم/م²',
                    textAlign: TextAlign.left,
                    style: _cairo(fontSize: 11, color: kInk)),
              ),
            ],
          ),
          if (r.warnings.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final w in r.warnings)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4E5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF0D3A6)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        size: 15, color: Color(0xFFB4771A)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(w,
                          style: _cairo(
                              fontSize: 10.5,
                              color: const Color(0xFF7A5312),
                              height: 1.6)),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.info_outline, size: 14, color: kMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                    'قطاع مستطيل ${dec(r.length)} م × ${dec(r.width)} م — محيط ${n(r.perimeter)} م',
                    style: _cairo(fontSize: 11, color: kMuted)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legend(String label, double pct, Color color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                    color: color, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 6),
            Expanded(
              child: Text(label,
                  style: _cairo(fontSize: 11.5, color: kInk),
                  overflow: TextOverflow.ellipsis),
            ),
            Text('${n(pct)}%',
                style: _cairo(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: kNavy)),
          ],
        ),
      );

  Widget _qtyCard(Estimate r) => _QtyCard(r: r);

  Widget _timelineCard(Estimate r) {
    final months = r.durationMonths;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_note_outlined, size: 18, color: kGold),
              const SizedBox(width: 6),
              Text('الجدول الزمني والإنتاجية',
                  style: _cairo(
                      fontSize: 15, fontWeight: FontWeight.w800, color: kNavy)),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: kCream,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kGoldSoft),
            ),
            child: Column(
              children: [
                Text('مدة التنفيذ المتوقعة',
                    style: _cairo(fontSize: 12, color: kInk)),
                const SizedBox(height: 4),
                Text('${dec(months)} شهر',
                    style: _cairo(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: kNavy)),
                Text('${n(r.totalArea)} م² ÷ ${n(app.v['prod_day']!)} م²/يوم',
                    style: _cairo(fontSize: 10.5, color: kMuted)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                  child: _statBox('متوسط الإنتاجية اليومية',
                      '${n(app.v['prod_day']!)} م²', 'افتراض قابل للتعديل',
                      Icons.speed, kBlue)),
              const SizedBox(width: 10),
              Expanded(
                  child: _statBox('عدد العمال المطلوب',
                      n(r.workers), 'عامل', Icons.engineering_outlined, kGold)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                  child: _statBox('عدد الفنيين', n(r.techs), 'فني',
                      Icons.handyman_outlined, kGreen)),
              const SizedBox(width: 10),
              Expanded(
                  child: _statBox('إجمالي المسطح', n(r.totalArea), 'م²',
                      Icons.crop_free, kMuted)),
            ],
          ),
          const SizedBox(height: 14),
          Text('درجات التشطيب',
              style: _cairo(
                  fontSize: 13, fontWeight: FontWeight.w700, color: kNavy)),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final lvl in ['اقتصادي', 'متوسط', 'سوبر لوكس', 'ألترا لوكس'])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: InkWell(
                      onTap: () {
                        app.finishing = lvl;
                        app.calculate();
                        setState(() {});
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: app.finishing == lvl ? kNavy : kCream,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(lvl,
                            textAlign: TextAlign.center,
                            style: _cairo(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: app.finishing == lvl
                                    ? Colors.white
                                    : kNavy)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _reportCard(Estimate r) => _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.description_outlined, size: 18, color: kGold),
                const SizedBox(width: 6),
                Text('تقرير المشروع',
                    style: _cairo(
                        fontSize: 15, fontWeight: FontWeight.w800, color: kNavy)),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF7F0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.check_circle, size: 18, color: kGreen),
                      const SizedBox(width: 6),
                      Text('تقرير Excel جاهز',
                          style: _cairo(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: kGreen)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('يحتوي على: الحصر والكميات، التكاليف، الجدول الزمني، الأرباح المتوقعة.',
                      style: _cairo(fontSize: 11, color: kInk)),
                ],
              ),
            ),
            _notesField(_n2, 'ملاحظات على الكميات'),
            _notesField(_n3, 'ملاحظات على التكاليف'),
            _notesField(_n4, 'ملاحظات على النتيجة'),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _excel(r),
                    icon: const Icon(Icons.table_chart_outlined, size: 18),
                    label: Text('تحميل Excel',
                        style: _cairo(fontSize: 13.5)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _pdf(r),
                    icon: const Icon(Icons.picture_as_pdf, size: 18),
                    label: Text('مشاركة PDF', style: _cairo(fontSize: 13.5)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kNavy,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _text(r),
                icon: const Icon(Icons.share_outlined, size: 18),
                label: Text('مشاركة نص', style: _cairo(fontSize: 13.5)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kNavy,
                  side: const BorderSide(color: kLine),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'تقدير مبدئي بمعاملات وافتراضات ظاهرة وقابلة للتعديل، وليس حصرًا تنفيذيًا ولا مقايسة معتمدة. '
              'الأسعار المستخدمة بتاريخ ${app.priceDate}.',
              style: _cairo(fontSize: 10.5, color: kMuted, height: 1.6),
            ),
          ],
        ),
      );

  String _textReport(Estimate r) {
    final b = StringBuffer()
      ..writeln('INFINITY — تقدير تكلفة مبنى')
      ..writeln('التاريخ: ${DateFormat('d/M/y').format(DateTime.now())}')
      ..writeln('أسعار: ${app.priceDate} — ${app.priceOrigin}')
      ..writeln('———————————————')
      ..writeln('نوع المبنى: ${r.buildingType}')
      ..writeln('المحافظة: ${r.governorate}')
      ..writeln('القطاع: ${dec(r.length)} م × ${dec(r.width)} م = ${dec(r.area)} م² × ${n(r.floors)} أدوار')
      ..writeln('إجمالي المسطح: ${n(r.totalArea)} م²')
      ..writeln('مستوى التشطيب: ${r.finishing}')
      ..writeln('نوع البلاطة: ${r.slabLabel}')
      ..writeln('———————————————')
      ..writeln('حصر الكميات:');
    for (final e in r.elements) {
      b.writeln('${e.label}: ${dec(e.volume)} م³ — حديد ${n(e.steelKg)} كجم (${e.assumption})');
    }
    b
      ..writeln('إجمالي الخرسانة: ${dec(r.concreteM3)} م³')
      ..writeln('إجمالي الحديد: ${n(r.steelKg)} كجم (${dec(r.steelKg / 1000)} طن)')
      ..writeln('الأسمنت: ${n(r.cementKg)} كجم (${n(r.cementKg / 50)} شيكارة)')
      ..writeln('الرمل: ${dec(r.sandM3)} م³')
      ..writeln('الزلط / السن: ${dec(r.aggM3)} م³')
      ..writeln('———————————————')
      ..writeln('تفصيل التكلفة:');
    for (final l in r.lines) {
      b.writeln(
          '${l.label}: ${dec(l.qty)} ${l.unit} × ${n(l.price)} = ${n(l.cost)}${l.included ? ' (داخل بند الخرسانة)' : ''}');
    }
    b
      ..writeln('التكلفة المباشرة: ${money(r.direct)}')
      ..writeln('مصروفات إدارية (${dec(r.adminPct)}%): ${money(r.admin)}')
      ..writeln('احتياطي (${dec(r.contPct)}%): ${money(r.contingency)}')
      ..writeln('التكلفة: ${money(r.cost)}')
      ..writeln('صافي الربح المتوقع (${dec(r.profitPct)}%): ${money(r.profit)}')
      ..writeln('الإجمالي: ${money(r.total)}')
      ..writeln('تكلفة المتر: ${money(r.perM2)}')
      ..writeln('مدة التنفيذ: ${dec(r.durationMonths)} شهر')
      ..writeln('———————————————')
      ..writeln('ملاحظات المشروع: ${app.projectNotes.trim().isEmpty ? '—' : app.projectNotes.trim()}')
      ..writeln('ملاحظات الكميات: ${app.qtyNotes.trim().isEmpty ? '—' : app.qtyNotes.trim()}')
      ..writeln('ملاحظات التكاليف: ${app.costNotes.trim().isEmpty ? '—' : app.costNotes.trim()}')
      ..writeln('ملاحظات النتيجة: ${app.resultNotes.trim().isEmpty ? '—' : app.resultNotes.trim()}')
      ..writeln('———————————————')
      ..writeln('تقدير مبدئي بمعاملات افتراضية ظاهرة، وليس حصرًا تنفيذيًا أو مقايسة معتمدة.');
    return b.toString();
  }

  Future<void> _text(Estimate r) async {
    await Share.share(_textReport(r), subject: 'INFINITY — تقدير تكلفة');
  }


  Future<void> _excel(Estimate r) async {
    try {
      final excel = xl.Excel.createExcel();
      final q = excel['الحصر والكميات'];
      q.appendRow([xl.TextCellValue('البند'), xl.TextCellValue('الكمية'), xl.TextCellValue('الوحدة'), xl.TextCellValue('ملاحظة')]);
      for (final e in r.elements) {
        q.appendRow([
          xl.TextCellValue(e.label),
          xl.DoubleCellValue(double.parse(e.volume.toStringAsFixed(2))),
          xl.TextCellValue('م³'),
          xl.TextCellValue(e.assumption),
        ]);
        q.appendRow([
          xl.TextCellValue('حديد ${e.label}'),
          xl.DoubleCellValue(double.parse(e.steelKg.toStringAsFixed(1))),
          xl.TextCellValue('كجم'),
          xl.TextCellValue(''),
        ]);
      }
      q.appendRow([xl.TextCellValue('إجمالي الخرسانة'), xl.DoubleCellValue(double.parse(r.concreteM3.toStringAsFixed(2))), xl.TextCellValue('م³'), xl.TextCellValue('')]);
      q.appendRow([xl.TextCellValue('إجمالي الحديد'), xl.DoubleCellValue(double.parse(r.steelKg.toStringAsFixed(1))), xl.TextCellValue('كجم'), xl.TextCellValue('')]);
      q.appendRow([xl.TextCellValue('الأسمنت'), xl.DoubleCellValue(double.parse((r.cementKg / 50).toStringAsFixed(0))), xl.TextCellValue('شيكارة'), xl.TextCellValue('${n(r.cementKg)} كجم')]);
      q.appendRow([xl.TextCellValue('الرمل'), xl.DoubleCellValue(double.parse(r.sandM3.toStringAsFixed(2))), xl.TextCellValue('م³'), xl.TextCellValue('')]);
      q.appendRow([xl.TextCellValue('الزلط / السن'), xl.DoubleCellValue(double.parse(r.aggM3.toStringAsFixed(2))), xl.TextCellValue('م³'), xl.TextCellValue('')]);

      final c = excel['التكاليف'];
      c.appendRow([xl.TextCellValue('البند'), xl.TextCellValue('الكمية'), xl.TextCellValue('الوحدة'), xl.TextCellValue('سعر الوحدة'), xl.TextCellValue('التكلفة'), xl.TextCellValue('ملاحظة')]);
      for (final l in r.lines) {
        c.appendRow([
          xl.TextCellValue(l.label),
          xl.DoubleCellValue(double.parse(l.qty.toStringAsFixed(2))),
          xl.TextCellValue(l.unit),
          xl.DoubleCellValue(double.parse(l.price.toStringAsFixed(2))),
          xl.DoubleCellValue(double.parse(l.cost.toStringAsFixed(2))),
          xl.TextCellValue(l.note),
        ]);
      }
      c.appendRow([xl.TextCellValue('التكلفة المباشرة'), xl.TextCellValue(''), xl.TextCellValue(''), xl.TextCellValue(''), xl.DoubleCellValue(double.parse(r.direct.toStringAsFixed(2))), xl.TextCellValue('')]);
      c.appendRow([xl.TextCellValue('مصروفات إدارية'), xl.TextCellValue('${dec(r.adminPct)}%'), xl.TextCellValue(''), xl.TextCellValue(''), xl.DoubleCellValue(double.parse(r.admin.toStringAsFixed(2))), xl.TextCellValue('')]);
      c.appendRow([xl.TextCellValue('احتياطي'), xl.TextCellValue('${dec(r.contPct)}%'), xl.TextCellValue(''), xl.TextCellValue(''), xl.DoubleCellValue(double.parse(r.contingency.toStringAsFixed(2))), xl.TextCellValue('')]);
      c.appendRow([xl.TextCellValue('التكلفة'), xl.TextCellValue(''), xl.TextCellValue(''), xl.TextCellValue(''), xl.DoubleCellValue(double.parse(r.cost.toStringAsFixed(2))), xl.TextCellValue('')]);

      final t = excel['الجدول الزمني'];
      t.appendRow([xl.TextCellValue('البند'), xl.TextCellValue('القيمة'), xl.TextCellValue('ملاحظة')]);
      t.appendRow([xl.TextCellValue('مدة التنفيذ (شهر)'), xl.DoubleCellValue(double.parse(r.durationMonths.toStringAsFixed(1))), xl.TextCellValue('المسطح ÷ الإنتاجية ÷ 26 يوم')]);
      t.appendRow([xl.TextCellValue('الإنتاجية اليومية (م²)'), xl.DoubleCellValue(app.v['prod_day']!), xl.TextCellValue('افتراض')]);
      t.appendRow([xl.TextCellValue('عدد العمال'), xl.DoubleCellValue(double.parse(r.workers.toStringAsFixed(0))), xl.TextCellValue('افتراض')]);
      t.appendRow([xl.TextCellValue('عدد الفنيين'), xl.DoubleCellValue(double.parse(r.techs.toStringAsFixed(0))), xl.TextCellValue('افتراض')]);

      final p = excel['الأرباح'];
      p.appendRow([xl.TextCellValue('البند'), xl.TextCellValue('القيمة'), xl.TextCellValue('ملاحظة')]);
      p.appendRow([xl.TextCellValue('التكلفة'), xl.DoubleCellValue(double.parse(r.cost.toStringAsFixed(2))), xl.TextCellValue('')]);
      p.appendRow([xl.TextCellValue('هامش الربح'), xl.TextCellValue('${dec(r.profitPct)}%'), xl.TextCellValue('افتراض قابل للتعديل')]);
      p.appendRow([xl.TextCellValue('صافي الربح'), xl.DoubleCellValue(double.parse(r.profit.toStringAsFixed(2))), xl.TextCellValue('')]);
      p.appendRow([xl.TextCellValue('الإجمالي'), xl.DoubleCellValue(double.parse(r.total.toStringAsFixed(2))), xl.TextCellValue('')]);
      p.appendRow([xl.TextCellValue('تكلفة المتر'), xl.DoubleCellValue(double.parse(r.perM2.toStringAsFixed(2))), xl.TextCellValue('')]);

      final bytes = excel.encode();
      if (bytes == null) throw 'encode failed';
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/INFINITY-report-${DateTime.now().millisecondsSinceEpoch}.xlsx');
      await f.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(f.path)],
          subject: 'INFINITY — تقرير المشروع',
          text: 'تقرير الحصر والتكاليف والجدول الزمني والأرباح');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إنشاء ملف Excel — تم إرسال الملخص النصي')));
      await _text(r);
    }
  }

  Future<void> _pdf(Estimate r) async {
    try {
      final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
      final font = pw.Font.ttf(data);
      final bold = pw.Font.ttf(data);
      final doc = pw.Document();
      final base = pw.TextStyle(font: font, fontSize: 10.5, color: PdfColors.black);
      final head = pw.TextStyle(font: bold, fontSize: 12.5, fontWeight: pw.FontWeight.bold);
      final title = pw.TextStyle(font: bold, fontSize: 20, fontWeight: pw.FontWeight.bold);
      final small = pw.TextStyle(font: font, fontSize: 8, color: PdfColors.grey700);

      pw.Widget kv(String k, String v) => pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [pw.Text(k, style: base), pw.Text(v, style: head)],
            ),
          );

      pw.Widget noteLine(String label, String text) => pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('$label:', style: head),
                pw.SizedBox(height: 2),
                pw.Text(text.trim().isEmpty ? '—' : text.trim(), style: base),
              ],
            ),
          );

      doc.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(26),
        build: (ctx) => [
          pw.Text('INFINITY', style: title),
          pw.Text('حصر كميات وتقدير تكلفة المباني — مصر', style: base),
          pw.SizedBox(height: 4),
          pw.Text('أسعار: ${app.priceDate} — ${app.priceOrigin}', style: head),
          pw.Divider(),
          kv('نوع المبنى', r.buildingType),
          kv('المحافظة', r.governorate),
          kv('القطاع', '${dec(r.length)} م × ${dec(r.width)} م = ${dec(r.area)} م²'),
          kv('عدد الأدوار', n(r.floors)),
          kv('إجمالي المسطح', '${n(r.totalArea)} م²'),
          kv('مستوى التشطيب', r.finishing),
          kv('نوع البلاطة', r.slabLabel),
          pw.Divider(),
          pw.Text('حصر الكميات التفصيلي', style: head),
          pw.SizedBox(height: 4),
          for (final e in r.elements) ...[
            kv('${e.label} — ${dec(e.volume)} م³', 'حديد ${n(e.steelKg)} كجم'),
            pw.Text(e.assumption, style: small),
          ],
          pw.SizedBox(height: 4),
          kv('إجمالي الخرسانة', '${dec(r.concreteM3)} م³'),
          kv('إجمالي الحديد', '${n(r.steelKg)} كجم (${dec(r.steelKg / 1000)} طن)'),
          kv('الأسمنت', '${n(r.cementKg / 50)} شيكارة (${n(r.cementKg)} كجم)'),
          kv('الرمل', '${dec(r.sandM3)} م³'),
          kv('الزلط / السن', '${dec(r.aggM3)} م³'),
          pw.Divider(),
          pw.Text('تفصيل التكلفة', style: head),
          pw.SizedBox(height: 4),
          for (final l in r.lines) ...[
            kv(l.label, l.included ? '٠' : money(l.cost)),
            pw.Text('${dec(l.qty)} ${l.unit} × ${n(l.price)} ج.م · ${l.note}', style: small),
          ],
          pw.Divider(),
          kv('التكلفة المباشرة', money(r.direct)),
          kv('مصروفات إدارية (${dec(r.adminPct)}%)', money(r.admin)),
          kv('احتياطي (${dec(r.contPct)}%)', money(r.contingency)),
          kv('التكلفة', money(r.cost)),
          kv('صافي الربح المتوقع (${dec(r.profitPct)}%)', money(r.profit)),
          kv('الإجمالي', money(r.total)),
          kv('تكلفة المتر', money(r.perM2)),
          pw.Divider(),
          noteLine('ملاحظات المشروع', app.projectNotes),
          noteLine('ملاحظات الكميات', app.qtyNotes),
          noteLine('ملاحظات التكاليف', app.costNotes),
          noteLine('ملاحظات النتيجة', app.resultNotes),
          pw.SizedBox(height: 8),
          pw.Text(
            'تنبيه: هذا تقدير مبدئي بمعاملات وافتراضات ظاهرة وقابلة للتعديل، وليس حصرًا تنفيذيًا ولا مقايسة معتمدة. '
            'سعر الخرسانة الجاهزة يشمل الأسمنت والرمل والزلط فلا تُحسب مرة ثانية. الأسعار بتاريخ ${app.priceDate}.',
            style: pw.TextStyle(font: font, fontSize: 8.5, color: PdfColors.grey800),
          ),
        ],
      ));
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(26),
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text('الواجهة والقطاع', style: head),
            pw.SizedBox(height: 4),
            pw.Text(
                'من الأبعاد المدخلة (${dec(r.length)} م × ${dec(r.width)} م، ${n(r.floors)} أدوار) — للتوضيح فقط وليس تصميمًا معماريًا.',
                style: base),
            pw.SizedBox(height: 10),
            pw.Text('الواجهة', style: head),
            pw.SizedBox(height: 4),
            pw.Container(
              height: 300,
              decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey600, width: 1.2)),
              child: pw.Column(
                children: [
                  for (var f = 0; f < r.floors; f++)
                    pw.Expanded(
                      child: pw.Container(
                        decoration: pw.BoxDecoration(
                          border: pw.Border(
                              bottom: pw.BorderSide(
                                  color: PdfColors.grey500, width: 0.6)),
                        ),
                        child: pw.Center(
                          child: pw.Text(
                              'الدور ${n(r.floors - f)} — ${dec(r.area)} م²',
                              style: base),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('العرض ${dec(r.width)} م', style: base),
                pw.Text('الارتفاع ${dec(r.floors * app.v['col_h']!)} م', style: base),
              ],
            ),
            pw.SizedBox(height: 14),
            pw.Text('القطاع', style: head),
            pw.SizedBox(height: 4),
            pw.Container(
              height: 34.0 * r.floors + 8,
              decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey600, width: 1.2)),
              child: pw.Column(
                children: [
                  for (var f = 0; f < r.floors; f++)
                    pw.Container(
                      height: 34,
                      decoration: pw.BoxDecoration(
                        border: pw.Border(
                            bottom: pw.BorderSide(
                                color: PdfColors.grey500, width: 0.6)),
                      ),
                      child: pw.Center(
                          child: pw.Text(
                              'الدور ${n(r.floors - f)} — ارتفاع ${dec(app.v['col_h']!)} م',
                              style: base)),
                    ),
                ],
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Text('ارتفاع الدور ${dec(app.v['col_h']!)} م — السماكات توضيحية.', style: base),
          ],
        ),
      ));
      final bytes = await doc.save();
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/INFINITY-estimate-${DateTime.now().millisecondsSinceEpoch}.pdf');
      await f.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(f.path)],
          subject: 'INFINITY — تقدير تكلفة', text: _textReport(r));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تعذر إنشاء PDF — تم إرسال الملخص النصي')));
      await _text(r);
    }
  }
}

// ---------------------------------------------------------------- quantities card
class _QtyCard extends StatefulWidget {
  final Estimate r;
  const _QtyCard({required this.r});
  @override
  State<_QtyCard> createState() => _QtyCardState();
}

class _QtyCardState extends State<_QtyCard> {
  int _tab = 0;
  static const _tabs = ['الخرسانات', 'التشطيبات', 'الواجهات'];

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final rows = <List<String>>[];
    if (_tab == 0) {
      rows.add(['البند', 'الكمية', 'الوحدة']);
      for (final e in r.elements) {
        rows.add([e.label, dec(e.volume), 'م³']);
      }
      rows.add(['حديد التسليح', n(r.steelKg), 'كجم']);
      rows.add(['الأسمنت', n(r.cementKg / 50), 'شيكارة']);
      rows.add(['الرمل', dec(r.sandM3), 'م³']);
      rows.add(['الزلط / السن', dec(r.aggM3), 'م³']);
    } else if (_tab == 1) {
      rows.add(['البند', 'الكمية', 'الوحدة']);
      for (final l in r.lines.where((l) => l.group == 'تشطيبات')) {
        rows.add([l.label, dec(l.qty), l.unit]);
      }
    } else {
      rows.add(['البند', 'الكمية', 'الوحدة']);
      rows.add(['مساحة الواجهات', dec(r.facadeArea), 'م²']);
      rows.add(['محيط المبنى', dec(r.perimeter), 'م']);
      rows.add(['ارتفاع المبنى', dec(r.floors * app.v['col_h']!), 'م']);
      for (final l in r.lines.where((l) => l.group == 'واجهات')) {
        rows.add([l.label, dec(l.qty), l.unit]);
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.list_alt, size: 18, color: kGold),
              const SizedBox(width: 6),
              Text('حصر الكميات التفصيلي',
                  style: _cairo(
                      fontSize: 15, fontWeight: FontWeight.w800, color: kNavy)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < _tabs.length; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: InkWell(
                      onTap: () => setState(() => _tab = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: _tab == i ? kNavy : kCream,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(_tabs[i],
                            textAlign: TextAlign.center,
                            style: _cairo(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _tab == i ? Colors.white : kNavy)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < rows.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              decoration: BoxDecoration(
                border: Border(
                    bottom: BorderSide(
                        color: i == 0 ? kLine : const Color(0xFFF0F3F7))),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(rows[i][0],
                        style: _cairo(
                            fontSize: 12,
                            fontWeight:
                                i == 0 ? FontWeight.w700 : FontWeight.w400,
                            color: i == 0 ? kMuted : kInk)),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(rows[i][1],
                        textAlign: TextAlign.center,
                        style: _cairo(
                            fontSize: 12.5,
                            fontWeight:
                                i == 0 ? FontWeight.w700 : FontWeight.w700,
                            color: i == 0 ? kMuted : kNavy)),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(rows[i][2],
                        textAlign: TextAlign.left,
                        style: _cairo(
                            fontSize: 11.5,
                            color: i == 0 ? kMuted : kMuted)),
                  ),
                ],
              ),
            ),
          if (_tab == 0) ...[
            const SizedBox(height: 10),
            Text('كل كمية تتبع معادلة ظاهرة: الحجم × معامل الحديد، والمواد لكل م³ خرسانة.',
                style: _cairo(fontSize: 10.5, color: kMuted)),
          ],
        ],
      ),
    );
  }
}

class DonutPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;
  const DonutPainter({required this.values, required this.colors});

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (a, b) => a + b);
    final rect = Rect.fromLTWH(4, 4, size.width - 8, size.height - 8);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * 2 * math.pi;
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..color = colors[i % colors.length];
      canvas.drawArc(rect, start, sweep, false, p);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant DonutPainter old) => true;
}


// ---------------------------------------------------------------- design page
class DesignPage extends StatefulWidget {
  const DesignPage({super.key});
  @override
  State<DesignPage> createState() => _DesignPageState();
}

class _DesignPageState extends State<DesignPage> {
  double _yaw = -0.7;
  double _pitch = 0.32;
  double _zoom = 1.0;
  double _baseZoom = 1.0;
  Offset _lastFocal = Offset.zero;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final r = app.result;
        return Scaffold(
          backgroundColor: kBg,
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 26),
              children: [
                Row(
                  children: [
                    const Icon(Icons.architecture, size: 22, color: kGold),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('التصميم',
                            style: _cairo(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: kNavy)),
                        Text('الكتلة والواجهة والقطاع من أبعادك',
                            style: _cairo(fontSize: 11, color: kMuted)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (r == null)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: kLine),
                    ),
                    child: Text('أدخل بيانات المشروع في «الحساب» أولًا.',
                        style: _cairo(fontSize: 13, color: kInk)),
                  )
                else ...[
                  const PlanCard(),
                  const SizedBox(height: 16),
                  _massing(r),
                  const SizedBox(height: 16),
                  _drawings(r),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _massing(Estimate r) {
    final h = r.floors * app.v['col_h']!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('تصور كتلي ثلاثي الأبعاد',
                  style: _cairo(
                      fontSize: 15, fontWeight: FontWeight.w800, color: kNavy)),
              const Spacer(),
              InkWell(
                onTap: () => setState(() {
                  _yaw = -0.7;
                  _pitch = 0.32;
                  _zoom = 1.0;
                  _baseZoom = 1.0;
                }),
                child: Text('إعادة الضبط',
                    style: _cairo(fontSize: 11, color: kGold)),
              ),
            ],
          ),
          Text('تصور كتلي لما أدخلته، وليس تصميمًا معماريًا أو تصميمًا تنفيذيًا.',
              style: _cairo(fontSize: 11, color: kMuted, height: 1.6)),
          const SizedBox(height: 10),
          GestureDetector(
            onScaleStart: (d) {
              _baseZoom = _zoom;
              _lastFocal = d.localFocalPoint;
            },
            onScaleUpdate: (d) {
              setState(() {
                _zoom = (_baseZoom * d.scale).clamp(0.5, 3.0);
                final dx = d.localFocalPoint.dx - _lastFocal.dx;
                final dy = d.localFocalPoint.dy - _lastFocal.dy;
                _yaw += dx * 0.01;
                _pitch = (_pitch + dy * 0.01).clamp(-1.2, 1.2);
                _lastFocal = d.localFocalPoint;
              });
            },
            child: AspectRatio(
              aspectRatio: 1.05,
              child: CustomPaint(
                painter: MassingPainter(
                  widthM: r.length,
                  depthM: r.width,
                  heightM: h,
                  floors: r.floors.toInt(),
                  yaw: _yaw,
                  pitch: _pitch,
                  zoom: _zoom,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
              'العرض ${dec(r.length)} م × العمق ${dec(r.width)} م × الارتفاع ${dec(h)} م',
              textAlign: TextAlign.center,
              style: _cairo(fontSize: 11.5, color: kInk)),
        ],
      ),
    );
  }

  Widget _drawings(Estimate r) {
    final h = r.floors * app.v['col_h']!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('الواجهة والقطاع',
              style: _cairo(
                  fontSize: 15, fontWeight: FontWeight.w800, color: kNavy)),
          const SizedBox(height: 10),
          Text('الواجهة',
              textAlign: TextAlign.center,
              style: _cairo(fontSize: 12, color: kInk)),
          const SizedBox(height: 4),
          AspectRatio(
            aspectRatio: 1.6,
            child: CustomPaint(
              painter: ElevationPainter(
                  widthM: r.length,
                  heightM: h,
                  floors: r.floors.toInt(),
                  areaPerFloor: r.area),
            ),
          ),
          const SizedBox(height: 14),
          Text('قطاع',
              textAlign: TextAlign.center,
              style: _cairo(fontSize: 12, color: kInk)),
          const SizedBox(height: 4),
          AspectRatio(
            aspectRatio: 1.6,
            child: CustomPaint(
              painter: SectionPainter(
                  widthM: r.length,
                  heightM: h,
                  floors: r.floors.toInt(),
                  areaPerFloor: r.area),
            ),
          ),
          const SizedBox(height: 6),
          Text('الرسمان من الأبعاد التي أدخلتها، للتوضيح فقط.',
              style: _cairo(fontSize: 11, color: kMuted)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- settings page
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final Map<String, TextEditingController> _c = {};

  @override
  void initState() {
    super.initState();
    for (final s in kSpecs) {
      _c[s.key] = TextEditingController(text: dec(app.v[s.key]!));
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String>[];
    for (final s in kSpecs) {
      if (!groups.contains(s.group)) groups.add(s.group);
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(
          backgroundColor: kNavy,
          foregroundColor: Colors.white,
          title: Text('الأسعار والمعاملات',
              style: _cairo(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 26),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: kCream,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kGoldSoft),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Switch(
                        value: app.readyMix,
                        activeColor: kGold,
                        onChanged: (v) {
                          app.readyMix = v;
                          app.save();
                          app.calculate();
                          setState(() {});
                        },
                      ),
                      Expanded(
                        child: Text(
                            app.readyMix
                                ? 'خرسانة جاهزة — سعر المتر يشمل الأسمنت والرمل والزلط'
                                : 'خرسانة موقع — تُحسب المواد بالبنود',
                            style: _cairo(fontSize: 12, color: kInk)),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Switch(
                        value: app.solidSlab,
                        activeColor: kGold,
                        onChanged: (v) {
                          app.solidSlab = v;
                          app.save();
                          app.calculate();
                          setState(() {});
                        },
                      ),
                      Expanded(
                        child: Text(
                            app.solidSlab
                                ? 'سوليد سلاب — حديد 75 كجم/م³'
                                : 'فلات سلاب — حديد 120 كجم/م³',
                            style: _cairo(fontSize: 12, color: kInk)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (app.result != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kLine),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ما تعنيه افتراضاتك الآن',
                        style: _cairo(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: kNavy)),
                    const SizedBox(height: 6),
                    for (final e in app.result!.elements)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text('${e.label}: ${e.assumption}',
                            style: _cairo(fontSize: 10.5, color: kMuted, height: 1.6)),
                      ),
                    const SizedBox(height: 4),
                    Text(
                        'الإجمالي: ${dec(app.result!.concreteM3)} م³ خرسانة (${dec(app.result!.concPerM2)} م³/م²) — ${n(app.result!.steelKg)} كجم حديد (${dec(app.result!.steelPerM2)} كجم/م²)',
                        style: _cairo(fontSize: 10.5, color: kNavy, height: 1.6)),
                  ],
                ),
              ),
            ],
            for (final g in groups) ...[
              const SizedBox(height: 16),
              Text(g,
                  style: _cairo(
                      fontSize: 14, fontWeight: FontWeight.w800, color: kNavy)),
              const SizedBox(height: 8),
              for (final s in kSpecs.where((s) => s.group == g))
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kLine),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.label,
                                style: _cairo(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: kInk)),
                            if (s.note != null)
                              Text(s.note!,
                                  style: _cairo(fontSize: 10, color: kMuted)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 78,
                        child: TextField(
                          controller: _c[s.key],
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.left,
                          textDirection: TextDirection.ltr,
                          style: _cairo(fontSize: 13, color: kNavy),
                          decoration: InputDecoration(
                            isDense: true,
                            suffixText: s.unit,
                            suffixStyle:
                                _cairo(fontSize: 9, color: kMuted),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 8),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: kLine)),
                            enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: kLine)),
                          ),
                          onSubmitted: (v) {
                            final x = double.tryParse(v.trim());
                            if (x != null) app.set(s.key, x);
                            app.calculate();
                          },
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () {
                app.resetPrices();
                for (final s in kSpecs) {
                  _c[s.key]!.text = dec(app.v[s.key]!);
                }
                app.calculate();
                setState(() {});
              },
              icon: const Icon(Icons.restore, size: 18),
              label: Text('استعادة الأسعار المنشورة',
                  style: _cairo(fontSize: 13)),
              style: OutlinedButton.styleFrom(
                foregroundColor: kNavy,
                side: const BorderSide(color: kLine),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 10),
            Text(
                'الأسعار الافتراضية: خرسانة 2600 (سعرك، 29 ديسمبر 2026) والمنشور 4050 للمرجعية؛ '
                'حديد 41 ج.م/كجم؛ أسمنت 210 ج.م/شيكارة؛ رمل 440؛ زلط 450؛ مصنعية 450 ج.م/م²؛ تشطيب 4750؛ واجهات 250.',
                style: _cairo(fontSize: 10.5, color: kMuted, height: 1.7)),
          ],
        ),
      ),
    );
  }
}


// ---------------------------------------------------------------- structural design
class StructuralPage extends StatelessWidget {
  const StructuralPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final r = app.result;
        return Scaffold(
          backgroundColor: kBg,
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 26),
              children: [
                Row(
                  children: [
                    const Icon(Icons.grid_on, size: 22, color: kGold),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('التصميم الإنشائي',
                            style: _cairo(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: kNavy)),
                        Text('قواعد وأعمدة وبلاطات — ومنها تأتي الكميات',
                            style: _cairo(fontSize: 11, color: kMuted)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (r == null)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: kLine),
                    ),
                    child: Text('أدخل بيانات المشروع في «الحساب» أولًا.',
                        style: _cairo(fontSize: 13, color: kInk)),
                  )
                else ...[
                  _totals(r),
                  const SizedBox(height: 14),
                  _sheet(r, 0, CustomPaint(
                    painter: StructPlanPainter(
                      plan: r.plan,
                      mode: 0,
                      label: 'قواعد',
                      footingL: app.v['foot_l']!,
                      footingW: app.v['foot_w']!,
                    ),
                  )),
                  const SizedBox(height: 14),
                  _sheet(r, 1, CustomPaint(
                    painter: StructPlanPainter(
                      plan: r.plan,
                      mode: 1,
                      label: 'أعمدة',
                    ),
                  )),
                  const SizedBox(height: 14),
                  _sheet(r, 2, CustomPaint(
                    painter: StructPlanPainter(
                      plan: r.plan,
                      mode: 2,
                      label: '${r.slabLabel} — ${dec(app.v['slab_t']!)} م',
                    ),
                  )),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _totals(Estimate r) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kLine),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ملخص العناصر',
                style: _cairo(
                    fontSize: 15, fontWeight: FontWeight.w800, color: kNavy)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                    child: _mini('إجمالي الخرسانة',
                        '${dec(r.concreteM3)} م³', '${dec(r.concPerM2)} م³/م²')),
                const SizedBox(width: 8),
                Expanded(
                    child: _mini('إجمالي الحديد',
                        '${n(r.steelKg / 1000)} طن', '${dec(r.steelPerM2)} كجم/م²')),
              ],
            ),
            if (r.warnings.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final w in r.warnings)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF4E5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFF0D3A6)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.warning_amber_rounded,
                          size: 16, color: Color(0xFFB4771A)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(w,
                            style: _cairo(
                                fontSize: 10.5,
                                color: const Color(0xFF7A5312),
                                height: 1.6)),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      );

  Widget _mini(String label, String value, String sub) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: kCream,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: _cairo(fontSize: 11, color: kMuted)),
            const SizedBox(height: 4),
            Text(value,
                style: _cairo(
                    fontSize: 16, fontWeight: FontWeight.w800, color: kNavy)),
            Text(sub, style: _cairo(fontSize: 10.5, color: kMuted)),
          ],
        ),
      );

  Widget _sheet(Estimate r, int i, Widget drawing) {
    final e = r.elements[i];
    final titles = ['القواعد', 'الأعمدة', 'البلاطات'];
    final subs = [
      'قاعدة تحت كل عمود — ${n(r.cols)} قاعدة',
      'الأعمدة موضوعة من المسقط: ${n(r.plan.stations.length)} محور طول × 4 محاور عرض = ${n(r.cols)} عمود × ${n(r.floors)} أدوار',
      'أطول بحر ${dec(r.plan.maxSpan)} م — كل بحر أطول من 5 م يُضاف له عمود',
      '${r.slabLabel} — سمك ${dec(app.v['slab_t']!)} م',
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titles[i],
              style: _cairo(
                  fontSize: 15, fontWeight: FontWeight.w800, color: kNavy)),
          const SizedBox(height: 2),
          Text(subs[i], style: _cairo(fontSize: 11, color: kMuted)),
          const SizedBox(height: 10),
          AspectRatio(aspectRatio: 1.25, child: drawing),
          const SizedBox(height: 10),
          Text(e.assumption,
              style: _cairo(fontSize: 10.5, color: kMuted, height: 1.6)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text('حجم الخرسانة',
                    style: _cairo(fontSize: 12, color: kInk)),
              ),
              Text('${dec(e.volume)} م³',
                  style: _cairo(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: kNavy)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text('وزن الحديد',
                    style: _cairo(fontSize: 12, color: kInk)),
              ),
              Text('${n(e.steelKg)} كجم',
                  style: _cairo(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: kNavy)),
            ],
          ),
        ],
      ),
    );
  }
}

class FootingPlanPainter extends CustomPainter {
  final double lengthM, widthM, footingL, footingW;
  final int nx, ny;
  const FootingPlanPainter(
      {required this.lengthM,
      required this.widthM,
      required this.nx,
      required this.ny,
      required this.footingL,
      required this.footingW});

  @override
  void paint(Canvas canvas, Size size) {
    final pad = 30.0;
    final w = size.width - pad * 2;
    final h = size.height - pad * 2;
    canvas.drawRect(
        Rect.fromLTWH(pad, pad, w, h),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = kNavy.withValues(alpha: 0.5));
    final fp = Paint()..color = kGold.withValues(alpha: 0.9);
    final sx = w / lengthM;
    final sy = h / widthM;
    for (var i = 0; i < nx; i++) {
      for (var j = 0; j < ny; j++) {
        final x = pad + (nx == 1 ? w / 2 : w * i / (nx - 1));
        final y = pad + (ny == 1 ? h / 2 : h * j / (ny - 1));
        canvas.drawRect(
            Rect.fromCenter(
                center: Offset(x, y), width: footingL * sx, height: footingW * sy),
            fp);
        canvas.drawRect(
            Rect.fromCenter(
                center: Offset(x, y), width: footingL * sx, height: footingW * sy),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = kNavy);
      }
    }
    _lbl(canvas, '${dec(lengthM)} م', Offset(size.width / 2, size.height - 12));
    _lbl(canvas, '${dec(widthM)} م', Offset(12, size.height / 2));
    _lbl(canvas, 'قاعدة ${dec(footingL)}×${dec(footingW)} م',
        Offset(size.width / 2, 12),
        size: 10);
  }

  void _lbl(Canvas canvas, String t, Offset at,
      {double size = 11, Color color = kNavy}) {
    final tp = TextPainter(
      text: TextSpan(
          text: t,
          style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: size,
              color: color,
              fontWeight: FontWeight.w500)),
      textDirection: TextDirection.rtl,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant FootingPlanPainter old) => true;
}

class ColumnGridPainter extends CustomPainter {
  final double lengthM, widthM;
  final int nx, ny;
  const ColumnGridPainter(
      {required this.lengthM,
      required this.widthM,
      required this.nx,
      required this.ny});

  @override
  void paint(Canvas canvas, Size size) {
    final pad = 30.0;
    final w = size.width - pad * 2;
    final h = size.height - pad * 2;
    final grid = Paint()
      ..color = kGold.withValues(alpha: 0.4)
      ..strokeWidth = 0.8;
    for (var i = 0; i < nx; i++) {
      final x = pad + (nx == 1 ? w / 2 : w * i / (nx - 1));
      canvas.drawLine(Offset(x, pad), Offset(x, pad + h), grid);
    }
    for (var j = 0; j < ny; j++) {
      final y = pad + (ny == 1 ? h / 2 : h * j / (ny - 1));
      canvas.drawLine(Offset(pad, y), Offset(pad + w, y), grid);
    }
    canvas.drawRect(
        Rect.fromLTWH(pad, pad, w, h),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = kNavy.withValues(alpha: 0.5));
    final col = Paint()..color = kNavy;
    for (var i = 0; i < nx; i++) {
      for (var j = 0; j < ny; j++) {
        final x = pad + (nx == 1 ? w / 2 : w * i / (nx - 1));
        final y = pad + (ny == 1 ? h / 2 : h * j / (ny - 1));
        canvas.drawRect(
            Rect.fromCenter(center: Offset(x, y), width: 9, height: 15), col);
      }
    }
    _lbl(canvas, '${dec(lengthM)} م', Offset(size.width / 2, size.height - 12));
    _lbl(canvas, '${dec(widthM)} م', Offset(12, size.height / 2));
    _lbl(canvas, '$nx × $ny = ${nx * ny} عمود', Offset(size.width / 2, 12),
        size: 10);
  }

  void _lbl(Canvas canvas, String t, Offset at,
      {double size = 11, Color color = kNavy}) {
    final tp = TextPainter(
      text: TextSpan(
          text: t,
          style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: size,
              color: color,
              fontWeight: FontWeight.w500)),
      textDirection: TextDirection.rtl,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant ColumnGridPainter old) => true;
}

class SlabPlanPainter extends CustomPainter {
  final double lengthM, widthM;
  final int nx, ny;
  final String label;
  const SlabPlanPainter(
      {required this.lengthM,
      required this.widthM,
      required this.nx,
      required this.ny,
      required this.label});

  @override
  void paint(Canvas canvas, Size size) {
    final pad = 30.0;
    final w = size.width - pad * 2;
    final h = size.height - pad * 2;
    canvas.drawRect(
        Rect.fromLTWH(pad, pad, w, h),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = kNavy);
    final line = Paint()
      ..color = kGold.withValues(alpha: 0.5)
      ..strokeWidth = 0.9;
    for (var i = 1; i < nx; i++) {
      final x = pad + w * i / nx;
      canvas.drawLine(Offset(x, pad), Offset(x, pad + h), line);
    }
    for (var j = 1; j < ny; j++) {
      final y = pad + h * j / ny;
      canvas.drawLine(Offset(pad, y), Offset(pad + w, y), line);
    }
    _lbl(canvas, '${dec(lengthM)} م', Offset(size.width / 2, size.height - 12));
    _lbl(canvas, '${dec(widthM)} م', Offset(12, size.height / 2));
    _lbl(canvas, label, Offset(size.width / 2, 12), size: 10);
  }

  void _lbl(Canvas canvas, String t, Offset at,
      {double size = 11, Color color = kNavy}) {
    final tp = TextPainter(
      text: TextSpan(
          text: t,
          style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: size,
              color: color,
              fontWeight: FontWeight.w500)),
      textDirection: TextDirection.rtl,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant SlabPlanPainter old) => true;
}


class _Pt3 {
  final double x, y, z;
  const _Pt3(this.x, this.y, this.z);
}

class MassingPainter extends CustomPainter {
  final double widthM, depthM, heightM;
  final int floors;
  final double yaw, pitch, zoom;

  MassingPainter({
    required this.widthM,
    required this.depthM,
    required this.heightM,
    required this.floors,
    required this.yaw,
    required this.pitch,
    required this.zoom,
  });

  Offset _project(_Pt3 p, Offset center, double scale) {
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final cp = math.cos(pitch), sp = math.sin(pitch);
    final x1 = p.x * cy - p.z * sy;
    final z1 = p.x * sy + p.z * cy;
    final y1 = p.y * cp - z1 * sp;
    final z2 = p.y * sp + z1 * cp;
    return Offset(center.dx + x1 * scale, center.dy - y1 * scale + z2 * scale * 0.0);
  }

  double _depth(_Pt3 p) {
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final cp = math.cos(pitch), sp = math.sin(pitch);
    final x1 = p.x * cy - p.z * sy;
    final z1 = p.x * sy + p.z * cy;
    final y1 = p.y * cp - z1 * sp;
    return p.y * sp + z1 * cp;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.56);
    final maxDim = math.max(math.max(widthM, depthM), heightM);
    final scale = (math.min(size.width, size.height) * 0.62 / maxDim) * zoom;

    final hw = widthM / 2, hd = depthM / 2;
    final v = <_Pt3>[
      _Pt3(-hw, 0, -hd), _Pt3(hw, 0, -hd), _Pt3(hw, 0, hd), _Pt3(-hw, 0, hd),
      _Pt3(-hw, heightM, -hd), _Pt3(hw, heightM, -hd), _Pt3(hw, heightM, hd), _Pt3(-hw, heightM, hd),
    ];
    final faces = <List<int>>[
      [4, 5, 6, 7], // top
      [0, 1, 5, 4], // front
      [1, 2, 6, 5], // right
      [2, 3, 7, 6], // back
      [3, 0, 4, 7], // left
    ];
    final faceColors = <Color>[
      kGold.withValues(alpha: 0.92),
      const Color(0xFF1B2C4B),
      const Color(0xFF22385E),
      const Color(0xFF16243D),
      const Color(0xFF2A4066),
    ];

    final order = List<int>.generate(faces.length, (i) => i);
    order.sort((a, b) {
      double da = 0, db = 0;
      for (final i in faces[a]) {
        da += _depth(v[i]);
      }
      for (final i in faces[b]) {
        db += _depth(v[i]);
      }
      da /= faces[a].length;
      db /= faces[b].length;
      return da.compareTo(db);
    });

    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = kGold.withValues(alpha: 0.85);

    for (final fi in order) {
      final path = Path();
      final idx = faces[fi];
      for (var k = 0; k < idx.length; k++) {
        final o = _project(v[idx[k]], center, scale);
        if (k == 0) {
          path.moveTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      path.close();
      canvas.drawPath(path, Paint()..color = faceColors[fi]);
      canvas.drawPath(path, edge);
    }

    // floor lines on the two visible side faces
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = kGold.withValues(alpha: 0.35);
    for (var f = 1; f < floors; f++) {
      final y = heightM * f / floors;
      for (final pair in [
        [_Pt3(-hw, y, -hd), _Pt3(hw, y, -hd)],
        [_Pt3(hw, y, -hd), _Pt3(hw, y, hd)],
      ]) {
        final a = _project(pair[0], center, scale);
        final b = _project(pair[1], center, scale);
        canvas.drawLine(a, b, line);
      }
    }

    // labels
    void label(String text, Offset at, {bool bold = false}) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            color: kInk,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    }

    final baseLeft = _project(_Pt3(-hw, 0, hd), center, scale);
    final baseRight = _project(_Pt3(hw, 0, hd), center, scale);
    label('${qty(widthM)} م', Offset((baseLeft.dx + baseRight.dx) / 2, baseRight.dy + 14));

    final topCorner = _project(_Pt3(hw, heightM, -hd), center, scale);
    label('${qty(heightM)} م', Offset(topCorner.dx + 26, (topCorner.dy + baseRight.dy) / 2));
    label('${qty(floors.toDouble())} أدوار', Offset(size.width / 2, 14), bold: true);
  }

  @override
  bool shouldRepaint(covariant MassingPainter old) =>
      old.yaw != yaw || old.pitch != pitch || old.zoom != zoom ||
      old.widthM != widthM || old.heightM != heightM || old.floors != floors;
}

class ElevationPainter extends CustomPainter {
  final double widthM, heightM, areaPerFloor;
  final int floors;
  ElevationPainter({required this.widthM, required this.heightM, required this.floors, required this.areaPerFloor});

  @override
  void paint(Canvas canvas, Size size) {
    const padL = 46.0, padR = 18.0, padT = 26.0, padB = 26.0;
    final availW = size.width - padL - padR;
    final availH = size.height - padT - padB;
    final scale = math.min(availW / widthM, availH / heightM);
    final w = widthM * scale;
    final h = heightM * scale;
    final left = padL + (availW - w) / 2;
    final top = padT + (availH - h) / 2;

    final body = Rect.fromLTWH(left, top, w, h);
    canvas.drawRect(body, Paint()..color = const Color(0xFFF2F5F9));
    canvas.drawRect(body, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..color = kNavy);

    final line = Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = kGold.withValues(alpha: 0.8);
    for (var f = 1; f < floors; f++) {
      final y = top + h * f / floors;
      canvas.drawLine(Offset(left, y), Offset(left + w, y), line);
    }

    void label(String t, Offset at, {double size = 11, Color color = kInk, bool bold = false}) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontFamily: 'Cairo', fontSize: size, color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    }

    label('الواجهة', Offset(size.width / 2, 12), size: 12, bold: true);
    label('${qty(widthM)} م', Offset(left + w / 2, top + h + 14));
    label('${qty(heightM)} م', Offset(left - 26, top + h / 2));
    for (var f = 0; f < floors; f++) {
      final y = top + h * (f + 0.5) / floors;
      label('الدور ${qty((floors - f).toDouble())}', Offset(left + w / 2, y), size: 10, color: const Color(0xFF44536B));
    }
  }

  @override
  bool shouldRepaint(covariant ElevationPainter old) => old.widthM != widthM || old.heightM != heightM || old.floors != floors;
}

class SectionPainter extends CustomPainter {
  final double widthM, heightM, areaPerFloor;
  final int floors;
  SectionPainter({required this.widthM, required this.heightM, required this.floors, required this.areaPerFloor});

  @override
  void paint(Canvas canvas, Size size) {
    const padL = 46.0, padR = 18.0, padT = 26.0, padB = 26.0;
    final availW = size.width - padL - padR;
    final availH = size.height - padT - padB;
    final scale = math.min(availW / widthM, availH / heightM);
    final w = widthM * scale;
    final h = heightM * scale;
    final left = padL + (availW - w) / 2;
    final top = padT + (availH - h) / 2;

    final body = Rect.fromLTWH(left, top, w, h);
    canvas.drawRect(body, Paint()..color = const Color(0xFFEDF1F7));
    canvas.drawRect(body, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..color = kNavy);

    final slab = Paint()..color = kNavy.withValues(alpha: 0.85);
    final slabH = math.max(2.0, h / heightM * 0.18);
    for (var f = 0; f <= floors; f++) {
      final y = top + h * f / floors;
      canvas.drawRect(Rect.fromLTWH(left, y - slabH / 2, w, slabH), slab);
    }

    void label(String t, Offset at, {double size = 11, Color color = kInk, bool bold = false}) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontFamily: 'Cairo', fontSize: size, color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    }

    label('قطاع', Offset(size.width / 2, 12), size: 12, bold: true);
    label('${qty(widthM)} م', Offset(left + w / 2, top + h + 14));
    label('${qty(heightM / math.max(floors, 1))} م', Offset(left - 26, top + h * 0.5 / floors + h * 0.5 / floors));
    for (var f = 0; f < floors; f++) {
      final y = top + h * (f + 0.5) / floors;
      label('${qty(areaPerFloor)} م²', Offset(left + w / 2, y), size: 10, color: const Color(0xFF44536B));
    }
  }

  @override
  bool shouldRepaint(covariant SectionPainter old) => old.widthM != widthM || old.heightM != heightM || old.floors != floors;
}



// ---------------------------------------------------------------- architectural plan
class Room {
  final String name;
  final String kind; // reception | bed | bath | kitchen | stairs | hall
  final double x, y, w, h;
  const Room(this.name, this.kind, this.x, this.y, this.w, this.h);
  double get area => w * h;
  double get x2 => x + w;
  double get y2 => y + h;
}

class PlanCol {
  final double x, y;
  const PlanCol(this.x, this.y);
}

class FloorPlan {
  final double length, width, corridorW, rowDepth;
  final List<Room> rooms;
  final List<double> stations;
  final List<PlanCol> cols;
  final List<String> notes;
  const FloorPlan({
    required this.length,
    required this.width,
    required this.corridorW,
    required this.rowDepth,
    required this.rooms,
    required this.stations,
    required this.cols,
    required this.notes,
  });
  double get corridorY1 => rowDepth;
  double get corridorY2 => rowDepth + corridorW;
  double get corridorArea => length * corridorW;
  double get builtArea => rooms.fold<double>(0, (a, r) => a + r.area);
  double get maxSpan {
    var m = 0.0;
    for (var i = 1; i < stations.length; i++) {
      final d = stations[i] - stations[i - 1];
      if (d > m) m = d;
    }
    return m;
  }
}

class _Slot {
  final String name;
  final String kind;
  final double want;
  final double minW;
  final bool flex;
  _Slot(this.name, this.kind, this.want, this.minW, {this.flex = false});
}

List<double> _fitWidths(List<_Slot> s, double L) {
  var w = s.map((e) => e.want).toList();
  final sum = w.fold<double>(0, (a, b) => a + b);
  if (sum < L) {
    final extra = L - sum;
    var idx = [
      for (var i = 0; i < s.length; i++)
        if (s[i].flex) i
    ];
    if (idx.isEmpty) {
      idx = [
        for (var i = 0; i < s.length; i++)
          if (s[i].kind == 'bed' || s[i].kind == 'reception' || s[i].kind == 'hall') i
      ];
    }
    if (idx.isEmpty) idx = [for (var i = 0; i < s.length; i++) i];
    final base = idx.fold<double>(0, (a, i) => a + w[i]);
    for (final i in idx) {
      w[i] += extra * (w[i] / base);
    }
  } else if (sum > L) {
    var over = sum - L;
    final order = [
      for (var i = 0; i < s.length; i++)
        if (!s[i].flex && s[i].kind != 'stairs') i,
      for (var i = 0; i < s.length; i++)
        if (s[i].flex || s[i].kind == 'stairs') i,
    ];
    for (final i in order) {
      if (over <= 0) break;
      final room = w[i] - s[i].minW;
      if (room <= 0) continue;
      final take = math.min(room, over);
      w[i] -= take;
      over -= take;
    }
    if (over > 0) {
      final tot = w.fold<double>(0, (a, b) => a + b);
      w = w.map((e) => e * (L / tot)).toList();
    }
  }
  return w;
}

FloorPlan buildFloorPlan(double L, double W, int beds, int baths) {
  final notes = <String>[];
  final safeL = L <= 0 ? 15.0 : L;
  final safeW = W <= 0 ? 10.0 : W;
  final b = beds < 1 ? 1 : beds;
  final ba = baths < 1 ? 1 : baths;
  final corridorW = safeW >= 9 ? 1.4 : (safeW >= 7 ? 1.2 : 1.0);
  var rowDepth = (safeW - corridorW) / 2;
  if (rowDepth < 2.8) rowDepth = 2.8;

  final bedsA = (b + 1) ~/ 2;
  final bedsB = b - bedsA;
  final bathsA = ba >= 2 ? 1 : 0;
  final bathsB = ba - bathsA;

  final rowA = <_Slot>[
    _Slot('استقبال', 'reception', 5.5, 3.5, flex: true),
    for (var i = 0; i < bedsA; i++)
      _Slot('غرفة نوم ${i + 1}', 'bed', i == 0 ? 4.0 : 3.5, 2.8),
    if (bathsA > 0) _Slot('حمام 1', 'bath', 2.0, 1.6),
  ];
  final rowB = <_Slot>[
    _Slot('مطبخ', 'kitchen', 3.0, 2.2),
    for (var i = 0; i < bedsB; i++)
      _Slot('غرفة نوم ${bedsA + i + 1}', 'bed', 4.0, 2.8),
    if (bathsB > 0) _Slot('حمام ${bathsA + 1}', 'bath', 2.0, 1.6),
    _Slot('سلم', 'stairs', 2.6, 2.2),
    _Slot('صالة', 'hall', 3.4, 2.4, flex: true),
  ];

  final wA = _fitWidths(rowA, safeL);
  final wB = _fitWidths(rowB, safeL);

  final rooms = <Room>[];
  var x = 0.0;
  for (var i = 0; i < rowA.length; i++) {
    rooms.add(Room(rowA[i].name, rowA[i].kind, x, 0, wA[i], rowDepth));
    x += wA[i];
  }
  x = 0.0;
  for (var i = 0; i < rowB.length; i++) {
    rooms.add(Room(rowB[i].name, rowB[i].kind, x, rowDepth + corridorW, wB[i], rowDepth));
    x += wB[i];
  }

  final raw = <double>{0.0, safeL};
  var acc = 0.0;
  for (var i = 0; i < wA.length; i++) {
    acc += wA[i];
    raw.add(acc);
  }
  acc = 0.0;
  for (var i = 0; i < wB.length; i++) {
    acc += wB[i];
    raw.add(acc);
  }
  final sorted = raw.toList()..sort();
  final stations = <double>[];
  for (final s in sorted) {
    if (stations.isEmpty || (s - stations.last) >= 2.0) {
      stations.add(s);
    } else {
      stations[stations.length - 1] = (stations.last + s) / 2;
    }
  }
  // no bay longer than 5 m without a column line
  final filled = <double>[stations.first];
  for (var i = 1; i < stations.length; i++) {
    final d = stations[i] - stations[i - 1];
    if (d > 5.0) {
      final parts = (d / 5.0).ceil();
      for (var k = 1; k < parts; k++) {
        filled.add(stations[i - 1] + d * k / parts);
      }
    }
    filled.add(stations[i]);
  }

  final ys = [0.0, rowDepth, rowDepth + corridorW, rowDepth + corridorW + rowDepth];
  final cols = <PlanCol>[
    for (final sx in filled)
      for (final sy in ys) PlanCol(sx, sy)
  ];

  if (rowDepth * 2 + corridorW > safeW + 0.01) {
    notes.add('العرض ${dec(safeW)} م ضيق على صفّين وطرقة — تم تصغير عمق الغرف إلى ${dec(rowDepth)} م.');
  }
  if (filled.length > 1) {
    final mx = (() {
      var m = 0.0;
      for (var i = 1; i < filled.length; i++) {
        final d = filled[i] - filled[i - 1];
        if (d > m) m = d;
      }
      return m;
    })();
    notes.add('أطول بحر بين الأعمدة ${dec(mx)} م — لا يزيد عن 5.0 م بدون عمود أو كمرة.');
  }

  return FloorPlan(
    length: safeL,
    width: rowDepth * 2 + corridorW,
    corridorW: corridorW,
    rowDepth: rowDepth,
    rooms: rooms,
    stations: filled,
    cols: cols,
    notes: notes,
  );
}

class PlanPainter extends CustomPainter {
  final FloorPlan plan;
  final bool showCols;
  final bool showDims;
  const PlanPainter({required this.plan, this.showCols = false, this.showDims = true});

  @override
  void paint(Canvas canvas, Size size) {
    final p = plan;
    const pad = 26.0;
    final sx = (size.width - pad * 2) / p.length;
    final sy = (size.height - pad * 2) / p.width;
    final s = math.min(sx, sy);
    final ox = (size.width - p.length * s) / 2;
    final oy = (size.height - p.width * s) / 2;
    Offset pt(double x, double y) => Offset(ox + x * s, oy + y * s);
    Rect rect(double x, double y, double w, double h) =>
        Rect.fromPoints(pt(x, y), pt(x + w, y + h));

    final fill = Paint()..style = PaintingStyle.fill;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = kNavy
      ..strokeWidth = 1.0;

    // corridor
    canvas.drawRect(
        rect(0, p.corridorY1, p.length, p.corridorW),
        Paint()
          ..style = PaintingStyle.fill
          ..color = const Color(0xFFEFF2F6));

    for (final r in p.rooms) {
      fill.color = r.kind == 'bath'
          ? const Color(0xFFE8F1F7)
          : r.kind == 'kitchen'
              ? const Color(0xFFF6F1E6)
              : r.kind == 'stairs'
                  ? const Color(0xFFEDEDED)
                  : r.kind == 'reception'
                      ? const Color(0xFFFBF7EC)
                      : Colors.white;
      canvas.drawRect(rect(r.x, r.y, r.w, r.h), fill);
      canvas.drawRect(rect(r.x, r.y, r.w, r.h), line);

      final c = pt(r.x + r.w / 2, r.y + r.h / 2);
      final fs = math.max(7.0, math.min(11.0, s * 0.42));
      _txt(canvas, r.name, c.translate(0, -fs * 0.85), fs,
          const Color(0xFF0B1B33), FontWeight.w700, r.w * s * 0.94);
      _txt(canvas, '${dec(r.area)} م²', c.translate(0, fs * 0.9), fs * 0.88,
          const Color(0xFF5B6B80), FontWeight.w500, r.w * s * 0.94);

      // window on the outer wall
      final outerY = r.y < 1 ? r.y : r.y2;
      final wx1 = r.x + r.w * 0.5 - 0.7;
      final wx2 = r.x + r.w * 0.5 + 0.7;
      final wCol = Paint()
        ..color = const Color(0xFF1F7A8C)
        ..strokeWidth = 2.4;
      canvas.drawLine(pt(wx1, outerY), pt(wx2, outerY), wCol);

      // door onto the corridor
      final doorY = r.y < 1 ? r.y2 : r.y;
      final dx1 = r.x + r.w * 0.5 - 0.45;
      final dx2 = r.x + r.w * 0.5 + 0.45;
      canvas.drawLine(
          pt(dx1, doorY),
          pt(dx2, doorY),
          Paint()
            ..color = Colors.white
            ..strokeWidth = math.max(2.0, s * 0.12));
      canvas.drawArc(
          Rect.fromCircle(center: pt(dx1, doorY), radius: 0.9 * s),
          r.y < 1 ? -math.pi / 2 : math.pi / 2,
          math.pi / 2,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.7
            ..color = const Color(0xFF8A97A8));

      if (r.kind == 'stairs') {
        final sp = Paint()
          ..color = const Color(0xFF6B7A8F)
          ..strokeWidth = 0.8;
        for (var i = 1; i < 6; i++) {
          final yy = r.y + r.h * i / 6;
          canvas.drawLine(pt(r.x + 0.15, yy), pt(r.x2 - 0.15, yy), sp);
        }
      }
    }

    // outer wall
    canvas.drawRect(
        rect(0, 0, p.length, p.width),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = kNavy
          ..strokeWidth = math.max(2.6, s * 0.25));

    if (showCols) {
      final cp = Paint()..color = kNavy;
      for (final c in p.cols) {
        canvas.drawRect(
            Rect.fromCenter(
                center: pt(c.x, c.y), width: 0.30 * s, height: 0.30 * s),
            cp);
      }
    }

    if (showDims) {
      final dp = Paint()
        ..color = const Color(0xFF8A97A8)
        ..strokeWidth = 0.7;
      final dy = oy + p.width * s + 14;
      canvas.drawLine(Offset(ox, dy), Offset(ox + p.length * s, dy), dp);
      _txt(canvas, '${dec(p.length)} م', Offset(ox + p.length * s / 2, dy + 8), 9,
          const Color(0xFF5B6B80), FontWeight.w600, 120);
      final dxp = ox - 14;
      canvas.drawLine(Offset(dxp, oy), Offset(dxp, oy + p.width * s), dp);
    }
  }

  void _txt(Canvas c, String s, Offset center, double size, Color col,
      FontWeight fw, double maxW) {
    final tp = TextPainter(
      text: TextSpan(
          text: s,
          style: _cairo(fontSize: size, color: col, fontWeight: fw)),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
      maxLines: 2,
    )..layout(maxWidth: maxW <= 8 ? 8 : maxW);
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(PlanPainter old) =>
      old.plan != plan || old.showCols != showCols;
}

// structural drawings, driven by the plan
class StructPlanPainter extends CustomPainter {
  final FloorPlan plan;
  final int mode; // 0 footings, 1 columns, 2 slab
  final String label;
  final double footingL, footingW;
  const StructPlanPainter({
    required this.plan,
    required this.mode,
    required this.label,
    this.footingL = 1.8,
    this.footingW = 1.8,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final p = plan;
    const pad = 30.0;
    final s = math.min((size.width - pad * 2) / p.length,
        (size.height - pad * 2) / p.width);
    final ox = (size.width - p.length * s) / 2;
    final oy = (size.height - p.width * s) / 2;
    Offset pt(double x, double y) => Offset(ox + x * s, oy + y * s);

    final wall = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFFB9C2CE)
      ..strokeWidth = math.max(2.0, s * 0.22);

    // room outlines faintly, so the reader sees the plan the elements come from
    for (final r in p.rooms) {
      canvas.drawRect(
          Rect.fromPoints(pt(r.x, r.y), pt(r.x2, r.y2)),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = const Color(0xFFE1E6EC)
            ..strokeWidth = 0.8);
    }
    canvas.drawRect(
        Rect.fromPoints(pt(0, 0), pt(p.length, p.width)), wall);

    if (mode == 2) {
      // slab bays between column lines
      final xs = p.stations;
      final ys = [0.0, p.corridorY1, p.corridorY2, p.width];
      final bp = Paint()
        ..style = PaintingStyle.stroke
        ..color = kNavy
        ..strokeWidth = 0.9;
      for (var i = 1; i < xs.length; i++) {
        for (var j = 1; j < ys.length; j++) {
          canvas.drawRect(
              Rect.fromPoints(pt(xs[i - 1], ys[j - 1]), pt(xs[i], ys[j])), bp);
        }
      }
      final cp = Paint()..color = kNavy;
      for (final c in p.cols) {
        canvas.drawRect(
            Rect.fromCenter(
                center: pt(c.x, c.y), width: 0.30 * s, height: 0.30 * s),
            cp);
      }
      _txt(canvas, label, Offset(size.width / 2, oy + p.width * s + 12), 9,
          const Color(0xFF5B6B80), FontWeight.w600, size.width - 20);
    } else if (mode == 1) {
      final cp = Paint()..color = kNavy;
      for (final c in p.cols) {
        canvas.drawRect(
            Rect.fromCenter(
                center: pt(c.x, c.y), width: 0.30 * s, height: 0.60 * s),
            cp);
      }
      // column line labels
      var i = 0;
      for (final x in p.stations) {
        _txt(canvas, String.fromCharCode(65 + (i % 26)),
            Offset(ox + x * s, oy - 10), 8, const Color(0xFF5B6B80),
            FontWeight.w700, 30);
        i++;
      }
    } else {
      final fp = Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFF1F5F8B)
        ..strokeWidth = 1.0;
      final ff = Paint()..color = const Color(0x221F5F8B);
      var i = 1;
      for (final c in p.cols) {
        final r = Rect.fromCenter(
            center: pt(c.x, c.y),
            width: footingW * s,
            height: footingL * s);
        canvas.drawRect(r, ff);
        canvas.drawRect(r, fp);
        _txt(canvas, 'F$i', r.center, 7.5, const Color(0xFF1F5F8B),
            FontWeight.w700, 40);
        i++;
      }
    }
  }

  void _txt(Canvas c, String s, Offset center, double size, Color col,
      FontWeight fw, double maxW) {
    final tp = TextPainter(
      text: TextSpan(
          text: s,
          style: _cairo(fontSize: size, color: col, fontWeight: fw)),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    )..layout(maxWidth: maxW);
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(StructPlanPainter old) => old.plan != plan || old.mode != mode;
}

class PlanCard extends StatelessWidget {
  const PlanCard({super.key});

  @override
  Widget build(BuildContext context) {
    final r = app.result;
    if (r == null) return const SizedBox.shrink();
    final p = r.plan;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('المسقط الأفقي — توزيع الغرف',
                  style: _cairo(
                      fontSize: 15, fontWeight: FontWeight.w800, color: kNavy)),
              const Spacer(),
              Text('${n(p.cols.length)} عمود',
                  style: _cairo(fontSize: 11, color: kMuted)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
              'مولّد من ${dec(p.length)} × ${dec(p.width)} م — ${n(p.rooms.length)} غرفة وطرقة ${dec(p.corridorW)} م',
              style: _cairo(fontSize: 10.5, color: kMuted, height: 1.5)),
          const SizedBox(height: 10),
          AspectRatio(
            aspectRatio: 1.45,
            child: CustomPaint(
              painter: PlanPainter(plan: p, showCols: true),
              size: Size.infinite,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final room in p.rooms)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: kCream,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('${room.name} · ${dec(room.area)} م²',
                      style: _cairo(fontSize: 10, color: kNavy)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final note in p.notes)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• $note',
                  style: _cairo(fontSize: 10, color: kMuted, height: 1.5)),
            ),
          Text('توزيع أولي يُراجع قبل التنفيذ — المساحات على المحاور.',
              style: _cairo(fontSize: 9.5, color: kMuted, height: 1.5)),
        ],
      ),
    );
  }
}
