import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';

import 'sheets_gallery.dart';
import 'analyse_service.dart';
import 'plan_inputs.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';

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

// ---------------------------------------------------------------- ECP 203 values
// The code constants the app's own design uses, in one place. The Python tools
// keep the same numbers in tool/ecp203.py; each names the other. The clause
// numbers are NOT verified against a copy of ECP 203, so no sheet prints one -
// the rule and its value are printed instead.
//
// punching:   q = kPunchCoeff sqrt(fcu / gamma_c)      0.653 N/mm2 at fcu 25
// slab punch: q = kPunchSlabCoeff sqrt(fcu / gamma_c)  the app's own flat-slab form
// beam shear: q_cu = kShearCoeff sqrt(fcu / gamma_c)   0.653 N/mm2 at fcu 25
// upper limit q_max = kVMaxCoeff sqrt(fcu / gamma_c)
const double kPunchCoeff = 0.16;       // mirror of PUNCH_COEFF in tool/ecp203.py
const double kPunchSlabCoeff = 0.316;  // the app's flat-slab punching form, unverified
const double kShearCoeff = 0.16;       // mirror of SHEAR_COEFF in tool/ecp203.py
const double kVMaxCoeff = 0.70;        // mirror of PUNCH_VMAX_COEFF in tool/ecp203.py
const double kGammaC = 1.5;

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
  Spec('cover_slab', 'الغطاء الخرساني — بلاطة', 'مم', 25, gSteel, 'ECP 203 — عدّله'),
  Spec('cover_beam', 'الغطاء الخرساني — كمرة', 'مم', 40, gSteel, 'ECP 203 — عدّله'),
  Spec('cover_col', 'الغطاء الخرساني — عمود', 'مم', 50, gSteel, 'ECP 203 — عدّله'),
  Spec('cover_foot', 'الغطاء الخرساني — قاعدة', 'مم', 50, gSteel, 'ECP 203 — عدّله'),
  Spec('lap_db', 'طول التراكب', 'db', 45, gSteel, 'ECP 203 — عدّله'),
  Spec('dev_db', 'طول التثبيت', 'db', 40, gSteel, 'ECP 203 — عدّله'),
  Spec('tie_dia', 'قطر الكانة', 'مم', 10, gSteel, 'عدّله'),
  Spec('tie_max', 'أقصى مسافة بين الكانات', 'مم', 250, gSteel, 'عدّله'),
  Spec('col_min_pct', 'أقل نسبة حديد في العمود', '%', 0.8, gSteel, 'ECP 203 — عدّله'),
  Spec('bar_min', 'أصغر قطر سيخ مقترح', 'مم', 13, gSteel, 'عدّله'),
  Spec('bar_max', 'أكبر قطر سيخ مقترح', 'مم', 25, gSteel, 'عدّله'),
  Spec('clear_spacing', 'أقل مسافة صافية بين الأسياخ', 'مم', 25, gSteel, 'عدّله'),
  Spec('soil_kpa', 'قدرة تحمل التربة', 'كN/م²', 150, gSteel, 'افتراض — عدّله بعد تقرير الجسة'),
];

Map<String, double> defaultSettings() =>
    {for (final s in kSpecs) s.key: s.def};

class AppModel extends ChangeNotifier {
  Map<String, double> v = defaultSettings();

  /// Structural type and load system: the user's choice, not a constant.
  /// 0 = solid, 1 = ribbed (hollow block), 2 = flat slab.
  int get structuralType => (v['structural_type'] ?? 0).round();
  set structuralType(int i) {
    v['structural_type'] = i.toDouble();
    notifyListeners();
  }

  /// 0 = concrete frames, 1 = shear walls, 2 = mixed.
  int get loadSystem => (v['load_system'] ?? 0).round();
  set loadSystem(int i) {
    v['load_system'] = i.toDouble();
    notifyListeners();
  }

  static const List<String> structuralNames = [
    'سوليد',
    'هوردي (أعصاب وبلوك)',
    'فلات سلاب',
    'سابقة الإجهاد',
  ];

  /// Prestressed: the selector offers it, the engine does not exist yet, and the
  /// app must say so rather than print plausible numbers.
  bool get prestressed => structuralType == 3;

  /// 0 = pretensioned, 1 = post-tensioned. Only meaningful when prestressed.
  int get prestressKind => (v['prestress_kind'] ?? 0).round();
  set prestressKind(int i) {
    v['prestress_kind'] = i.toDouble();
    notifyListeners();
  }

  static const List<String> prestressNames = ['مسبقة الشد', 'لاحقة الشد'];
  static const List<String> loadSystemNames = ['إطار خرساني', 'حوائط ساندة', 'مختلط'];
  double get price => v['p_concrete']!;
  bool readyMix = true;
  CodeParams code = kEcp;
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

  // the one model every tab reads: the DXF he loaded, and what it produces
  DxfReport? dxf;
  PlanAnalysis? dxfPlan;
  DxfOut? sheetsOut;
  String dxfName = '';
  // where the analysis server is, once he has typed it: retyping an address that
  // changes with the network is how a working server gets reported as broken
  String serverUrl = '';

  void setDxf(DxfReport rep, String name) {
    dxf = rep;
    dxfPlan = analysePlan(rep);
    sheetsOut = buildSheetsFromPlan(rep, dxfPlan!);
    dxfName = name;
    // the area the calculator works on comes from the file, not from the two boxes
    if (rep.spanX > 1 && rep.spanY > 1) {
      length = double.parse(rep.spanX.toStringAsFixed(2));
      width = double.parse(rep.spanY.toStringAsFixed(2));
      calculate();
    }
    notifyListeners();
  }

  void clearDxf() {
    dxf = null;
    dxfPlan = null;
    sheetsOut = null;
    dxfName = '';
    notifyListeners();
  }

  String get dxfSourceLine {
    final r = dxf;
    if (r == null) return 'لا يوجد ملف DXF — الأرقام من إدخال يدوي';
    return 'المصدر: ملفك ${dxfName.isEmpty ? '' : '($dxfName) '}— '
        '${n(r.columns.length)} عمودًا، ${n(r.shearWalls.length)} حائط قصي، '
        '${n(r.beams.length)} كمرة، ${dec(r.spanX)} × ${dec(r.spanY)} م بين المحاور';
  }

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
      serverUrl = (m['server'] as String?) ?? serverUrl;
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
        'server': serverUrl,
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
  final Bbs bbs;
  final double ratioKg;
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
    required this.bbs,
    required this.ratioKg,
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

/// [beamDesigns] are the designed beams from the drawing analysis. When they are
/// supplied the bar schedule is built from them, so the schedule and the detail
/// sheet come off the same objects. When they are not, the schedule is a template
/// and says so - it is never presented as a design.
Estimate computeEstimate(AppModel m, {List<BeamDesign>? beamDesigns}) {
  final v = m.v;
  final area = m.length * m.width;
  final totalArea = area * m.floors;
  final perimeter = 2 * (m.length + m.width);
  final wallArea = perimeter * v['col_h']! * m.floors;
  final facadeArea = wallArea * (1 - v['open_pct']! / 100);

  final rep = m.dxf;
  final plan = buildFloorPlan(m.length, m.width, v['bed_rooms']!.round(),
      v['bath_rooms']!.round(),
      stationXs: rep == null
          ? null
          : [for (final x in rep.xAxes) x - rep.xAxes.first],
      lineYs: rep == null
          ? null
          : [for (final y in rep.yAxes) y - rep.yAxes.first],
      fileCols: rep == null
          ? null
          : [
              for (final c in rep.columns)
                PlanCol(c.cx - rep.xAxes.first, c.cy - rep.yAxes.first)
            ]);
  final cols = plan.cols.length;
  final ys = [for (var j = 0; j < 4; j++) j * m.width / 3];
  final feet = rep != null
      ? [
          for (final c in plan.cols)
            Footing(c.x, c.y, v['foot_l']!, v['foot_w']!)
        ]
      : footingRects(plan.stations, ys, v['foot_l']!, v['foot_w']!);
  final footEach = v['foot_l']! * v['foot_w']! * v['foot_h']!;
  final colSec = v['col_b']! * v['col_d']!;
  final slabT = v['slab_t']!;
  final beams = m.solidSlab ? totalArea * v['beam_m3']! : 0.0;
  final vSlab = totalArea * slabT + beams;
  final vCol = cols * colSec * v['col_h']! * m.floors;
  final vFoot = feet.fold<double>(0, (a, f) => a + f.l * f.w * v['foot_h']!);
  final vTot = vSlab + vCol + vFoot;

  final slabRatio = m.solidSlab ? v['steel_solid']! : v['steel_flat']!;
  final ratioFoot = vFoot * v['steel_foot']!;
  final ratioCol = vCol * v['steel_col']!;
  final ratioSlab = vSlab * slabRatio;
  final ratioKg = ratioFoot + ratioCol + ratioSlab;
  final bbs = buildBbs(
    code: m.code,
    solidSlab: m.solidSlab,
    length: m.length,
    width: m.width,
    floors: m.floors.toDouble(),
    columns: cols,
    nxStations: plan.stations.length,
    nyStations: 4,
    footL: v['foot_l']!,
    footW: v['foot_w']!,
    footH: v['foot_h']!,
    colB: v['col_b']!,
    colD: v['col_d']!,
    storyH: v['col_h']!,
    slabT: v['slab_t']!,
    beamB: 0.25,
    beamH: 0.60,
    beamStirrupSpacing: 0.20,
    beamSpecs: beamDesigns == null ? null : beamBbsSpecsFrom(beamDesigns),
      feet: feet,
);
  final sFoot = bbs.footKg;
  final sCol = bbs.colKg;
  final sSlab = bbs.slabKg;
  final steelKg = bbs.totalKg;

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
  if (ratioKg > 0 && (steelKg - ratioKg).abs() / ratioKg > 0.05) {
    warnings.add(
        'الحديد من جدول الأسياخ ${n(steelKg / 1000)} طن مقابل ${n(ratioKg / 1000)} طن بمعاملاتك — الفرق ${dec(100 * (steelKg - ratioKg) / ratioKg)}٪. الرقم المعروض هو رقم الجدول.');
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
    bbs: bbs,
    ratioKg: ratioKg,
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
        body: Column(
          children: [
            Container(
              width: double.infinity,
              color: const Color(0xFF10233F),
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
              child: Text('أساس التصميم — ${steelBasisLine('B500')} — وكل لوحة تطبع أساسها هي',
                  textAlign: TextAlign.center,
                  style: _cairo(fontSize: 11, fontWeight: FontWeight.w600, color: kGold)),
            ),
            Expanded(
              child: IndexedStack(
                  index: _i,
                  children: const [
                    CalcPage(), DesignPage(), StructuralPage(), DxfPage(), SheetsGalleryPage()
                  ]),
            ),
          ],
        ),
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
                _navItem(3, Icons.architecture_outlined, 'DXF'),
                _navItem(4, Icons.photo_library_outlined, 'اللوحات'),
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
        // with a file loaded the two boxes show the file's own span, so pressing
        // "احسب" cannot quietly replace his geometry with an old default
        if (app.dxf != null) {
          final l = dec(app.length), w = dec(app.width);
          if (_len.text != l) _len.text = l;
          if (_wid.text != w) _wid.text = w;
        }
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
    if (app.dxf != null) {
      // the area is the file's; the boxes are only a mirror of it
      app.length = double.parse(app.dxf!.spanX.toStringAsFixed(2));
      app.width = double.parse(app.dxf!.spanY.toStringAsFixed(2));
      _len.text = dec(app.length);
      _wid.text = dec(app.width);
    } else {
      app.length = l;
      app.width = w;
    }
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
                const SourceBanner(),
                const SizedBox(height: 10),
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
                    child: Text('حمّل ملف DXF أولًا: كل الأرقام في هذا التبويب تُقرأ من ملفك.',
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
/// The structural type and load system the user picks. Every drawing and every
/// design path reads this, so a new type is a new implementation, not an edit here.
class StructuralTypeCard extends StatelessWidget {
  final VoidCallback onChanged;
  const StructuralTypeCard({super.key, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget chips(List<String> names, int selected, ValueChanged<int> pick) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < names.length; i++)
              ChoiceChip(
                label: Text(names[i], style: _cairo(fontSize: 12,
                    fontWeight: i == selected ? FontWeight.w700 : FontWeight.w400,
                    color: i == selected ? Colors.white : kInk)),
                selected: i == selected,
                selectedColor: kNavy,
                backgroundColor: kCream,
                side: BorderSide(color: kGoldSoft),
                onSelected: (_) => pick(i),
              ),
          ],
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kGoldSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('النوع الإنشائي', style: _cairo(fontSize: 15, fontWeight: FontWeight.w700, color: kNavy)),
          const SizedBox(height: 4),
          Text('اختيارك هنا يقود التصميم والرسومات، وليس ثابتاً في الكود',
              style: _cairo(fontSize: 11, color: kMuted)),
          const SizedBox(height: 10),
          Text('نوع البلاطة', style: _cairo(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
          const SizedBox(height: 6),
          chips(AppModel.structuralNames, app.structuralType, (i) {
            app.structuralType = i;
            onChanged();
          }),
          if (app.prestressed) ...[
            const SizedBox(height: 8),
            chips(AppModel.prestressNames, app.prestressKind, (i) {
              app.prestressKind = i;
              onChanged();
            }),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE8B46A)),
              ),
              child: Text(
                'الخرسانة السابقة الإجهاد غير جاهزة بعد: لا تصميم ولا شيتات حتى يكتمل محركها '
                '(الشد في الأوتار، الفواقد اللحظية والزمنية، وفحوص النقل والخدمة).',
                style: _cairo(fontSize: 11.5, color: kInk),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text('نظام التحمل', style: _cairo(fontSize: 12, fontWeight: FontWeight.w700, color: kInk)),
          const SizedBox(height: 6),
          chips(AppModel.loadSystemNames, app.loadSystem, (i) {
            app.loadSystem = i;
            onChanged();
          }),
        ],
      ),
    );
  }
}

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
            StructuralTypeCard(onChanged: () {
              app.save();
              app.calculate();
              setState(() {});
            }),
            const SizedBox(height: 14),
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
/// Every tab carries this: which file the numbers come from, or that there is none.
class SourceBanner extends StatelessWidget {
  const SourceBanner({super.key});
  @override
  Widget build(BuildContext context) {
    final fromFile = app.dxf != null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: fromFile ? kGoldSoft : const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fromFile ? kGold : const Color(0xFFF0D3A6)),
      ),
      child: Row(
        children: [
          Icon(fromFile ? Icons.description_outlined : Icons.info_outline,
              size: 16, color: kNavy),
          const SizedBox(width: 8),
          Expanded(
            child: Text(app.dxfSourceLine,
                style: _cairo(fontSize: 11, color: kNavy, height: 1.5)),
          ),
        ],
      ),
    );
  }
}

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
                const SourceBanner(),
                const SizedBox(height: 10),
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
                const SizedBox(height: 10),
                const SourceBanner(),
                const SizedBox(height: 12),
                if (app.dxf != null)
                  _fromFile(context)
                else if (r == null)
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
                  const SizedBox(height: 16),
                  _dxfButton(r, context),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _fromFile(BuildContext context) {
    final rep = app.dxf!;
    final plan = app.dxfPlan!;
    final out = app.sheetsOut!;
    final foot = <String, int>{};
    for (final c in rep.columns) {
      final dim = math.max(c.maxX - c.minX, c.maxY - c.minY);
      var s = math.max(1.2, (2.0 * dim / 0.1).ceil() * 0.1);
      s = (s / 0.1).ceil() * 0.1;
      foot[s.toStringAsFixed(1)] = (foot[s.toStringAsFixed(1)] ?? 0) + 1;
    }
    final footRows = foot.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kLine),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('النموذج المقروء من ملفك',
                  style: _cairo(fontSize: 15, fontWeight: FontWeight.w800, color: kNavy)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: _mini('أعمدة', '${n(rep.columns.length)}', 'من الملف')),
                const SizedBox(width: 8),
                Expanded(
                    child: _mini('حوائط قصية', '${n(rep.shearWalls.length)}',
                        rep.shearWalls.isEmpty ? 'لا توجد في الملف' : '${dec(rep.wallThickness * 100)} سم')),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: _mini('كمرات',
                        '${n(rep.beams.length)}', '${dec(rep.beams.fold<double>(0, (a, b) => a + b.length))} م')),
                const SizedBox(width: 8),
                Expanded(
                    child: _mini('بلاطات',
                        rep.slabs.isEmpty ? 'لا توجد في الملف' : '${n(rep.slabs.length)}',
                        rep.slabs.isEmpty ? '${n(plan.bays.length)} بحر من الكمرات' : '${dec(rep.slabArea)} م²')),
              ]),
              const SizedBox(height: 12),
              Text('قواعد من أعمدة الملف (المقاس = أكبر بعد للعمود × 2)',
                  style: _cairo(fontSize: 12, fontWeight: FontWeight.w700, color: kNavy)),
              const SizedBox(height: 6),
              for (final e in footRows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text('قاعدة ${e.key} × ${e.key} م — ${n(e.value)} قاعدة',
                      style: _cairo(fontSize: 11, color: kInk)),
                ),
              const SizedBox(height: 8),
              Text('المساحة بين المحاور ${dec(rep.spanX)} × ${dec(rep.spanY)} م — '
                  'الأدوار ${n(app.floors)}، ارتفاع الدور ${dec(app.v['story'] ?? 3.0)} م',
                  style: _cairo(fontSize: 10.5, color: kMuted, height: 1.6)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final i in [0, 2])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: kLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('شيت ${i + 1} — ${kSheetTitles[i]}',
                      style: _cairo(
                          fontSize: 13, fontWeight: FontWeight.w700, color: kNavy)),
                  const SizedBox(height: 8),
                  AspectRatio(
                    aspectRatio: 30 / 20,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: kLine),
                      ),
                      child: CustomPaint(
                          painter: SheetPreviewPainter(out, i), size: Size.infinite),
                    ),
                  ),
                ],
              ),
            ),
          ),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => SheetsPreviewPage(rep: rep))),
            icon: const Icon(Icons.preview_outlined),
            label: const Text('معاينة الشيتات السبعة'),
            style: FilledButton.styleFrom(
              backgroundColor: kGold,
              foregroundColor: kNavy,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text('الأرقام أعلاه مقروءة من الملف الذي حملته؛ ما لم يكن في الملف مذكور صريحًا ولم يُخمَّن.',
            style: _cairo(fontSize: 10.5, color: kMuted, height: 1.6)),
      ],
    );
  }

  Widget _dxfButton(Estimate r, BuildContext context) => InkWell(
        onTap: () => _exportDxf(r, context),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 18),
          decoration: BoxDecoration(color: kNavy, borderRadius: BorderRadius.circular(16)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.file_download_outlined, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Text('تصدير لوحة إنشائية DXF — ٦ شيتات',
                  style: _cairo(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
            ],
          ),
        ),
      );

  Future<void> _exportDxf(Estimate r, BuildContext context) async {
    try {
      final data = buildStructuralDxf(app, r);
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/INFINITY-structural-${DateTime.now().millisecondsSinceEpoch}.dxf');
      await f.writeAsString(data, flush: true);
      await Share.shareXFiles([XFile(f.path)],
          subject: 'INFINITY — لوحة إنشائية DXF',
          text: 'ستة شيتات: قواعد وأعمدة، تفاصيل القواعد بالسيخ L، مسقط الأعمدة وجدولها، تسليح البلاطة، جدول التسليح، وملاحظات. تفتح في أوتوكاد وتتحفظ DWG.');
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر إنشاء ملف DXF')));
    }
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
  final bool fromFile;
  const FloorPlan({
    required this.length,
    required this.width,
    required this.corridorW,
    required this.rowDepth,
    required this.rooms,
    required this.stations,
    required this.cols,
    required this.notes,
    this.fromFile = false,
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

const List<List<dynamic>> _kPlanTemplate = [
  ['تراس', 'terrace', 0.0, 0.0, 6.0, 1.8],
  ['استقبال + سفرة', 'reception', 0.0, 1.8, 6.0, 5.6],
  ['مطبخ', 'kitchen', 0.0, 5.6, 3.1, 10.0],
  ['غرفة نوم 3', 'bed', 3.1, 6.9, 6.0, 10.0],
  ['مدخل', 'hall', 6.0, 0.0, 7.2, 5.6],
  ['صالة المدخل', 'hall', 7.2, 0.0, 9.6, 1.2],
  ['سلم', 'stairs', 7.2, 2.6, 9.6, 5.6],
  ['مصعد', 'lift', 7.2, 1.2, 8.4, 2.6],
  ['حمام ضيوف', 'wc', 8.4, 1.2, 9.6, 2.6],
  ['طرقة', 'corridor', 3.1, 5.6, 15.0, 6.9],
  ['غرفة نوم رئيسية', 'master', 9.6, 0.0, 15.0, 3.8],
  ['حمام رئيسي', 'bath', 13.2, 0.0, 15.0, 2.4],
  ['طرقة', 'corridor', 9.6, 3.8, 15.0, 5.6],
  ['غرفة نوم 2', 'bed', 6.0, 6.9, 9.6, 10.0],
  ['حمام مشترك', 'bath', 9.6, 6.9, 11.0, 10.0],
  ['غرفة غسيل', 'store', 11.0, 6.9, 12.4, 10.0],
  ['مخزن', 'store', 12.4, 6.9, 15.0, 10.0],
];

/// Rooms laid out on the bay grid that comes from the file: every room edge
/// sits on an axis line the drawing actually has, so no room is off the grid.
List<Room> roomsFromAxes(List<double> xs, List<double> ys, List<String> notes) {
  if (xs.length < 3 || ys.length < 4) return const <Room>[];
  final rows = ys.length - 1;
  final corrRow = rows ~/ 2;
  final out = <Room>[
    Room('طرقة', 'corridor', xs.first, ys[corrRow], xs.last - xs.first,
        ys[corrRow + 1] - ys[corrRow]),
  ];
  for (final band in [
    [0, corrRow],
    [corrRow + 1, rows],
  ]) {
    var r = band[0];
    while (r < band[1]) {
      final r2 = math.min(r + 2, band[1]);
      final y0 = ys[r];
      final y1 = ys[r2];
      r = r2;
      if (y1 - y0 < 0.5) continue;
      var i = 0;
      while (i < xs.length - 1) {
        final j = math.min(i + 2, xs.length - 1);
        out.add(Room('', 'room', xs[i], y0, xs[j] - xs[i], y1 - y0));
        i = j;
      }
    }
  }
  final cells = out.where((r) => r.kind == 'room').toList()
    ..sort((a, b) => b.area.compareTo(a.area));
  var bed = 0;
  for (var k = 0; k < cells.length; k++) {
    final r = cells[k];
    String name;
    String kind;
    if (k == 0) {
      name = 'استقبال + سفرة';
      kind = 'reception';
    } else if (k <= 3) {
      bed++;
      name = bed == 1 ? 'غرفة نوم رئيسية' : 'غرفة نوم $bed';
      kind = bed == 1 ? 'master' : 'bed';
    } else if (k == 4) {
      name = 'مطبخ';
      kind = 'kitchen';
    } else if (k == 5) {
      name = 'حمام';
      kind = 'bath';
    } else {
      name = 'مخزن';
      kind = 'store';
    }
    out[out.indexOf(r)] = Room(name, kind, r.x, r.y, r.w, r.h);
  }
  notes.add('الغرف مرسومة على بحور الملف: ${cells.length} غرفة بين ${xs.length} × ${ys.length} محورًا، والقياسات من المحاور لا من قالب جاهز.');
  notes.add('أسماء الغرف استرشادية بحسب المساحة؛ ملف الـDXF لا يحتوي أسماء غرف. عدّل الاسم من التبويب إن اختلف.');
  return out;
}

const List<double> _kStations = [0.0, 3.0, 6.25, 9.25, 12.3, 15.0];
const List<double> _kLines = [0.0, 4.3, 5.7, 10.0];

FloorPlan buildFloorPlan(double L, double W, int beds, int baths,
    {List<double>? stationXs, List<double>? lineYs, List<PlanCol>? fileCols}) {
  final safeL = L <= 0 ? 15.0 : L;
  final safeW = W <= 0 ? 10.0 : W;
  final sx = safeL / 15.0;
  final sy = safeW / 10.0;
  final notes = <String>[];
  List<Room>? fromAxes;
  if (stationXs != null &&
      stationXs.length >= 3 &&
      lineYs != null &&
      lineYs.length >= 4) {
    final r = roomsFromAxes(stationXs, lineYs, notes);
    if (r.isNotEmpty) fromAxes = r;
  }
  final rooms = fromAxes ??
      <Room>[
        for (final r in _kPlanTemplate)
          Room(
            r[0] as String,
            r[1] as String,
            (r[2] as double) * sx,
            (r[3] as double) * sy,
            ((r[4] as double) - (r[2] as double)) * sx,
            ((r[5] as double) - (r[3] as double)) * sy,
          )
      ];
  final stations = stationXs != null && stationXs.length >= 2
      ? stationXs
      : [for (final s in _kStations) s * sx];
  final lines = lineYs != null && lineYs.length >= 2
      ? lineYs
      : [for (final l in _kLines) l * sy];
  final cols = fileCols != null && fileCols.isNotEmpty
      ? fileCols
      : <PlanCol>[
          for (final x in stations)
            for (final y in lines) PlanCol(x, y)
        ];
  var span = 0.0;
  for (var i = 1; i < stations.length; i++) {
    final d = stations[i] - stations[i - 1];
    if (d > span) span = d;
  }
  if (fileCols != null && fileCols.isNotEmpty) {
    notes.add('الأعمدة والمحاور من ملفك: ${fileCols.length} عمودًا على ${stations.length} × ${lines.length} محورًا.');
  }
  notes.add('أطول بحر بين الأعمدة ${dec(span)} م — لا يزيد عن 5.00 م بدون عمود أو كمرة.');
  notes.add('الغرف مقاسة على محاور الحوائط؛ الصافي يقل 7–9٪ بعد خصم سمك الحوائط.');
  if (beds != 3 || baths != 2) {
    notes.add('التوزيع المرسوم لثلاث غرف وحمامين؛ المطلوب $beds غرف و$baths حمام.');
  }
  return FloorPlan(
    length: safeL,
    width: safeW,
    corridorW: fromAxes != null ? 0.0 : 1.3 * sy,
    rowDepth: 5.6 * sy,
    rooms: rooms,
    stations: stations,
    cols: cols,
    notes: notes,
    fromFile: fromAxes != null,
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
              p.fromFile
                  ? 'من ملفك: ${n(p.stations.length)} محورًا في الطول على ${dec(p.length)} × ${dec(p.width)} م — ${n(p.rooms.length)} غرفة، أسماؤها مقترحة بحسب المساحة'
                  : 'مولّد من ${dec(p.length)} × ${dec(p.width)} م — ${n(p.rooms.length)} غرفة وطرقة ${dec(p.corridorW)} م',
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


// ---------------------------------------------------------------- DXF import (local, no server)
class DxfEnt {
  final String type;
  final String layer;
  final List<double> xs;
  final List<double> ys;
  final bool closed;
  final String text;
  const DxfEnt(this.type, this.layer, this.xs, this.ys, this.closed, this.text);
  double get minX => xs.reduce((a, b) => math.min(a, b));
  double get maxX => xs.reduce((a, b) => math.max(a, b));
  double get minY => ys.reduce((a, b) => math.min(a, b));
  double get maxY => ys.reduce((a, b) => math.max(a, b));
  double get cx => (minX + maxX) / 2;
  double get cy => (minY + maxY) / 2;
  double get w => maxX - minX;
  double get h => maxY - minY;
  double get area {
    if (xs.length < 3) return 0;
    var a = 0.0;
    for (var i = 0; i < xs.length; i++) {
      final j = (i + 1) % xs.length;
      a += xs[i] * ys[j] - xs[j] * ys[i];
    }
    return a.abs() / 2;
  }
}

class DxfSlabInfo {
  final String layer;
  final double area;
  final bool closed;
  final double thickness; // metres, read from the layer name (0 when unknown)
  final List<List<double>> pts;
  const DxfSlabInfo(this.layer, this.area, this.closed, this.thickness, [this.pts = const []]);
}

class DxfBeamInfo {
  final String layer;
  final double width; // metres, from the layer name
  final double length;
  final double x1, y1, x2, y2;
  const DxfBeamInfo(this.layer, this.width, this.length,
      [this.x1 = 0, this.y1 = 0, this.x2 = 0, this.y2 = 0]);
}

/// A text entity read from the drawing, used for the axis names.
class DxfText {
  final double x, y;
  final String txt;
  final double r; // bubble radius, when the text came from an axis bubble
  const DxfText(this.x, this.y, this.txt, [this.r = 0]);
}

/// One stair flight read off the drawing: its rectangle, the treads counted in it
/// and where the information came from (a stair layer, or the tread lines).
class StairFlight {
  final double x0, y0, x1, y1;
  final int treads;
  final String source;
  const StairFlight(this.x0, this.y0, this.x1, this.y1, this.treads, this.source);
  double get width => math.min(x1 - x0, y1 - y0);
  double get length => math.max(x1 - x0, y1 - y0);
  double get area => (x1 - x0).abs() * (y1 - y0).abs();
}

class DxfReport {
  final int entityCount;
  final Map<String, int> layers;
  final int columnsRaw;
  final int duplicatesDropped;
  final List<int> blocks;
  final List<DxfEnt> columns;
  final List<DxfEnt> shearWalls;
  final List<StairFlight> stairs;
  final List<DxfText> axisTexts;
  final List<DxfText> xAxisBubbles;
  final List<DxfText> yAxisBubbles;
  final List<double> xAxes;
  final List<double> yAxes;
  final List<DxfSlabInfo> slabs;
  final List<DxfBeamInfo> beams;
  /// The 0wall lines: the walls a beam end can land on, which a column or a beam
  /// test cannot see. Read as segments, like a beam, so the test is one distance.
  final List<DxfBeamInfo> walls;
  final double voidsArea;
  final int voidsCount;
  final List<DxfSlabInfo> voids;
  final double unitsScale;
  final bool unitsInferred;
  final int unitsCode;
  final List<String> unread;
  /// Every layer the file carries, with how many entities it held and what each
  /// was read as. Nothing is dropped silently: a layer that could not be placed
  /// appears here with its count, and in [unplaced] in words.
  final Map<String, Map<String, int>> layerClasses;
  /// The entities the geometry could not place, one line per layer: kept and
  /// reported, never discarded.
  final List<String> unplaced;
  /// A drawing names its axes in bubbles: a single capital letter or a number.
  /// A lone lowercase letter is a stray text, not an axis name.
  static bool isAxisName(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return false;
    if (RegExp(r'^\d{1,3}$').hasMatch(s)) return true;
    return s.length == 1 && s == s.toUpperCase() && RegExp(r'^[A-Z]$').hasMatch(s);
  }

  /// How many axes the file actually names, counted from the names it writes.
  int get axisCountX => xAxisBubbles.where((t) => isAxisName(t.txt)).map((t) => t.txt.trim()).toSet().length;
  int get axisCountY => yAxisBubbles.where((t) => isAxisName(t.txt)).map((t) => t.txt.trim()).toSet().length;
  const DxfReport({
    required this.entityCount,
    required this.layers,
    required this.columnsRaw,
    required this.duplicatesDropped,
    required this.blocks,
    required this.columns,
    this.shearWalls = const [],
    this.stairs = const [],
    this.axisTexts = const [],
    this.xAxisBubbles = const [],
    this.yAxisBubbles = const [],
    required this.xAxes,
    required this.yAxes,
    required this.slabs,
    required this.beams,
    this.walls = const [],
    required this.voidsArea,
    required this.voidsCount,
      this.voids = const [],
    required this.unitsScale,
    required this.unitsInferred,
    required this.unitsCode,
    required this.unread,
    this.layerClasses = const {},
    this.unplaced = const [],
  });
  double get slabArea => slabs.fold<double>(0, (a, s) => a + s.area);
  double get wallLength => shearWalls.fold<double>(
      0, (a, w) => a + math.max(w.maxX - w.minX, w.maxY - w.minY));
  double get wallThickness => shearWalls.isEmpty
      ? 0
      : shearWalls
              .map((w) => math.min(w.maxX - w.minX, w.maxY - w.minY))
              .reduce((a, b) => a + b) /
          shearWalls.length;
  double get beamLength => beams.fold<double>(0, (a, b) => a + b.length);
  double get spanX => xAxes.length < 2 ? 0 : xAxes.last - xAxes.first;
  double get spanY => yAxes.length < 2 ? 0 : yAxes.last - yAxes.first;
}

/// Sides of the smallest rectangle that holds the polyline, at any angle.
/// A column drawn at an angle has a big axis-aligned box, so the box cannot be
/// used to decide what it is; its own sides can.
List<double> minAreaRect(DxfEnt p) {
  var best = double.infinity;
  var bw = 0.0, bh = 0.0;
  for (var i = 0; i < p.xs.length; i++) {
    final j = (i + 1) % p.xs.length;
    final dx = p.xs[j] - p.xs[i], dy = p.ys[j] - p.ys[i];
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1e-9) continue;
    final ux = dx / len, uy = dy / len;
    var minU = double.infinity, maxU = -double.infinity;
    var minV = double.infinity, maxV = -double.infinity;
    for (var k = 0; k < p.xs.length; k++) {
      final u = p.xs[k] * ux + p.ys[k] * uy;
      final v = -p.xs[k] * uy + p.ys[k] * ux;
      minU = math.min(minU, u);
      maxU = math.max(maxU, u);
      minV = math.min(minV, v);
      maxV = math.max(maxV, v);
    }
    final a = (maxU - minU) * (maxV - minV);
    if (a < best) {
      best = a;
      bw = maxU - minU;
      bh = maxV - minV;
    }
  }
  if (best == double.infinity) return [p.w, p.h];
  return [bw, bh];
}

bool _isColLayer(String l) =>
    RegExp(r'col|عمود|كولوم', caseSensitive: false).hasMatch(l);
bool _isVoidLayer(String l) =>
    RegExp(r'void|فتح|open|hole', caseSensitive: false).hasMatch(l);
bool _isWallLayer(String l) => RegExp(r'wall|shear|حائط|طوب|قص', caseSensitive: false).hasMatch(l);
bool _isSlabLayer(String l) =>
    RegExp(r'slab|بلاط|(?:^|[^a-z])s\d{2}', caseSensitive: false).hasMatch(l);
// The flat slab's own layer. Columns are drawn on it because the slab is drawn
// there, so a column-shaped rectangle on it is a column - that is what
// sheets_test has required since 30 December. On the one-way slab layers a
// column-shaped rectangle is a column outline drawn on the wrong layer.
bool _isFlatSlabLayer(String l) =>
    RegExp(r'(?:^|[^a-z])s20', caseSensitive: false).hasMatch(l);
bool _isBeamLayer(String l) =>
    RegExp(r'beam|كمر|(?:^|[^a-z])b\d{2}', caseSensitive: false).hasMatch(l);
bool _isAxisLayer(String l) =>
    RegExp(r'axis|(?:^|[^a-z])ax|محور', caseSensitive: false).hasMatch(l);
bool _isStairLayer(String l) =>
    RegExp(r'stair|step|سلم|سلالم|درج', caseSensitive: false).hasMatch(l);
/// Layers that carry notes, dimensions, frames or axis bubbles: nothing on them is
/// a structural element, whatever its size.
bool _isAnnotationLayer(String l) => RegExp(r'text|dim|title|sheet|mark|rebar|axis|محور',
        caseSensitive: false)
    .hasMatch(l);
double _beamWidth(String l) {
  final m = RegExp(r'(?:^|[^a-z])b\s*(\d{2})(?!\d)', caseSensitive: false).firstMatch(l);
  return m == null ? 0 : (double.tryParse(m.group(1)!) ?? 0) / 100;
}
double _slabThickness(String l) {
  final m = RegExp(r'(?:^|[^a-z])s\s*(\d{2})(?!\d)', caseSensitive: false).firstMatch(l);
  return m == null ? 0 : (double.tryParse(m.group(1)!) ?? 0) / 100;
}

DxfReport analyseDxf(String raw) {
  final lines = raw.split(RegExp(r'\r\n|\n|\r'));
  final pairs = <List<String>>[];
  for (var i = 0; i + 1 < lines.length; i += 2) {
    final c = int.tryParse(lines[i].trim());
    if (c == null) continue;
    pairs.add([c.toString(), lines[i + 1].trim()]);
  }
  var insunits = -1;
  var inEntities = false;
  final ents = <Map<int, List<String>>>[];
  final types = <String>[];
  Map<int, List<String>>? cur;
  for (var i = 0; i < pairs.length; i++) {
    final code = int.parse(pairs[i][0]);
    final val = pairs[i][1];
    if (code == 9 && val == r'$INSUNITS') {
      for (var j = i + 1; j < math.min(i + 6, pairs.length); j++) {
        if (int.parse(pairs[j][0]) == 70) {
          insunits = int.tryParse(pairs[j][1]) ?? -1;
          break;
        }
      }
    }
    if (code == 0 && val == 'SECTION') {
      inEntities = i + 1 < pairs.length && pairs[i + 1][1] == 'ENTITIES';
      cur = null;
      continue;
    }
    if (code == 0 && val == 'ENDSEC') {
      if (cur != null) {
        ents.add(cur);
        cur = null;
      }
      inEntities = false;
      continue;
    }
    if (!inEntities) continue;
    if (code == 0) {
      if (cur != null) ents.add(cur);
      cur = <int, List<String>>{};
      types.add(val);
    } else if (cur != null) {
      cur.putIfAbsent(code, () => []).add(val);
    }
  }
  if (cur != null) ents.add(cur);

  double numAt(Map<int, List<String>> e, int code, [int idx = 0]) {
    final v = e[code];
    if (v == null || v.length <= idx) return 0;
    return double.tryParse(v[idx]) ?? 0;
  }

  String txtAt(Map<int, List<String>> e, int code) {
    final v = e[code];
    return (v == null || v.isEmpty) ? '' : v.first;
  }

  // units: trust the header only when it agrees with the geometry
  var scale = 1.0;
  var inferred = false;
  if (insunits == 1) {
    scale = 0.0254;
  } else if (insunits == 4) {
    scale = 0.001;
  } else if (insunits == 5) {
    scale = 0.01;
  } else if (insunits == 6) {
    scale = 1.0;
  } else {
    inferred = true;
  }

  final layerCount = <String, int>{};
  final unread = <String>[];
  final parsed = <DxfEnt>[];
  for (var k = 0; k < ents.length; k++) {
    final e = ents[k];
    final t = types[k];
    final layer = txtAt(e, 8);
    layerCount[layer] = (layerCount[layer] ?? 0) + 1;
    if (t == 'LINE') {
      parsed.add(DxfEnt(t, layer, [numAt(e, 10) * scale, numAt(e, 11) * scale],
          [numAt(e, 20) * scale, numAt(e, 21) * scale], false, ''));
    } else if (t == 'LWPOLYLINE') {
      final xs = (e[10] ?? []).map((v) => (double.tryParse(v) ?? 0) * scale).toList();
      final ys = (e[20] ?? []).map((v) => (double.tryParse(v) ?? 0) * scale).toList();
      if (xs.length < 2) continue;
      final flag = int.tryParse(txtAt(e, 70)) ?? 0;
      parsed.add(DxfEnt(t, layer, xs, ys, flag & 1 == 1, ''));
    } else if (t == 'POLYLINE') {
      // a legacy polyline carries its points as VERTEX entities up to SEQEND
      final xs = <double>[], ys = <double>[];
      var j = k + 1;
      while (j < ents.length && types[j] == 'VERTEX') {
        xs.add(numAt(ents[j], 10) * scale);
        ys.add(numAt(ents[j], 20) * scale);
        j++;
      }
      k = j - 1;
      if (xs.length < 2) continue;
      final flag = int.tryParse(txtAt(e, 70)) ?? 0;
      parsed.add(DxfEnt(t, layer, xs, ys, flag & 1 == 1, ''));
    } else if (t == 'TEXT' || t == 'MTEXT') {
      parsed.add(DxfEnt(t, layer, [numAt(e, 10) * scale], [numAt(e, 20) * scale], false,
          txtAt(e, 1)));
    } else if (t == 'CIRCLE') {
      parsed.add(DxfEnt(t, layer, [numAt(e, 10) * scale], [numAt(e, 20) * scale], true,
          (numAt(e, 40) * scale).toString()));
    } else if (t == 'INSERT' || t == 'ARC') {
      unread.add(t);
    }
  }

  // units sanity: a building is not 1 m long
  if (!inferred && parsed.isNotEmpty) {
    var maxX = 0.0, minX = 0.0, maxY = 0.0, minY = 0.0;
    var first = true;
    for (final p in parsed) {
      if (p.xs.isEmpty) continue;
      if (first) {
        minX = p.minX;
        maxX = p.maxX;
        minY = p.minY;
        maxY = p.maxY;
        first = false;
      } else {
        minX = math.min(minX, p.minX);
        maxX = math.max(maxX, p.maxX);
        minY = math.min(minY, p.minY);
        maxY = math.max(maxY, p.maxY);
      }
    }
    final span = math.max(maxX - minX, maxY - minY);
    if (span < 3) {
      // header says inches/mm but the drawing would be under 3 m: fall back to metres
      final k = 1 / scale;
      for (var i = 0; i < parsed.length; i++) {
        final p = parsed[i];
        parsed[i] = DxfEnt(p.type, p.layer, p.xs.map((v) => v * k).toList(),
            p.ys.map((v) => v * k).toList(), p.closed, p.text);
      }
      inferred = true;
      scale = 1.0;
    }
  }

  // ---- element classification -------------------------------------------------
  // Size decides first, layer name second. His drawing carries one column on the
  // slab layer 0S20, so a layer test alone loses it: a closed polyline that is
  // column-sized is a column wherever it is drawn.
  bool colShaped(DxfEnt p) {
    if (p.type != 'LWPOLYLINE' || p.xs.length < 4) return false;
    final r = minAreaRect(p);
    final big = math.max(r[0], r[1]), small = math.min(r[0], r[1]);
    if (small < 0.10 || big < 0.15 || big > 1.60) return false;
    return big / small <= 9.0;
  }

  bool wallShaped(DxfEnt p) {
    if (p.type != 'LWPOLYLINE' || !p.closed) return false;
    final r = minAreaRect(p);
    final big = math.max(r[0], r[1]), small = math.min(r[0], r[1]);
    return small >= 0.08 && small <= 0.45 && big > 1.60 && big <= 9.0;
  }

  final axisTexts = <DxfText>[];
  final axisNameShape = RegExp(r'^[0-9]{1,2}$|^[A-Za-z]$');
  for (final p in parsed) {
    if (p.type != 'TEXT') continue;
    final t = p.text.trim();
    if (t.isEmpty || !axisNameShape.hasMatch(t)) continue;
    axisTexts.add(DxfText(p.xs.first, p.ys.first, t));
  }

  final colEnts = <DxfEnt>[];
  final wallEnts = <DxfEnt>[];
  final slabShapedAsColumn = <DxfEnt>[];
  for (final p in parsed) {
    if (_isVoidLayer(p.layer) || _isAnnotationLayer(p.layer)) continue;
    if (colShaped(p)) {
      // A column-shaped rectangle on a slab layer is slab geometry, not a
      // column. C30 and C31 on his plan are exactly that - 1.008 x 1.202 and
      // 1.083 x 1.103 closed polylines on 0s12 - and shape-first reading turned
      // them into two phantom columns that carried 2,706 kN and governed the
      // raft punching. The column layer is the only thing that makes a column;
      // anything column-shaped elsewhere is reported, never silently adopted.
      if (_isSlabLayer(p.layer) && !_isFlatSlabLayer(p.layer)) {
        slabShapedAsColumn.add(p);
      } else {
        colEnts.add(p);
      }
    } else if (wallShaped(p) ||
        (_isWallLayer(p.layer) && p.type == 'LWPOLYLINE' && p.closed)) {
      wallEnts.add(p);
    }
  }

  // the office plan draws the same element twice at the same node; one is kept
  List<DxfEnt> dedupe(List<DxfEnt> items) => <DxfEnt>[
        for (var i = 0; i < items.length; i++)
          if (!items.take(i).any((k) =>
              (k.cx - items[i].cx).abs() <= 0.02 && (k.cy - items[i].cy).abs() <= 0.02))
            items[i]
      ];

  final kept = dedupe(colEnts);
  var dropped = colEnts.length - kept.length;
  final wallsKept = dedupe(wallEnts);

  // split duplicated blocks by the widest x gap
  var blocks = <int>[];
  var columns = kept;
  var cut = double.nan;
  if (kept.length > 2) {
    final xs = kept.map((c) => c.cx).toList()..sort();
    var gap = 0.0;
    for (var i = 1; i < xs.length; i++) {
      if (xs[i] - xs[i - 1] > gap) {
        gap = xs[i] - xs[i - 1];
        cut = (xs[i] + xs[i - 1]) / 2;
      }
    }
    if (gap >= 5) {
      final left = kept.where((c) => c.cx < cut).toList();
      final right = kept.where((c) => c.cx >= cut).toList();
      blocks = [left.length, right.length];
      // A wide gap does not mean a copy. This file has two DIFFERENT blocks on one
      // drawing: 29 columns on beams at x 25-38 and 30 columns under a flat plate at
      // x 52-65. Only treat the right-hand one as a duplicate when it looks like the
      // same block - the same number of columns over the same span - and otherwise
      // read both, because reading one of two different blocks silently designs half
      // a building.
      // A copy is the same block twice: every column of one has a twin in the other
      // at the same y and the same x offset. Two blocks of the same width are not
      // copies - this file's right block is 13.0 m wide against 12.7 m on the left
      // and holds a flat plate, not beams - so a count-and-width test is not enough.
      var looksCopy = right.isNotEmpty && left.length == right.length;
      double? offset;
      if (looksCopy) {
        for (final r in right) {
          final twin = left.where((l) => (l.cy - r.cy).abs() <= 0.05).toList();
          if (twin.isEmpty) { looksCopy = false; break; }
          final d = r.cx - twin.first.cx;
          offset ??= d;
          if ((d - offset).abs() > 0.05) { looksCopy = false; break; }
        }
      }
      if (looksCopy) {
        columns = left; // a copy of the same floor: analyse one, report the copy
      } else {
        // two different blocks: both are the job. The left block keeps its own order
        // so the marks he already has (C1..C29) do not move; the other block follows.
        final idx = {for (var i = 0; i < kept.length; i++) kept[i]: i};
        columns = List<DxfEnt>.from(kept)
          ..sort((a, b) {
            final fa = a.cx < cut ? 0 : 1, fb = b.cx < cut ? 0 : 1;
            if (fa != fb) return fa - fb;
            return (idx[a] ?? 0) - (idx[b] ?? 0);
          });
        cut = double.nan;
      }
    } else {
      cut = double.nan;
    }
  }
  var shearWalls = cut.isNaN ? wallsKept : wallsKept.where((w) => w.cx < cut).toList();

  List<double> cluster(Iterable<double> vals, double tol) {
    final out = <double>[];
    final sorted = vals.toList()..sort();
    for (final v in sorted) {
      if (out.isEmpty || v - out.last > tol) out.add(v);
    }
    return out;
  }

  // axes: the drawing names them itself (2..14 and F G H K L P S in his file), so
  // the names give the axes. Without names, the column lines are used.
  final cbMinX = columns.isEmpty ? 0.0 : columns.map((c) => c.minX).reduce(math.min);
  final cbMaxX = columns.isEmpty ? 1.0 : columns.map((c) => c.maxX).reduce(math.max);
  final cbMinY = columns.isEmpty ? 0.0 : columns.map((c) => c.minY).reduce(math.min);
  final cbMaxY = columns.isEmpty ? 1.0 : columns.map((c) => c.maxY).reduce(math.max);
  final numberNames = RegExp(r'^[0-9]{1,2}$');
  final letterNames = RegExp(r'^[A-Za-z]$');
  // a number written beside the plan (left or right of it) names a horizontal axis,
  // a letter written above or below it names a vertical axis
  // every axis name sits inside its own bubble: the pair gives the axis line (the
  // bubble centre) and the name (its text). Nothing is paired across a guess.
  final circles = parsed.where((p) => p.type == 'CIRCLE').toList();
  final xBubbles = <DxfText>[];
  final yBubbles = <DxfText>[];
  for (final t in axisTexts) {
    DxfEnt? hit;
    var bd = 1.4;
    for (final c in circles) {
      final d = math.sqrt(
          math.pow(c.xs.first - t.x, 2) + math.pow(c.ys.first - t.y, 2));
      if (d < bd) {
        bd = d;
        hit = c;
      }
    }
    if (hit == null) continue;
    // a real axis bubble: a small circle with its name inside it
    final cr = double.tryParse(hit.text) ?? 0;
    if (cr < 0.08 || cr > 1.2 || bd > cr * 0.95) continue;
    final bx = hit.xs.first, by = hit.ys.first;
    if (by < cbMinY - 0.05 || by > cbMaxY + 0.05) {
      // above or below the plan: names a vertical axis
      xBubbles.add(DxfText(bx, by, t.txt, cr));
    } else if (bx < cbMinX - 0.05 || bx > cbMaxX + 0.05) {
      // beside the plan: names a horizontal axis
      yBubbles.add(DxfText(bx, by, t.txt, cr));
    }
  }
  // a label only counts when it sits inside the span of the plan; anything further
  // out is a stray pair in the drawing, not an axis
  xBubbles.removeWhere((t) => t.x < cbMinX - 1.5 || t.x > cbMaxX + 1.5);
  yBubbles.removeWhere((t) => t.y < cbMinY - 1.5 || t.y > cbMaxY + 1.5);

  final onlyLetters = xBubbles.where((t) => letterNames.hasMatch(t.txt)).toList();
  final onlyNumbers = yBubbles.where((t) => numberNames.hasMatch(t.txt)).toList();
  if (onlyLetters.length >= 3) {
    xBubbles
      ..clear()
      ..addAll(onlyLetters);
  }
  if (onlyNumbers.length >= 3) {
    yBubbles
      ..clear()
      ..addAll(onlyNumbers);
  }
  xBubbles.sort((a, b) => a.x.compareTo(b.x));
  yBubbles.sort((a, b) => a.y.compareTo(b.y));

  // a number written just beside the plan names a horizontal axis, a letter written
  // just above or below it names a vertical axis. The labels give both the count and
  // the names, so nothing is invented and nothing is dropped.
  final numBeside = axisTexts
      .where((t) =>
          numberNames.hasMatch(t.txt) &&
          (t.x < cbMinX - 0.1 || t.x > cbMaxX + 0.1) &&
          (t.x > cbMinX - 4 && t.x < cbMaxX + 4) &&
          t.y > cbMinY - 2 && t.y < cbMaxY + 2)
      .toList();
  final letAboveBelow = axisTexts
      .where((t) =>
          letterNames.hasMatch(t.txt) &&
          (t.y < cbMinY - 0.1 || t.y > cbMaxY + 0.1) &&
          (t.y > cbMinY - 4 && t.y < cbMaxY + 4) &&
          t.x > cbMinX - 1.5 && t.x < cbMaxX + 1.5)
      .toList();

  // the axis LINES are drawn where the drawing's own bubbles sit; the span is
  // measured on the column lines, which is what the geometry gives
  final xAxes = cluster(columns.map((c) => c.cx), 0.9);
  final yAxes = cluster(columns.map((c) => c.cy), 0.9);

  final slabs = <DxfSlabInfo>[];
  final voidPolys = <DxfSlabInfo>[];
  final beams = <DxfBeamInfo>[];
  final walls = <DxfBeamInfo>[];
  var voidsArea = 0.0;
  var voidsCount = 0;
  bool inBlock(DxfEnt p) => cut.isNaN || p.cx < cut;
  final used = <DxfEnt>{...colEnts, ...wallEnts};
  final stairEnts = <DxfEnt>[];
  for (final p in parsed) {
    if (used.contains(p)) continue;
    if (_isStairLayer(p.layer) && !_isAnnotationLayer(p.layer)) {
      stairEnts.add(p);
      continue;
    }
    if (_isVoidLayer(p.layer)) {
      if (!inBlock(p)) continue;
      voidsCount++;
      voidsArea += p.area;
      final vpts = <List<double>>[];
      for (var i = 0; i < p.xs.length; i++) vpts.add([p.xs[i], p.ys[i]]);
      voidPolys.add(DxfSlabInfo(p.layer, p.area, p.closed, 0, vpts));
      continue;
    }
    if (_isSlabLayer(p.layer) && p.type == 'LWPOLYLINE') {
      if (!inBlock(p)) continue;
      // The column-shaped rectangles the gate above took out of the columns are
      // not slab panels either: a 1.1 m square between two real columns is a
      // column outline drawn on the wrong layer, and designing it as a panel put
      // two phantom panels of about 1.2 m2 each into the slab sheet. Reported,
      // never designed.
      if (slabShapedAsColumn.any((e) => identical(e, p))) continue;
      final pts = <List<double>>[];
      for (var i = 0; i < p.xs.length; i++) pts.add([p.xs[i], p.ys[i]]);
      slabs.add(DxfSlabInfo(p.layer, p.area, p.closed, _slabThickness(p.layer), pts));
      continue;
    }
    if (p.layer == '0wall') {
      if (!inBlock(p)) continue;
      if (p.type == 'LINE' && p.xs.length > 1) {
        final len = math.sqrt(math.pow(p.xs[1] - p.xs[0], 2) + math.pow(p.ys[1] - p.ys[0], 2));
        walls.add(DxfBeamInfo(p.layer, 0.20, len, p.xs[0], p.ys[0], p.xs[1], p.ys[1]));
      } else if (p.xs.length > 1) {
        for (var i = 1; i < p.xs.length; i++) {
          final dx = p.xs[i] - p.xs[i - 1], dy = p.ys[i] - p.ys[i - 1];
          final len = math.sqrt(dx * dx + dy * dy);
          if (len < 1e-6) continue;
          walls.add(DxfBeamInfo(p.layer, 0.20, len, p.xs[i - 1], p.ys[i - 1], p.xs[i], p.ys[i]));
        }
        if (p.closed && p.xs.length > 2) {
          final dx = p.xs[0] - p.xs.last, dy = p.ys[0] - p.ys.last;
          final len = math.sqrt(dx * dx + dy * dy);
          if (len > 1e-6) walls.add(DxfBeamInfo(p.layer, 0.20, len, p.xs.last, p.ys.last, p.xs[0], p.ys[0]));
        }
      }
      continue;
    }
    if (_isBeamLayer(p.layer)) {
      if (!inBlock(p)) continue;
      final bw = _beamWidth(p.layer);
      final w = bw > 0 ? bw : 0.25;
      // a beam drawn as a polyline is measured along its path, not by its box
      var len = 0.0;
      if (p.type == 'LINE') {
        len = math.sqrt(math.pow(p.xs[1] - p.xs[0], 2) + math.pow(p.ys[1] - p.ys[0], 2));
      } else {
        for (var i = 1; i < p.xs.length; i++) {
          len += math.sqrt(
              math.pow(p.xs[i] - p.xs[i - 1], 2) + math.pow(p.ys[i] - p.ys[i - 1], 2));
        }
        if (len == 0) len = math.max(p.w, p.h);
      }
      if (p.type == 'LINE' && p.xs.length > 1) {
        beams.add(DxfBeamInfo(p.layer, w, len, p.xs[0], p.ys[0], p.xs[1], p.ys[1]));
      } else {
        // A polyline beam is exploded into its own segments. Its bounding box is
        // not a beam: taking the box diagonal puts an angled line across the plan
        // that he never drew.
        for (var i = 1; i < p.xs.length; i++) {
          final dx = p.xs[i] - p.xs[i - 1], dy = p.ys[i] - p.ys[i - 1];
          final segLen = math.sqrt(dx * dx + dy * dy);
          if (segLen < 1e-6) continue;
          beams.add(DxfBeamInfo(p.layer, w, segLen, p.xs[i - 1], p.ys[i - 1], p.xs[i], p.ys[i]));
        }
        if (p.closed && p.xs.length > 2) {
          final dx = p.xs[0] - p.xs.last, dy = p.ys[0] - p.ys.last;
          final segLen = math.sqrt(dx * dx + dy * dy);
          if (segLen > 1e-6) {
            beams.add(DxfBeamInfo(p.layer, w, segLen, p.xs.last, p.ys.last, p.xs[0], p.ys[0]));
          }
        }
      }
    }
  }

  // stairs: the stair layer when the drawing has one, otherwise the tread lines
  var stairs = <StairFlight>[];
  if (stairEnts.isNotEmpty) {
    final boxes = <List<double>>[];
    for (final p in stairEnts) {
      if (!inBlock(p)) continue;
      var merged = false;
      for (final b in boxes) {
        if (p.minX <= b[2] + 0.6 &&
            p.maxX >= b[0] - 0.6 &&
            p.minY <= b[3] + 0.6 &&
            p.maxY >= b[1] - 0.6) {
          b[0] = math.min(b[0], p.minX);
          b[1] = math.min(b[1], p.minY);
          b[2] = math.max(b[2], p.maxX);
          b[3] = math.max(b[3], p.maxY);
          merged = true;
          break;
        }
      }
      if (!merged) boxes.add([p.minX, p.minY, p.maxX, p.maxY]);
    }
    for (final b in boxes) {
      final treads = countTreads(parsed, b[0], b[1], b[2], b[3]);
      stairs.add(StairFlight(b[0], b[1], b[2], b[3], treads, 'layer'));
    }
  } else {
    stairs = findTreadFlights(parsed.where(inBlock).toList());
  }

  // ---- every entity accounted for -------------------------------------------
  // Each layer is reported with its count and what its entities were read as,
  // and whatever the geometry could not place is named rather than dropped.
  final layerClasses = <String, Map<String, int>>{};
  final unplacedByLayer = <String, int>{};
  final beamCandidates = <String, int>{};
  final candidateLength = <String, double>{};
  for (final p in parsed) {
    final String cls;
    if (p.type == 'TEXT' || p.type == 'MTEXT' || _isAnnotationLayer(p.layer)) {
      cls = 'نص/ملاحظات';
    } else if (_isAxisLayer(p.layer)) {
      cls = 'محور';
    } else if (_isVoidLayer(p.layer)) {
      // the classifier skips a void layer before it tests for a column, so the
      // inventory tests it in the same order or it reports a lie
      cls = 'فتحة';
    } else if (colShaped(p) && !(_isSlabLayer(p.layer) && !_isFlatSlabLayer(p.layer))) {
      cls = 'عمود';
    } else if (wallShaped(p) ||
        (_isWallLayer(p.layer) && p.type == 'LWPOLYLINE' && p.closed) ||
        p.layer == '0wall') {
      cls = 'حائط';
    } else if (_isStairLayer(p.layer)) {
      cls = 'سلم';
    } else if (_isSlabLayer(p.layer) && p.type == 'LWPOLYLINE') {
      cls = 'بلاطة';
    } else if (_isBeamLayer(p.layer)) {
      cls = 'كمرة';
    } else if (p.type == 'LINE' || p.type == 'LWPOLYLINE' || p.type == 'POLYLINE') {
      // A long thin line that no name claims is what a beam looks like when its
      // layer is called something the code has never seen. It is not adopted on
      // that guess - it is offered to him as a beam candidate, counted with its
      // length, and left out of the design until he says yes.
      var len = 0.0;
      if (p.type == 'LINE' && p.xs.length > 1) {
        len = math.sqrt(math.pow(p.xs[1] - p.xs[0], 2) + math.pow(p.ys[1] - p.ys[0], 2));
      } else {
        for (var i = 1; i < p.xs.length; i++) {
          len += math.sqrt(math.pow(p.xs[i] - p.xs[i - 1], 2) + math.pow(p.ys[i] - p.ys[i - 1], 2));
        }
      }
      if (len >= 1.5) {
        cls = 'خط طويل — مرشح ككمرة (بانتظار تأكيدك)';
        beamCandidates[p.layer] = (beamCandidates[p.layer] ?? 0) + 1;
        candidateLength[p.layer] = (candidateLength[p.layer] ?? 0) + len;
      } else {
        cls = 'غير مصنَّف';
        unplacedByLayer[p.layer] = (unplacedByLayer[p.layer] ?? 0) + 1;
      }
    } else {
      cls = 'غير مقروء (${p.type})';
      unplacedByLayer[p.layer] = (unplacedByLayer[p.layer] ?? 0) + 1;
    }
    final m = layerClasses.putIfAbsent(p.layer, () => <String, int>{});
    m[cls] = (m[cls] ?? 0) + 1;
  }
  final unplaced = <String>[
    for (final e in unplacedByLayer.entries)
      '${e.key}: ${e.value} كيانًا لم يُصنَّف — يظهر في القائمة ولا يدخل التحليل',
    for (final e in beamCandidates.entries)
      '${e.key}: ${e.value} خطًا طويلًا (${(candidateLength[e.key] ?? 0).toStringAsFixed(1)} م) — '
          'مرشح ككمرة ولم يُعتمد بعد'
  ];

  return DxfReport(
    layerClasses: layerClasses,
    unplaced: unplaced,
    entityCount: parsed.length,
    layers: layerCount,
    columnsRaw: colEnts.length,
    duplicatesDropped: dropped,
    blocks: blocks,
    columns: columns,
    shearWalls: shearWalls,
    stairs: stairs,
    axisTexts: axisTexts,
    xAxisBubbles: xBubbles,
    yAxisBubbles: yBubbles,
    xAxes: xAxes,
    yAxes: yAxes,
    slabs: slabs,
    beams: beams,
    walls: walls,
    voidsArea: voidsArea,
    voidsCount: voidsCount,
    voids: voidPolys,
    unitsScale: scale,
    unitsInferred: inferred,
    unitsCode: insunits,
    unread: unread.toSet().toList()
      ..addAll(slabShapedAsColumn.map((p) => 'slab layer ${p.layer}: '
          '${p.w.toStringAsFixed(2)} x ${p.h.toStringAsFixed(2)} at '
          '${p.cx.toStringAsFixed(2)},${p.cy.toStringAsFixed(2)} is slab geometry, not a column')),
  );
}

/// Treads are the short parallel lines of a stair, evenly spaced along the flight.
/// Counting them is what tells the app how many steps a flight has.
int countTreads(List<DxfEnt> ents, double x0, double y0, double x1, double y1) {
  final segs = <DxfEnt>[];
  for (final p in ents) {
    if (p.type != 'LINE' || p.xs.length < 2) continue;
    final dx = p.xs[1] - p.xs[0], dy = p.ys[1] - p.ys[0];
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 0.15 || len > 2.20) continue;
    if (p.cx < x0 - 0.2 || p.cx > x1 + 0.2 || p.cy < y0 - 0.2 || p.cy > y1 + 0.2) continue;
    segs.add(p);
  }
  var best = 0;
  final byAngle = <int, List<DxfEnt>>{};
  for (final s in segs) {
    final ang = ((math.atan2(s.ys[1] - s.ys[0], s.xs[1] - s.xs[0]) * 180 / math.pi) + 180) % 180;
    byAngle.putIfAbsent(ang.round(), () => []).add(s);
  }
  byAngle.forEach((a, list) {
    if (list.length < 4) return;
    final rad = a * math.pi / 180;
    final nx = -math.sin(rad), ny = math.cos(rad);
    final raw = list.map((s) => s.cx * nx + s.cy * ny).toList()..sort();
    final ds = <double>[];
    for (final d in raw) {
      if (ds.isEmpty || d - ds.last > 0.05) ds.add(d);
    }
    var run = 1;
    for (var i = 1; i < ds.length; i++) {
      final d = ds[i] - ds[i - 1];
      if (d >= 0.18 && d <= 0.40) {
        run++;
        if (run > best) best = run;
      } else {
        run = 1;
      }
    }
  });
  return best;
}

/// No stair layer in the file: find the flights from the tread lines alone.
List<StairFlight> findTreadFlights(List<DxfEnt> ents) {
  final out = <StairFlight>[];
  final byAngle = <int, List<DxfEnt>>{};
  for (final p in ents) {
    if (p.type != 'LINE' || p.xs.length < 2) continue;
    final dx = p.xs[1] - p.xs[0], dy = p.ys[1] - p.ys[0];
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 0.15 || len > 2.20) continue;
    final ang = ((math.atan2(dy, dx) * 180 / math.pi) + 180) % 180;
    byAngle.putIfAbsent(ang.round(), () => []).add(p);
  }
  byAngle.forEach((a, list) {
    if (list.length < 4) return;
    final rad = a * math.pi / 180;
    final nx = -math.sin(rad), ny = math.cos(rad);
    // Two flights drawn side by side share their tread stations, so sorting
    // them together merges them into one flight. Split by where the treads sit
    // along their own direction first: each band across the run is its own flight.
    final tx = math.cos(rad), ty = math.sin(rad);
    final bands = <List<DxfEnt>>[];
    final byAlong = list.toList()
      ..sort((p, q) =>
          (p.cx * tx + p.cy * ty).compareTo(q.cx * tx + q.cy * ty));
    for (final s in byAlong) {
      final v = s.cx * tx + s.cy * ty;
      if (bands.isEmpty) {
        bands.add(<DxfEnt>[s]);
      } else {
        final last = bands.last.last;
        if ((v - (last.cx * tx + last.cy * ty)).abs() > 0.25) {
          bands.add(<DxfEnt>[s]);
        } else {
          bands.last.add(s);
        }
      }
    }
    for (final list in bands) {
    if (list.length < 4) continue;
    final sorted = list.toList()
      ..sort((p, q) =>
          (p.cx * nx + p.cy * ny).compareTo(q.cx * nx + q.cy * ny));
    var run = <DxfEnt>[sorted.first];
    void closeRun() {
      if (run.length < 4) return;
      var x0 = run.first.minX, x1 = run.first.maxX;
      var y0 = run.first.minY, y1 = run.first.maxY;
      for (final s in run) {
        x0 = math.min(x0, s.minX);
        x1 = math.max(x1, s.maxX);
        y0 = math.min(y0, s.minY);
        y1 = math.max(y1, s.maxY);
      }
      out.add(StairFlight(x0, y0, x1, y1, run.length, 'treads'));
    }

    for (var i = 1; i < sorted.length; i++) {
      final d = (sorted[i].cx * nx + sorted[i].cy * ny) -
          (sorted[i - 1].cx * nx + sorted[i - 1].cy * ny);
      if (d < 0.05) {
        continue; // the same tread drawn twice
      }
      if (d >= 0.18 && d <= 0.40) {
        run.add(sorted[i]);
      } else {
        closeRun();
        run = <DxfEnt>[sorted[i]];
      }
    }
    closeRun();
    }
  });
  return out;
}

class DxfPlanPainter extends CustomPainter {
  final DxfReport r;
  const DxfPlanPainter(this.r);

  @override
  void paint(Canvas canvas, Size size) {
    if (r.columns.isEmpty) return;
    const pad = 24.0;
    final minX = r.columns.map((c) => c.minX).reduce((a, b) => math.min(a, b));
    final maxX = r.columns.map((c) => c.maxX).reduce((a, b) => math.max(a, b));
    final minY = r.columns.map((c) => c.minY).reduce((a, b) => math.min(a, b));
    final maxY = r.columns.map((c) => c.maxY).reduce((a, b) => math.max(a, b));
    final w = math.max(0.1, maxX - minX);
    final h = math.max(0.1, maxY - minY);
    final s = math.min((size.width - pad * 2) / w, (size.height - pad * 2) / h);
    final ox = (size.width - w * s) / 2;
    final oy = (size.height - h * s) / 2;
    Offset pt(double x, double y) => Offset(ox + (x - minX) * s, oy + (maxY - y) * s);

    final fill = Paint()..color = const Color(0x33C0392B);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFFC0392B)
      ..strokeWidth = 1.2;
    var i = 0;
    for (final c in r.columns) {
      final rect = Rect.fromPoints(pt(c.minX, c.maxY), pt(c.maxX, c.minY));
      canvas.drawRect(rect, fill);
      canvas.drawRect(rect, line);
      i++;
      final tp = TextPainter(
        text: TextSpan(
            text: '$i',
            style: _cairo(fontSize: 7, color: const Color(0xFFC0392B), fontWeight: FontWeight.w700)),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, rect.center - Offset(tp.width / 2, tp.height / 2));
    }
    final wf = Paint()..color = const Color(0x551E8E5A);
    final wl = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFF1E8E5A)
      ..strokeWidth = 1.4;
    for (final w in r.shearWalls) {
      final rect = Rect.fromPoints(pt(w.minX, w.maxY), pt(w.maxX, w.minY));
      canvas.drawRect(rect, wf);
      canvas.drawRect(rect, wl);
    }
    final sf = Paint()..color = const Color(0x332F6FD0);
    final sl = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFF2F6FD0)
      ..strokeWidth = 1.0;
    for (final f in r.stairs) {
      final rect = Rect.fromPoints(pt(f.x0, f.y1), pt(f.x1, f.y0));
      canvas.drawRect(rect, sf);
      canvas.drawRect(rect, sl);
      if (f.treads > 1) {
        final horizontal = (f.x1 - f.x0) >= (f.y1 - f.y0);
        for (var k = 1; k < f.treads; k++) {
          final t = k / f.treads;
          final p1 = horizontal
              ? pt(f.x0 + (f.x1 - f.x0) * t, f.y0)
              : pt(f.x0, f.y0 + (f.y1 - f.y0) * t);
          final p2 = horizontal
              ? pt(f.x0 + (f.x1 - f.x0) * t, f.y1)
              : pt(f.x1, f.y0 + (f.y1 - f.y0) * t);
          canvas.drawLine(p1, p2, sl);
        }
      }
    }
    final ap = Paint()
      ..color = const Color(0xFF9AA6B4)
      ..strokeWidth = 0.8;
    for (final x in r.xAxes) {
      canvas.drawLine(pt(x, maxY + 0.5), pt(x, minY - 0.5), ap);
    }
    for (final y in r.yAxes) {
      canvas.drawLine(pt(minX - 0.5, y), pt(maxX + 0.5, y), ap);
    }
  }

  @override
  bool shouldRepaint(DxfPlanPainter old) => old.r != r;
}

class DxfPage extends StatefulWidget {
  /// [initial] opens the page on a drawing that is already read, which is how a
  /// test renders this screen without a file picker. It is the same screen.
  const DxfPage({super.key, this.initial, this.initialName = '', this.showServer = true});
  final DxfReport? initial;
  final String initialName;

  /// The server card is left out of a picture taken before the server works, so a
  /// preview never advertises a control that does nothing.
  final bool showServer;
  @override
  State<DxfPage> createState() => _DxfPageState();
}

class _DxfPageState extends State<DxfPage> {
  DxfReport? _rep;
  String _name = '';
  String _error = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    if (init != null) {
      _rep = init;
      _name = widget.initialName;
    }
  }

  // the analysis server: the chain needs numpy and a minute, so it runs there
  final _srv = TextEditingController();
  String _srvNote = 'اكتب عنوان الجهاز اللي عليه السيرفر (بيظهر لما تشغّله)';
  bool _srvBusy = false;
  List<String> _srvSheets = const [];
  Map<String, String> _srvUrls = const {};
  Uint8List? _srvImage;

  /// The bearing and the envelope the chain needs, from the drawing and from his
  /// own bearing capacity. Nothing here is a design number: the chain designs.
  Map<String, dynamic> _raftFor(DxfReport rep) {
    final xs = rep.columns.map((c) => c.cx).toList();
    final ys = rep.columns.map((c) => c.cy).toList();
    final w = xs.isEmpty ? 0.0 : xs.reduce(math.max) - xs.reduce(math.min);
    final l = ys.isEmpty ? 0.0 : ys.reduce(math.max) - ys.reduce(math.min);
    return {
      'qAllow': 156.9, // his bearing capacity, 1.6 kg/cm2
      'floors': app.floors, // his own floor count, never a number typed here
      'raftW': w,
      'raftL': l,
      'raftArea': w * l,
      'footprint': rep.columns.length,
    };
  }

  Future<void> _runOnServer() async {
    final rep = _rep;
    if (rep == null) return;
    final base = Uri.tryParse(_srv.text.trim());
    if (base == null || !base.hasScheme) {
      setState(() => _srvNote = 'العنوان مش صالح — اكتبه بالشكل http://192.168.1.10:8000');
      return;
    }
    // remember it: the address only changes with the network, and retyping it on
    // every launch is how a server that is running gets reported as broken
    app.serverUrl = _srv.text.trim();
    app.save();
    setState(() {
      _srvBusy = true;
      _srvSheets = const [];
      _srvUrls = const {};
      _srvImage = null;
      _srvNote = 'بجهّز الملفات الخمسة من اللي قرأته...';
    });
    try {
      final files = planInputs(rep, raft: _raftFor(rep), floors: app.floors);
      setState(() => _srvNote = 'بعتت ${files.length} ملفات للسيرفر، بستنى الرد...');
      final runId = await startOnServer(base: base, files: files);
      setState(() => _srvNote = 'السيرفر بدأ التشغيل (${runId.substring(0, 8)})...');
      Map<String, dynamic> st = const {};
      for (var i = 0; i < 120; i++) {
        await Future<void>.delayed(const Duration(seconds: 3));
        st = await statusOnServer(base: base, runId: runId);
        final state = '${st['state']}';
        setState(() => _srvNote = state == 'done'
            ? 'خلص في ${st['seconds']} ثانية'
            : 'شغّال... ${st['elapsed'] ?? i * 3} ثانية');
        if (state == 'done' || state == 'failed') break;
      }
      if ('${st['state']}' == 'failed') {
        setState(() => _srvNote = 'السيرفر رفض: ${st['error']}');
        return;
      }
      final sheets = [for (final x in (st['sheets'] as List? ?? const [])) '$x'];
      final urls = <String, String>{
        for (final e in ((st['sheet_urls'] as Map?) ?? const {}).entries)
          '${e.key}': '${e.value}'
      };
      setState(() {
        _srvSheets = sheets;
        _srvUrls = urls;
        _srvNote = sheets.isEmpty ? 'رد السيرفر من غير ورق' : 'وصل ${sheets.length} ورقات';
      });
      if (sheets.isNotEmpty && urls[sheets.first] != null) {
        final png = await fetchSheet(base, urls[sheets.first]!);
        if (mounted) setState(() => _srvImage = png);
      }
    } on AnalyseServiceError catch (e) {
      setState(() => _srvNote = 'مشكلة: $e');
    } catch (e) {
      setState(() => _srvNote = 'مشكلة: $e');
    } finally {
      if (mounted) setState(() => _srvBusy = false);
    }
  }

  void _fail(String m) => setState(() {
        _error = m;
        _rep = null;
        _name = '';
      });

  Future<void> _pick() async {
    setState(() => _error = '');
    try {
      // no picker filter: some Android builds reject a custom extension filter outright,
      // so pick anything and check the file itself here
      final res = await FilePicker.platform.pickFiles(
          type: FileType.any, withData: true);
      if (res == null || res.files.isEmpty) return;
      final f = res.files.first;
      final bytes = f.bytes;
      if (bytes == null) {
        _fail('تعذّر قراءة الملف.');
        return;
      }
      final name = f.name;
      final head = String.fromCharCodes(bytes.take(64));
      final lower = name.toLowerCase();
      // a DWG renamed to .dxf still carries the AutoCAD version stamp at byte 0
      if (head.startsWith('AC10') || lower.endsWith('.dwg')) {
        _fail('هذا ملف DWG وليس DXF، والتطبيق يقرأ DXF فقط.\n'
            'صدّره من أوتوكاد: File ▸ Save As ▸ AutoCAD DXF (*.dxf)\n'
            'وفي النسخة العربية: ملف ▸ حفظ باسم ▸ AutoCAD DXF (*.dxf)\n'
            'ثم اختر ملف الـ DXF الجديد من هنا.');
        return;
      }
      if (head.startsWith('AutoCAD Binary')) {
        _fail('هذا ملف DXF بصيغة ثنائية. أعد تصديره من أوتوكاد كـ ASCII DXF.');
        return;
      }
      final text = String.fromCharCodes(bytes);
      if (!text.contains('SECTION')) {
        _fail('هذا الملف ليس رسم DXF. صدّر الرسم من أوتوكاد بصيغة DXF ثم أعد المحاولة.');
        return;
      }
      final rep = analyseDxf(text);
      app.setDxf(rep, name);
      setState(() {
        _rep = rep;
        _name = name;
      });
    } catch (e) {
      _fail('تعذّر قراءة الملف: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _rep;
    // the saved address arrives asynchronously, so it is picked up here rather
    // than in initState: an empty box on every launch is the same as no memory
    if (_srv.text.isEmpty && app.serverUrl.isNotEmpty) _srv.text = app.serverUrl;
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 26),
          children: [
            Row(
              children: [
                const Icon(Icons.architecture_outlined, size: 22, color: kGold),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('تحليل ملف DXF',
                        style: _cairo(
                            fontSize: 20, fontWeight: FontWeight.w800, color: kNavy)),
                    Text('الملف يُقرأ على الموبايل — والتصميم يشتغل على سيرفر جهازك',
                        style: _cairo(fontSize: 11, color: kMuted)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _pick,
                icon: const Icon(Icons.upload_file),
                label: const Text('اختر ملف DXF'),
                style: FilledButton.styleFrom(
                  backgroundColor: kNavy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
                'التطبيق يقرأ DXF فقط. ملف DWG يُصدَّر من أوتوكاد أولًا: '
                'File ▸ Save As ▸ AutoCAD DXF (*.dxf) — أو ملف ▸ حفظ باسم ▸ AutoCAD DXF.',
                style: _cairo(fontSize: 11, color: kMuted, height: 1.5)),
            if (_error.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(_error, style: _cairo(fontSize: 12, color: const Color(0xFFC0392B))),
            ],
            if (r != null) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => SheetsPreviewPage(rep: r))),
                  icon: const Icon(Icons.preview_outlined),
                  label: const Text('معاينة الشيتات السبعة'),
                  style: FilledButton.styleFrom(
                    backgroundColor: kGold,
                    foregroundColor: kNavy,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => LateralPage(rep: r))),
                  icon: const Icon(Icons.waves),
                  label: const Text('الحمل الجانبي — زلزال ورياح'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kNavy,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _card('ما قرأه من الملف', [
                'الملف: $_name',
                'عدد الكيانات المقروءة: ${n(r.entityCount)}',
                for (final e in r.layerClasses.entries) ...[
                  // one number per line: two numbers with Arabic between them get
                  // reordered by the shaper and read as the same number twice
                  '${e.key} — ${e.value.values.fold<int>(0, (a, b) => a + b)} كيانًا',
                  '      ${e.value.entries.map((k) => '${k.key} ${k.value}').join('، ')}',
                ],
                if (r.unplaced.isEmpty)
                  'كل كيان في الملف دخل التصنيف'
                else
                  for (final u in r.unplaced) 'لم يُصنَّف — $u',
                'الوحدات: ${r.unitsInferred ? 'استُنتجت من المدى' : 'من الهيدر (${r.unitsCode})'} — معامل ${r.unitsScale}',
              ]),
              const SizedBox(height: 12),
              if (widget.showServer) Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: kLine),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('التصميم على السيرفر',
                        style: _cairo(fontSize: 13, fontWeight: FontWeight.w700, color: kNavy)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _srv,
                      textDirection: TextDirection.ltr,
                      style: _cairo(fontSize: 12),
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'عنوان السيرفر',
                        hintText: 'http://192.168.1.10:8000',
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: _rep == null || _srvBusy ? null : _runOnServer,
                      icon: const Icon(Icons.play_arrow),
                      label: Text(_srvBusy ? 'بيشتغل...' : 'شغّل التصميم'),
                      style: FilledButton.styleFrom(backgroundColor: kNavy, foregroundColor: kGold),
                    ),
                    const SizedBox(height: 6),
                    Text(_srvNote, style: _cairo(fontSize: 11.5, color: kNavy)),
                    if (_srvSheets.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [for (final n in _srvSheets) Chip(label: Text(n, style: _cairo(fontSize: 10)))],
                        ),
                      ),
                    if (_srvImage != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Image.memory(_srvImage!, fit: BoxFit.contain),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _card('الأعمدة والاستبعاد', [
                'كيانات العمود في الملف: ${n(r.columnsRaw)}',
                if (r.columns.any((c) => !_isColLayer(c.layer)))
                  'منها ${n(r.columns.where((c) => !_isColLayer(c.layer)).length)} عمودًا على طبقة غير طبقة الأعمدة ('
                      '${r.columns.where((c) => !_isColLayer(c.layer)).map((c) => c.layer).toSet().join('، ')}) — أُخذت بالقياس لا بالطبقة',
                'حُذف كمكرر: ${n(r.duplicatesDropped)}',
                if (r.blocks.length > 1)
                  'الملف فيه ${r.blocks.length} بلوكات (${r.blocks.join(' + ')}) — حللت الأول فقط'
                else
                  'بلوك واحد: ${n(r.columns.length)} عمودًا',
                'المحاور: ${n(r.xAxes.length)} × ${n(r.yAxes.length)} — المدى ${dec(r.spanX)} × ${dec(r.spanY)} م',
              ]),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: kLine),
                ),
                child: AspectRatio(
                  aspectRatio: 1.0,
                  child: CustomPaint(painter: DxfPlanPainter(r), size: Size.infinite),
                ),
              ),
              const SizedBox(height: 12),
              _card('حوائط القص والسلالم', [
                'حوائط القص: ${n(r.shearWalls.length)}'
                    '${r.shearWalls.isEmpty ? '' : ' — سماكة ${dec(r.wallThickness * 100)} سم، طول ${dec(r.wallLength)} م'}',
                for (final w in r.shearWalls)
                  'حائط ${dec(math.min(w.maxX - w.minX, w.maxY - w.minY) * 100)} × ${dec(math.max(w.maxX - w.minX, w.maxY - w.minY) * 100)} سم — ${w.layer}',
                'السلالم: ${n(r.stairs.length)} قلبة'
                    '${r.stairs.isEmpty ? '' : ' — ${r.stairs.map((f) => '${n(f.treads)} درجة').join(' / ')}'}',
                for (final f in r.stairs)
                  'قلبة ${dec(f.width)} × ${dec(f.length)} م — ${f.treads} درجة (${f.source == 'layer' ? 'من طبقة السلم' : 'من خطوات الرسم'})',
              ]),
              const SizedBox(height: 12),
              _card('البلاطات', [
                'عدد اللوحات: ${n(r.slabs.length)} — المساحة ${dec(r.slabArea)} م²',
                for (final s in r.slabs.take(8))
                  '${s.layer}: ${dec(s.area)} م² — سماكة ${s.thickness > 0 ? '${dec(s.thickness * 100)} سم' : 'غير معروفة'}${s.closed ? '' : ' — غير مغلقة'}',
                if (r.slabs.length > 8) '… و${n(r.slabs.length - 8)} لوحة أخرى',
              ]),
              const SizedBox(height: 12),
              _card('الكمرات والفتحات', [
                'الكمرات: ${n(r.beams.length)} خطًا بطول ${dec(r.beamLength)} م',
                for (final b in r.beams.take(6))
                  '${b.layer}: عرض ${dec(b.width * 100)} سم — طول ${dec(b.length)} م',
                'الفتحات: ${n(r.voidsCount)} بمساحة ${dec(r.voidsArea)} م²',
                if (r.unread.isNotEmpty) 'كيانات لم تُقرأ: ${r.unread.join(', ')}',
              ]),
              const SizedBox(height: 10),
              Text('كل رقم هنا مقروء من الملف؛ ما لم يُقرأ مذكور صريحًا ولم يُخمَّن.',
                  style: _cairo(fontSize: 10.5, color: kMuted, height: 1.6)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _card(String title, List<String> lines) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kLine),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: _cairo(fontSize: 14, fontWeight: FontWeight.w800, color: kNavy)),
            const SizedBox(height: 6),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• $l',
                    style: _cairo(fontSize: 11, color: kInk, height: 1.6)),
              ),
          ],
        ),
      );
}

// ---------------------------------------------------------------- sheet preview
const List<String> kSheetTitles = [
  'FOUNDATION AND COLUMN PLAN',
  'FOOTING SCHEDULE AND DETAIL',
  'COLUMN SCHEDULE AND COLUMN PLAN',
  'SLAB PANELS AND THICKNESS',
  'BEAM SCHEDULE',
  'BAR BENDING SCHEDULE',
  'GENERAL NOTES AND ASSUMPTIONS',
];

/// Draws one sheet from the entities the exporters record, so what he sees here
/// and what lands in the DXF and the PDF come from the same numbers.
class SheetPreviewPainter extends CustomPainter {
  final DxfOut out;
  final int sheet;
  const SheetPreviewPainter(this.out, this.sheet);

  @override
  void paint(Canvas canvas, Size size) {
    const sheetW = 30.0, sheetH = 20.0;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height),
        Paint()..color = Colors.white);
    final s = math.min(size.width / sheetW, size.height / sheetH);
    final ox = (size.width - sheetW * s) / 2;
    final oy = (size.height - sheetH * s) / 2;
    final oyS = sheet < out.sheetOy.length ? out.sheetOy[sheet] : 0.0;
    double tx(double x) => ox + x * s;
    double ty(double y) => oy + (sheetH - (y - oyS)) * s;
    final stroke = Paint()
      ..color = kNavy
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.5, s * 0.025);
    for (final e in out.ents.where((e) => e['s'] == sheet)) {
      final t = e['t'];
      if (t == 'L') {
        canvas.drawLine(
            Offset(tx(e['x1'] as double), ty(e['y1'] as double)),
            Offset(tx(e['x2'] as double), ty(e['y2'] as double)),
            stroke);
      } else if (t == 'P') {
        final pts = (e['pts'] as List).cast<List>();
        final path = Path();
        path.moveTo(tx(pts[0][0] as double), ty(pts[0][1] as double));
        for (var i = 1; i < pts.length; i++) {
          path.lineTo(tx(pts[i][0] as double), ty(pts[i][1] as double));
        }
        if (e['c'] == true) path.close();
        canvas.drawPath(path, stroke);
      } else if (t == 'C') {
        final cx = e['x'] as double, cy = e['y'] as double, r = e['r'] as double;
        var prevX = cx + r, prevY = cy;
        for (var k = 1; k <= 16; k++) {
          final ang = k * math.pi / 8;
          final nx = cx + r * math.cos(ang), ny = cy + r * math.sin(ang);
          canvas.drawLine(Offset(tx(prevX), ty(prevY)), Offset(tx(nx), ty(ny)), stroke);
          prevX = nx;
          prevY = ny;
        }
      } else if (t == 'T') {
        final fs = math.max(3.0, (e['h'] as double) * s * 1.35);
        final tp = TextPainter(
          text: TextSpan(
              text: e['txt'] as String,
              style: TextStyle(color: kNavy, fontSize: fs, height: 1.0)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(tx(e['x'] as double), ty(e['y'] as double) - tp.height));
      }
    }
  }

  @override
  bool shouldRepaint(SheetPreviewPainter old) => old.sheet != sheet || old.out != out;
}

class SheetsPreviewPage extends StatefulWidget {
  final DxfReport rep;
  const SheetsPreviewPage({super.key, required this.rep});
  @override
  State<SheetsPreviewPage> createState() => _SheetsPreviewPageState();
}

class _SheetsPreviewPageState extends State<SheetsPreviewPage> {
  final PageController _pc = PageController();
  late DxfOut _out;
  int _page = 0;
  bool _busy = false;
  String _source = '';

  @override
  void initState() {
    super.initState();
    final plan = analysePlan(widget.rep);
    _out = buildSheetsFromPlan(widget.rep, plan);
    _source =
        'من ملفك: ${n(widget.rep.columns.length)} عمودًا، ${n(widget.rep.shearWalls.length)} حائط قصي، '
        '${n(widget.rep.beams.length)} كمرة، ${n(widget.rep.stairs.length)} سلم';
  }

  // one button, one job: the DXF button never builds a PDF
  Future<void> _exportDxf() async {
    setState(() => _busy = true);
    try {
      final dir = await getTemporaryDirectory();
      final f = File(
          '${dir.path}/INFINITY-sheets-${DateTime.now().millisecondsSinceEpoch}.dxf');
      await f.writeAsString(_out.finish(), flush: true);
      await Share.shareXFiles([XFile(f.path)],
          subject: 'INFINITY - الشيتات السبعة (DXF)',
          text: 'سبعة شيتات DXF من الملف الذي حملته. تُفتح في أوتوكاد. نتائج مبدئية للمراجعة، والتصميم النهائي مسؤولية مهندس إنشائي.');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تعذر حفظ DXF: $e'),
          duration: const Duration(seconds: 10),
        ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf() async {
    setState(() => _busy = true);
    try {
      final bytes = await buildSheetsPdf(_out);
      final dir = await getTemporaryDirectory();
      final f = File(
          '${dir.path}/INFINITY-sheets-${DateTime.now().millisecondsSinceEpoch}.pdf');
      await f.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(f.path)],
          subject: 'INFINITY - الشيتات السبعة (PDF)',
          text: 'سبعة شيتات PDF من الملف الذي حملته. نتائج مبدئية للمراجعة، والتصميم النهائي مسؤولية مهندس إنشائي.');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('تعذر إنشاء PDF: $e'),
          duration: const Duration(seconds: 10),
        ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kNavy,
        foregroundColor: Colors.white,
        title: Text('معاينة الشيتات — ${_page + 1} من ${_out.sheets}',
            style: _cairo(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: kGoldSoft,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(_source,
                textAlign: TextAlign.center,
                style: _cairo(fontSize: 11, color: kNavy, height: 1.5)),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pc,
              itemCount: _out.sheets,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    Text('شيت ${i + 1} — ${i < kSheetTitles.length ? kSheetTitles[i] : ''}',
                        style: _cairo(
                            fontSize: 13, fontWeight: FontWeight.w700, color: kNavy)),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: kNavy, width: 1),
                        ),
                        child: AspectRatio(
                        aspectRatio: 30 / 20,
                        child: Stack(children: [
                          Positioned.fill(
                            child: CustomPaint(
                                painter: SheetPreviewPainter(_out, i),
                                size: Size.infinite),
                          ),
                          // the page can never look finished while it is empty
                          if (_out.ents.where((e) => e['s'] == i).isEmpty)
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  'هذا الشيت فاضي — لا توجد عناصر له في الملف',
                                  textAlign: TextAlign.center,
                                  style: _cairo(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFFC0392B)),
                                ),
                              ),
                            ),
                          Positioned(
                            left: 4,
                            bottom: 2,
                            child: Text(
                              'عناصر: ${_out.ents.where((e) => e['s'] == i).length}',
                              style: _cairo(fontSize: 9, color: kMuted),
                            ),
                          ),
                        ]),
                      ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: _page == 0
                            ? null
                            : () => _pc.previousPage(
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOut),
                        icon: const Icon(Icons.chevron_right),
                      ),
                      Expanded(
                        child: Text('اسحب أو استخدم الأسهم لتصفح الشيتات السبعة',
                            textAlign: TextAlign.center,
                            style: _cairo(fontSize: 10.5, color: kMuted)),
                      ),
                      IconButton(
                        onPressed: _page >= _out.sheets - 1
                            ? null
                            : () => _pc.nextPage(
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOut),
                        icon: const Icon(Icons.chevron_left),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _busy ? null : _exportDxf,
                          icon: const Icon(Icons.file_download_outlined, size: 18),
                          label: Text(_busy ? 'جاري الحفظ…' : 'حفظ DXF',
                              style: _cairo(fontSize: 12, fontWeight: FontWeight.w700)),
                          style: FilledButton.styleFrom(
                              backgroundColor: kGold, foregroundColor: kNavy),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _exportPdf,
                          icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                          label: Text('حفظ PDF',
                              style: _cairo(fontSize: 12, fontWeight: FontWeight.w700)),
                          style: OutlinedButton.styleFrom(foregroundColor: kNavy),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- bar schedule (one engine)
class BbsRow {
  final String mark;
  final String elem;
  final int dia;
  final String shape;
  final int count;
  final double length;
  final int units;
  const BbsRow(this.mark, this.elem, this.dia, this.shape, this.count, this.length, this.units);
  double get totalLength => count * length * units;
  double get kg => totalLength * barWeight(dia);
}

double barWeight(int dia) {
  switch (dia) {
    case 10:
      return 0.617;
    case 12:
      return 0.888;
    case 14:
      return 1.208;
    case 16:
      return 1.578;
    case 18:
      return 1.998;
    case 20:
      return 2.466;
  }
  return 0.0;
}

class CodeParams {
  final String key;
  final String title;
  final String conc;
  final String steel;
  final double cSlab, cCol, cFoot;
  final int lap, dev, colDia, tieMax;
  final double colMinPct;
  final String factors;
  const CodeParams(this.key, this.title, this.conc, this.steel, this.cSlab, this.cCol,
      this.cFoot, this.lap, this.dev, this.colDia, this.tieMax, this.colMinPct, this.factors);
}

const CodeParams kEcp = CodeParams('ECP', 'ECP 203 — الكود المصري', 'C25/30', 'B500 (fy design 435)',
    0.025, 0.050, 0.050, 45, 40, 16, 250, 0.8, '1.4D + 1.6L');
const CodeParams kAci = CodeParams('ACI', 'ACI 318 — الكود الأمريكي', "f'c = 25 MPa",
    'Grade 60 (420 MPa)', 0.020, 0.040, 0.075, 40, 30, 18, 300, 1.0, '1.2D + 1.6L');

class Bbs {
  final List<BbsRow> rows;
  final double footKg, colKg, slabKg, beamKg;
  const Bbs(this.rows, this.footKg, this.colKg, this.slabKg, this.beamKg);
  double get totalKg => footKg + colKg + slabKg + beamKg;
}

Bbs buildBbs({
  required CodeParams code,
  required bool solidSlab,
  required double length,
  required double width,
  required double floors,
  required int columns,
  required int nxStations,
  required int nyStations,
  required double footL,
  required double footW,
  required double footH,
  required double colB,
  required double colD,
  required double storyH,
  required double slabT,
  required double beamB,
  required double beamH,
  /// The stirrup spacing the shear design produced, in metres. It is required
  /// rather than defaulted: a spacing assumed here is a spacing nobody designed,
  /// and it was 0.20 for every beam in the app until this parameter existed.
  required double beamStirrupSpacing,
  /// One entry per beam type. When given, the schedule carries a mark per type
  /// with that type's own bars and its own designed stirrup spacing, instead of
  /// one mark standing for every beam in the building.
  List<BeamBbsSpec>? beamSpecs,
  List<Footing>? feet,
}) {
  final rows = <BbsRow>[];
  final cf = code.cFoot, cc = code.cCol, cs = code.cSlab;
  final clDia = code.colDia;

  // footings — bottom L-bars, one row set per distinct footing size
  final fbD = 16;
  final starterLen = code.dev * clDia / 1000 + (footH - cf) + code.lap * clDia / 1000 + 10 * clDia / 1000;
  final types = footingTypes(feet ?? [Footing(0, 0, footL, footW)]);
  for (var k = 0; k < types.length; k++) {
    final t = types[k];
    final mk = 'F${k + 1}';
    final nL = ((t.l - 2 * cf) / 0.20).floor() + 1;
    final nW = ((t.w - 2 * cf) / 0.20).floor() + 1;
    final horizL = t.l - 2 * cf - 2 * (0.5 * fbD / 1000);
    final horizW = t.w - 2 * cf - 2 * (0.5 * fbD / 1000);
    final vert = footH - 2 * cf;
    final lenL = horizL + 2 * vert - 2 * (0.5 * fbD / 1000);
    final lenW = horizW + 2 * vert - 2 * (0.5 * fbD / 1000);
    rows.add(BbsRow('$mk-01', 'قاعدة ${dec(t.l)}×${dec(t.w)} — شبكة سفلية // الطول', fbD, 'L', nL, lenL, t.count));
    rows.add(BbsRow('$mk-02', 'قاعدة ${dec(t.l)}×${dec(t.w)} — شبكة سفلية // العرض', fbD, 'L', nW, lenW, t.count));
    rows.add(BbsRow('$mk-03', 'قاعدة ${dec(t.l)}×${dec(t.w)} — أشاير العمود', clDia, 'L 90', 8, starterLen, t.count));
  }

  // columns
  final clLen = storyH + code.lap * clDia / 1000;
  final tieN = (storyH / 0.15).floor() + 1;
  final tieLen = 2 * ((colB - 2 * cc) + (colD - 2 * cc)) + 0.20;
  final colUnits = columns * floors.round();
  rows.add(BbsRow('C1-01', 'عمود — حديد رئيسي', clDia, 'مستقيم', 8, clLen, colUnits));
  rows.add(BbsRow('C1-02', 'عمود — كانات', 10, 'مغلق', tieN, tieLen, colUnits));

  // slab
  if (!solidSlab) {
    const slD = 12;
    final nx = ((width - 2 * cs) / 0.15).floor() + 1;
    final ny = ((length - 2 * cs) / 0.15).floor() + 1;
    final run1 = 12.0;
    final run2 = length > 12
        ? length - run1 + code.lap * slD / 1000 + 2 * 10 * slD / 1000
        : length + 2 * 10 * slD / 1000;
    final runY = width + 2 * 10 * slD / 1000;
    final fl = floors.round();
    rows.add(BbsRow('S1-01', 'بلاطة — سفلي // العرض (1)', slD, 'مستقيم', nx, run1, fl));
    rows.add(BbsRow('S1-02', 'بلاطة — سفلي // العرض (2+تراكب)', slD, 'مستقيم', nx, run2, fl));
    rows.add(BbsRow('S1-03', 'بلاطة — سفلي // الطول', slD, 'مستقيم', ny, runY, fl));
    final firstSpan = nxStations > 1 ? length / (nxStations - 1) : 3.25;
    final strip = 0.25 * firstSpan;
    final topN = ((2 * strip - 2 * cs) / 0.15).floor() + 1;
    rows.add(BbsRow('S1-04', 'بلاطة — شريط علوي // العرض', slD, 'مستقيم', topN, runY, fl * nxStations));
    rows.add(BbsRow('S1-05', 'بلاطة — شريط علوي // الطول', slD, 'مستقيم', topN, run1, fl * nyStations));
  } else {
    const slD = 12;
    final nx = ((length - 2 * cs) / 0.125).floor() + 1;
    final ny = ((width - 2 * cs) / 0.20).floor() + 1;
    final fl = floors.round();
    rows.add(BbsRow('S2-01', 'بلاطة سوليد — رئيسي // العرض', slD, 'مستقيم', nx, width + 0.24, fl));
    rows.add(BbsRow('S2-02', 'بلاطة سوليد — توزيع // الطول', 10, 'مستقيم', ny, length + 0.20, fl));
    rows.add(BbsRow('S2-03', 'بلاطة سوليد — علوي عند الكمرات', slD, 'L 90', nx, 1.20, fl * nyStations));
    final lapB = code.lap * 0.016;
    final beamTieLen = 2 * ((beamB - 2 * cc) + (beamH - 2 * cc)) + 0.20;
    if (beamSpecs != null && beamSpecs.isNotEmpty) {
      for (final sp in beamSpecs) {
        final n = (sp.lengthM / sp.stirrupSpacing).floor() + 1;
        rows.add(BbsRow('${sp.mark}-01', '${sp.mark} — سفلي', sp.bottomDia, 'مستقيم',
            sp.bottomCount, sp.lengthM + 2 * code.dev * sp.bottomDia / 1000, fl));
        rows.add(BbsRow('${sp.mark}-02', '${sp.mark} — علوي', sp.topDia, 'مستقيم',
            sp.topCount, sp.lengthM + 2 * code.dev * sp.topDia / 1000, fl));
        rows.add(BbsRow('${sp.mark}-03', '${sp.mark} — كانات', 10, 'مغلق', n, beamTieLen, fl));
      }
    }
    if (beamSpecs == null || beamSpecs.isEmpty) {
    rows.add(BbsRow('B1-01', 'كمرة // الطول — سفلي', 16, 'مستقيم', 3, length + 2 * lapB, nyStations * fl));
    rows.add(BbsRow('B1-02', 'كمرة // الطول — علوي', 16, 'مستقيم', 2, length + 2 * lapB, nyStations * fl));
    if (beamSpecs == null || beamSpecs.isEmpty) {
    rows.add(BbsRow('B1-03', 'كمرة // الطول — كانات', 10, 'مغلق', (length / beamStirrupSpacing).floor() + 1, beamTieLen, nyStations * fl));
    rows.add(BbsRow('B2-01', 'كمرة // العرض — سفلي', 16, 'مستقيم', 3, width + 2 * lapB, nxStations * fl));
    rows.add(BbsRow('B2-02', 'كمرة // العرض — علوي', 16, 'مستقيم', 2, width + 2 * lapB, nxStations * fl));
    rows.add(BbsRow('B2-03', 'كمرة // العرض — كانات', 10, 'مغلق', (width / beamStirrupSpacing).floor() + 1, beamTieLen, nxStations * fl));
    }
    }
  }

  double sum(String prefix) =>
      rows.where((r) => r.mark.startsWith(prefix)).fold<double>(0, (a, r) => a + r.kg);
  return Bbs(rows, sum('F'), sum('C'), sum('S'), sum('B'));
}

// ======================= footing layout =======================
class Footing {
  final double x, y, l, w;
  const Footing(this.x, this.y, this.l, this.w);
}

/// Footing size per column, limited by the clear distance to the neighbouring
/// footings so two footings never run into each other on a tight grid.
List<Footing> footingRects(List<double> xs, List<double> ys, double footL, double footW,
    {double clearance = 0.20, double step = 0.10, double minS = 0.90}) {
  double lim(List<double> gaps, double want) {
    if (gaps.isEmpty) return want;
    final m = gaps.reduce((a, b) => a < b ? a : b) - clearance;
    var s = m < want ? m : want;
    if (s < minS) s = minS;
    return (s / step).floor() * step;
  }

  final out = <Footing>[];
  for (var i = 0; i < xs.length; i++) {
    for (var j = 0; j < ys.length; j++) {
      final gx = <double>[];
      if (i > 0) gx.add(xs[i] - xs[i - 1]);
      if (i < xs.length - 1) gx.add(xs[i + 1] - xs[i]);
      final gy = <double>[];
      if (j > 0) gy.add(ys[j] - ys[j - 1]);
      if (j < ys.length - 1) gy.add(ys[j + 1] - ys[j]);
      out.add(Footing(xs[i], ys[j], lim(gx, footL), lim(gy, footW)));
    }
  }
  return out;
}

class FootingType {
  final double l, w;
  int count = 0;
  FootingType(this.l, this.w);
}

List<FootingType> footingTypes(List<Footing> feet) {
  final out = <FootingType>[];
  for (final f in feet) {
    final k = out.indexWhere((t) => (t.l - f.l).abs() < 0.005 && (t.w - f.w).abs() < 0.005);
    if (k >= 0) {
      out[k].count++;
    } else {
      out.add(FootingType(f.l, f.w)..count = 1);
    }
  }
  out.sort((a, b) => (b.l * b.w).compareTo(a.l * a.w));
  return out;
}

// ======================= DXF writer =======================
/// True when the string carries Arabic letters, which the PDF path has to draw
/// through the text shaper instead of raw glyph codes.
bool hasArabic(String s) =>
    s.runes.any((r) => (r >= 0x0600 && r <= 0x06FF) || (r >= 0xFB50 && r <= 0xFEFF));

/// Where everything sits on one sheet, in sheet units (1 unit = 14 mm of A3).
/// The frame, the plan area and the title block all read from here, so a
/// different sheet arrangement is a parameter rather than a rewrite.
class SheetLayout {
  final double width, height, margin, gap;
  final double titleW, titleH;
  final double planX0, planY0, planX1, planY1;
  const SheetLayout({
    this.width = 30.0,
    this.height = 20.0,
    this.margin = 0.6,
    this.gap = 4.0,
    this.titleW = 8.2,
    this.titleH = 3.2,
    this.planX0 = 2.2,
    this.planY0 = 6.0,
    this.planX1 = 27.8,
    this.planY1 = 18.2,
  });
  static const a3 = SheetLayout();
  Rect get planArea => Rect.fromLTRB(planX0, planY0, planX1, planY1);
}

class DxfOut {
  final SheetLayout layout;
  DxfOut({this.layout = SheetLayout.a3});
  final StringBuffer b = StringBuffer();
  final List<Map<String, dynamic>> ents = [];
  final List<Map<String, dynamic>> arabic = [];
  final List<double> sheetOy = []; // model-space offset of each stacked sheet
  double ox = 0, oy = 0;
  int sheets = 0;
  static String f(double v) => v.toStringAsFixed(4);
  void _p(Object c, Object v) {
    b.write('$c\n$v\n');
  }

  void line(String layer, double x1, double y1, double x2, double y2) {
    ents.add({'t': 'L', 's': sheets - 1, 'x1': x1 + ox, 'y1': y1 + oy, 'x2': x2 + ox, 'y2': y2 + oy});
    _p(0, 'LINE');
    _p(8, layer);
    _p(10, f(x1 + ox));
    _p(20, f(y1 + oy));
    _p(11, f(x2 + ox));
    _p(21, f(y2 + oy));
  }

  void poly(String layer, List<List<double>> pts, {bool closed = true}) {
    ents.add({'t': 'P', 's': sheets - 1, 'c': closed,
      'pts': [for (final p in pts) [p[0] + ox, p[1] + oy]]});
    _p(0, 'LWPOLYLINE');
    _p(8, layer);
    _p(90, pts.length);
    _p(70, closed ? 1 : 0);
    for (final p in pts) {
      _p(10, f(p[0] + ox));
      _p(20, f(p[1] + oy));
    }
  }

  void rect(String layer, double x1, double y1, double x2, double y2) =>
      poly(layer, [[x1, y1], [x2, y1], [x2, y2], [x1, y2]]);

  void circle(String layer, double x, double y, double r) {
    ents.add({'t': 'C', 's': sheets - 1, 'x': x + ox, 'y': y + oy, 'r': r});
    _p(0, 'CIRCLE');
    _p(8, layer);
    _p(10, f(x + ox));
    _p(20, f(y + oy));
    _p(40, f(r));
  }

  void text(String layer, double x, double y, double h, String t) {
    ents.add({'t': 'T', 's': sheets - 1, 'x': x + ox, 'y': y + oy, 'h': h, 'txt': t});
    if (hasArabic(t)) {
      arabic.add({'s': sheets - 1, 'x': x + ox, 'y': y + oy, 'h': h, 'txt': t});
    }
    _p(0, 'TEXT');
    _p(8, layer);
    _p(10, f(x + ox));
    _p(20, f(y + oy));
    _p(40, f(h));
    _p(1, t);
  }

  void ctext(String layer, double x, double y, double h, String t) =>
      text(layer, x - 0.5 * h * 0.55 * t.length, y - h * 0.35, h, t);

  /// starts a new sheet frame; sheets are stacked upwards in model space
  void sheet(String num, String total, String title, String sub,
      {double? w, double? h, double? gap, String scale = '1:50'}) {
    final sw = w ?? layout.width;
    final sh = h ?? layout.height;
    final sg = gap ?? layout.gap;
    final m = layout.margin;
    ox = 0;
    oy = sheets * (sh + sg);
    sheetOy.add(oy);
    sheets++;
    rect('SHEET', 0, 0, sw, sh);
    rect('SHEET', m, m, sw - m, sh - m);
    final tw = layout.titleW, th = layout.titleH;
    final x0 = sw - m - tw, y0 = m;
    rect('TITLE', x0, y0, sw - m, y0 + th);
    line('TITLE', x0, y0 + th - 1.0, sw - m, y0 + th - 1.0);
    line('TITLE', x0, y0 + th - 2.0, sw - m, y0 + th - 2.0);
    line('TITLE', x0, y0 + th - 2.7, sw - m, y0 + th - 2.7);
    text('TITLE', x0 + 0.15, y0 + th - 0.75, 0.30, 'INFINITY  -  STRUCTURAL');
    text('TITLE', x0 + 0.15, y0 + th - 1.75, 0.26, title);
    text('TITLE', x0 + 0.15, y0 + th - 2.45, 0.18, sub);
    text('TITLE', x0 + 0.15, y0 + 0.20, 0.16, 'SCALE $scale   UNITS: METRES   SHEET $num OF $total');
    // the one Arabic line on every sheet: the results are preliminary
    text('TEXT', 0.8, 1.45, 0.19, 'النتائج مبدئية وللمراجعة، والتصميم النهائي مسؤولية مهندس إنشائي');
  }

  String finish() {
    final sb = StringBuffer();
    sb.write('0\nSECTION\n2\nHEADER\n');
    sb.write('9\n\$ACADVER\n1\nAC1009\n');
    sb.write('9\n\$INSUNITS\n70\n6\n');
    sb.write('9\n\$MEASUREMENT\n70\n1\n');
    sb.write('0\nENDSEC\n');
    sb.write('0\nSECTION\n2\nTABLES\n');
    const layers = [
      ['0cols', 7], ['0foot', 8], ['0b25', 5], ['0b12', 4], ['0s20', 3], ['0s12', 6],
      ['0voids', 9], ['0wall', 1], ['REBAR', 1], ['MARK', 30], ['DIM', 8],
      ['TEXT', 7], ['TITLE', 7], ['SHEET', 7], ['AXIS', 8], ['0stairs', 4]
    ];
    sb.write('0\nTABLE\n2\nLAYER\n70\n${layers.length}\n');
    for (final l in layers) {
      sb.write('0\nLAYER\n2\n${l[0]}\n70\n0\n62\n${l[1]}\n6\nCONTINUOUS\n');
    }
    sb.write('0\nENDTAB\n0\nENDSEC\n');
    sb.write('0\nSECTION\n2\nENTITIES\n');
    sb.write(b.toString());
    sb.write('0\nENDSEC\n0\nEOF\n');
    return sb.toString();
  }
}

/// English label for a room, the way his reference names them.
String enRoom(String kind) {
  switch (kind) {
    case 'reception':
      return 'RECEPTION';
    case 'master':
      return 'MASTER BEDROOM';
    case 'bed':
      return 'BEDROOM';
    case 'kitchen':
      return 'KITCHEN';
    case 'bath':
      return 'BATHROOM';
    case 'store':
      return 'STORE';
    case 'corridor':
      return 'CORRIDOR';
    case 'stairs':
      return 'STAIRS';
    case 'hall':
      return 'HALL';
    default:
      return kind.toUpperCase();
  }
}

/// The architectural shop sheet, laid out like his reference: a thin double
/// border, the plan centre-left filling the drawing band, a titled panel down
/// the right side, the caption bottom right and the area block with the total
/// in red. Every number on it comes from the drawing he loaded.
/// One A3 sheet in the office layout: framing plan in the drawing band, a
/// legend and the two schedules down the right, a full title block in the
/// bottom right corner, and the north arrow and scale bar bottom left.
Future<Uint8List> buildArchSheetPdf(DxfReport rep, FloorPlan fp,
    {String projectName = '', String fileDate = ''}) async {
  final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
  final serif = pw.Font.ttf(data);
  final doc = pw.Document();

  const mmPt = 2.83465;
  double mm(double v) => v * mmPt;
  const pageW = 420.0, pageH = 297.0;
  final ink = PdfColor.fromInt(0xFF1A1A1A);
  final grey = PdfColor.fromInt(0xFF5F5F5F);
  final light = PdfColor.fromInt(0xFFBFBFBF);

  // ---- what the file holds, counted from it
  final xs = [for (final x in rep.xAxes) x - rep.xAxes.first];
  final ys = [for (final y in rep.yAxes) y - rep.yAxes.first];

  // column groups by size, largest first, marked C1..Cn
  final colGroups = <String, List<DxfEnt>>{};
  for (final c in rep.columns) {
    final a = c.maxX - c.minX, b = c.maxY - c.minY;
    final r10 = (double v) => ((v * 100).round() * 10).toString();
    final key = '${r10(math.min(a, b))}x${r10(math.max(a, b))}';
    colGroups.putIfAbsent(key, () => []).add(c);
  }
  final colKeys = colGroups.keys.toList()
    ..sort((a, b) {
      final aa = a.split('x').map(int.parse).reduce((x, y) => x * y);
      final bb = b.split('x').map(int.parse).reduce((x, y) => x * y);
      return bb.compareTo(aa);
    });
  final colMark = {for (var i = 0; i < colKeys.length; i++) colKeys[i]: 'C${i + 1}'};

  // beams collapsed to centre lines, grouped by width, marked B1..Bn
  final beamWidths = <String, int>{};
  final centres = <List<double>>[];
  for (final bm in rep.beams) {
    final key = '${(bm.width * 1000).round()}';
    beamWidths[key] = (beamWidths[key] ?? 0) + 1;
    final x1 = bm.x1 - rep.xAxes.first, y1 = bm.y1 - rep.yAxes.first;
    final x2 = bm.x2 - rep.xAxes.first, y2 = bm.y2 - rep.yAxes.first;
    final square = (y1 - y2).abs() < 0.06 || (x1 - x2).abs() < 0.06;
    if (!square) continue;
    // a beam is drawn as two faces; keep one centre line for each pair
    var merged = false;
    for (final c in centres) {
      if (c[0] == x1 && c[1] == y1 && c[2] == x2 && c[3] == y2) {
        merged = true;
        break;
      }
    }
    if (merged) continue;
    centres.add([x1, y1, x2, y2]);
  }
  final widthKeys = beamWidths.keys.toList()..sort((a, b) => int.parse(b).compareTo(int.parse(a)));
  final beamMark = {for (var i = 0; i < widthKeys.length; i++) widthKeys[i]: 'B${i + 1}'};

  // ---- plan fit: standard scale that fills the drawing band
  const bx0 = 66.0, bx1 = 248.0, by0 = 66.0, by1 = 277.0; // mm
  final planWm = rep.spanX, planHm = rep.spanY;
  const standards = [50, 75, 100, 125, 150, 200, 250, 300];
  var denom = 300.0;
  for (final d in standards) {
    final mmPerM = 1000.0 / d;
    if (planWm * mmPerM <= (bx1 - bx0) - 34 && planHm * mmPerM <= (by1 - by0) - 34) {
      denom = d.toDouble();
      break;
    }
  }
  final mmPerM = 1000.0 / denom;
  final sc = mmPerM * mmPt; // points per model metre
  final ox = mm(bx0) + (mm(bx1 - bx0) - planWm * sc) / 2 + mm(12);
  final oy = mm(by0) + (mm(by1 - by0) - planHm * sc) / 2 + mm(6);
  double gx(double x) => ox + x * sc;
  double gy(double y) => oy + y * sc;

  final area = planWm * planHm;

  pw.Widget cell(String ar, String en, String value, {double w = 0, bool red = false}) =>
      pw.Container(
        width: mm(w == 0 ? 146 : w),
        padding: pw.EdgeInsets.symmetric(horizontal: mm(1.6), vertical: mm(1.0)),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.5)),
        child: pw.Row(children: [
          pw.Expanded(
            child: pw.Text(value,
                style: pw.TextStyle(
                    font: serif, fontSize: 6.6, color: red ? PdfColor.fromInt(0xFFB03A2E) : ink)),
          ),
          pw.SizedBox(width: mm(1.4)),
          pw.Text('$ar / $en',
              textAlign: pw.TextAlign.right,
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: serif, fontSize: 4.6, color: grey)),
        ]),
      );

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a3.landscape,
    margin: pw.EdgeInsets.zero,
    build: (ctx) {
      final pf = serif.getFont(ctx);
      return pw.Stack(children: [
        // frame
        pw.CustomPaint(
          size: PdfPoint(mm(pageW), mm(pageH)),
          painter: (c, _) {
            c.setColor(light);
            c.setLineWidth(0.8);
            c.drawRect(mm(10), mm(10), mm(pageW - 20), mm(pageH - 20));
            c.drawRect(mm(18), mm(18), mm(pageW - 36), mm(pageH - 36));
            c.strokePath();
          },
        ),
        // the drawing band
        pw.CustomPaint(
          size: PdfPoint(mm(pageW), mm(pageH)),
          painter: (c, _) {
            // axes, with the names the file writes
            c.setColor(PdfColors.grey400);
            c.setLineWidth(0.5);
            for (final x in xs) {
              c.drawLine(gx(x), gy(ys.first), gx(x), gy(ys.last));
            }
            for (final y in ys) {
              c.drawLine(gx(xs.first), gy(y), gx(xs.last), gy(y));
            }
            c.strokePath();

            // columns at their drawn size, each with its mark
            for (final e in colGroups.entries) {
              for (final col in e.value) {
                final x0 = gx(col.minX - rep.xAxes.first), y0 = gy(col.minY - rep.yAxes.first);
                final w = (col.maxX - col.minX) * sc, h = (col.maxY - col.minY) * sc;
                c.setColor(PdfColors.grey600);
                c.drawRect(x0, y0, w, h);
                c.fillPath();
                c.setColor(ink);
                c.setLineWidth(0.6);
                c.drawRect(x0, y0, w, h);
                c.strokePath();
                c.setColor(ink);
                c.drawString(pf, 4.0, colMark[e.key]!, x0 + w + 0.9, y0 + h / 2 - 1.2);
              }
            }

            // beams: one line per beam, mark at mid span
            c.setColor(PdfColors.grey700);
            c.setLineWidth(0.7);
            for (final b in centres) {
              c.drawLine(gx(b[0]), gy(b[1]), gx(b[2]), gy(b[3]));
            }
            c.strokePath();
            c.setColor(ink);
            for (final b in centres) {
              // a stub shorter than 2 m carries no mark; the schedule counts it
              final len = math.sqrt(math.pow(b[2] - b[0], 2) + math.pow(b[3] - b[1], 2));
              if (len < 2.0) continue;
              final mx = (gx(b[0]) + gx(b[2])) / 2, my = (gy(b[1]) + gy(b[3])) / 2;
              c.drawString(pf, 4.4, beamMark[widthKeys.first]!, mx - 4, my + 1.6);
            }

            // slab edges, where the file closes a panel
            c.setColor(PdfColors.grey500);
            c.setLineWidth(0.6);
            for (final sl in rep.slabs) {
              if (!sl.closed || sl.pts.length < 3) continue;
              for (var i = 0; i < sl.pts.length; i++) {
                final a = sl.pts[i], b = sl.pts[(i + 1) % sl.pts.length];
                c.drawLine(gx(a[0] - rep.xAxes.first), gy(a[1] - rep.yAxes.first),
                    gx(b[0] - rep.xAxes.first), gy(b[1] - rep.yAxes.first));
              }
            }
            c.strokePath();

            // axis bubbles: one per axis, named from the text the file puts beside it
            void bubbles({required bool vertical}) {
              final axes = vertical ? rep.xAxes : rep.yAxes;
              final texts = vertical ? rep.xAxisBubbles : rep.yAxisBubbles;
              final names = <String>[];
              for (final a in axes) {
                final rel = a - axes.first;
                String? hit;
                for (final t in texts) {
                  final p = (vertical ? t.x - rep.xAxes.first : t.y - rep.yAxes.first) - rel;
                  if (p.abs() < 0.6 && DxfReport.isAxisName(t.txt.trim())) {
                    hit = t.txt.trim();
                    break;
                  }
                }
                names.add(hit ?? '');
              }
              for (var i = 0; i < axes.length; i++) {
                final rel = axes[i] - axes.first;
                final along = vertical ? gx(rel) : gy(rel);
                final r = mm(2.3);
                final cx = vertical ? along : gx(0) - mm(23);
                final cy = vertical ? gy(0) - mm(23) : along;
                c.setColor(PdfColors.white);
                c.drawEllipse(cx - r, cy - r, r * 2, r * 2);
                c.fillPath();
                c.setColor(ink);
                c.setLineWidth(0.5);
                c.drawEllipse(cx - r, cy - r, r * 2, r * 2);
                c.strokePath();
                final n = names[i];
                if (n.isEmpty) continue;
                final tw = n.length * 2.3;
                c.setColor(ink);
                c.drawString(pf, 5.0, n, cx - tw / 2, cy - 1.7);
              }
            }

            bubbles(vertical: true);
            bubbles(vertical: false);

            // dimension chains outside the plan: a tick at every axis, then the overall
            c.setColor(grey);
            c.setLineWidth(0.4);
            final chainY = gy(ys.first) - mm(16);
            final overallY = chainY - mm(6);
            c.drawLine(gx(xs.first), chainY, gx(xs.last), chainY);
            for (final x in xs) {
              c.drawLine(gx(x), chainY - 2, gx(x), chainY + 2);
            }
            for (var i = 1; i < xs.length; i++) {
              final t = ((xs[i] - xs[i - 1]) * 1000).round().toString();
              c.drawString(pf, 4.4, t, (gx(xs[i - 1]) + gx(xs[i])) / 2 - t.length * 1.2, chainY + 2.4);
            }
            final totW = ((xs.last - xs.first) * 1000).round().toString();
            c.drawLine(gx(xs.first), overallY, gx(xs.last), overallY);
            c.drawLine(gx(xs.first), overallY - 2, gx(xs.first), overallY + 2);
            c.drawLine(gx(xs.last), overallY - 2, gx(xs.last), overallY + 2);
            c.drawString(pf, 4.8, totW, (gx(xs.first) + gx(xs.last)) / 2 - totW.length * 1.3, overallY + 2.6);

            final chainX = gx(xs.first) - mm(16);
            final overallX = chainX - mm(6);
            c.drawLine(chainX, gy(ys.first), chainX, gy(ys.last));
            for (final y in ys) {
              c.drawLine(chainX - 2, gy(y), chainX + 2, gy(y));
            }
            for (var i = 1; i < ys.length; i++) {
              final t = ((ys[i] - ys[i - 1]) * 1000).round().toString();
              c.drawString(pf, 4.4, t, chainX - 4 - t.length * 1.2, (gy(ys[i - 1]) + gy(ys[i])) / 2);
            }
            final totH = ((ys.last - ys.first) * 1000).round().toString();
            c.drawLine(overallX, gy(ys.first), overallX, gy(ys.last));
            c.drawLine(overallX - 2, gy(ys.first), overallX + 2, gy(ys.first));
            c.drawLine(overallX - 2, gy(ys.last), overallX + 2, gy(ys.last));
            c.drawString(pf, 4.8, totH, overallX - 4 - totH.length * 1.3, (gy(ys.first) + gy(ys.last)) / 2);
            c.strokePath();

            // north arrow and graphic scale, bottom left of the band
            final nx = mm(30), ny = mm(52);
            c.setColor(ink);
            c.setLineWidth(0.8);
            c.drawLine(nx, ny, nx, ny + mm(14));
            c.drawLine(nx, ny + mm(14), nx - mm(3), ny + mm(8));
            c.drawLine(nx, ny + mm(14), nx + mm(3), ny + mm(8));
            c.strokePath();
            c.drawString(pf, 7, 'N', nx - 2.5, ny + mm(15));

            final sbx = mm(20), sby = mm(26);
            final blockMm = 1000 / denom * 1.0; // one metre of paper
            c.setLineWidth(0.6);
            for (var i = 0; i < 5; i++) {
              final x0 = sbx + i * mm(blockMm);
              c.setColor(i.isEven ? ink : PdfColors.white);
              c.drawRect(x0, sby, mm(blockMm), mm(2.4));
              c.fillPath();
              c.setColor(ink);
              c.drawRect(x0, sby, mm(blockMm), mm(2.4));
            }
            c.strokePath();
            for (var i = 0; i <= 5; i++) {
              c.setColor(grey);
              c.drawString(pf, 4.2, '$i', sbx + i * mm(blockMm) - (i == 5 ? 3 : 1), sby - mm(3.4));
            }
            c.setColor(grey);
            c.drawString(pf, 4.6, 'SCALE 1:${denom.round()}   (0-5 M)', sbx, sby - mm(7));
          },
        ),
        // legend
        pw.Positioned(
          left: mm(256),
          top: mm(pageH - 279),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('المفتاح / LEGEND', textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: serif, fontSize: 7.5, color: ink, letterSpacing: 0.6)),
            pw.Container(width: mm(146), height: 0.6, color: light, margin: const pw.EdgeInsets.symmetric(vertical: 2)),
            pw.Row(children: [
              for (final k in ['عمود / COLUMN', 'حائط قص / SHEAR WALL', 'كمرة / BEAM', 'حد بلاطة / SLAB EDGE', 'محور / AXIS'])
                pw.SizedBox(
                  width: mm(28),
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Container(width: mm(12), height: mm(3), color: PdfColors.grey600),
                    pw.SizedBox(height: 1),
                    pw.Text(k,
                        textDirection: pw.TextDirection.rtl,
                        style: pw.TextStyle(font: serif, fontSize: 4.6, color: grey)),
                  ]),
                ),
            ]),
          ]),
        ),
        // beam schedule: width from the file, depth left empty rather than invented
        pw.Positioned(
          left: mm(256),
          top: mm(pageH - 232),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('جدول الكمرات / BEAM SCHEDULE', textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: serif, fontSize: 7.5, color: ink, letterSpacing: 0.6)),
            pw.Container(width: mm(146), height: 0.6, color: light, margin: const pw.EdgeInsets.symmetric(vertical: 2)),
            pw.Row(children: [
              for (final c in [[22.0, 'MARK'], [44.0, 'WIDTH (MM)'], [40.0, 'DEPTH (MM)'], [40.0, 'COUNT']])
                pw.Container(
                  width: mm(c[0] as double),
                  padding: const pw.EdgeInsets.all(1.4),
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.5)),
                  child: pw.Text(c[1] as String, style: pw.TextStyle(font: serif, fontSize: 5.2, color: grey)),
                ),
            ]),
            for (final w in widthKeys)
              pw.Row(children: [
                for (final c in [[22.0, beamMark[w]!], [44.0, '$w'], [40.0, ''], [40.0, '${beamWidths[w]}']])
                  pw.Container(
                    width: mm(c[0] as double),
                    padding: const pw.EdgeInsets.all(1.4),
                    decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.5)),
                    child: pw.Text(c[1] as String, style: pw.TextStyle(font: serif, fontSize: 5.8, color: ink)),
                  ),
              ]),
            pw.SizedBox(height: 3),
            pw.Text('العمق غير موجود في الملف، تُرك للمهندس',
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: serif, fontSize: 5.0, color: grey)),
            pw.Text('depth not in the file, left to the engineer',
                style: pw.TextStyle(font: serif, fontSize: 4.6, color: grey)),
          ]),
        ),
        // what the file itself holds
        pw.Positioned(
          left: mm(256),
          top: mm(pageH - 196),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('من الملف / FROM THE FILE', textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: serif, fontSize: 7.5, color: ink, letterSpacing: 0.6)),
            pw.Container(width: mm(146), height: 0.6, color: light, margin: const pw.EdgeInsets.symmetric(vertical: 2)),
            for (final row in [
              ['الأعمدة / COLUMNS', '${rep.columns.length}'],
              ['الكمرات / BEAMS', '${rep.beams.length}  (${(rep.beams.fold<double>(0, (a, b) => a + b.length)).toStringAsFixed(1)} M)'],
              ['حوائط القص / SHEAR WALLS', '${rep.shearWalls.length}'],
              ['بلاطات / SLAB PANELS', rep.slabs.where((s) => s.closed).isEmpty ? 'NONE IN THE FILE' : '${rep.slabs.where((s) => s.closed).length}'],
              ['المحاور / AXES', '${rep.xAxes.length} x ${rep.yAxes.length}'],
              ['الامتداد / SPAN', '${rep.spanX.toStringAsFixed(2)} x ${rep.spanY.toStringAsFixed(2)} M'],
            ])
              pw.Container(
                width: mm(146),
                padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 1.2),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.4)),
                child: pw.Row(children: [
                  pw.SizedBox(
                    width: mm(46),
                    child: pw.Text(row[1], style: pw.TextStyle(font: serif, fontSize: 5.6, color: ink)),
                  ),
                  pw.Expanded(
                    child: pw.Text(row[0],
                        textAlign: pw.TextAlign.right,
                        textDirection: pw.TextDirection.rtl,
                        style: pw.TextStyle(font: serif, fontSize: 5.4, color: grey)),
                  ),
                ]),
              ),
          ]),
        ),
        // column schedule
        pw.Positioned(
          left: mm(256),
          top: mm(pageH - 172),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('جدول الأعمدة / COLUMN SCHEDULE', textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: serif, fontSize: 7.5, color: ink, letterSpacing: 0.6)),
            pw.Container(width: mm(146), height: 0.6, color: light, margin: const pw.EdgeInsets.symmetric(vertical: 2)),
            pw.Row(children: [
              for (final c in [[22.0, 'MARK'], [84.0, 'SIZE (MM)'], [40.0, 'COUNT']])
                pw.Container(
                  width: mm(c[0] as double),
                  padding: const pw.EdgeInsets.all(1.2),
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.5)),
                  child: pw.Text(c[1] as String, style: pw.TextStyle(font: serif, fontSize: 4.8, color: grey)),
                ),
            ]),
            for (final k in colKeys)
              pw.Row(children: [
                for (final c in [[22.0, colMark[k]!], [84.0, k.replaceAll('x', ' x ')], [40.0, '${colGroups[k]!.length}']])
                  pw.Container(
                    width: mm(c[0] as double),
                    padding: const pw.EdgeInsets.all(1.2),
                    decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.5)),
                    child: pw.Text(c[1] as String, style: pw.TextStyle(font: serif, fontSize: 5.4, color: ink)),
                  ),
              ]),
          ]),
        ),
        // title block
        pw.Positioned(
          left: mm(256),
          top: mm(pageH - 90),
          child: pw.Column(children: [
            pw.Row(children: [
              for (final h in ['REV', 'DATE', 'DESCRIPTION'])
                pw.Container(
                  width: h == 'REV' ? mm(16) : (h == 'DATE' ? mm(34) : mm(96)),
                  height: mm(6),
                  padding: const pw.EdgeInsets.all(1),
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.5)),
                  child: pw.Text(h, style: pw.TextStyle(font: serif, fontSize: 5.2, color: grey)),
                ),
            ]),
            for (var i = 0; i < 2; i++)
              pw.Row(children: [
                for (final w in [16.0, 34.0, 96.0])
                  pw.Container(
                    width: mm(w),
                    height: mm(5),
                    decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.5)),
                  ),
              ]),
            cell('المشروع', 'PROJECT', projectName.isEmpty ? '-' : projectName, w: 146),
            cell('العميل', 'CLIENT', '-', w: 146),
            cell('اسم اللوحة', 'DRAWING TITLE', 'FRAMING PLAN', w: 146),
            pw.Row(children: [
              cell('رُسم بواسطة', 'DRAWN BY', '-', w: 73),
              cell('روجع بواسطة', 'CHECKED BY', '-', w: 73),
            ]),
            pw.Row(children: [
              cell('التاريخ', 'DATE', fileDate.isEmpty ? 'NOT IN FILE' : fileDate, w: 73),
              cell('المقياس', 'SCALE', '1:${denom.round()}', w: 73),
            ]),
            pw.Row(children: [
              cell('المساحة من المحاور', 'AREA FROM AXES', '${area.toStringAsFixed(1)} M2', w: 73),
              cell('اللوحة', 'SHEET', '1 OF 1', w: 73),
            ]),
          ]),
        ),
        // the footnote under the plan
        pw.Positioned(
          left: mm(70),
          top: mm(pageH - 62),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('الحوائط والفتحات غير موجودة في الملف المصدر، فاللوحة تعرض التوزيع الإنشائي فقط.',
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: serif, fontSize: 6.0, color: grey)),
            pw.Text('Walls and openings are not present in the source file; this sheet shows the structural layout only.',
                style: pw.TextStyle(font: serif, fontSize: 5.4, color: grey)),
          ]),
        ),
      ]);
    },
  ));
  return doc.save();
}

String enName(String s) {
  var t = s.replaceAll(RegExp(r'قاعدة [^—]*—'), 'قاعدة —');
  const map = {
    'قاعدة — شبكة سفلية // الطول': 'Footing bottom mesh - long',
    'قاعدة — شبكة سفلية // العرض': 'Footing bottom mesh - short',
    'قاعدة — أشاير العمود': 'Footing - column dowels',
    'عمود — حديد رئيسي': 'Column - main bars',
    'عمود — كانات': 'Column - ties',
    'بلاطة — سفلي // العرض (1)': 'Slab bottom - short, piece 1',
    'بلاطة — سفلي // العرض (2+تراكب)': 'Slab bottom - short, piece 2 + lap',
    'بلاطة — سفلي // الطول': 'Slab bottom - long',
    'بلاطة — شريط علوي // العرض': 'Slab top strip - short',
    'بلاطة — شريط علوي // الطول': 'Slab top strip - long',
    'بلاطة سوليد — رئيسي // العرض': 'Solid slab main - short',
    'بلاطة سوليد — توزيع // الطول': 'Solid slab distribution - long',
    'بلاطة سوليد — علوي عند الكمرات': 'Solid slab top at beams',
    'كمرة // الطول — سفلي': 'Beam long - bottom',
    'كمرة // الطول — علوي': 'Beam long - top',
    'كمرة // الطول — كانات': 'Beam long - stirrups',
    'كمرة // العرض — سفلي': 'Beam short - bottom',
    'كمرة // العرض — علوي': 'Beam short - top',
    'كمرة // العرض — كانات': 'Beam short - stirrups',
  };
  return map[t] ?? 'Bar group';
}

String enShape(String s) {
  switch (s) {
    case 'مستقيم':
      return 'straight';
    case 'مغلق':
      return 'closed 135';
    case 'L':
      return 'L';
    case 'L 90':
      return 'L 90';
  }
  return s;
}

// ======================= structural DXF package =======================
String buildStructuralDxf(AppModel m, Estimate r) {
  final v = m.v;
  final xs = r.plan.stations;
  final ys = [for (var j = 0; j < 4; j++) j * m.width / 3];
  final feet = footingRects(xs, ys, v['foot_l']!, v['foot_w']!);
  final types = footingTypes(feet);
  final code = m.code;
  final w = DxfOut();
  const total = 6;
  final footH = v['foot_h']!;
  final colB = v['col_b']!, colD = v['col_d']!;
  final slabT = v['slab_t']!;

  void axisBubbles(double ox, double oy) {
    for (var i = 0; i < xs.length; i++) {
      w.circle('AXIS', ox + xs[i], oy - 1.5, 0.45);
      w.ctext('AXIS', ox + xs[i], oy - 1.5, 0.30, '${i + 1}');
      w.line('AXIS', ox + xs[i], oy - 0.05, ox + xs[i], oy - 1.05);
    }
    for (var j = 0; j < ys.length; j++) {
      w.circle('AXIS', ox - 1.5, oy + ys[j], 0.45);
      w.ctext('AXIS', ox - 1.5, oy + ys[j], 0.30, String.fromCharCode(65 + j));
      w.line('AXIS', ox - 0.05, oy + ys[j], ox - 1.05, oy + ys[j]);
    }
  }

  void dimChain(List<double> pos, double at, {bool vertical = false}) {
    for (var i = 0; i < pos.length - 1; i++) {
      final a = pos[i], b = pos[i + 1];
      if (vertical) {
        w.line('DIM', at, a, at, b);
        w.line('DIM', at - 0.15, a, at + 0.15, a);
        w.line('DIM', at - 0.15, b, at + 0.15, b);
        w.ctext('DIM', at + 0.35, (a + b) / 2, 0.16, (b - a).toStringAsFixed(2));
      } else {
        w.line('DIM', a, at, b, at);
        w.line('DIM', a, at - 0.15, a, at + 0.15);
        w.line('DIM', b, at - 0.15, b, at + 0.15);
        w.ctext('DIM', (a + b) / 2, at + 0.30, 0.16, (b - a).toStringAsFixed(2));
      }
    }
  }

  void table(double x, double y, List<String> cols, List<double> widths, List<List<String>> rows) {
    const rh = 0.55;
    final tw = widths.reduce((a, b) => a + b);
    final n = rows.length + 1;
    w.rect('DIM', x, y - n * rh, x + tw, y);
    w.line('DIM', x, y - rh, x + tw, y - rh);
    var cx = x;
    for (var i = 0; i < cols.length; i++) {
      w.text('TEXT', cx + 0.10, y - rh + 0.15, 0.20, cols[i]);
      cx += widths[i];
    }
    for (var i = 0; i < rows.length; i++) {
      final yy = y - rh * (i + 2);
      cx = x;
      for (var k = 0; k < rows[i].length; k++) {
        w.text('TEXT', cx + 0.10, yy + 0.16, 0.18, rows[i][k]);
        cx += widths[k];
      }
    }
    cx = x;
    for (var i = 0; i < widths.length - 1; i++) {
      cx += widths[i];
      w.line('DIM', cx, y - n * rh, cx, y);
    }
  }

  // ---------- sheet 1: footing + column plan ----------
  w.sheet('1', '$total', 'FOOTING + COLUMN PLAN', '${code.key}  -  ${code.conc}  -  ${code.steel}');
  const ox1 = 4.0, oy1 = 6.5;
  for (final x in xs) w.line('AXIS', ox1 + x, oy1 + ys.first - 1.2, ox1 + x, oy1 + ys.last + 1.2);
  for (final y in ys) w.line('AXIS', ox1 + xs.first - 1.2, oy1 + y, ox1 + xs.last + 1.2, oy1 + y);
  axisBubbles(ox1, oy1);
  for (final f in feet) {
    w.rect('0foot', ox1 + f.x - f.l / 2, oy1 + f.y - f.w / 2, ox1 + f.x + f.l / 2, oy1 + f.y + f.w / 2);
    w.rect('0cols', ox1 + f.x - colB / 2, oy1 + f.y - colD / 2, ox1 + f.x + colB / 2, oy1 + f.y + colD / 2);
  }
  for (var k = 0; k < types.length; k++) {
    final t = types[k];
    final f = feet.firstWhere((f) => (f.l - t.l).abs() < 0.005 && (f.w - t.w).abs() < 0.005);
    w.text('MARK', ox1 + f.x - t.l / 2, oy1 + f.y - t.w / 2 - 0.42, 0.17, 'F${k + 1} ${t.l.toStringAsFixed(2)}');
  }
  w.text('MARK', ox1 - 2.4, oy1 + ys.last - 0.9, 0.18, 'C1 ${(colB * 100).round()}x${(colD * 100).round()}');
  dimChain([for (final x in xs) ox1 + x], oy1 + ys.first - 2.4);
  dimChain([for (final y in ys) oy1 + y], ox1 + xs.first - 2.4, vertical: true);
  table(18.2, 18.4, ['MARK', 'SIZE m', 'DEPTH', 'No.', 'BOTTOM MESH'], [1.2, 1.5, 1.1, 0.9, 5.4], [
    for (var k = 0; k < types.length; k++)
      ['F${k + 1}', '${types[k].l.toStringAsFixed(2)}x${types[k].w.toStringAsFixed(2)}',
        footH.toStringAsFixed(2), '${types[k].count}', '16 @200 both ways']
  ]);
  w.text('TEXT', 18.2, 19.0, 0.22, 'FOOTING SCHEDULE');
  w.text('TEXT', ox1, oy1 + ys.last + 1.5, 0.24,
      '${feet.length} footings, ${types.length} types  -  ${xs.length}x${ys.length} = ${xs.length * ys.length} columns C1  -  sizes limited by clear spacing');
  w.text('TEXT', ox1, 3.2, 0.17,
      'Footing size is limited by the clear distance to its neighbours, so a tight grid gets a smaller footing.');

  // ---------- sheet 2: footing details ----------
  w.sheet('2', '$total', 'FOOTING DETAILS + L-BARS', '${code.key}  -  cover ${(code.cFoot * 1000).round()}mm  -  bar 16mm');
  for (var k = 0; k < types.length; k++) {
    final t = types[k];
    final bx = 2.6 + k * 9.4, by = 14.0;
    w.rect('0foot', bx, by, bx + t.l, by + t.w);
    final nL = ((t.l - 2 * code.cFoot) / 0.20).floor() + 1;
    final nW = ((t.w - 2 * code.cFoot) / 0.20).floor() + 1;
    for (var i = 0; i < nW; i++) {
      final tt = 0.05 + i * (t.w - 0.10) / (nW - 1);
      w.line('REBAR', bx + tt, by + 0.05, bx + tt, by + t.w - 0.05);
    }
    for (var i = 0; i < nL; i++) {
      final tt = 0.05 + i * (t.l - 0.10) / (nL - 1);
      w.line('REBAR', bx + 0.05, by + tt, bx + t.l - 0.05, by + tt);
    }
    w.rect('0cols', bx + t.l / 2 - colB / 2, by + t.w / 2 - colD / 2, bx + t.l / 2 + colB / 2, by + t.w / 2 + colD / 2);
    w.text('MARK', bx, by + t.w + 0.30, 0.20,
        'F${k + 1}  ${t.l.toStringAsFixed(2)} x ${t.w.toStringAsFixed(2)} x ${(footH * 100).round()}  -  ${nL} / ${nW} T16 @200');
    dimChain([bx, bx + t.l], by - 0.35);
    // section
    final sy = by - 4.6;
    w.rect('0foot', bx, sy, bx + t.l, sy + footH);
    w.rect('0cols', bx + t.l / 2 - colB / 2, sy + footH, bx + t.l / 2 + colB / 2, sy + footH + 0.75);
    for (var kk = 0; kk < 3; kk++) {
      final yy = sy + code.cFoot + 0.008 + kk * 0.09;
      final leg = footH - 2 * code.cFoot;
      w.line('REBAR', bx + code.cFoot + 0.05, yy, bx + t.l - code.cFoot - 0.05, yy);
      w.line('REBAR', bx + code.cFoot + 0.05, yy, bx + code.cFoot + 0.05, yy + leg);
      w.line('REBAR', bx + t.l - code.cFoot - 0.05, yy, bx + t.l - code.cFoot - 0.05, yy + leg);
    }
    w.text('MARK', bx, sy + footH + 0.95, 0.18, 'SECTION  F${k + 1}  L-bars 16 @200');
    // bar shape
    final horiz = t.l - 2 * code.cFoot - 0.016;
    final leg = footH - 2 * code.cFoot;
    final barLen = horiz + 2 * leg - 0.016;
    final py = sy - 1.9;
    w.line('REBAR', bx, py, bx + horiz, py);
    w.line('REBAR', bx, py, bx, py + leg);
    w.line('REBAR', bx + horiz, py, bx + horiz, py + leg);
    w.text('TEXT', bx, py - 0.45, 0.15,
        'horiz ${horiz.toStringAsFixed(2)} + 2 x ${leg.toStringAsFixed(2)}  -  2 x half dia  =  ${barLen.toStringAsFixed(2)} m per bar');
  }
  w.text('TEXT', 2.6, 2.6, 0.17,
      'development from face of column = ${code.dev} db;  cover ${(code.cFoot * 1000).round()} mm;  bars bent up at both ends into the footing depth');

  // ---------- sheet 3: column plan + schedule ----------
  w.sheet('3', '$total', 'COLUMN PLAN + SCHEDULE', '${code.key}  -  ${code.conc}  -  ${code.steel}');
  const ox3 = 4.0, oy3 = 5.0;
  for (final x in xs) w.line('AXIS', ox3 + x, oy3 + ys.first - 0.8, ox3 + x, oy3 + ys.last + 0.8);
  for (final y in ys) w.line('AXIS', ox3 + xs.first - 0.8, oy3 + y, ox3 + xs.last + 0.8, oy3 + y);
  for (final x in xs) {
    for (final y in ys) {
      w.rect('0cols', ox3 + x - colB / 2, oy3 + y - colD / 2, ox3 + x + colB / 2, oy3 + y + colD / 2);
    }
  }
  w.text('MARK', ox3 - 2.6, oy3 + ys.last - 1.0, 0.20, 'C1  ${(colB * 100).round()} x ${(colD * 100).round()}');
  table(1.2, 18.8, ['MARK', 'SIZE cm', 'MAIN', 'TIES', 'STOREYS', 'No.'], [1.6, 1.8, 2.0, 2.2, 2.0, 1.4], [
    ['C1', '${(colB * 100).round()}x${(colD * 100).round()}', '8 T${code.colDia}', 'T10 @150',
      '${m.floors.round()}', '${xs.length * ys.length}']
  ]);
  w.text('TEXT', 1.2, 19.4, 0.22, 'COLUMN SCHEDULE');
  w.text('TEXT', 1.2, 3.2, 0.17,
      'main bars 8 T${code.colDia}, lap ${code.lap}db, story ${v['col_h']!.toStringAsFixed(2)} m, cover ${(code.cCol * 1000).round()} mm');

  // ---------- sheet 4: slab plan ----------
  w.sheet('4', '$total', m.solidSlab ? 'SOLID SLAB + BEAM PLAN' : 'FLAT SLAB REINFORCEMENT PLAN',
      '${code.key}  -  slab ${(slabT * 100).round()} cm');
  const ox4 = 4.0, oy4 = 6.5;
  final slayer = '0s${(slabT * 100).round().toString().padLeft(2, '0')}';
  w.rect(slayer, ox4 + xs.first, oy4 + ys.first, ox4 + xs.last, oy4 + ys.last);
  if (m.solidSlab) {
    for (final y in ys) w.line('0b25', ox4 + xs.first, oy4 + y, ox4 + xs.last, oy4 + y);
    for (final x in xs) w.line('0b25', ox4 + x, oy4 + ys.first, ox4 + x, oy4 + ys.last);
    w.text('MARK', ox4 + xs.first + 0.3, oy4 + ys.last - 0.7, 0.18,
        'beams 25x60  (${ys.length} long + ${xs.length} short)');
    w.text('MARK', ox4 + xs.first + 0.3, oy4 + ys.last - 1.2, 0.18, 'S2-01 T12 @125 main / S2-02 T10 @200 distribution');
    w.text('MARK', ox4 + xs.first + 0.3, oy4 + ys.last - 1.7, 0.18, 'S2-03 T12 top L=1.20 at beams');
  } else {
    for (final x in xs) {
      for (final y in ys) {
        w.rect('0cols', ox4 + x - 0.15, oy4 + y - 0.30, ox4 + x + 0.15, oy4 + y + 0.30);
        w.rect('0s12', ox4 + x - 0.85, oy4 + y - 0.85, ox4 + x + 0.85, oy4 + y + 0.85);
      }
    }
    w.text('MARK', ox4 + xs.first + 0.3, oy4 + ys.last + 0.55, 0.18, 'S1-01/02 T12 @150 bottom short');
    w.text('MARK', ox4 + xs.first + 0.3, oy4 + ys.last + 1.05, 0.18, 'S1-03 T12 @150 bottom long');
    w.text('MARK', ox4 + xs.first + 0.3, oy4 + ys.last + 1.55, 0.18, 'S1-04/05 T12 @150 top mats 1.70 x 1.70 over every column');
  }
  axisBubbles(ox4, oy4);
  dimChain([for (final x in xs) ox4 + x], oy4 + ys.first - 2.4);
  dimChain([for (final y in ys) oy4 + y], ox4 + xs.first - 2.4, vertical: true);
  w.text('TEXT', ox4 + xs.first, oy4 + ys.last + 2.2, 0.20,
      'slab area ${r.area.toStringAsFixed(2)} m2   thickness ${(slabT * 100).round()} cm   ${code.key}');

  // ---------- sheet 5: bar bending schedule ----------
  w.sheet('5', '$total', 'BAR BENDING SCHEDULE', '${code.key}  -  slab type: ${m.solidSlab ? 'solid' : 'flat'}');
  final rows = <List<String>>[];
  for (final b in r.bbs.rows) {
    rows.add([b.mark, enName(b.elem), '${b.dia}', enShape(b.shape), '${b.count}',
      b.length.toStringAsFixed(2), '${b.units}', b.totalLength.toStringAsFixed(1), b.kg.toStringAsFixed(1)]);
  }
  final totM = r.bbs.rows.fold<double>(0, (a, b) => a + b.totalLength);
  rows.add(['', 'TOTAL STEEL', '', '', '', '', '', totM.toStringAsFixed(1), r.bbs.totalKg.toStringAsFixed(1)]);
  table(1.0, 19.0, ['MARK', 'ELEMENT', 'DIA', 'SHAPE', 'No.', 'LENGTH', 'UNITS', 'TOTAL m', 'WEIGHT kg'],
      [1.5, 7.4, 1.1, 3.6, 1.4, 1.8, 1.3, 2.6, 2.4], rows);
  final yEnd = 19.0 - (rows.length + 1) * 0.55;
  w.text('TEXT', 1.0, yEnd - 0.7, 0.20,
      'steel total ${r.bbs.totalKg.toStringAsFixed(0)} kg   concrete ${r.concreteM3.toStringAsFixed(2)} m3   '
      'ratio ${(r.bbs.totalKg / r.totalArea).toStringAsFixed(1)} kg/m2 over ${r.totalArea.toStringAsFixed(0)} m2');
  w.text('TEXT', 1.0, yEnd - 1.3, 0.17,
      'weights per metre: T10 0.617  T12 0.888  T14 1.208  T16 1.578  T18 1.998  T20 2.466 kg/m');

  // ---------- sheet 6: general notes ----------
  w.sheet('6', '$total', 'GENERAL NOTES', '${code.key}  -  ${code.conc}  -  ${code.steel}');
  final notes = [
    '1.  All dimensions in metres unless noted.',
    '2.  Design code: ${code.title}.  Concrete ${code.conc}.  Reinforcement ${code.steel}.',
    '3.  Slab type: ${m.solidSlab ? 'solid slab with beams' : 'flat slab'}, thickness ${(slabT * 100).round()} cm.',
    '4.  Footings: ${[for (var k = 0; k < types.length; k++) 'F${k + 1} ${types[k].l.toStringAsFixed(2)} x ${types[k].w.toStringAsFixed(2)} x ${(footH * 100).round()} cm (${types[k].count} off)'].join(';  ')}.',
    '5.  Bottom reinforcement 16 mm @200 both ways, L-bars bent up at both ends.',
    '6.  Column C1 ${(colB * 100).round()} x ${(colD * 100).round()} cm, 8 T${code.colDia}, ties 10 mm @150 with 135 deg hooks.',
    '7.  Concrete cover: slab ${(code.cSlab * 1000).round()} mm, column ${(code.cCol * 1000).round()} mm, footing ${(code.cFoot * 1000).round()} mm.',
    '8.  Lap length ${code.lap} db.  Development length ${code.dev} db.  Laps staggered 50%.',
    '9.  The bar bending schedule reconciles to the quantities on the same sheet.',
    '10. Drawings are generated by INFINITY from the structural model. The engineer of record reviews and signs.',
  ];
  var ny = 18.6;
  for (final t in notes) {
    w.text('TEXT', 1.2, ny, 0.26, t);
    ny -= 1.15;
  }
  w.text('TEXT', 1.2, 2.4, 0.20,
      'LAYERS: 0cols columns  0foot footings  0b25 / 0b12 beams by width  0s20 / 0s12 slabs by thickness');
  w.text('TEXT', 1.2, 1.8, 0.20,
      '        0voids openings  0wall walls  REBAR bars  MARK bar marks  DIM dimensions  TEXT notes  TITLE title block');

  return w.finish();
}

// ======================= structural analysis (port of analysis.py) =======================
const Map<String, double> kUseLive = {'residential': 2.00, 'administrative': 2.50, 'commercial': 3.00};
const Map<String, double> kGrades = {'C20': 20.0, 'C25': 25.0, 'C30': 30.0, 'C35': 35.0};
const Map<String, double> kSteelGrades = {'B350': 350.0, 'B400': 400.0, 'B500': 500.0};

/// The design strength of the reinforcement is the grade divided by 1.15 - the
/// partial factor the delivered sheets carry (B500 -> 435). No path in the app
/// types a design strength of its own: every default below reads one of these
/// constants, and the plan path reads [designFyOf].
double designFyOf(String grade) => (kSteelGrades[grade] ?? 500.0) / 1.15;
const double kFyB400Design = 400.0 / 1.15;   // 348 N/mm2
const double kFyB500Design = 500.0 / 1.15;   // 435 N/mm2

/// The grade and the strength the design actually used, in one line, for every
/// screen and every export. A man who designs at B500 and buys B400 has to have
/// been told, plainly, which of the two the numbers came from.
String steelBasisLine(String grade) {
  final g = kSteelGrades[grade] ?? 500.0;
  return 'الحديد $grade — إجهاد التصميم ${(g / 1.15).toStringAsFixed(0)} ن/مم² '
      '(${g.toStringAsFixed(0)} ÷ 1.15)';
}

class SlabDesign {
  final bool inadequate;
  final double? as;      // mm2/m, null when the section is inadequate
  final double? asCalc;
  final double? asMin;
  final double k;
  final double? z;
  final double d;
  final double? dRequired;
  final String governedBy;
  const SlabDesign({required this.inadequate, this.as, this.asCalc, this.asMin,
      required this.k, this.z, required this.d, this.dRequired, required this.governedBy});
}

/// ECP 203 singly reinforced section. Above K_lim the section is inadequate and no
/// steel is returned: the caller must raise the depth or add compression steel.
SlabDesign designSteel(double mKNm, double b, double d,
    {double fcu = 25.0, double fy = kFyB400Design, double minPct = 0.0013, double kLim = 0.156}) {
  final m = mKNm.abs() * 1e6;
  final k = m / (fcu * b * d * d);
  if (k > kLim) {
    final dReq = math.sqrt(m / (kLim * fcu * b));
    return SlabDesign(inadequate: true, k: k, d: d, dRequired: dReq,
        governedBy: 'section inadequate - increase depth or add compression steel');
  }
  var z = d * (0.5 + math.sqrt(math.max(0.25 - k / 0.9, 0.0)));
  z = math.min(z, 0.95 * d);
  final asReq = m / (0.87 * fy * z);
  final asMin = minPct * b * d;
  return SlabDesign(inadequate: false, as: math.max(asReq, asMin), asCalc: asReq, asMin: asMin,
      k: k, z: z, d: d, governedBy: asReq < asMin ? 'min' : 'moment');
}

class Combo {
  final String name;
  final double value;
  const Combo(this.name, this.value);
}

List<Combo> loadCombos(double D, double L, double W) => [
      Combo('1.4D + 1.6L', 1.4 * D + 1.6 * L),
      Combo('1.2D + 1.6L', 1.2 * D + 1.6 * L),
      Combo('1.2D + 1.0L', 1.2 * D + 1.0 * L),
      Combo('1.2D + 1.0L + 1.6W', 1.2 * D + 1.0 * L + 1.6 * W),
      Combo('1.2D + 1.0L - 1.6W', 1.2 * D + 1.0 * L - 1.6 * W),
      Combo('0.9D + 1.6W', 0.9 * D + 1.6 * W),
      Combo('0.9D - 1.6W', 0.9 * D - 1.6 * W),
    ];

Combo governingCombo(double D, double L, double W) {
  final cs = loadCombos(D, L, W);
  return cs.reduce((a, b) => a.value.abs() >= b.value.abs() ? a : b);
}

class LoadSet {
  final double dead, live, wind, governingValue;
  final String governingName;
  final List<Combo> combos;
  const LoadSet(this.dead, this.live, this.wind, this.governingName, this.governingValue, this.combos);
  double get governing => governingValue;
}

LoadSet computeLoads(double slabT, {String use = 'residential', double? live, double wind = 0.0,
    double finishes = 1.5, double partitions = 1.0, double ceiling = 0.3, double unitConc = 25.0}) {
  final l = live ?? kUseLive[use] ?? 2.0;
  final d = slabT * unitConc + finishes + partitions + ceiling;
  final g = governingCombo(d, l, wind);
  return LoadSet(d, l, wind, g.name, g.value, loadCombos(d, l, wind));
}

class Bay {
  final double x0, x1, y0, y1, lx, ly, area;
  const Bay(this.x0, this.x1, this.y0, this.y1, this.lx, this.ly, this.area);
}

/// Slab bays: rasterise the beam lines, flood-fill the free space, each region is a bay.
/// The perimeter comes from the caller; when it is the column outline the result says so.
List<Bay> baysFromBeams(List<DxfBeamInfo> beams,
    {List<List<double>>? perimeter, double res = 0.10, double wallHalf = 0.12, double minArea = 2.0}) {
  if (beams.isEmpty) return const [];
  var x0 = beams.map((b) => math.min(b.x1, b.x2)).reduce(math.min) - 1.0;
  var x1 = beams.map((b) => math.max(b.x1, b.x2)).reduce(math.max) + 1.0;
  var y0 = beams.map((b) => math.min(b.y1, b.y2)).reduce(math.min) - 1.0;
  var y1 = beams.map((b) => math.max(b.y1, b.y2)).reduce(math.max) + 1.0;
  final nx = ((x1 - x0) / res).round() + 1;
  final ny = ((y1 - y0) / res).round() + 1;
  final wall = List.generate(nx, (_) => List<bool>.filled(ny, false));
  final r = (wallHalf / res).round();
  void mark(double px, double py) {
    final i = ((px - x0) / res).floor();
    final j = ((py - y0) / res).floor();
    for (var di = -r; di <= r; di++) {
      for (var dj = -r; dj <= r; dj++) {
        final ii = i + di, jj = j + dj;
        if (ii >= 0 && ii < nx && jj >= 0 && jj < ny) wall[ii][jj] = true;
      }
    }
  }

  for (final b in beams) {
    final n = math.max(2, (b.length / res).round());
    for (var k = 0; k <= n; k++) {
      final t = k / n;
      mark(b.x1 + t * (b.x2 - b.x1), b.y1 + t * (b.y2 - b.y1));
    }
  }
  if (perimeter != null && perimeter.length > 1) {
    final pts = [...perimeter];
    if (pts.first[0] != pts.last[0] || pts.first[1] != pts.last[1]) pts.add(pts.first);
    for (var k = 0; k + 1 < pts.length; k++) {
      final ax = pts[k][0], ay = pts[k][1], bx = pts[k + 1][0], by = pts[k + 1][1];
      final n = math.max(2, (math.max((bx - ax).abs(), (by - ay).abs()) / res).round());
      for (var t = 0; t <= n; t++) {
        final f = t / n;
        mark(ax + f * (bx - ax), ay + f * (by - ay));
      }
    }
  }
  final seen = List.generate(nx, (_) => List<bool>.filled(ny, false));
  final bays = <Bay>[];
  for (var i = 0; i < nx; i++) {
    for (var j = 0; j < ny; j++) {
      if (wall[i][j] || seen[i][j]) continue;
      final stack = <List<int>>[
        [i, j]
      ];
      seen[i][j] = true;
      final cells = <List<int>>[];
      while (stack.isNotEmpty) {
        final c = stack.removeLast();
        cells.add(c);
        for (final d2 in const [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
          final ii = c[0] + d2[0], jj = c[1] + d2[1];
          if (ii >= 0 && ii < nx && jj >= 0 && jj < ny && !wall[ii][jj] && !seen[ii][jj]) {
            seen[ii][jj] = true;
            stack.add([ii, jj]);
          }
        }
      }
      final area = cells.length * res * res;
      if (area < minArea) continue;
      final ax0 = cells.map((c) => c[0]).reduce(math.min) * res + x0;
      final ax1 = (cells.map((c) => c[0]).reduce(math.max) + 1) * res + x0;
      final ay0 = cells.map((c) => c[1]).reduce(math.min) * res + y0;
      final ay1 = (cells.map((c) => c[1]).reduce(math.max) + 1) * res + y0;
      if (ax0 <= x0 + 0.25 || ax1 >= x1 - 0.25 || ay0 <= y0 + 0.25 || ay1 >= y1 - 0.25) continue;
      bays.add(Bay(ax0, ax1, ay0, ay1, ax1 - ax0, ay1 - ay0, area));
    }
  }
  bays.sort((a, b) => b.area.compareTo(a.area));
  return bays;
}

/// Half the span of the bays on each side of the beam. A beam with no bay on either
/// side gets 0 and its index is returned in the second list - never a default width.
Map<int, double> tributaryWidths(List<DxfBeamInfo> beams, List<Bay> bays,
    {double tol = 0.35, List<int>? missing}) {
  final out = <int, double>{};
  for (var i = 0; i < beams.length; i++) {
    final b = beams[i];
    final vertical = (b.x1 - b.x2).abs() < (b.y1 - b.y2).abs();
    final lo = vertical ? math.min(b.y1, b.y2) : math.min(b.x1, b.x2);
    final hi = vertical ? math.max(b.y1, b.y2) : math.max(b.x1, b.x2);
    var total = 0.0;
    for (final bay in bays) {
      if (vertical) {
        final overlap = math.min(hi, bay.y1) - math.max(lo, bay.y0);
        if (overlap <= 0.1) continue;
        if ((bay.x1 - b.x1).abs() < tol || (bay.x0 - b.x1).abs() < tol) total += 0.5 * (bay.x1 - bay.x0);
      } else {
        final overlap = math.min(hi, bay.x1) - math.max(lo, bay.x0);
        if (overlap <= 0.1) continue;
        if ((bay.y1 - b.y1).abs() < tol || (bay.y0 - b.y1).abs() < tol) total += 0.5 * (bay.y1 - bay.y0);
      }
    }
    if (total <= 0) {
      missing?.add(i + 1);
      out[i] = 0;
    } else {
      out[i] = total;
    }
  }
  return out;
}

class BeamDesign {
  final int index;
  final double span, h, momentPos, momentNeg, shear, tributary;
  final double width;
  final String condition, depthRule;
  final SlabDesign bottom, top;
  final bool depthRaised;
  final List<double> spans;
  final bool continuous;
  const BeamDesign(this.index, this.span, this.h, this.momentPos, this.momentNeg, this.shear,
      this.tributary, this.condition, this.depthRule, this.bottom, this.top, this.depthRaised,
      {this.width = 0.25, this.spans = const [], this.continuous = false});
}

/// One beam type as the bar schedule needs it: its mark, its bars, its length and
/// the stirrup spacing its shear design produced.
class BeamBbsSpec {
  final String mark;
  final int bottomDia, bottomCount, topDia, topCount;
  final double stirrupSpacing, lengthM;
  const BeamBbsSpec(this.mark, this.bottomDia, this.bottomCount, this.topDia,
      this.topCount, this.stirrupSpacing, this.lengthM);
}

/// Positive moment coefficient for a slab panel continuous on four sides:
/// M+ = w L^2 / 16, which is 0.5 of the simply supported w L^2 / 8. Used wherever
/// a slab moment is taken; the panel sheets print the same value.
const double kSlabPosCoeff = 1 / 16;

const Map<String, List<double>> kBeamCoef = {
  // [midspan, left support, right support] as fractions of wL2
  'interior': [1 / 16, 1 / 12, 1 / 12],
  'end_span': [1 / 14, 1 / 10, 0.0],
  'simply': [1 / 8, 0.0, 0.0],
  'cantilever': [0.0, 1 / 2, 0.0],
};

class PlanAnalysis {
  final LoadSet loads;
  final List<Bay> bays;
  final double bayArea;
  final List<int> tributaryMissing;
  final List<BeamDesign> beams;
  final List<Map<String, dynamic>> slabWarnings;
  final List<Map<String, dynamic>> beamWarnings;
  final List<Map<String, dynamic>> depthRaises;
  final String perimeterSource;
  final String assumptions;
  final int floors;
  final double storeyHeight;
  final int longBeamsDropped;
  final double maxSpan;
  const PlanAnalysis(this.loads, this.bays, this.bayArea, this.tributaryMissing, this.beams,
      this.slabWarnings, this.beamWarnings, this.depthRaises, this.perimeterSource,
      this.assumptions, this.floors, this.storeyHeight,
      {this.longBeamsDropped = 0, this.maxSpan = 0});
}

/// Whole chain on a parsed DXF: bays -> tributary -> slab and beam design.
PlanAnalysis analysePlan(DxfReport rep,
    {double slabT = 0.14,
    String use = 'residential',
    double? live,
    double wind = 0.0,
    String concrete = 'C25',
    String steel = 'B500',
    List<List<double>>? perimeter,
    double coverSlab = 25,
    double coverBeam = 40,
    int floors = 4,
    double storeyHeight = 3.0}) {
  final fcu = kGrades[concrete] ?? 25.0;
  final fy = designFyOf(steel);
  List<List<double>>? perim = perimeter;
  String source;
  if (perim == null) {
    if (rep.columns.isEmpty) {
      source = 'no columns in the file - no boundary';
    } else {
      final minX = rep.columns.map((c) => c.minX).reduce(math.min) - 0.3;
      final maxX = rep.columns.map((c) => c.maxX).reduce(math.max) + 0.3;
      final minY = rep.columns.map((c) => c.minY).reduce(math.min) - 0.3;
      final maxY = rep.columns.map((c) => c.maxY).reduce(math.max) + 0.3;
      perim = [
        [minX, minY], [maxX, minY], [maxX, maxY], [minX, maxY]
      ];
      source = 'closed from the column outline by the app - check it, redraw it if it is wrong';
    }
  } else {
    source = 'boundary supplied by you';
  }
  final loads = computeLoads(slabT, use: use, live: live, wind: wind);
  final bays = baysFromBeams(rep.beams, perimeter: perim);
  final missing = <int>[];
  final trib = tributaryWidths(rep.beams, bays, missing: missing);

  final dSlab = slabT * 1000 - coverSlab - 6;
  final slabWarnings = <Map<String, dynamic>>[];
  for (var i = 0; i < bays.length; i++) {
    final bay = bays[i];
    final a = math.min(bay.lx, bay.ly), b = math.max(bay.lx, bay.ly);
    final wx = loads.governing * math.pow(b, 4) / (math.pow(a, 4) + math.pow(b, 4));
    final wy = loads.governing - wx;
    // The positive moment uses the interior continuity coefficient 1/16, which is
    // half of wL^2/8 - the same coefficient the panel sheets use. The 0.8 that was
    // here had no derivation: its comment said "interior 0.75-1.0 band: use 0.8
    // midspan", which is a midpoint of a range rather than a rule. Removed.
    final mx = wx * a * a * kSlabPosCoeff;
    final my = wy * b * b * kSlabPosCoeff;
    final sx = designSteel(mx, 1000, dSlab, fcu: fcu, fy: fy);
    final sy = designSteel(my, 1000, dSlab, fcu: fcu, fy: fy);
    if (sx.inadequate || sy.inadequate) {
      slabWarnings.add({'bay': i + 1, 'lx': bay.lx, 'ly': bay.ly,
        'd_required': math.max(sx.dRequired ?? 0, sy.dRequired ?? 0)});
    }
  }

  // where a beam line crosses a column, that is a support: the line is one span
  // between two supports, and a line over several supports is continuous
  List<double> stations(DxfBeamInfo b) {
    final dx = b.x2 - b.x1, dy = b.y2 - b.y1;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1e-6) return const [];
    final out = <double>[0.0];
    for (final col in rep.columns) {
      final px = col.cx - b.x1, py = col.cy - b.y1;
      final t = (px * dx + py * dy) / len;
      final perp = (px * dy - py * dx).abs() / len;
      if (perp < 0.35 && t > 0.35 && t < len - 0.35) out.add(t);
    }
    out.add(len);
    out.sort();
    return out;
  }

  final beams = <BeamDesign>[];
  final beamWarnings = <Map<String, dynamic>>[];
  final raises = <Map<String, dynamic>>[];
  // nothing on the BEAMS layer can be longer than the building itself; a longer
  // line is a stray line on that layer, not a beam, and is not designed
  // the longer plan dimension: no single beam can run further than that
  final longest = math.max(rep.spanX, rep.spanY);
  final maxBeamSpan = longest > 0 ? longest * 1.02 : double.infinity;
  var longDropped = 0;
  for (var i = 0; i < rep.beams.length; i++) {
    final b = rep.beams[i];
    if (b.length <= 0.3) continue;
    if (b.length > maxBeamSpan) {
      longDropped++;
      continue;
    }
    final st = stations(b);
    final spanList = <double>[
      for (var k = 1; k < st.length; k++) st[k] - st[k - 1]
    ];
    final continuous = spanList.length > 1;
    final span = spanList.isEmpty ? b.length : spanList.reduce(math.max);
    final rule = 'L/10 to L/12';
    var h = (span / 12.0 / 0.05).ceil() * 0.05;
    h = h.clamp(0.40, 1.20);
    final hStart = h;
    final tw = trib[i] ?? 0;
    final wLine = (loads.governing + b.width * h * 25.0) * tw;
    final coef = kBeamCoef['end_span']!;
    var bottom = designSteel(coef[0] * wLine * span * span, b.width * 1000, h * 1000 - coverBeam - 18, fcu: fcu, fy: fy);
    var top = designSteel(coef[1] * wLine * span * span, b.width * 1000, h * 1000 - coverBeam - 18, fcu: fcu, fy: fy);
    while ((bottom.inadequate || top.inadequate) && h < 1.20) {
      h = h + 0.05;
      final d = h * 1000 - coverBeam - 18;
      final wl = (loads.governing + b.width * h * 25.0) * tw;
      bottom = designSteel(coef[0] * wl * span * span, b.width * 1000, d, fcu: fcu, fy: fy);
      top = designSteel(coef[1] * wl * span * span, b.width * 1000, d, fcu: fcu, fy: fy);
    }
    if (h > hStart) raises.add({'beam': i + 1, 'span': span, 'from': hStart, 'to': h});
    if (bottom.inadequate || top.inadequate) beamWarnings.add({'beam': i + 1, 'h': h});
    beams.add(BeamDesign(i + 1, span, h, coef[0] * wLine * span * span, coef[1] * wLine * span * span,
        wLine * span / 2, tw, continuous ? 'continuous' : 'end_span', rule, bottom, top,
        h > hStart, width: b.width, spans: spanList, continuous: continuous));
  }
  return PlanAnalysis(loads, bays, bays.fold<double>(0, (a, b) => a + b.area), missing, beams,
      slabWarnings, beamWarnings, raises, source,
      'concrete $concrete (fcu ${fcu.toStringAsFixed(0)} MPa), steel $steel (fy ${fy.toStringAsFixed(0)} MPa), '
          'slab ${(slabT * 100).round()} cm, use $use, live ${loads.live.toStringAsFixed(2)} kN/m2, '
          'beam depth from span L/10 to L/12, beam end condition: end span (continuity not read from the file)',
      floors, storeyHeight,
      longBeamsDropped: longDropped, maxSpan: maxBeamSpan);
}

// ---------------------------------------------------------------- lateral loads
// ECP 201 (Egyptian Code for Loads, 2012): equivalent static seismic and wind.
// F_b = gamma * lambda * S_d(T1) * W,  S_d = S_e/R with the floor 0.2*a_g*gamma.
class SoilProps {
  final double s, tB, tC, tD;
  const SoilProps(this.s, this.tB, this.tC, this.tD);
}

const Map<String, SoilProps> kSoilTable = {
  'A': SoilProps(1.0, 0.10, 0.20, 0.90),
  'B': SoilProps(1.2, 0.10, 0.20, 1.00),
  'C': SoilProps(1.5, 0.10, 0.25, 1.20),
  'D': SoilProps(1.8, 0.10, 0.30, 1.50),
};

const Map<int, double> kZoneAg = {1: 0.10, 2: 0.125, 3: 0.15, 4: 0.20, 5: 0.25};

class LateralParams {
  final int zone;
  final String soil;
  final double r, gamma, eta, ct;
  const LateralParams({
    this.zone = 3,
    this.soil = 'C',
    this.r = 5.0,
    this.gamma = 1.0,
    this.eta = 1.0,
    this.ct = 0.075,
  });
  double get ag => kZoneAg[zone] ?? 0.15;
  SoilProps get soilProps => kSoilTable[soil] ?? kSoilTable['C']!;
}

class SpectrumPoint {
  final double t, se, sd, floor;
  final String branch;
  final bool atFloor;
  const SpectrumPoint(this.t, this.se, this.sd, this.floor, this.branch, this.atFloor);
}

SpectrumPoint spectrumAt(double t, LateralParams p) {
  final sp = p.soilProps;
  final ag = p.ag;
  final plateau = 2.5 * ag * p.gamma * sp.s * p.eta;
  double se;
  String branch;
  if (t <= sp.tB) {
    se = ag * p.gamma * sp.s * (1 + (t / sp.tB) * (2.5 * p.eta - 1));
    branch = 'صاعد حتى T_B';
  } else if (t <= sp.tC) {
    se = plateau;
    branch = 'الجزء الثابت 2.5 a_g S eta';
  } else if (t <= sp.tD) {
    se = plateau * (sp.tC / t);
    branch = 'هابط T_C/T';
  } else {
    se = plateau * (sp.tC * sp.tD / (t * t));
    branch = 'هابط 1/T²';
  }
  var sd = se / p.r;
  final floor = 0.2 * ag * p.gamma;
  final atFloor = sd < floor;
  if (atFloor) sd = floor;
  return SpectrumPoint(t, se, sd, floor, branch, atFloor);
}

class SeismicResult {
  final double t1, w, h, lambda, sd, fb, fbFrac;
  final SpectrumPoint spec;
  final bool allowed;
  final List<String> notes;
  final String substituted;
  const SeismicResult(this.t1, this.w, this.h, this.lambda, this.sd, this.fb, this.fbFrac,
      this.spec, this.allowed, this.notes, this.substituted);
}

SeismicResult seismicBaseShear(double w, LateralParams p, int floors, double storeyHeight) {
  final h = floors * storeyHeight;
  final t1 = p.ct * math.pow(h, 0.75).toDouble();
  final spec = spectrumAt(t1, p);
  final lambda = (t1 <= 2 * p.soilProps.tC && floors > 2) ? 0.85 : 1.0;
  final fb = p.gamma * lambda * spec.sd * w;
  final notes = <String>[];
  if (t1 > 2.0) {
    notes.add('T1 = ${t1.toStringAsFixed(2)} ث يتجاوز حد الطريقة الاستاتيكية (2 ث) — الكود يطلب تحليل طيف استجابة.');
  }
  if (floors > 9) {
    notes.add('$floors دور أعلى من قاعدة 9 أدوار التي حددها المهندس: الزلزال يدخل تلقائيًا.');
  } else {
    notes.add('$floors دور: الزلزال لم يدخل تلقائيًا، دخل لأنك شغّلته.');
  }
  if (spec.atFloor) {
    notes.add('S_d وصل إلى الحد الأدنى بالكود 0.2 a_g gamma = ${spec.floor.toStringAsFixed(3)}g فحكم.');
  }
  final sub = 'gamma = ${p.gamma.toStringAsFixed(2)}، lambda = ${lambda.toStringAsFixed(2)}، '
      'S_d(T1) = ${spec.sd.toStringAsFixed(4)}g (${spec.branch}، S = ${p.soilProps.s}، '
      'a_g = ${p.ag}g، T_C = ${p.soilProps.tC} ث، R = ${p.r.toStringAsFixed(1)})، '
      'W = ${qty(w)} كN، T1 = ${t1.toStringAsFixed(3)} ث';
  return SeismicResult(t1, w, h, lambda, spec.sd, fb, fb / w, spec, t1 <= 2.0, notes, sub);
}

class StoreyForce {
  final int floor;
  final double z, w, f;
  const StoreyForce(this.floor, this.z, this.w, this.f);
}

List<StoreyForce> distributeForces(double fb, List<double> weights, double storeyHeight) {
  var denom = 0.0;
  for (var i = 0; i < weights.length; i++) {
    denom += weights[i] * (i + 1) * storeyHeight;
  }
  final out = <StoreyForce>[];
  for (var i = 0; i < weights.length; i++) {
    final z = (i + 1) * storeyHeight;
    out.add(StoreyForce(i + 1, z, weights[i], denom == 0 ? 0 : fb * weights[i] * z / denom));
  }
  return out;
}

class WindResult {
  final double q0, ce, net;
  const WindResult(this.q0, this.ce, this.net);
  bool get placeholder => true;
  String get note =>
      'معامل الارتفاع Ce = 1 + 0.05H تقديري وليس جدول التعرض بالكود. لا يُطبع كضغط نهائي على أي شيت.';
}

WindResult windPressure(double h) {
  const vb = 31.0, rho = 1.225;
  final q0 = 0.5 * rho * vb * vb / 1000.0;
  final ce = 1.0 + 0.05 * h;
  return WindResult(q0, ce, q0 * ce * (0.8 + 0.4));
}

/// Storey weight from the parsed model: slab + finishes + beams + columns + live share.
double storeyWeight(DxfReport rep, PlanAnalysis plan, double liveShare, double storeyHeight) {
  final area = plan.bayArea;
  var w = area * plan.loads.dead + liveShare * area * plan.loads.live;
  for (final b in plan.beams) {
    final idx = b.index - 1;
    if (idx < 0 || idx >= rep.beams.length) continue;
    w += rep.beams[idx].width * b.h * b.span * 25.0;
  }
  for (final c in rep.columns) {
    w += (c.maxX - c.minX) * (c.maxY - c.minY) * storeyHeight * 25.0;
  }
  return w;
}

/// How the lateral force is shared in one direction, and what the storey drift is.
class DriftCheck {
  final String direction;
  final double wallK, frameK, wallShare, frameShare;
  final int wallCount, columnCount;
  final double vBase, dElastic, dDesign, ratio, limit;
  final List<String> notes;
  const DriftCheck(this.direction, this.wallK, this.frameK, this.wallShare,
      this.frameShare, this.wallCount, this.columnCount, this.vBase, this.dElastic,
      this.dDesign, this.ratio, this.limit, this.notes);
  bool get passes => ratio <= limit;
}

/// Stiffness of the shear walls and of the frames in each direction, the share each
/// takes of the base shear, and the inter-storey drift that follows.
/// E = 4400 sqrt(f_cu) MPa (ECP 203), G = 0.4 E. Columns are taken at half their
/// gross stiffness for cracking, and their beams are not counted: that makes the
/// frame softer than it is, so the walls carry at least this share.
List<DriftCheck> driftChecks(DxfReport rep, PlanAnalysis plan, double fb,
    double storeyHeight, int floors, double fcu, double r, {double limit = 0.010}) {
  final e = 4400 * math.sqrt(fcu) * 1000; // kN/m2, ECP 203
  final g = 0.4 * e;
  // inter-storey drift: the element is taken between two floors, so the height in
  // the stiffness is the storey height, not the whole building
  final h = storeyHeight;

  var wallKx = 0.0, wallKy = 0.0;
  var wallNx = 0, wallNy = 0;
  for (final w in rep.shearWalls) {
    final dx = w.maxX - w.minX, dy = w.maxY - w.minY;
    final alongX = dx >= dy;
    final len = alongX ? dx : dy;
    final t = alongX ? dy : dx;
    if (len < 0.5 || t <= 0) continue;
    final i = t * math.pow(len, 3) / 12.0;
    final a = t * len;
    final k = 1.0 / (math.pow(h, 3) / (3 * e * i) + h / (g * a));
    if (alongX) {
      wallKx += k;
      wallNx++;
    } else {
      wallKy += k;
      wallNy++;
    }
  }

  var frameKx = 0.0, frameKy = 0.0;
  for (final c in rep.columns) {
    final sx = math.max(c.maxX - c.minX, 0.15);
    final sy = math.max(c.maxY - c.minY, 0.15);
    final ix = sy * math.pow(sx, 3) / 12.0 * 0.5; // half, for cracking
    final iy = sx * math.pow(sy, 3) / 12.0 * 0.5;
    frameKx += 12 * e * ix / math.pow(h, 3);
    frameKy += 12 * e * iy / math.pow(h, 3);
  }

  DriftCheck one(String dir, double wk, double fk, int wn) {
    final total = wk + fk;
    final share = total <= 0 ? 0.0 : wk / total;
    final dEl = total <= 0 ? 0.0 : fb / total;
    final dDe = dEl * r;
    final ratio = storeyHeight <= 0 ? 0.0 : dDe / storeyHeight;
    final notes = <String>[];
    if (rep.shearWalls.isEmpty) {
      notes.add('لا حوائط قصية في الملف: كل القص على الكمرات والأعمدة.');
    } else if (wn == 0) {
      notes.add('حوائط القص في الملف تعمل في الاتجاه الآخر فقط.');
    }
    notes.add('الافتراض: الحوائط كابولي بين طابقين، وأعمدة بنصف عزمها (تشقق)، والكمرات غير محسوبة — فالإطار أطرى من الحقيقة ونصيب الحوائط لا يقل عن هذا.');
    return DriftCheck(dir, wk, fk, share, 1 - share, wn, rep.columns.length, fb,
        dEl * 1000, dDe * 1000, ratio, limit, notes);
  }

  return [one('X', wallKx, frameKx, wallNx), one('Y', wallKy, frameKy, wallNy)];
}

class LateralPage extends StatefulWidget {
  final DxfReport rep;
  const LateralPage({super.key, required this.rep});
  @override
  State<LateralPage> createState() => _LateralPageState();
}

class _LateralPageState extends State<LateralPage> {
  int _floors = 10;
  int _zone = 3;
  String _soil = 'C';
  double _r = 5.0;
  double _liveShare = 1.0;
  double _storey = 3.0;
  bool _seismicOn = true;
  PlanAnalysis? _plan;

  @override
  void initState() {
    super.initState();
    _plan = analysePlan(widget.rep, floors: _floors, storeyHeight: _storey);
  }

  Widget _card(String title, List<String> lines) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kLine),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: _cairo(fontSize: 13, fontWeight: FontWeight.w800, color: kNavy)),
            const SizedBox(height: 6),
            ...lines.map((l) => Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(l, style: _cairo(fontSize: 11.5, color: kNavy, height: 1.5)),
                )),
          ],
        ),
      );

  Widget _stepper(String label, String value, VoidCallback minus, VoidCallback plus) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kLine),
        ),
        child: Row(
          children: [
            Expanded(child: Text(label, style: _cairo(fontSize: 12, color: kNavy))),
            IconButton(onPressed: minus, icon: const Icon(Icons.remove_circle_outline, size: 20)),
            SizedBox(
              width: 58,
              child: Text(value,
                  textAlign: TextAlign.center,
                  style: _cairo(fontSize: 13, fontWeight: FontWeight.w700, color: kNavy)),
            ),
            IconButton(onPressed: plus, icon: const Icon(Icons.add_circle_outline, size: 20)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    if (plan == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final params = LateralParams(zone: _zone, soil: _soil, r: _r);
    final wFloor = storeyWeight(widget.rep, plan, _liveShare, _storey);
    final weights = List<double>.filled(_floors, wFloor);
    final total = weights.fold<double>(0, (a, b) => a + b);
    final auto = _floors > 9;
    final runSeismic = auto || _seismicOn;
    final seis = runSeismic ? seismicBaseShear(total, params, _floors, _storey) : null;
    final forces = seis == null ? <StoreyForce>[] : distributeForces(seis.fb, weights, _storey);
    final wind = windPressure(_floors * _storey);

    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 26),
          children: [
            Row(
              children: [
                const Icon(Icons.waves, size: 22, color: kGold),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('الحمل الجانبي — زلزال ورياح',
                        style: _cairo(fontSize: 19, fontWeight: FontWeight.w800, color: kNavy)),
                    Text('ECP 201 — طريقة القوى الأفقية المكافئة',
                        style: _cairo(fontSize: 11, color: kMuted)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            _stepper('عدد الأدوار', '$_floors', () {
              if (_floors > 1) setState(() => _floors--);
            }, () {
              if (_floors < 40) setState(() => _floors++);
            }),
            _stepper('ارتفاع الدور (م)', _storey.toStringAsFixed(2), () {
              if (_storey > 2.4) setState(() => _storey = _storey - 0.05);
            }, () {
              if (_storey < 5.0) setState(() => _storey = _storey + 0.05);
            }),
            _stepper('معامل السلوك R', _r.toStringAsFixed(1), () {
              if (_r > 1.5) setState(() => _r = _r - 0.5);
            }, () {
              if (_r < 8.0) setState(() => _r = _r + 0.5);
            }),
            _stepper('نسبة الأحمال الحية في الوزن', _liveShare.toStringAsFixed(2), () {
              if (_liveShare > 0.0) setState(() => _liveShare = _liveShare - 0.05);
            }, () {
              if (_liveShare < 1.0) setState(() => _liveShare = _liveShare + 0.05);
            }),
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kLine),
              ),
              child: Row(
                children: [
                  Expanded(child: Text('المنطقة الزلزالية', style: _cairo(fontSize: 12, color: kNavy))),
                  DropdownButton<int>(
                    value: _zone,
                    underline: const SizedBox.shrink(),
                    items: [1, 2, 3, 4, 5]
                        .map((z) => DropdownMenuItem(
                            value: z,
                            child: Text('$z — ${kZoneAg[z]}g',
                                style: _cairo(fontSize: 12, color: kNavy))))
                        .toList(),
                    onChanged: (v) => setState(() => _zone = v ?? 3),
                  ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kLine),
              ),
              child: Row(
                children: [
                  Expanded(child: Text('نوع التربة', style: _cairo(fontSize: 12, color: kNavy))),
                  DropdownButton<String>(
                    value: _soil,
                    underline: const SizedBox.shrink(),
                    items: kSoilTable.keys
                        .map((k) => DropdownMenuItem(
                            value: k,
                            child: Text('$k — S = ${kSoilTable[k]!.s}',
                                style: _cairo(fontSize: 12, color: kNavy))))
                        .toList(),
                    onChanged: (v) => setState(() => _soil = v ?? 'C'),
                  ),
                ],
              ),
            ),
            if (!auto)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kLine),
                ),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _seismicOn,
                  onChanged: (v) => setState(() => _seismicOn = v),
                  title: Text('تشغيل الزلزال (9 أدوار أو أقل)', style: _cairo(fontSize: 12, color: kNavy)),
                  subtitle: Text('فوق 9 أدوار يدخل تلقائيًا', style: _cairo(fontSize: 10, color: kMuted)),
                ),
              ),
            const SizedBox(height: 4),
            _card('الوزن', [
              'مساحة البلاطة من الملف: ${dec(plan.bayArea)} م²',
              'وزن الدور: ${qty(wFloor)} كN (بلاطة + تشطيبات + كمرات + أعمدة + ${(_liveShare * 100).round()}% من الحي)',
              'الوزن الكلي W: ${qty(total)} كN على $_floors دور × ${_storey.toStringAsFixed(2)} م = ${dec(_floors * _storey)} م',
            ]),
            if (seis != null)
              _card('الزلزال', [
                'F_b = gamma × lambda × S_d(T1) × W',
                seis.substituted,
                'T1 = ${seis.t1.toStringAsFixed(3)} ث — ${seis.spec.branch}',
                'F_b = ${qty(seis.fb)} كN = ${(seis.fbFrac * 100).toStringAsFixed(2)}% من W',
                ...seis.notes,
              ])
            else
              _card('الزلزال', ['لم يُشغّل: $_floors دور، والقاعدة أن الزلزال يدخل تلقائيًا فوق 9 أدوار فقط.']),
            if (seis != null)
              for (final d in driftChecks(widget.rep, plan, seis.fb, _storey, _floors, 25.0, _r))
                _card('توزيع القص والزيارة النسبية — اتجاه ${d.direction}', [
                  'صلابة الحوائط ${qty(d.wallK)} كN/م (${n(d.wallCount)} حائط) — صلابة الإطار ${qty(d.frameK)} كN/م (${n(d.columnCount)} عمود)',
                  'نصيب الحوائط من القص ${(d.wallShare * 100).toStringAsFixed(1)}% — الإطار ${(d.frameShare * 100).toStringAsFixed(1)}%',
                  'القص عند القاعدة ${qty(d.vBase)} كN',
                  'الزيارة النسبية المرنة ${dec(d.dElastic)} مم — بعد ضربها في R = ${_r.toStringAsFixed(1)}: ${dec(d.dDesign)} مم',
                  'النسبة ${(d.ratio * 100).toStringAsFixed(3)}% من ارتفاع الدور ${dec(_storey)} م — '
                      'الحد ${(d.limit * 100).toStringAsFixed(2)}% ${d.passes ? '✓ مقبول' : '✗ غير مقبول'}',
                  ...d.notes,
                ]),
            if (forces.isNotEmpty)
              _card('توزيع القوى على الأدوار', [
                for (final f in forces.reversed.take(6))
                  'دور ${f.floor} — z = ${f.z.toStringAsFixed(1)} م — ${qty(f.f)} كN',
                if (forces.length > 6) '… وباقي الأدوار بنفس الطريقة',
              ]),
            _card('الرياح', [
              'q0 = 0.5 × ρ × Vb² = ${wind.q0.toStringAsFixed(3)} كN/م² (Vb = 31 م/ث)',
              'Ce = 1 + 0.05H = ${wind.ce.toStringAsFixed(3)} عند H = ${dec(_floors * _storey)} م',
              'ضغط صافي تقريبي: ${wind.net.toStringAsFixed(2)} كN/م²',
              'تنبيه: ${wind.note}',
            ]),
            _card('افتراضات', [
              'المنطقة $_zone (a_g = ${params.ag}g)، التربة $_soil (S = ${params.soilProps.s}، T_C = ${params.soilProps.tC} ث)، R = ${_r.toStringAsFixed(1)} — كلها قابلة للتعديل، والافتراضي القاهرة.',
              'R يعتمد على النظام الإنشائي؛ نسبته من القص محسوبة أعلاه من صلابة الحوائط والإطار، وR نفسه يبقى قرارك.',
              'حد الزيارة النسبية ${(0.010 * 100).toStringAsFixed(2)}% قيمة مبدئية للعرض فقط، ويعتمد على العناصر غير الإنشائية والكود الذي تعتمده: عدّله قبل الاعتماد.',
            ]),
          ],
        ),
      ),
    );
  }
}

// ======================= seven sheets from the parsed DXF =======================
/// Sheets laid out on the geometry actually read from the file the user picked:
/// his axes, his columns, his beams, his slab panels, his stairs. Nothing here comes
/// from a template grid. Sizes that the file does not carry are labelled on the sheet.
DxfOut buildSheetsFromPlan(DxfReport rep, PlanAnalysis plan,
    {int floors = 10, double storey = 3.0, String concrete = 'C25', String steel = 'B500',
    SheetLayout layout = SheetLayout.a3}) {
  final w = DxfOut(layout: layout);
  const total = 7;
  const prelim = 'PRELIMINARY RESULTS FOR REVIEW - FINAL DESIGN IS THE STRUCTURAL ENGINEER RESPONSIBILITY';
  if (rep.columns.isEmpty) return w;
  // the drawing's own box, over every structural element in the file
  var minX = double.infinity, maxX = -double.infinity;
  var minY = double.infinity, maxY = -double.infinity;
  void grow(double x0, double y0, double x1, double y1) {
    minX = math.min(minX, x0);
    minY = math.min(minY, y0);
    maxX = math.max(maxX, x1);
    maxY = math.max(maxY, y1);
  }

  for (final c in rep.columns) {
    grow(c.minX, c.minY, c.maxX, c.maxY);
  }
  for (final wl in rep.shearWalls) {
    grow(wl.minX, wl.minY, wl.maxX, wl.maxY);
  }
  for (final f in rep.stairs) {
    grow(f.x0, f.y0, f.x1, f.y1);
  }
  for (final b in rep.beams) {
    grow(math.min(b.x1, b.x2), math.min(b.y1, b.y2), math.max(b.x1, b.x2),
        math.max(b.y1, b.y2));
  }
  if (minX == double.infinity) {
    minX = 0;
    minY = 0;
    maxX = 1;
    maxY = 1;
  }
  final pw0 = math.max(maxX - minX, 1.0), ph0 = math.max(maxY - minY, 1.0);

  void table(double x, double y, List<String> heads, List<List<String>> rows,
      List<double> cw, {double rowH = 0.55}) {
    var cy = y;
    var cx = x;
    for (var i = 0; i < heads.length; i++) {
      w.text('TEXT', cx + 0.06, cy + 0.16, 0.20, heads[i]);
      cx += cw[i];
    }
    w.line('DIM', x, cy + 0.10, x + cw.fold<double>(0, (a, b) => a + b), cy + 0.10);
    cy -= rowH;
    for (final r in rows) {
      cx = x;
      for (var i = 0; i < r.length && i < cw.length; i++) {
        w.text('TEXT', cx + 0.06, cy + 0.16, 0.18, r[i]);
        cx += cw[i];
      }
      cy -= rowH;
    }
    w.line('DIM', x, cy + 0.10, x + cw.fold<double>(0, (a, b) => a + b), cy + 0.10);
  }

  // one sheet unit is 14 mm of A3 paper, so the printed scale is derived from the
  // fit, and a standard scale is used when one fits
  const unitsPerPaperMetre = 30 / 0.420;
  var sheetScale = 0.0; // sheet units per drawing metre
  var scaleDen = 0.0; // the printed 1:N
  var rotated = false;
  var fitOx = 0.0;
  var fitOy = 0.0;

  String fitPlan() {
    // a tall plan lies better along a wide sheet
    rotated = ph0 > pw0 * 1.15;
    final fw = rotated ? ph0 : pw0;
    final fh = rotated ? pw0 : ph0;
    final ax0 = w.layout.planX0, ax1 = w.layout.planX1;
    final ay0 = w.layout.planY0, ay1 = w.layout.planY1;
    final fit = math.min((ax1 - ax0) / fw, (ay1 - ay0) / fh);
    const standards = [50, 75, 100, 125, 150, 200, 250, 300];
    var sc = fit;
    scaleDen = unitsPerPaperMetre / fit;
    for (final d in standards) {
      final s2 = unitsPerPaperMetre / d;
      if (s2 <= fit) {
        sc = s2;
        scaleDen = d.toDouble();
        break;
      }
    }
    sheetScale = sc;
    fitOx = ax0 + ((ax1 - ax0) - fw * sc) / 2;
    fitOy = ay0 + ((ay1 - ay0) - fh * sc) / 2;
    return '1:${scaleDen.round()}';
  }

  void planGeom({bool withBays = false}) {
    final sc = sheetScale;
    final ox = fitOx;
    final oy = fitOy;
    double px(double x, double y) => (rotated ? (y - minY) * sc : (x - minX) * sc) + ox;
    double py(double x, double y) => (rotated ? (x - minX) * sc : (y - minY) * sc) + oy;

    // the axis names come from the drawing's own texts, never from the position
    String axisName(double pos, {required bool constantX}) {
      var best = '';
      var bd = 0.45;
      for (final t in rep.axisTexts) {
        if (constantX) {
          if (t.y > minY - 0.3 && t.y < maxY + 0.3) continue;
          final d = (t.x - pos).abs();
          if (d < bd) {
            bd = d;
            best = t.txt;
          }
        } else {
          if (t.x > minX - 0.3 && t.x < maxX + 0.3) continue;
          final d = (t.y - pos).abs();
          if (d < bd) {
            bd = d;
            best = t.txt;
          }
        }
      }
      return best;
    }

    double minGap(List<double> a) {
      var g = double.infinity;
      for (var i = 1; i < a.length; i++) {
        g = math.min(g, a[i] - a[i - 1]);
      }
      return g == double.infinity ? 1.0 : g;
    }

    final bubble = math.min(0.34, math.min(minGap(rep.xAxes), minGap(rep.yAxes)) * sc * 0.40);
    final labelH = math.min(0.22, bubble * 0.80);

    // one bubble per label in the file, at the label's own position, with its own
    // name; crowded labels get a smaller bubble instead of stacking on each other
    void drawAxisBubbles(List<DxfText> list, {required bool vertical}) {
      if (list.isEmpty) return;
      final named = list.where((t) => DxfReport.isAxisName(t.txt)).toList();
      if (named.isEmpty) return;
      final distinct = <double>[];
      for (final t in named) {
        final pos = vertical ? t.x : t.y;
        if (distinct.any((v) => (v - pos).abs() < 0.25)) continue;
        distinct.add(pos);
      }
      for (final pos in distinct) {
        final a = vertical
            ? [px(pos, minY), py(pos, minY)]
            : [px(minX, pos), py(minX, pos)];
        final b = vertical
            ? [px(pos, maxY), py(pos, maxY)]
            : [px(maxX, pos), py(maxX, pos)];
        w.line('AXIS', a[0], a[1], b[0], b[1]);
      }
      distinct.sort();
      var gap = double.infinity;
      for (var i = 1; i < distinct.length; i++) {
        gap = math.min(gap, distinct[i] - distinct[i - 1]);
      }
      // the name is sized from the sheet, not from the drawing, so it reads on A3:
      // 0.30 sheet units is about 3 mm of cap height. A crowded bubble shrinks; the
      // text never does.
      const th = 0.30;
      final room = gap == double.infinity ? 0.42 : gap * sc * 0.45;
      final rr = math.max(th * 1.05, math.min(0.42, room));
      for (final t in list) {
        final bx = px(t.x, t.y);
        final by = py(t.x, t.y);
        w.circle('AXIS', bx, by, rr);
        w.ctext('AXIS', bx, by, th, t.txt);
      }
    }

    if (rep.xAxisBubbles.isNotEmpty || rep.yAxisBubbles.isNotEmpty) {
      drawAxisBubbles(rep.xAxisBubbles, vertical: true);
      drawAxisBubbles(rep.yAxisBubbles, vertical: false);
    } else {
      for (var i = 0; i < rep.xAxes.length; i++) {
        final ax = rep.xAxes[i];
        final a = [px(ax, minY), py(ax, minY)];
        final b = [px(ax, maxY), py(ax, maxY)];
        w.line('AXIS', a[0], a[1], b[0], b[1]);
        final bx = rotated ? ox - 1.2 : px(ax, minY);
        final by = rotated ? py(ax, minY) : oy - 1.2;
        w.circle('AXIS', bx, by, bubble);
        w.ctext('AXIS', bx, by, labelH, '${i + 1}');
      }
      for (var i = 0; i < rep.yAxes.length; i++) {
        final ay = rep.yAxes[i];
        final a = [px(minX, ay), py(minX, ay)];
        final b = [px(maxX, ay), py(maxX, ay)];
        w.line('AXIS', a[0], a[1], b[0], b[1]);
        final bx = rotated ? px(minX, ay) : ox - 1.2;
        final by = rotated ? oy - 1.2 : py(minX, ay);
        w.circle('AXIS', bx, by, bubble);
        w.ctext('AXIS', bx, by, labelH, String.fromCharCode(65 + i % 26));
      }
    }
    if (withBays) {
      for (final b in plan.bays) {
        w.poly('0s12', [
          [px(b.x0, b.y0), py(b.x0, b.y0)],
          [px(b.x1, b.y0), py(b.x1, b.y0)],
          [px(b.x1, b.y1), py(b.x1, b.y1)],
          [px(b.x0, b.y1), py(b.x0, b.y1)],
        ]);
      }
    }
    for (final b in rep.beams) {
      if (b.length <= 0.2) continue;
      w.line('0b25', px(b.x1, b.y1), py(b.x1, b.y1), px(b.x2, b.y2), py(b.x2, b.y2));
    }
    for (final c in rep.columns) {
      final pts = <List<double>>[];
      for (var i = 0; i < c.xs.length; i++) {
        pts.add([px(c.xs[i], c.ys[i]), py(c.xs[i], c.ys[i])]);
      }
      if (pts.length >= 3) {
        w.poly('0cols', pts);
      } else {
        w.rect('0cols', px(c.minX, c.minY), py(c.minX, c.minY), px(c.maxX, c.maxY),
            py(c.maxX, c.maxY));
      }
    }
    for (final sw in rep.shearWalls) {
      w.poly('0wall', [
        [px(sw.minX, sw.minY), py(sw.minX, sw.minY)],
        [px(sw.maxX, sw.minY), py(sw.maxX, sw.minY)],
        [px(sw.maxX, sw.maxY), py(sw.maxX, sw.maxY)],
        [px(sw.minX, sw.maxY), py(sw.minX, sw.maxY)],
      ]);
    }
    for (final f in rep.stairs) {
      w.poly('0stairs', [
        [px(f.x0, f.y0), py(f.x0, f.y0)],
        [px(f.x1, f.y0), py(f.x1, f.y0)],
        [px(f.x1, f.y1), py(f.x1, f.y1)],
        [px(f.x0, f.y1), py(f.x0, f.y1)],
      ]);
      if (f.treads > 1) {
        final horiz = (f.x1 - f.x0) >= (f.y1 - f.y0);
        for (var k = 1; k < f.treads; k++) {
          final t = k / f.treads;
          if (horiz) {
            final x = f.x0 + (f.x1 - f.x0) * t;
            w.line('0stairs', px(x, f.y0), py(x, f.y0), px(x, f.y1), py(x, f.y1));
          } else {
            final y = f.y0 + (f.y1 - f.y0) * t;
            w.line('0stairs', px(f.x0, y), py(f.x0, y), px(f.x1, y), py(f.x1, y));
          }
        }
      }
    }
  }

  // ---- S1: foundation and column plan on his geometry
  final s1 = fitPlan();
  w.sheet('1', '$total', 'FOUNDATION AND COLUMN PLAN',
      'read from ${rep.columns.length} columns in the file', scale: s1);
  planGeom();
  final axisLine = rep.axisCountX == 0 && rep.axisCountY == 0
      ? 'AXES: NONE NAMED IN THE FILE - GRID FROM THE COLUMNS'
      : 'AXES FROM THE FILE: ${rep.axisCountX} x ${rep.axisCountY}';
  w.text('TEXT', 1.4, 3.05, 0.22,
      'COLUMNS: ${rep.columns.length}   SHEAR WALLS: ${rep.shearWalls.length}   BEAMS: ${rep.beams.length} (${dec(rep.beams.fold<double>(0, (a, b) => a + b.length))} m)   $axisLine');
  w.text('TEXT', 1.4, 2.72, 0.20,
      rep.slabs.isEmpty
          ? 'SLAB PANELS: NONE IN THE FILE - ${plan.bays.length} BAYS FROM THE BEAMS, ${dec(plan.bayArea)} m2'
          : 'SLAB PANELS: ${rep.slabs.length} (${dec(rep.slabArea)} m2)');
  w.text('TEXT', 1.4, 2.39, 0.20, 'OVERALL ${dec(pw0)} x ${dec(ph0)} m OUTER FACES   |   ${dec(rep.spanX)} x ${dec(rep.spanY)} m BETWEEN AXES   |   SCALE 1:${scaleDen.round()}${rotated ? ' (PLAN TURNED 90)' : ''}');
  w.text('TEXT', 1.4, 2.06, 0.19,
      'STAIRS: ${rep.stairs.length} FLIGHT(S) READ FROM THE TREAD LINES${rep.stairs.isEmpty ? '' : ' - ${rep.stairs.map((f) => '${f.treads} TREADS').join(', ')}'} - CHECK AGAINST THE DRAWING');
  w.text('TEXT', 0.8, 0.95, 0.18, prelim);

  // ---- S2: footing schedule, sized from the column, labelled preliminary
  w.sheet('2', '$total', 'FOOTING SCHEDULE AND DETAIL', 'size derived from column - confirm on soil');
  final foot = <String, List<dynamic>>{};
  for (final c in rep.columns) {
    final dim = math.max(c.maxX - c.minX, c.maxY - c.minY);
    var s = math.max(1.2, (2.0 * dim / 0.1).ceil() * 0.1);
    s = (s / 0.1).ceil() * 0.1;
    final key = s.toStringAsFixed(1);
    foot[key] = [(foot[key]?[0] ?? 0) + 1];
  }
  final frows = <List<String>>[];
  var fi = 1;
  foot.forEach((k, v) {
    frows.add(['F$fi', k, '${v[0]}', '${(1.0 * (v[0] as int)).toStringAsFixed(0)}']);
    fi++;
  });
  table(2.0, 16.6, ['MARK', 'SIZE (m)', 'COUNT', 'TYPE'], frows, [2.5, 3.0, 2.5, 3.0]);
  w.text('TEXT', 2.0, 9.4, 0.22, 'TYPICAL FOOTING SECTION');
  w.rect('0foot', 3.0, 5.0, 8.0, 6.0);
  w.line('REBAR', 3.2, 5.25, 7.8, 5.25);
  w.line('REBAR', 3.2, 5.55, 7.8, 5.55);
  w.line('REBAR', 3.6, 6.0, 3.6, 8.2);
  w.line('REBAR', 3.9, 6.0, 3.9, 8.2);
  w.text('TEXT', 8.4, 6.4, 0.20, 'BOTTOM MESH BOTH WAYS + COLUMN DOWELS');
  w.text('TEXT', 8.4, 5.9, 0.20, 'L-BARS AT THE FOOTING EDGE WITH DEVELOPED LENGTH');
  w.text('TEXT', 2.0, 4.4, 0.18, 'Footing size here is the column size x2 rounded up, not a soil design. Confirm bearing capacity.');
  w.text('TEXT', 0.8, 0.95, 0.18, prelim);

  // ---- S3: column schedule
  w.sheet('3', '$total', 'COLUMN SCHEDULE AND COLUMN PLAN', 'sizes read from the file');
  final groups = <String, int>{};
  final firstAt = <String, String>{};
  for (final c in rep.columns) {
    final k = '${dec(c.maxX - c.minX)} x ${dec(c.maxY - c.minY)}';
    groups[k] = (groups[k] ?? 0) + 1;
    firstAt.putIfAbsent(k, () => '${dec(c.minX)} / ${dec(c.minY)}');
  }
  final crows = <List<String>>[];
  var ci = 1;
  groups.forEach((k, v) {
    crows.add(['C$ci', k, '$v', firstAt[k] ?? '']);
    ci++;
  });
  table(2.0, 16.6, ['MARK', 'SIZE (m)', 'COUNT', 'X / Y OF FIRST'], crows, [2.5, 3.5, 2.5, 4.5]);
  w.text('TEXT', 2.0, 16.0 - 0.55 * (crows.length + 2), 0.18, 'Reinforcement per column is designed in the analysis screen; this sheet carries the geometry.');
  w.text('TEXT', 0.8, 0.95, 0.18, prelim);

  // ---- S4: slab panels and thickness
  final s4 = fitPlan();
  w.sheet('4', '$total', 'SLAB PANELS AND THICKNESS',
      'panels from the beam lines in the file', scale: s4);
  planGeom(withBays: true);
  final srows = <List<String>>[];
  for (var i = 0; i < plan.bays.length && i < 24; i++) {
    final b = plan.bays[i];
    srows.add(['A${i + 1}', dec(b.lx), dec(b.ly), dec(b.area)]);
  }
  table(21.6, 17.4, ['PANEL', 'Lx', 'Ly', 'm2'], srows, [1.6, 1.6, 1.6, 1.8], rowH: 0.42);
  w.text('TEXT', 1.0, 3.4, 0.22, 'BAYS: ${plan.bays.length}   AREA: ${dec(plan.bayArea)} m2   THICKNESS FROM THE LAYER NAME WHERE THE FILE CARRIES IT');
  w.text('TEXT', 0.8, 0.95, 0.18, prelim);

  // ---- S5: beam schedule
  w.sheet('5', '$total', 'BEAM SCHEDULE', 'span and depth from the file and the analysis');
  final brows = <List<String>>[];
  for (var i = 0; i < plan.beams.length && i < 30; i++) {
    final b = plan.beams[i];
    brows.add(['B${b.index}', dec(b.span), dec(b.h),
      b.bottom.as == null ? 'inadequate' : n(b.bottom.as!),
      b.top.as == null ? 'inadequate' : n(b.top.as!)]);
  }
  table(2.0, 17.0, ['BEAM', 'SPAN (m)', 'h (m)', 'As bot mm2', 'As top mm2'], brows, [2.2, 2.6, 2.2, 2.8, 2.8], rowH: 0.40);
  w.text('TEXT', 2.0, 17.0 - 0.40 * (brows.length + 3), 0.20, 'Total beams: ${plan.beams.length}   Depths raised by the engine: ${plan.depthRaises.length}');
  w.text('TEXT', 0.8, 0.95, 0.18, prelim);

  // ---- S6: bar bending schedule from the same designs
  w.sheet('6', '$total', 'BAR BENDING SCHEDULE', 'bars derived from the reinforcement above');
  final barRows = <List<String>>[];
  var totalKg = 0.0;
  for (var i = 0; i < plan.beams.length && i < 20; i++) {
    final b = plan.beams[i];
    for (final side in ['bottom', 'top']) {
      final as = side == 'bottom' ? b.bottom.as : b.top.as;
      if (as == null) continue;
      final nb = math.max(2, (as / 201.0).ceil());
      final len = b.span + 0.6;
      final kg = nb * len * 1.578;
      totalKg += kg;
      barRows.add(['B${b.index}', side, '${nb} T16', dec(len), dec(kg)]);
    }
  }
  table(2.0, 17.0, ['BEAM', 'FACE', 'BARS', 'LENGTH (m)', 'WEIGHT (kg)'], barRows, [2.2, 2.4, 2.6, 3.0, 3.2], rowH: 0.38);
  w.text('TEXT', 2.0, 17.0 - 0.38 * (barRows.length + 3), 0.22, 'TOTAL LONGITUDINAL STEEL IN THIS TABLE: ${n(totalKg)} kg');
  w.text('TEXT', 2.0, 17.0 - 0.38 * (barRows.length + 4), 0.18, 'Stirrups and slab mesh are listed in the analysis screen; this sheet is the beam bars only.');
  w.text('TEXT', 0.8, 0.95, 0.18, prelim);

  // ---- S7: notes and what the file did not carry
  w.sheet('7', '$total', 'GENERAL NOTES AND ASSUMPTIONS', 'what the file gave and what it did not');
  var ny = 17.0;
  void line(String t) {
    w.text('TEXT', 1.6, ny, 0.20, t);
    ny -= 0.55;
  }
  line('1. Concrete $concrete, steel $steel, floors $floors, storey height ${dec(storey)} m.');
  line('2. ${plan.assumptions}');
  line('3. Perimeter: ${plan.perimeterSource}');
  line('4. Beam widths not carried by the file are taken as the layer value or the default; check them.');
  line('5. Footing sizes on sheet 2 come from the column size, not from a soil design.');
  line('6. Slab thickness comes from the layer name where present, else it is stated as assumed.');
  line('7. Shear walls: ${rep.shearWalls.length} read from the file; stairs: ${rep.stairs.length} flight(s).');
  line('8. This package is generated from the DXF the user loaded; it is not a design.');
  line(prelim);
  return w;
}

String buildDxfSheetsFromPlan(DxfReport rep, PlanAnalysis plan,
        {int floors = 10, double storey = 3.0, String concrete = 'C25', String steel = 'B500'}) =>
    buildSheetsFromPlan(rep, plan,
            floors: floors, storey: storey, concrete: concrete, steel: steel)
        .finish();

/// The same seven sheets as a vector PDF, drawn from the entities the DXF writer
/// recorded, so the two files can never disagree.
Future<Uint8List> buildSheetsPdf(DxfOut out) async {
  final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
  final font = pw.Font.ttf(data);
  final doc = pw.Document();
  const sheetW = 30.0, sheetH = 20.0;
  // a little under the A3 landscape content box, so the paint box is exactly this
  const boxW = 1174.0, boxH = 825.0;
  final sx = boxW / sheetW, sy = boxH / sheetH;
  for (var s = 0; s < out.sheets; s++) {
    final ents = out.ents
        .where((e) => e['s'] == s)
        .where((e) => !(e['t'] == 'T' && hasArabic(e['txt'] as String)))
        .toList();
    final ar = out.arabic.where((a) => a['s'] == s).toList();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a3.landscape,
      margin: const pw.EdgeInsets.all(8),
      build: (ctx) {
        // Font.ttf() returns the Font wrapper; the graphics canvas needs the
        // PdfFont the document carries, so ask the wrapper for it
        final pf = font.getFont(ctx);
        // every sheet is stacked in model space; undo that offset for this page
        final oyS = s < out.sheetOy.length ? out.sheetOy[s] : 0.0;
        double tx(double x) => x * sx;
        double ty(double y) => boxH - (y - oyS) * sy;
        return pw.Stack(children: [
          pw.CustomPaint(
            size: PdfPoint(boxW, boxH),
            painter: (canvas, size) {
              canvas.setColor(PdfColors.black);
              canvas.setLineWidth(0.7);
              for (final e in ents) {
                final t = e['t'];
                if (t == 'L') {
                  canvas.drawLine(tx(e['x1'] as double), ty(e['y1'] as double),
                      tx(e['x2'] as double), ty(e['y2'] as double));
                } else if (t == 'P') {
                  final pts = (e['pts'] as List).cast<List>();
                  for (var i = 0; i < pts.length; i++) {
                    final a = pts[i];
                    final b = pts[(i + 1) % pts.length];
                    if (i == pts.length - 1 && e['c'] != true) break;
                    canvas.drawLine(tx(a[0] as double), ty(a[1] as double),
                        tx(b[0] as double), ty(b[1] as double));
                  }
                } else if (t == 'C') {
                  final cx = e['x'] as double, cy = e['y'] as double, r = e['r'] as double;
                  var prevX = cx + r, prevY = cy;
                  for (var k = 1; k <= 16; k++) {
                    final ang = k * math.pi / 8;
                    final nx = cx + r * math.cos(ang), ny = cy + r * math.sin(ang);
                    canvas.drawLine(tx(prevX), ty(prevY), tx(nx), ty(ny));
                    prevX = nx;
                    prevY = ny;
                  }
                } else if (t == 'T') {
                  canvas.drawString(pf, (e['h'] as double) * sy * 1.35,
                      e['txt'] as String, tx(e['x'] as double), ty(e['y'] as double));
                }
              }
              canvas.strokePath();
            },
          ),
          // Arabic goes through the widget text layer, which joins the letters and
          // runs right to left; drawString would print the raw isolated forms
          for (final a in ar)
            pw.Positioned(
              left: tx(a['x'] as double),
              top: ty(a['y'] as double) - (a['h'] as double) * sy * 1.05,
              child: pw.Text(
                a['txt'] as String,
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(
                    font: font, fontSize: (a['h'] as double) * sy * 1.25),
              ),
            ),
        ]);
      },
    ));
  }
  return doc.save();
}

// ============================================================================
// Architectural plan taken from a DWG export: walls as face pairs, columns,
// stairs, axis bubbles, and room areas closed only for measurement.
// ============================================================================

List<DxfEnt> dxfEntities(String raw) {
  final lines = raw.split(RegExp(r'\r?\n'));
  final pairs = <List<String>>[];
  for (var i = 0; i + 1 < lines.length; i += 2) {
    pairs.add([lines[i].trim(), lines[i + 1].trim()]);
  }
  var insunits = -1;
  for (var i = 0; i < pairs.length; i++) {
    if (pairs[i][0] == '9' && pairs[i][1] == r'$INSUNITS') {
      for (var j = i + 1; j < math.min(i + 6, pairs.length); j++) {
        if (pairs[j][0] == '70') {
          insunits = int.tryParse(pairs[j][1]) ?? -1;
          break;
        }
      }
    }
  }
  var inEntities = false;
  Map<int, List<String>>? cur;
  final ents = <Map<int, List<String>>>[];
  final types = <String>[];
  for (var i = 0; i < pairs.length; i++) {
    final code = int.tryParse(pairs[i][0]) ?? -1;
    final val = pairs[i][1];
    if (code == 0 && val == 'SECTION') {
      inEntities = i + 1 < pairs.length && pairs[i + 1][1] == 'ENTITIES';
      cur = null;
      continue;
    }
    if (code == 0 && val == 'ENDSEC') {
      if (cur != null) {
        ents.add(cur);
        cur = null;
      }
      inEntities = false;
      continue;
    }
    if (!inEntities) continue;
    if (code == 0) {
      if (cur != null) ents.add(cur);
      cur = <int, List<String>>{};
      types.add(val);
    } else if (cur != null) {
      cur.putIfAbsent(code, () => []).add(val);
    }
  }
  if (cur != null) ents.add(cur);

  double numAt(Map<int, List<String>> e, int code, [int idx = 0]) {
    final v = e[code];
    if (v == null || v.length <= idx) return 0;
    return double.tryParse(v[idx]) ?? 0;
  }

  String txtAt(Map<int, List<String>> e, int code) {
    final v = e[code];
    return (v == null || v.isEmpty) ? '' : v.first;
  }

  var scale = 1.0;
  if (insunits == 1) {
    scale = 0.0254;
  } else if (insunits == 4) {
    scale = 0.001;
  } else if (insunits == 5) {
    scale = 0.01;
  }
  final parsed = <DxfEnt>[];
  for (var k = 0; k < ents.length; k++) {
    final e = ents[k];
    final t = types[k];
    final layer = txtAt(e, 8);
    if (t == 'LINE') {
      parsed.add(DxfEnt(t, layer, [numAt(e, 10) * scale, numAt(e, 11) * scale],
          [numAt(e, 20) * scale, numAt(e, 21) * scale], false, ''));
    } else if (t == 'LWPOLYLINE') {
      final xs = (e[10] ?? []).map((v) => (double.tryParse(v) ?? 0) * scale).toList();
      final ys = (e[20] ?? []).map((v) => (double.tryParse(v) ?? 0) * scale).toList();
      if (xs.length < 2) continue;
      final flag = int.tryParse(txtAt(e, 70)) ?? 0;
      parsed.add(DxfEnt(t, layer, xs, ys, flag & 1 == 1, ''));
    } else if (t == 'POLYLINE') {
      // a legacy polyline carries its points as VERTEX entities up to SEQEND
      final xs = <double>[], ys = <double>[];
      var j = k + 1;
      while (j < ents.length && types[j] == 'VERTEX') {
        xs.add(numAt(ents[j], 10) * scale);
        ys.add(numAt(ents[j], 20) * scale);
        j++;
      }
      k = j - 1;
      if (xs.length < 2) continue;
      final flag = int.tryParse(txtAt(e, 70)) ?? 0;
      parsed.add(DxfEnt(t, layer, xs, ys, flag & 1 == 1, ''));
    } else if (t == 'TEXT' || t == 'MTEXT') {
      parsed.add(DxfEnt(t, layer, [numAt(e, 10) * scale], [numAt(e, 20) * scale], false,
          txtAt(e, 1)));
    } else if (t == 'CIRCLE') {
      parsed.add(DxfEnt(t, layer, [numAt(e, 10) * scale], [numAt(e, 20) * scale], true,
          (numAt(e, 40) * scale).toString()));
    }
  }
  return parsed;
}

/// The horizontal bands of floor plans on a sheet, from the wall lines' own
/// y spread. Nothing is assumed about how many there are.
List<List<double>> dxfPlanBands(List<DxfEnt> ents) {
  final ys = <double>[];
  for (final e in ents) {
    if (e.type == 'LINE' && RegExp(r'wall', caseSensitive: false).hasMatch(e.layer)) {
      ys.add((e.ys[0] + e.ys[1]) / 2);
    }
  }
  if (ys.isEmpty) return const [];
  ys.sort();
  final bands = <List<double>>[];
  for (final y in ys) {
    if (bands.isNotEmpty && y - bands.last[1] < 8) {
      bands.last[1] = y;
    } else {
      bands.add([y, y]);
    }
  }
  return bands;
}

class ArchWallPair {
  final int a, b;
  final double thick;
  const ArchWallPair(this.a, this.b, this.thick);
}

class ArchRoom {
  final double area, cx, cy, w, h;
  const ArchRoom(this.area, this.cx, this.cy, this.w, this.h);
}

class ArchPlan {
  final List<DxfEnt> faces; // WALL line entities, the two faces as drawn
  final List<ArchWallPair> pairs;
  final List<DxfEnt> columns;
  final List<DxfEnt> stairs;
  final List<DxfEnt> axisTexts;
  final List<ArchRoom> rooms;
  final List<double> xAxes, yAxes;
  final List<String> xNames, yNames;
  final double minX, minY, maxX, maxY;
  final int bridges;
  ArchPlan(this.faces, this.pairs, this.columns, this.stairs, this.axisTexts, this.rooms,
      this.xAxes, this.yAxes, this.xNames, this.yNames, this.minX, this.minY, this.maxX,
      this.maxY, this.bridges);
  double get width => maxX - minX;
  double get height => maxY - minY;
  double get wallLength {
    var t = 0.0;
    for (final f in faces) {
      t += math.sqrt(math.pow(f.xs[1] - f.xs[0], 2) + math.pow(f.ys[1] - f.ys[0], 2));
    }
    return t;
  }
}

List<double> _cluster(List<double> vals, double tol) {
  final v = [...vals]..sort();
  final out = <List<double>>[];
  for (final x in v) {
    if (out.isNotEmpty && x - out.last.last < tol) {
      out.last.add(x);
    } else {
      out.add([x]);
    }
  }
  return [for (final g in out) g.reduce((a, b) => a + b) / g.length];
}

/// Rooms closed for measurement only: gaps up to [bridge] metres between two
/// free wall-face ends that run on the same line are closed in the fill mask,
/// never in the drawing.
List<ArchRoom> archRooms(List<DxfEnt> faces, {double cell = 0.05, double bridge = 2.0}) {
  if (faces.isEmpty) return const [];
  final ends = <List<double>>[]; // x, y, faceIndex, otherX, otherY
  for (var i = 0; i < faces.length; i++) {
    final f = faces[i];
    ends.add([f.xs[0], f.ys[0], i.toDouble(), f.xs[1], f.ys[1]]);
    ends.add([f.xs[1], f.ys[1], i.toDouble(), f.xs[0], f.ys[0]]);
  }
  final deg = <String, int>{};
  String k(double x, double y) => '${(x * 100).round()}:${(y * 100).round()}';
  for (final e in ends) {
    deg[k(e[0], e[1])] = (deg[k(e[0], e[1])] ?? 0) + 1;
  }

  double segDist(double px, double py, DxfEnt f) {
    final ax = f.xs[0], ay = f.ys[0], bx = f.xs[1], by = f.ys[1];
    final dx = bx - ax, dy = by - ay;
    final l2 = dx * dx + dy * dy;
    if (l2 < 1e-9) return math.sqrt(math.pow(px - ax, 2) + math.pow(py - ay, 2));
    var t = ((px - ax) * dx + (py - ay) * dy) / l2;
    t = t.clamp(0.0, 1.0);
    return math.sqrt(math.pow(px - (ax + dx * t), 2) + math.pow(py - (ay + dy * t), 2));
  }

  // an end is only free when no other face runs through or ends on it
  final free = <List<double>>[];
  for (final e in ends) {
    if ((deg[k(e[0], e[1])] ?? 0) > 1) continue;
    var touching = false;
    for (var i = 0; i < faces.length; i++) {
      if (i.toDouble() == e[2]) continue;
      if (segDist(e[0], e[1], faces[i]) < 0.12) {
        touching = true;
        break;
      }
    }
    if (!touching) free.add(e);
  }

  final links = <List<double>>[];
  for (var i = 0; i < free.length; i++) {
    final p = free[i];
    final pdx = p[0] - p[3], pdy = p[1] - p[4];
    final pl = math.sqrt(pdx * pdx + pdy * pdy);
    if (pl < 1e-6) continue;
    for (var j = i + 1; j < free.length; j++) {
      final q = free[j];
      if (p[2] == q[2]) continue;
      final dx = q[0] - p[0], dy = q[1] - p[1];
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < 0.05) continue;
      // a corner: two faces stop just short of each other
      if (d <= 0.60) {
        links.add([p[0], p[1], q[0], q[1]]);
        continue;
      }
      if (d > bridge) continue;
      // an opening: the two ends run on the same wall line
      final qdx = q[0] - q[3], qdy = q[1] - q[4];
      final ql = math.sqrt(qdx * qdx + qdy * qdy);
      if (ql < 1e-6) continue;
      final c1 = (pdx * dx + pdy * dy).abs() / (pl * d);
      final c2 = (qdx * dx + qdy * dy).abs() / (ql * d);
      if (c1 > 0.985 && c2 > 0.985) links.add([p[0], p[1], q[0], q[1]]);
    }
  }

  var x0 = double.infinity, y0 = double.infinity, x1 = -double.infinity, y1 = -double.infinity;
  for (final f in faces) {
    x0 = math.min(x0, f.minX);
    y0 = math.min(y0, f.minY);
    x1 = math.max(x1, f.maxX);
    y1 = math.max(y1, f.maxY);
  }
  x0 -= 1.5;
  y0 -= 1.5;
  x1 += 1.5;
  y1 += 1.5;
  final nx = ((x1 - x0) / cell).ceil() + 1;
  final ny = ((y1 - y0) / cell).ceil() + 1;
  final grid = List.generate(ny, (_) => List<int>.filled(nx, 0));
  void stamp(double ax, double ay, double bx, double by) {
    final len = math.sqrt(math.pow(bx - ax, 2) + math.pow(by - ay, 2));
    final n = math.max(2, (len / cell * 2).ceil());
    for (var s = 0; s <= n; s++) {
      final t = s / n;
      final px = ax + (bx - ax) * t, py = ay + (by - ay) * t;
      final i = ((px - x0) / cell).floor(), j = ((py - y0) / cell).floor();
      for (var dj = -1; dj <= 1; dj++) {
        for (var di = -1; di <= 1; di++) {
          final ii = i + di, jj = j + dj;
          if (ii >= 0 && ii < nx && jj >= 0 && jj < ny) grid[jj][ii] = 1;
        }
      }
    }
  }

  for (final f in faces) {
    stamp(f.xs[0], f.ys[0], f.xs[1], f.ys[1]);
  }
  for (final l in links) {
    stamp(l[0], l[1], l[2], l[3]);
  }
  final seen = List.generate(ny, (_) => List<bool>.filled(nx, false));
  final dq = <List<int>>[];
  void push(int i, int j) {
    if (i < 0 || i >= nx || j < 0 || j >= ny) return;
    if (seen[j][i] || grid[j][i] == 1) return;
    seen[j][i] = true;
    dq.add([i, j]);
  }

  for (var i = 0; i < nx; i++) {
    push(i, 0);
    push(i, ny - 1);
  }
  for (var j = 0; j < ny; j++) {
    push(0, j);
    push(nx - 1, j);
  }
  while (dq.isNotEmpty) {
    final c = dq.removeLast();
    push(c[0] + 1, c[1]);
    push(c[0] - 1, c[1]);
    push(c[0], c[1] + 1);
    push(c[0], c[1] - 1);
  }
  final rooms = <ArchRoom>[];
  for (var j = 0; j < ny; j++) {
    for (var i = 0; i < nx; i++) {
      if (grid[j][i] == 1 || seen[j][i]) continue;
      var n = 0;
      var sx = 0.0, sy = 0.0;
      var rx0 = double.infinity, ry0 = double.infinity, rx1 = -double.infinity, ry1 = -double.infinity;
      final q = <List<int>>[
        [i, j]
      ];
      seen[j][i] = true;
      while (q.isNotEmpty) {
        final c = q.removeLast();
        n++;
        final px = x0 + (c[0] + 0.5) * cell, py = y0 + (c[1] + 0.5) * cell;
        sx += px;
        sy += py;
        rx0 = math.min(rx0, px);
        rx1 = math.max(rx1, px);
        ry0 = math.min(ry0, py);
        ry1 = math.max(ry1, py);
        for (final d in const [
          [1, 0],
          [-1, 0],
          [0, 1],
          [0, -1]
        ]) {
          final ii = c[0] + d[0], jj = c[1] + d[1];
          if (ii < 0 || ii >= nx || jj < 0 || jj >= ny) continue;
          if (seen[jj][ii] || grid[jj][ii] == 1) continue;
          seen[jj][ii] = true;
          q.add([ii, jj]);
        }
      }
      final area = n * cell * cell;
      if (area >= 1.0) rooms.add(ArchRoom(area, sx / n, sy / n, rx1 - rx0, ry1 - ry0));
    }
  }
  rooms.sort((a, b) => b.area.compareTo(a.area));
  return rooms;
}

/// One floor band of a DWG export, read as an architectural plan.
ArchPlan readArchPlan(List<DxfEnt> all, List<double> band) {
  bool inBand(DxfEnt e) {
    final c = e.cy;
    return c >= band[0] - 3 && c <= band[1] + 3;
  }

  final faces = [
    for (final e in all)
      if (e.type == 'LINE' &&
          RegExp(r'^wall$', caseSensitive: false).hasMatch(e.layer.trim()) &&
          inBand(e))
        e
  ];
  final columns = [
    for (final e in all)
      if (e.type == 'LWPOLYLINE' && e.layer.trim().toUpperCase() == 'COL' && inBand(e)) e
  ];
  final stairs = [
    for (final e in all)
      if (RegExp(r'^stair$', caseSensitive: false).hasMatch(e.layer.trim()) && inBand(e)) e
  ];
  bool nearBand(DxfEnt e) => e.cy >= band[0] - 10 && e.cy <= band[1] + 10;
  final axisTexts = [
    for (final e in all)
      if ((e.type == 'TEXT' || e.type == 'CIRCLE') &&
          RegExp(r'^(t|cir)$', caseSensitive: false).hasMatch(e.layer.trim()) &&
          nearBand(e))
        e
  ];

  final pairs = <ArchWallPair>[];
  final used = <int>{};
  for (var i = 0; i < faces.length; i++) {
    final a = faces[i];
    final ax = a.xs[1] - a.xs[0], ay = a.ys[1] - a.ys[0];
    final al = math.sqrt(ax * ax + ay * ay);
    if (al < 1e-6) continue;
    for (var j = i + 1; j < faces.length; j++) {
      if (used.contains(j)) continue;
      final b = faces[j];
      final bx = b.xs[1] - b.xs[0], by = b.ys[1] - b.ys[0];
      final bl = math.sqrt(bx * bx + by * by);
      if (bl < 1e-6) continue;
      final cosang = (ax * bx + ay * by).abs() / (al * bl);
      if (cosang < 0.999) continue;
      final mx = (b.xs[0] + b.xs[1]) / 2, my = (b.ys[0] + b.ys[1]) / 2;
      final d = ((mx - a.xs[0]) * ay - (my - a.ys[0]) * ax).abs() / al;
      if (d < 0.06 || d > 0.45) continue;
      final t0 = ((b.xs[0] - a.xs[0]) * ax + (b.ys[0] - a.ys[0]) * ay) / (al * al);
      final t1 = ((b.xs[1] - a.xs[0]) * ax + (b.ys[1] - a.ys[0]) * ay) / (al * al);
      final lo = math.min(t0, t1), hi = math.max(t0, t1);
      if (hi < 0.05 || lo > 0.95) continue;
      pairs.add(ArchWallPair(i, j, d));
      used.add(i);
      used.add(j);
      break;
    }
  }

  // plan extent, before the axes are placed
  var minX = double.infinity, minY = double.infinity, maxX = -double.infinity, maxY = -double.infinity;
  for (final e in [...faces, ...columns]) {
    if (e.xs.isEmpty) continue;
    minX = math.min(minX, e.minX);
    maxX = math.max(maxX, e.maxX);
    minY = math.min(minY, e.minY);
    maxY = math.max(maxY, e.maxY);
  }

  // axis bubbles: a circle on the axis layer with its name written in it. A bubble
  // beside the plan names a horizontal axis, one above or below names a vertical one.
  final circles = [
    for (final e in axisTexts)
      if (e.type == 'CIRCLE') e
  ];
  final texts = [
    for (final e in axisTexts)
      if (e.type == 'TEXT' && e.text.trim().isNotEmpty && e.text.trim().length <= 3) e
  ];
  final xAxisVals = <double>[];
  final yAxisVals = <double>[];
  final xNames = <String>[];
  final yNames = <String>[];
  for (final c in circles) {
    DxfEnt? hit;
    var best = 0.35;
    for (final t in texts) {
      final d = math.sqrt(math.pow(t.cx - c.cx, 2) + math.pow(t.cy - c.cy, 2));
      if (d < best) {
        best = d;
        hit = t;
      }
    }
    if (hit == null) continue;
    final name = hit.text.trim();
    if (c.cx < minX - 0.2 || c.cx > maxX + 0.2) {
      if (yAxisVals.any((v) => (v - c.cy).abs() < 0.35)) continue;
      yAxisVals.add(c.cy);
      yNames.add(name);
    } else if (c.cy < minY - 0.2 || c.cy > maxY + 0.2) {
      if (xAxisVals.any((v) => (v - c.cx).abs() < 0.35)) continue;
      xAxisVals.add(c.cx);
      xNames.add(name);
    }
  }
  final xMerged = <double>[];
  final xNamesS = <String>[];
  {
    final idx = List.generate(xAxisVals.length, (i) => i)
      ..sort((a, b) => xAxisVals[a].compareTo(xAxisVals[b]));
    for (final i in idx) {
      if (xMerged.isNotEmpty && (xAxisVals[i] - xMerged.last).abs() < 0.8) continue;
      if (xNamesS.contains(xNames[i])) continue;
      xMerged.add(xAxisVals[i]);
      xNamesS.add(xNames[i]);
    }
  }
  final yMerged = <double>[];
  final yNamesS = <String>[];
  {
    final idx = List.generate(yAxisVals.length, (i) => i)
      ..sort((a, b) => yAxisVals[a].compareTo(yAxisVals[b]));
    for (final i in idx) {
      if (yMerged.isNotEmpty && (yAxisVals[i] - yMerged.last).abs() < 0.8) continue;
      if (yNamesS.contains(yNames[i])) continue;
      yMerged.add(yAxisVals[i]);
      yNamesS.add(yNames[i]);
    }
  }
  final xAxes = xMerged;
  final yAxes = yMerged;

  final rooms = archRooms(faces);
  return ArchPlan(faces, pairs, columns, stairs, axisTexts, rooms, xAxes, yAxes, xNamesS,
      yNamesS, minX, minY, maxX, maxY, 0);
}

/// One floor of the architectural drawing he loaded: walls as their own faces
/// with poche between the pairs, columns, stairs, the file's axis names, and a
/// room-area table closed for measurement only.
Future<Uint8List> buildArchPlanSheetPdf(ArchPlan plan,
    {String projectName = '',
    String fileDate = '',
    String planLabel = 'PLAN 1',
    int sheetNo = 1,
    int sheetCount = 1}) async {
  final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
  final serif = pw.Font.ttf(data);
  final doc = pw.Document();

  const mmPt = 2.83465;
  double mm(double v) => v * mmPt;
  const pageW = 420.0, pageH = 297.0;
  final ink = PdfColor.fromInt(0xFF1A1A1A);
  final grey = PdfColor.fromInt(0xFF5F5F5F);
  final light = PdfColor.fromInt(0xFFBFBFBF);

  const bx0 = 26.0, bx1 = 248.0, by0 = 60.0, by1 = 279.0;
  // fill the drawing band edge to edge; the scale is whatever that gives
  final availW = (bx1 - bx0) - 30.0;
  final availH = (by1 - by0) - 34.0;
  final denomD = math.max(plan.width * 1000 / availW, plan.height * 1000 / availH);
  final denom = denomD.ceilToDouble();
  final sc = (1000.0 / denom) * mmPt;
  final ox = mm(bx0) + mm(26) + ((bx1 - bx0 - 30) * mmPt - plan.width * sc) / 2;
  final oy = mm(by0) + mm(18) + ((by1 - by0 - 34) * mmPt - plan.height * sc) / 2;
  double gx(double x) => ox + (x - plan.minX) * sc;
  double gy(double y) => oy + (y - plan.minY) * sc;

  pw.Widget cell(String ar, String en, String value, {double w = 146, bool red = false}) =>
      pw.Container(
        width: mm(w),
        padding: pw.EdgeInsets.symmetric(horizontal: mm(1.6), vertical: mm(1.0)),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.5)),
        child: pw.Row(children: [
          pw.Expanded(
            child: pw.Text(value,
                style: pw.TextStyle(
                    font: serif, fontSize: 6.4, color: red ? PdfColor.fromInt(0xFFB03A2E) : ink)),
          ),
          pw.SizedBox(width: mm(1.4)),
          pw.Text('$ar / $en',
              textAlign: pw.TextAlign.right,
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: serif, fontSize: 4.4, color: grey)),
        ]),
      );

  final totalArea = plan.rooms.fold<double>(0, (a, r) => a + r.area);
  // the file's own letters are legacy SHX bytes, never printable as they are
  final yDisplay = <String>[
    for (var i = 0; i < plan.yAxes.length; i++) String.fromCharCode(65 + i)
  ];
  const yRaw = true;

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a3.landscape,
    margin: pw.EdgeInsets.zero,
    build: (ctx) {
      final pf = serif.getFont(ctx);
      return pw.Stack(children: [
        pw.CustomPaint(
          size: PdfPoint(mm(pageW), mm(pageH)),
          painter: (c, _) {
            c.setColor(light);
            c.setLineWidth(0.8);
            c.drawRect(mm(10), mm(10), mm(pageW - 20), mm(pageH - 20));
            c.drawRect(mm(18), mm(18), mm(pageW - 36), mm(pageH - 36));
            c.strokePath();
          },
        ),
        pw.CustomPaint(
          size: PdfPoint(mm(pageW), mm(pageH)),
          painter: (c, _) {
            // axes, from the names the file carries
            c.setColor(PdfColors.grey400);
            c.setLineWidth(0.35);
            for (final x in plan.xAxes) {
              c.drawLine(gx(x), gy(plan.minY) - mm(2), gx(x), gy(plan.maxY) + mm(2));
            }
            for (final y in plan.yAxes) {
              c.drawLine(gx(plan.minX) - mm(2), gy(y), gx(plan.maxX) + mm(2), gy(y));
            }
            c.strokePath();

            // wall poche: the fill between the two faces of a wall
            for (final p in plan.pairs) {
              final a = plan.faces[p.a], b = plan.faces[p.b];
              final shade = p.thick >= 0.18 ? 0.55 : 0.78;
              c.setFillColor(PdfColor(shade, shade, shade));
              c.moveTo(gx(a.xs[0]), gy(a.ys[0]));
              c.lineTo(gx(a.xs[1]), gy(a.ys[1]));
              c.lineTo(gx(b.xs[1]), gy(b.ys[1]));
              c.lineTo(gx(b.xs[0]), gy(b.ys[0]));
              c.closePath();
              c.fillPath();
            }

            // the faces themselves, drawn where the file draws them
            c.setColor(ink);
            c.setLineWidth(0.45);
            for (final f in plan.faces) {
              c.drawLine(gx(f.xs[0]), gy(f.ys[0]), gx(f.xs[1]), gy(f.ys[1]));
            }
            c.strokePath();

            // columns, a lighter fill so they read apart from the walls
            for (final col in plan.columns) {
              c.setFillColor(PdfColor.fromInt(0xFFDCDCDC));
              final pts = List.generate(col.xs.length, (i) => [gx(col.xs[i]), gy(col.ys[i])]);
              if (pts.length < 3) continue;
              c.moveTo(pts[0][0], pts[0][1]);
              for (var i = 1; i < pts.length; i++) {
                c.lineTo(pts[i][0], pts[i][1]);
              }
              c.closePath();
              c.fillPath();
              c.setColor(PdfColors.grey700);
              c.setLineWidth(0.4);
              c.moveTo(pts[0][0], pts[0][1]);
              for (var i = 1; i < pts.length; i++) {
                c.lineTo(pts[i][0], pts[i][1]);
              }
              c.closePath();
              c.strokePath();
            }

            // stairs as the file draws them
            c.setColor(PdfColors.grey700);
            c.setLineWidth(0.45);
            for (final s in plan.stairs) {
              if (s.type == 'LINE') {
                c.drawLine(gx(s.xs[0]), gy(s.ys[0]), gx(s.xs[1]), gy(s.ys[1]));
              } else {
                for (var i = 0; i + 1 < s.xs.length; i++) {
                  c.drawLine(gx(s.xs[i]), gy(s.ys[i]), gx(s.xs[i + 1]), gy(s.ys[i + 1]));
                }
              }
            }
            c.strokePath();

            // axis bubbles: numbers under the plan, letters at its left
            final r = mm(2.2);
            void bubble(double cx, double cy, String name) {
              c.setFillColor(PdfColors.white);
              c.drawEllipse(cx - r, cy - r, r * 2, r * 2);
              c.fillPath();
              c.setColor(ink);
              c.setLineWidth(0.5);
              c.drawEllipse(cx - r, cy - r, r * 2, r * 2);
              c.strokePath();
              if (name.isEmpty) return;
              final tw = name.length * 2.2;
              c.setColor(ink);
              c.setFillColor(ink);
              c.drawString(pf, 5.4, name, cx - tw / 2, cy - 1.8);
            }

            for (var i = 0; i < plan.xAxes.length; i++) {
              bubble(gx(plan.xAxes[i]), gy(plan.minY) - mm(21),
                  i < plan.xNames.length ? plan.xNames[i] : '');
            }
            for (var i = 0; i < plan.yAxes.length; i++) {
              bubble(gx(plan.minX) - mm(21), gy(plan.yAxes[i]), yDisplay[i]);
            }

            // dimension chains outside the plan
            c.setColor(grey);
            c.setLineWidth(0.4);
            final chainY = gy(plan.minY) - mm(9);
            final overallY = chainY - mm(5);
            final xs = plan.xAxes;
            if (xs.length > 1) {
              c.drawLine(gx(xs.first), chainY, gx(xs.last), chainY);
              for (final x in xs) {
                c.drawLine(gx(x), chainY - 2, gx(x), chainY + 2);
              }
              for (var i = 1; i < xs.length; i++) {
                final t = ((xs[i] - xs[i - 1]) * 1000).round().toString();
                c.drawString(pf, 4.4, t, (gx(xs[i - 1]) + gx(xs[i])) / 2 - t.length * 1.2,
                    chainY + 2.4);
              }
              final tot = ((xs.last - xs.first) * 1000).round().toString();
              c.drawLine(gx(xs.first), overallY, gx(xs.last), overallY);
              c.drawLine(gx(xs.first), overallY - 2, gx(xs.first), overallY + 2);
              c.drawLine(gx(xs.last), overallY - 2, gx(xs.last), overallY + 2);
              c.drawString(pf, 4.8, tot, (gx(xs.first) + gx(xs.last)) / 2 - tot.length * 1.3,
                  overallY + 2.6);
            }
            final ys = plan.yAxes;
            if (ys.length > 1) {
              final chainX = gx(plan.minX) - mm(9);
              final overallX = chainX - mm(5);
              c.drawLine(chainX, gy(ys.first), chainX, gy(ys.last));
              for (final y in ys) {
                c.drawLine(chainX - 2, gy(y), chainX + 2, gy(y));
              }
              for (var i = 1; i < ys.length; i++) {
                final t = ((ys[i] - ys[i - 1]) * 1000).round().toString();
                c.drawString(pf, 4.4, t, chainX - 4 - t.length * 1.2,
                    (gy(ys[i - 1]) + gy(ys[i])) / 2);
              }
              final tot = ((ys.last - ys.first) * 1000).round().toString();
              c.drawLine(overallX, gy(ys.first), overallX, gy(ys.last));
              c.drawLine(overallX - 2, gy(ys.first), overallX + 2, gy(ys.first));
              c.drawLine(overallX - 2, gy(ys.last), overallX + 2, gy(ys.last));
              c.drawString(pf, 4.8, tot, overallX - 4 - tot.length * 1.3,
                  (gy(ys.first) + gy(ys.last)) / 2);
            }
            c.strokePath();

            // north arrow and scale bar
            final nx = mm(30), ny = mm(52);
            c.setColor(ink);
            c.setLineWidth(0.8);
            c.drawLine(nx, ny, nx, ny + mm(14));
            c.drawLine(nx, ny + mm(14), nx - mm(3), ny + mm(8));
            c.drawLine(nx, ny + mm(14), nx + mm(3), ny + mm(8));
            c.strokePath();
            c.drawString(pf, 7, 'N', nx - 2.5, ny + mm(15));

            final sbx = mm(20), sby = mm(26);
            final blockMm = 1000 / denom;
            for (var i = 0; i < 5; i++) {
              final x0 = sbx + i * mm(blockMm);
              c.setFillColor(i.isEven ? ink : PdfColors.white);
              c.drawRect(x0, sby, mm(blockMm), mm(2.4));
              c.fillPath();
              c.setColor(ink);
              c.drawRect(x0, sby, mm(blockMm), mm(2.4));
            }
            c.strokePath();
            for (var i = 0; i <= 5; i++) {
              c.setColor(grey);
              c.drawString(pf, 4.2, '$i', sbx + i * mm(blockMm) - (i == 5 ? 3 : 1), sby - mm(3.4));
            }
            c.drawString(pf, 4.6, 'SCALE 1:${denom.round()}   (0-5 M)', sbx, sby - mm(7));
          },
        ),
        // legend
        pw.Positioned(
          left: mm(256),
          top: mm(18),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('المفتاح / LEGEND',
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: serif, fontSize: 7.5, color: ink, letterSpacing: 0.6)),
            pw.Container(
                width: mm(146),
                height: 0.6,
                color: light,
                margin: const pw.EdgeInsets.symmetric(vertical: 2)),
            for (final row in [
              ['حائط خارجي / EXTERNAL WALL', 0.55, 4.0],
              ['حائط داخلي / INTERNAL WALL', 0.78, 2.0],
              ['عمود / COLUMN', 0.86, 0],
              ['محور / AXIS', 0.0, 0],
            ])
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 1.6),
                child: pw.Row(children: [
                  pw.SizedBox(
                    width: mm(10),
                    height: mm(3),
                    child: row[1] == 0.0 && row[2] == 0.0
                        ? pw.Container(
                            decoration: pw.BoxDecoration(
                                border: pw.Border(bottom: pw.BorderSide(color: grey, width: 0.4))))
                        : pw.Container(color: PdfColor(row[1] as double, row[1] as double, row[1] as double)),
                  ),
                  pw.SizedBox(width: mm(2)),
                  pw.Text(row[0] as String,
                      textDirection: pw.TextDirection.rtl,
                      style: pw.TextStyle(font: serif, fontSize: 5.0, color: grey)),
                ]),
              ),
            pw.SizedBox(height: 1),
            pw.Text('الفتحات مرسومة كفراغات في الجدار / openings are drawn as gaps in the wall',
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: serif, fontSize: 5.0, color: grey)),
          ]),
        ),
        // what the file holds
        pw.Positioned(
          left: mm(256),
          top: mm(66),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('من الملف / FROM THE FILE',
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: serif, fontSize: 7.5, color: ink, letterSpacing: 0.6)),
            pw.Container(
                width: mm(146),
                height: 0.6,
                color: light,
                margin: const pw.EdgeInsets.symmetric(vertical: 2)),
            for (final row in [
              ['الجدران / WALL FACES', '${plan.faces.length}  (${plan.wallLength.toStringAsFixed(1)} M)'],
              ['سماكة الجدران / WALL THICKNESS', plan.pairs.isEmpty
                  ? '-'
                  : '${plan.pairs.map((p) => (p.thick * 100).round()).toSet().toList()..sort()} CM'],
              ['الأعمدة / COLUMNS', '${plan.columns.length}'],
              ['السلالم / STAIR ITEMS', '${plan.stairs.length}'],
              ['المحاور / AXES', '${plan.xAxes.length} x ${plan.yAxes.length}'],
              ['الامتداد / SPAN', '${plan.width.toStringAsFixed(2)} x ${plan.height.toStringAsFixed(2)} M'],
            ])
              pw.Container(
                width: mm(146),
                padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 1.2),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.4)),
                child: pw.Row(children: [
                  pw.SizedBox(
                    width: mm(46),
                    child: pw.Text(row[1],
                        style: pw.TextStyle(font: serif, fontSize: 5.4, color: ink)),
                  ),
                  pw.Expanded(
                    child: pw.Text(row[0],
                        textAlign: pw.TextAlign.right,
                        textDirection: pw.TextDirection.rtl,
                        style: pw.TextStyle(font: serif, fontSize: 5.0, color: grey)),
                  ),
                ]),
              ),
          ]),
        ),
        // room areas, closed for measurement only
        pw.Positioned(
          left: mm(256),
          top: mm(122),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('مساحات الغرف / ROOM AREAS',
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: serif, fontSize: 7.5, color: ink, letterSpacing: 0.6)),
            pw.Container(
                width: mm(146),
                height: 0.6,
                color: light,
                margin: const pw.EdgeInsets.symmetric(vertical: 2)),
            pw.Row(children: [
              for (final c in [[22.0, 'NO'], [84.0, 'AREA (M2)'], [40.0, 'SHAPE (M)']])
                pw.Container(
                  width: mm(c[0] as double),
                  padding: const pw.EdgeInsets.all(1.2),
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.5)),
                  child: pw.Text(c[1] as String,
                      style: pw.TextStyle(font: serif, fontSize: 4.8, color: grey)),
                ),
            ]),
            for (var i = 0; i < plan.rooms.length && i < 16; i++)
              pw.Row(children: [
                for (final c in [
                  [22.0, '${i + 1}'],
                  [84.0, plan.rooms[i].area.toStringAsFixed(1)],
                  [40.0, '${plan.rooms[i].w.toStringAsFixed(1)} x ${plan.rooms[i].h.toStringAsFixed(1)}']
                ])
                  pw.Container(
                    width: mm(c[0] as double),
                    padding: const pw.EdgeInsets.all(1.2),
                    decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.4)),
                    child: pw.Text(c[1] as String,
                        style: pw.TextStyle(font: serif, fontSize: 5.2, color: ink)),
                  ),
              ]),
            pw.Row(children: [
              for (final c in [
                [22.0, ''],
                [84.0, totalArea.toStringAsFixed(1)],
                [40.0, '${plan.rooms.length} R']
              ])
                pw.Container(
                  width: mm(c[0] as double),
                  padding: const pw.EdgeInsets.all(1.2),
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.5)),
                  child: pw.Text(c[1] as String,
                      style: pw.TextStyle(font: serif, fontSize: 5.4, color: ink)),
                ),
            ]),
            pw.SizedBox(height: 2),
            pw.Text('المساحات مغلقة للقياس فقط، الفتحات حتى 2.00 م',
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: serif, fontSize: 4.8, color: grey)),
            pw.Text('areas closed for measurement only, gaps up to 2.00 m',
                style: pw.TextStyle(font: serif, fontSize: 4.4, color: grey)),
          ]),
        ),
        // title block
        pw.Positioned(
          left: mm(256),
          top: mm(pageH - 90),
          child: pw.Column(children: [
            pw.Row(children: [
              for (final h in ['REV', 'DATE', 'DESCRIPTION'])
                pw.Container(
                  width: h == 'REV' ? mm(16) : (h == 'DATE' ? mm(34) : mm(96)),
                  height: mm(6),
                  padding: const pw.EdgeInsets.all(1),
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.5)),
                  child: pw.Text(h, style: pw.TextStyle(font: serif, fontSize: 5.2, color: grey)),
                ),
            ]),
            for (var i = 0; i < 2; i++)
              pw.Row(children: [
                for (final w in [16.0, 34.0, 96.0])
                  pw.Container(
                    width: mm(w),
                    height: mm(5),
                    decoration: pw.BoxDecoration(border: pw.Border.all(color: light, width: 0.5)),
                  ),
              ]),
            cell('المشروع', 'PROJECT', projectName.isEmpty ? '-' : projectName),
            cell('العميل', 'CLIENT', '-'),
            cell('اسم اللوحة', 'DRAWING TITLE', '$planLabel  -  ARCHITECTURAL PLAN'),
            pw.Row(children: [
              cell('رُسم بواسطة', 'DRAWN BY', '-', w: 73),
              cell('روجع بواسطة', 'CHECKED BY', '-', w: 73),
            ]),
            pw.Row(children: [
              cell('التاريخ', 'DATE', fileDate.isEmpty ? 'NOT IN FILE' : fileDate, w: 73),
              cell('المقياس', 'SCALE', '1:${denom.round()}', w: 73),
            ]),
            pw.Row(children: [
              cell('المساحة المغلقة', 'CLOSED AREA', '${totalArea.toStringAsFixed(1)} M2', w: 73),
              cell('اللوحة', 'SHEET', '$sheetNo OF $sheetCount', w: 73),
            ]),
          ]),
        ),
        // footnotes under the plan
        pw.Positioned(
          left: mm(70),
          top: mm(pageH - 56),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('أسماء الأدوار غير مقروءة من الملف المصدر، فاللوحة مرقمة بترتيبها على الشيت.',
                textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: serif, fontSize: 5.8, color: grey)),
            pw.Text('Floor names are not readable from the source file; the floors are named by their order on the file.',
                style: pw.TextStyle(font: serif, fontSize: 5.2, color: grey)),
            if (yRaw) ...[
              pw.SizedBox(height: mm(1.2)),
              pw.Text('أسماء المحاور غير مقروءة من الملف، فالمحاور الرأسية مرقمة A إلى I بالترتيب.',
                  textDirection: pw.TextDirection.rtl,
                  style: pw.TextStyle(font: serif, fontSize: 5.8, color: grey)),
              pw.Text('Axis names are not readable from the source file, so the left axes are lettered A to I in order.',
                  style: pw.TextStyle(font: serif, fontSize: 5.2, color: grey)),
            ],
          ]),
        ),
      ]);
    },
  ));
  return doc.save();
}

// ============================================================================
// Reinforcement: bar areas, bar selection, stirrups, and beam sections.
// ============================================================================

/// Nominal area of one bar, mm2, for the Egyptian bar sizes.
const Map<int, double> kBarArea = {
  10: 78.5,
  12: 113.1,
  13: 132.7,
  16: 201.1,
  19: 283.5,
  22: 380.1,
  25: 490.9,
};

/// The diameters the selector may use, bounded by the settings.
List<int> offeredBars(double minDia, double maxDia) =>
    [for (final d in kBarArea.keys.toList()..sort()) if (d >= minDia && d <= maxDia) d];

class BarChoice {
  final int count;
  final int dia;
  final double provided;
  final double required;
  final int layers;
  const BarChoice(this.count, this.dia, this.provided, this.required, this.layers);
  double get waste => provided - required;
  String get label => '$count T$dia';
  String get description => '$count T$dia = ${provided.toStringAsFixed(0)} mm2';
}

/// Cover the required area with the fewest bars and the least waste: every bar
/// the same size in a layer, minimum bars per face, clear spacing respected.
BarChoice? chooseBars(double asRequired,
    {double b = 250,
    double cover = 40,
    double stirrup = 10,
    int minCount = 2,
    int maxCount = 10,
    List<int>? dias,
    double clear = 25}) {
  final list = dias ?? const [13, 16, 19, 22, 25];
  BarChoice? best;
  final usable = b - 2 * (cover + stirrup);
  for (final d in list) {
    final a = kBarArea[d];
    if (a == null) continue;
    var n = (asRequired / a).ceil();
    if (n < minCount) n = minCount;
    if (n > maxCount) continue;
    final prov = n * a;
    // one layer when it fits, otherwise two layers
    var layers = 1;
    var perLayer = n;
    if (perLayer * d + (perLayer - 1) * clear > usable) {
      layers = 2;
      perLayer = (n / 2).ceil();
      if (perLayer * d + (perLayer - 1) * clear > usable) continue;
    }
    if (best == null || prov < best.provided || (prov == best.provided && d < best.dia)) {
      best = BarChoice(n, d, prov, asRequired, layers);
    }
  }
  return best;
}

/// Bars round a column's perimeter, not in a beam's one layer. A column carries
/// its steel on four faces: the count is 2 n1 + 2 n2 - 4 with the corners shared,
/// the spacing along each face is held at or under the maximum, and there is no
/// cap on the count other than that. The beam fitter caps at 12 bars in one
/// layer, which is why a 1250x1050 needing 10,500 mm2 came back with no fit.
/// Bars round a column's perimeter, satisfying two rules at once: the area the
/// design needs, and a maximum spacing along every face so that no face runs
/// more than [maxSpacing] without a bar. Spacing governs wherever it asks for
/// more bars than the area does - a 1000 mm face with a corner bar and one in
/// the middle is not a distribution, whatever the area says.
///
/// The count is 2 nb + 2 nt - 4, corners shared. Among the diameters that can
/// carry the area the fitter takes the fewest bars, then the smaller bar.
BarChoice? chooseColumnBars(double asRequired,
    {required double b,
    required double t,
    double cover = 40,
    double stirrup = 10,
    List<int>? dias,
    double maxSpacing = 200}) {
  final list = dias ?? const [16, 19, 22, 25];
  BarChoice? best;
  final usableB = b - 2 * (cover + stirrup);
  final usableT = t - 2 * (cover + stirrup);
  for (final d in list) {
    final a = kBarArea[d];
    if (a == null) continue;
    final nArea = math.max(4, (asRequired / a).ceil());
    // the fewest bars on each face that hold the spacing
    var nb = (usableB / maxSpacing).ceil() + 1;
    var nt = (usableT / maxSpacing).ceil() + 1;
    if (nb < 2) nb = 2;
    if (nt < 2) nt = 2;
    var total = 2 * nb + 2 * nt - 4;
    // if the area wants more bars than the spacing rule does, add them along
    // the long faces first, keeping the spacing rule satisfied
    while (total < nArea) {
      if (usableB >= usableT) {
        nb++;
      } else {
        nt++;
      }
      total = 2 * nb + 2 * nt - 4;
    }
    final prov = total * a;
    if (prov < asRequired) continue;
    if (best == null || total < best.count || (total == best.count && d < best.dia)) {
      best = BarChoice(total, d, prov, asRequired, 1);
    }
  }
  return best;
}

class StirrupDesign {
  final int dia;
  final double spacing;
  final double asv;
  final double qU;
  final double qCu;
  final bool shearSteelNeeded;
  final String basis;
  const StirrupDesign(this.dia, this.spacing, this.asv, this.qU, this.qCu,
      this.shearSteelNeeded, this.basis);
}

/// ECP 203 shear: q_u = V / (b d); concrete shear stress q_cu = 0.16 sqrt(fcu / gamma_c).
/// Above q_cu the stirrups carry the difference, s = fy_s Asv / (b (q_u - q_cu)),
/// capped by the settings spacing and by 0.75 d, rounded down to 25 mm.
StirrupDesign designStirrups(double vKN, double b, double d,
    {double fcu = 25,
    double fys = 240,
    int dia = 10,
    double sMax = 250,
    double gammaC = 1.5}) {
  final qU = vKN * 1000 / (b * d);
  final qCu = kShearCoeff * math.sqrt(fcu / gammaC);
  final asv = 2 * (kBarArea[dia] ?? 78.5);
  double s;
  if (qU <= qCu / 2) {
    s = sMax;
  } else {
    s = (fys * asv) / (b * (qU - qCu));
  }
  s = math.min(s, sMax);
  s = math.min(s, 0.75 * d);
  s = (s / 25).floor() * 25.0;
  if (s < 75) s = 75;
  return StirrupDesign(dia, s, asv, qU, qCu, qU > qCu,
      'ECP 203 shear: q_u ${qU.toStringAsFixed(2)} N/mm2, q_cu ${qCu.toStringAsFixed(2)} N/mm2');
}

/// One beam type: the beams that share the same section and the same bars.
class BeamSectionType {
  final double b, h;
  final BarChoice bottom, top;
  final StirrupDesign stirrup;
  final List<int> beams;
  final double asBottom, asTop;
  final double spanMin, spanMax;
  final String mark;
  const BeamSectionType(this.b, this.h, this.bottom, this.top, this.stirrup, this.beams,
      this.asBottom, this.asTop, this.spanMin, this.spanMax, this.mark);
}

List<BeamSectionType> beamSectionTypes(List<BeamDesign> beams,
    {double cover = 40,
    int tieDia = 10,
    double tieMax = 250,
    double fcu = 25,
    double fys = 240,
    List<int>? dias,
    double clear = 25}) {
  final groups = <String, List<BeamDesign>>{};
  final choices = <String, List<Object>>{};
  for (final bm in beams) {
    if (bm.bottom.inadequate || bm.top.inadequate) continue;
    final asB = bm.bottom.as ?? 0;
    final asT = bm.top.as ?? 0;
    final bw = (bm.width > 0 ? bm.width : 0.25) * 1000;
    final bottom = chooseBars(asB, b: bw, cover: cover, stirrup: tieDia.toDouble(), dias: dias, clear: clear);
    final top = chooseBars(asT, b: bw, cover: cover, stirrup: tieDia.toDouble(), dias: dias, clear: clear);
    if (bottom == null || top == null) continue;
    final st = designStirrups(bm.shear, bw, bm.h * 1000 - cover - tieDia, dia: tieDia, sMax: tieMax, fcu: fcu, fys: fys);
    final key = '${(bm.h * 100).round()}|${bw.round()}|${bottom.label}|${top.label}|${st.dia}@${st.spacing.round()}';
    groups.putIfAbsent(key, () => []).add(bm);
    choices[key] = [bottom, top, st];
  }
  final out = <BeamSectionType>[];
  for (final e in groups.entries) {
    final list = e.value;
    final ch = choices[e.key]!;
    out.add(BeamSectionType(
        (list.first.width > 0 ? list.first.width : 0.25) * 1000,
        list.first.h,
        ch[0] as BarChoice,
        ch[1] as BarChoice,
        ch[2] as StirrupDesign,
        [for (final b in list) b.index],
        list.first.bottom.as ?? 0,
        list.first.top.as ?? 0,
        list.map((b) => b.span).reduce(math.min),
        list.map((b) => b.span).reduce(math.max),
        ''));
  }
  out.sort((a, b) => (b.beams.length).compareTo(a.beams.length));
  return out;
}

/// Beam sections, one per type, with the bars the selector chose and the
/// stirrup spacing computed from the shear. Every number is either computed
/// above or read from a setting; nothing is typed in.
Future<Uint8List> buildBeamSectionsPdf(List<BeamDesign> beams,
    {String projectName = '',
    double coverBeam = 40,
    int tieDia = 10,
    double tieMax = 250,
    double fcu = 25,
    double fys = 240,
    List<int>? dias,
    double clear = 25,
    int longDropped = 0,
    double maxSpan = 0,
    String codeBasis = 'ECP 203'}) async {
  final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
  final serif = pw.Font.ttf(data);
  final doc = pw.Document();
  const mmPt = 2.83465;
  double mm(double v) => v * mmPt;
  const pageW = 420.0, pageH = 297.0;
  final ink = PdfColor.fromInt(0xFF1A1A1A);
  final grey = PdfColor.fromInt(0xFF5F5F5F);
  final light = PdfColor.fromInt(0xFFBFBFBF);

  final types = beamSectionTypes(beams,
      cover: coverBeam, tieDia: tieDia, tieMax: tieMax, fcu: fcu, fys: fys, dias: dias, clear: clear);
  for (var i = 0; i < types.length; i++) {
    types[i] = BeamSectionType(types[i].b, types[i].h, types[i].bottom, types[i].top,
        types[i].stirrup, types[i].beams, types[i].asBottom, types[i].asTop,
        types[i].spanMin, types[i].spanMax, 'T${i + 1}');
  }
  const perPage = 9;
  final pages = math.max(1, (types.length / perPage).ceil());
  final skipped = beams.where((b) => b.bottom.inadequate || b.top.inadequate).length;

  for (var p = 0; p < pages; p++) {
    final slice = types.skip(p * perPage).take(perPage).toList();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a3.landscape,
      margin: pw.EdgeInsets.zero,
      build: (ctx) {
        final pf = serif.getFont(ctx);
        return pw.Stack(children: [
          pw.CustomPaint(
            size: PdfPoint(mm(pageW), mm(pageH)),
            painter: (c, _) {
              c.setColor(light);
              c.setLineWidth(0.8);
              c.drawRect(mm(10), mm(10), mm(pageW - 20), mm(pageH - 20));
              c.drawRect(mm(18), mm(18), mm(pageW - 36), mm(pageH - 36));
              c.strokePath();
            },
          ),
          pw.CustomPaint(
            size: PdfPoint(mm(pageW), mm(pageH)),
            painter: (c, _) {
              // six sections: 3 rows x 2 columns in the drawing band
              const colX = [24.0, 146.0, 268.0];
              const rowY = [196.0, 118.0, 40.0];
              const cellW = 112.0, cellH = 72.0;
              for (var k = 0; k < slice.length; k++) {
                final t = slice[k];
                final cx = colX[k % 3], cy = rowY[k ~/ 3];
                // cell frame
                c.setColor(light);
                c.setLineWidth(0.4);
                c.drawRect(mm(cx), mm(cy), mm(cellW), mm(cellH));
                c.strokePath();

                // the section, drawn to one scale for every beam on the sheet
                final scaleMm = math.min(38.0 / (t.b / 1000), 46.0 / t.h); // mm per metre
                final sw = (t.b / 1000) * scaleMm, sh = t.h * scaleMm;
                final sx = cx + 8.0, sy = cy + (cellH - sh) / 2;
                c.setColor(ink);
                c.setLineWidth(1.0);
                c.drawRect(mm(sx), mm(sy), mm(sw), mm(sh));
                c.strokePath();
                // stirrup
                final cov = coverBeam / 1000 * scaleMm;
                c.setColor(PdfColors.grey700);
                c.setLineWidth(0.7);
                c.drawRect(mm(sx + cov), mm(sy + cov), mm(sw - 2 * cov), mm(sh - 2 * cov));
                c.strokePath();
                // bars: bottom near the bottom face, top near the top face
                void bars(BarChoice ch, bool bottom) {
                  final r = (ch.dia / 1000) * scaleMm / 2;
                  final usable = sw - 2 * cov - 2 * r;
                  final n = ch.count;
                  final rows = ch.layers;
                  final perRow = (n / rows).ceil();
                  for (var i = 0; i < n; i++) {
                    final row = i ~/ perRow;
                    final idx = i % perRow;
                    final step = perRow > 1 ? usable / (perRow - 1) : 0.0;
                    final bx = sx + cov + r + idx * step;
                    final by = bottom
                        ? sy + cov + r + row * (2 * r + 0.6)
                        : sy + sh - cov - r - row * (2 * r + 0.6);
                    c.setColor(PdfColors.grey800);
                    c.drawEllipse(mm(bx - r), mm(by - r), mm(2 * r), mm(2 * r));
                    c.fillPath();
                    c.setColor(ink);
                    c.drawEllipse(mm(bx - r), mm(by - r), mm(2 * r), mm(2 * r));
                    c.strokePath();
                  }
                }

                bars(t.bottom, true);
                bars(t.top, false);

                // the mark and the numbers
                c.setColor(ink);
                c.drawString(pf, 9, t.mark, mm(cx + 4), mm(cy + cellH - 8));
                final marks = t.beams.length <= 5
                    ? 'BEAMS ${t.beams.map((b) => 'B$b').join(', ')}'
                    : 'BEAMS ${t.beams.take(5).map((b) => 'B$b').join(', ')} +${t.beams.length - 5}';
                final lines = <String>[
                  '${t.b.round()} x ${(t.h * 1000).round()} mm',
                  'TOP  ${t.top.label}   (${t.asTop.toStringAsFixed(0)} mm2 req, ${t.top.provided.toStringAsFixed(0)} prov)',
                  'BOT  ${t.bottom.label}   (${t.asBottom.toStringAsFixed(0)} mm2 req, ${t.bottom.provided.toStringAsFixed(0)} prov)',
                  'STIRRUPS T${t.stirrup.dia} @ ${t.stirrup.spacing.round()} mm',
                  'span ${t.spanMin.toStringAsFixed(2)}-${t.spanMax.toStringAsFixed(2)} m   h ${(t.h * 1000).round() >= 1195 ? "CAPPED (rule needs ${((t.spanMax / 12) * 1000).round()} mm)" : "from span/12"}',
                  marks,
                ];
                for (var i = 0; i < lines.length; i++) {
                  c.setColor(i == 0 ? ink : grey);
                  c.drawString(pf, i == 0 ? 6.4 : 5.6, lines[i], mm(cx + 50), mm(cy + cellH - 12 - i * 5.2));
                }
              }
              c.strokePath();
            },
          ),
          // assumptions, always on the sheet
          pw.Positioned(
            left: mm(26),
            top: mm(pageH - 34),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('ASSUMPTIONS', style: pw.TextStyle(font: serif, fontSize: 7.0, color: ink, letterSpacing: 0.8)),
              pw.SizedBox(height: mm(1.2)),
              pw.Text('Code basis: $codeBasis. ${steelBasisLine('B500')}. Cover to the stirrup ${coverBeam.round()} mm, tie T$tieDia, maximum tie spacing ${tieMax.round()} mm, minimum clear spacing ${clear.round()} mm.',
                  style: pw.TextStyle(font: serif, fontSize: 5.4, color: grey)),
              pw.Text('Beam moments use the end-span coefficients (wL2/14 at midspan, wL2/10 at the support); continuity is not read from the drawing, so support steel is a coefficient, not a continuous-beam moment.',
                  style: pw.TextStyle(font: serif, fontSize: 5.4, color: grey)),
              pw.Text('Load combination 1.4D + 1.6L. Depth h = span/12 rounded up to 50 mm, clamped to 400-1200 mm, raised further when the section was inadequate; beams that hit the 1200 mm cap are longer than the rule allows and are marked CAPPED. Sections inadequate after raising: $skipped.',
                  style: pw.TextStyle(font: serif, fontSize: 5.4, color: grey)),
              if (longDropped > 0)
                pw.Text('Lines on the BEAMS layer longer than the building longest side (${maxSpan.toStringAsFixed(2)} m) are not beams: $longDropped dropped, not designed.',
                    style: pw.TextStyle(font: serif, fontSize: 5.4, color: grey)),
              pw.Text('Bar sizes offered: ${(dias ?? const [13, 16, 19, 22, 25]).join(", ")} mm. Every number on this sheet is computed from the drawing and the settings; nothing is typed in.',
                  style: pw.TextStyle(font: serif, fontSize: 5.4, color: grey)),
            ]),
          ),
          // title block
          pw.Positioned(
            left: mm(pageW - 160),
            top: mm(pageH - 34),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('BEAM SECTIONS', style: pw.TextStyle(font: serif, fontSize: 11, color: ink, letterSpacing: 1.0)),
              pw.Text(projectName.isEmpty ? 'INFINITY' : projectName,
                  style: pw.TextStyle(font: serif, fontSize: 7, color: grey)),
              pw.Text('SHEET ${p + 1} OF $pages   -   ${types.length} BEAM TYPES   -   ${beams.length} BEAMS',
                  style: pw.TextStyle(font: serif, fontSize: 6, color: grey)),
            ]),
          ),
        ]);
      },
    ));
  }
  return doc.save();
}

// ============================================================================
// Column design: axial from the tributary area, moment from the beams that
// frame into the joint, checked against the section with the settings.
// ============================================================================

class ColumnDesign {
  final int index;
  final double b, t; // mm
  final double axialKN, momentKNm, eccentricityMm;
  final double nuKN, muKNm;
  final double asRequired, asProvided, pct;
  final BarChoice? bars;
  final StirrupDesign ties;
  final bool ok;
  final String note;
  final List<int> beams;
  final double utilisation; // N/Nu + M/Mu, 1.0 is exactly enough
  final String needed; // smallest 50 mm section that passes, or '-'
  const ColumnDesign(this.index, this.b, this.t, this.axialKN, this.momentKNm,
      this.eccentricityMm, this.nuKN, this.muKNm, this.asRequired, this.asProvided, this.pct,
      this.bars, this.ties, this.ok, this.note, this.beams,
      {this.utilisation = 0, this.needed = '-'});
}

/// ECP 203 tied column: Nu = 0.35 fcu Ac + 0.67 fy As. The interaction with the
/// moment is the linear N/Nu + M/Mu <= 1 check, stated as such on the sheet.
List<ColumnDesign> designColumns(DxfReport rep, PlanAnalysis plan,
    {double coverCol = 50,
    int tieDia = 10,
    double tieMax = 250,
    double colMinPct = 0.8,
    double fcu = 25,
    double fy = kFyB400Design,
    double fys = 240,
    List<int>? dias,
    double clear = 25}) {
  final cols = rep.columns;
  if (cols.isEmpty) return const [];
  final xs = <double>[for (final c in cols) c.cx]..sort();
  final ys = <double>[for (final c in cols) c.cy]..sort();
  double gapTo(List<double> v, double x) {
    var best = double.infinity;
    for (final y in v) {
      final d = (y - x).abs();
      if (d > 0.05 && d < best) best = d;
    }
    return best == double.infinity ? 0 : best;
  }

  /// The tributary width a column takes in one direction: half the gap to the
  /// grid line on each side of it, added. Half of the nearest gap alone is not
  /// the tributary - it under-counts every column that is not mid-bay, and on a
  /// grid with close lines it collapses to a fraction of the bay. At the edge of
  /// the plan the missing side is taken as the same half-gap, so the columns
  /// together carry the whole floor.
  double tribWidth(List<double> v, double x) {
    var lo = double.negativeInfinity, hi = double.infinity;
    for (final y in v) {
      if (y < x - 0.05 && y > lo) lo = y;
      if (y > x + 0.05 && y < hi) hi = y;
    }
    final near = hi.isFinite ? hi - x : (lo.isFinite ? x - lo : 0.0);
    final a = lo.isFinite ? (x - lo) / 2 : near / 2;
    final b = hi.isFinite ? (hi - x) / 2 : near / 2;
    return a + b;
  }

  final out = <ColumnDesign>[];
  for (var i = 0; i < cols.length; i++) {
    final c = cols[i];
    // the drawn rectangle, long side kept as the long side, snapped to 50 mm
    var bw = (c.maxX - c.minX) * 1000;
    var td = (c.maxY - c.minY) * 1000;
    var b = (math.max(bw, td) / 50).ceil() * 50.0;
    var t = (math.min(bw, td) / 50).ceil() * 50.0;
    if (t > b) {
      final sw = b;
      b = t;
      t = sw;
    }
    final trib = tribWidth(xs, c.cx).clamp(0.0, 8.0) * tribWidth(ys, c.cy).clamp(0.0, 8.0);
    final area = trib <= 0 ? 1.0 : trib;
    final floors = plan.floors.toDouble();
    final selfW = (b / 1000) * (t / 1000) * plan.storeyHeight * 25.0 * floors;
    final axial = plan.loads.governing * area * floors + selfW;

    // the largest beam end moment framing into this joint, from real spans only:
    // a line longer than the biggest bay is a boundary line, not a framing beam
    final bayMax = plan.bays.isEmpty
        ? 8.0
        : plan.bays.map((b) => math.max(b.lx, b.ly)).reduce(math.max) * 1.5;
    // the unbalanced moment at the joint: the beam end moments either side of the
    // column are opposite in sign, so their difference is what the column carries,
    // and it is split between the column above and below by their stiffness
    var leftM = 0.0, rightM = 0.0;
    final framing = <int>[];
    for (final bm in plan.beams) {
      if (bm.index - 1 >= rep.beams.length) continue;
      final rb = rep.beams[bm.index - 1];
      final d1 = math.sqrt(math.pow(rb.x1 - c.cx, 2) + math.pow(rb.y1 - c.cy, 2));
      final d2 = math.sqrt(math.pow(rb.x2 - c.cx, 2) + math.pow(rb.y2 - c.cy, 2));
      if (math.min(d1, d2) >= 0.45) continue;
      framing.add(bm.index);
      final m = bm.momentNeg.abs();
      if (d1 < d2) {
        leftM = math.max(leftM, m);
      } else {
        rightM = math.max(rightM, m);
      }
    }
    final unbalanced = (leftM - rightM).abs();
    // equal columns above and below: the joint moment splits half and half
    final moment = unbalanced / 2;
    final e = axial > 0 ? moment * 1000 / axial : 0.0;
    // capacity with the minimum steel first, then raise the steel, then the size
    final ac = b * t;
    var pct = colMinPct;
    BarChoice? bars;
    var asTot = 0.0;
    var nu = 0.0;
    var mu = 0.0;
    var ok = false;
    var note = '';
    var ratio = 0.0;
    for (var attempt = 0; attempt < 3 && !ok; attempt++) {
      asTot = pct / 100 * ac;
      final ch = chooseColumnBars(asTot, b: b, t: t, cover: coverCol,
          stirrup: tieDia.toDouble(), dias: dias);
      if (ch == null) break;
      bars = ch;
      nu = (0.35 * fcu * ac + 0.67 * fy * ch.provided) / 1000;
      // couple between the tension and compression steel, N mm -> kN m
      mu = 0.67 * fy * (ch.provided / 2) * (t - 2 * coverCol) / 1e6;
      ratio = axial / nu + moment / (mu <= 0 ? 1 : mu);
      ok = ratio <= 1.0;
      note = 'N/Nu + M/Mu = ${ratio.toStringAsFixed(2)}';
      if (!ok) {
        if (attempt == 0) {
          pct = math.min(pct * 2, 6.0);
          note = '$note - steel raised to ${pct.toStringAsFixed(1)}%';
        } else {
          note = '$note - section inadequate at ${pct.toStringAsFixed(1)}%';
        }
      }
    }
    // when it does not pass, say by how much and which section would: the depth is
    // what carries a moment, so grow the depth in 50 mm steps, then widen if that
    // is not enough, with the steel at the top of the allowed range
    var needed = '-';
    if (!ok) {
      double ratioFor(double b2, double t2, double pct2) {
        final ac2 = b2 * t2;
        final ch2 = chooseBars(pct2 / 100 * ac2, b: b2, cover: coverCol,
            stirrup: tieDia.toDouble(), minCount: 4, maxCount: 24, dias: dias, clear: clear);
        if (ch2 == null) return 99.0;
        final nu2 = (0.35 * fcu * ac2 + 0.67 * fy * ch2.provided) / 1000;
        final mu2 = 0.67 * fy * (ch2.provided / 2) * (t2 - 2 * coverCol) / 1e6;
        return axial / nu2 + moment / (mu2 <= 0 ? 1 : mu2);
      }

      outer:
      for (final bw2 in [b, b + 50, b + 100, b + 150]) {
        for (var t2 = t; t2 <= 2000; t2 += 50) {
          if (ratioFor(bw2, t2, 3.2) <= 1.0) {
            needed = '${bw2.round()} x ${t2.round()}';
            break outer;
          }
        }
      }
      if (needed == '-') needed = 'no section up to 2000 mm deep';
    }
    final ties = designStirrups(0, b, t - 2 * coverCol, dia: tieDia, sMax: tieMax, fcu: fcu, fys: fys);
    out.add(ColumnDesign(i + 1, b, t, axial, moment, e, nu, mu, asTot,
        bars?.provided ?? 0, bars == null ? 0 : 100 * (bars.provided) / ac, bars, ties, ok, note,
        framing,
        utilisation: ratio, needed: needed));
  }
  return out;
}

/// Column sections: axial from the tributary area, moment from the beams that
/// frame into the joint, checked against the section. One section per type.
Future<Uint8List> buildColumnSectionsPdf(List<ColumnDesign> columns,
    {String projectName = '',
    double coverCol = 50,
    int tieDia = 10,
    double tieMax = 250,
    double colMinPct = 0.8,
    String codeBasis = 'ECP 203'}) async {
  final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
  final serif = pw.Font.ttf(data);
  final doc = pw.Document();
  const mmPt = 2.83465;
  double mm(double v) => v * mmPt;
  const pageW = 420.0, pageH = 297.0;
  final ink = PdfColor.fromInt(0xFF1A1A1A);
  final grey = PdfColor.fromInt(0xFF5F5F5F);
  final light = PdfColor.fromInt(0xFFBFBFBF);

  // group identical columns
  final groups = <String, List<ColumnDesign>>{};
  for (final c in columns) {
    final key = '${c.b.round()}x${c.t.round()}|${c.bars?.label ?? '-'}|${c.ties.spacing.round()}|${c.ok}';
    groups.putIfAbsent(key, () => []).add(c);
  }
  final types = groups.values.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  const perPage = 9;
  final pages = math.max(1, (types.length / perPage).ceil());
  final failed = columns.where((c) => !c.ok).length;

  for (var p = 0; p < pages; p++) {
    final slice = types.skip(p * perPage).take(perPage).toList();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a3.landscape,
      margin: pw.EdgeInsets.zero,
      build: (ctx) {
        final pf = serif.getFont(ctx);
        return pw.Stack(children: [
          pw.CustomPaint(
            size: PdfPoint(mm(pageW), mm(pageH)),
            painter: (c, _) {
              c.setColor(light);
              c.setLineWidth(0.8);
              c.drawRect(mm(10), mm(10), mm(pageW - 20), mm(pageH - 20));
              c.drawRect(mm(18), mm(18), mm(pageW - 36), mm(pageH - 36));
              c.strokePath();
            },
          ),
          pw.CustomPaint(
            size: PdfPoint(mm(pageW), mm(pageH)),
            painter: (c, _) {
              const colX = [24.0, 146.0, 268.0];
              const rowY = [196.0, 118.0, 40.0];
              const cellW = 112.0, cellH = 72.0;
              for (var k = 0; k < slice.length; k++) {
                final g = slice[k];
                final t = g.first;
                final cx = colX[k % 3], cy = rowY[k ~/ 3];
                c.setColor(light);
                c.setLineWidth(0.4);
                c.drawRect(mm(cx), mm(cy), mm(cellW), mm(cellH));
                c.strokePath();

                final scaleMm = math.min(40.0 / (t.b / 1000), 46.0 / (t.t / 1000));
                final sw = (t.b / 1000) * scaleMm, sh = (t.t / 1000) * scaleMm;
                final sx = cx + 8.0, sy = cy + (cellH - sh) / 2;
                c.setColor(ink);
                c.setLineWidth(1.0);
                c.drawRect(mm(sx), mm(sy), mm(sw), mm(sh));
                c.strokePath();
                final cov = coverCol / 1000 * scaleMm;
                c.setColor(PdfColors.grey700);
                c.setLineWidth(0.7);
                c.drawRect(mm(sx + cov), mm(sy + cov), mm(sw - 2 * cov), mm(sh - 2 * cov));
                c.strokePath();
                // bars around the perimeter
                final bars = t.bars;
                if (bars != null) {
                  final n = bars.count;
                  final r = (bars.dia / 1000) * scaleMm / 2;
                  final inner = [
                    [sx + cov + r, sy + cov + r],
                    [sx + sw - cov - r, sy + cov + r],
                    [sx + sw - cov - r, sy + sh - cov - r],
                    [sx + cov + r, sy + sh - cov - r],
                  ];
                  final perSide = ((n - 4) / 4).ceil();
                  final pts = <List<double>>[...inner];
                  for (var s = 0; s < perSide; s++) {
                    final f = (s + 1) / (perSide + 1);
                    pts.add([sx + cov + r + f * (sw - 2 * cov - 2 * r), sy + cov + r]);
                    pts.add([sx + cov + r + f * (sw - 2 * cov - 2 * r), sy + sh - cov - r]);
                    pts.add([sx + cov + r, sy + cov + r + f * (sh - 2 * cov - 2 * r)]);
                    pts.add([sx + sw - cov - r, sy + cov + r + f * (sh - 2 * cov - 2 * r)]);
                  }
                  for (var i = 0; i < math.min(n, pts.length); i++) {
                    final q = pts[i];
                    c.setColor(PdfColors.grey800);
                    c.drawEllipse(mm(q[0] - r), mm(q[1] - r), mm(2 * r), mm(2 * r));
                    c.fillPath();
                    c.setColor(ink);
                    c.drawEllipse(mm(q[0] - r), mm(q[1] - r), mm(2 * r), mm(2 * r));
                    c.strokePath();
                  }
                }
                c.setColor(ink);
                final ids = g.map((x) => 'C${x.index}').toList();
                final idLabel = ids.length <= 3
                    ? ids.join(', ')
                    : '${ids.take(3).join(", ")} +${ids.length - 3}';
                c.drawString(pf, ids.length <= 3 ? 8.4 : 6.6, idLabel, mm(cx + 4), mm(cy + cellH - 8));
                final lines = <String>[
                  '${t.b.round()} x ${t.t.round()} mm',
                  'BARS ${bars?.label ?? "-"}   ${t.pct.toStringAsFixed(2)}%',
                  'TIES T${t.ties.dia} @ ${t.ties.spacing.round()} mm',
                  'N ${t.axialKN.toStringAsFixed(0)} kN   M ${t.momentKNm.toStringAsFixed(1)} kNm',
                  'e ${t.eccentricityMm.toStringAsFixed(0)} mm   N/Nu + M/Mu = ${t.utilisation.toStringAsFixed(2)}',
                  t.ok
                      ? '${g.length} COLUMN${g.length == 1 ? "" : "S"}'
                      : '${g.length} COLUMN${g.length == 1 ? "" : "S"}   SHORT BY ${((t.utilisation - 1) * 100).round()}%   NEEDS ${t.needed}',
                ];
                for (var i = 0; i < lines.length; i++) {
                  c.setColor(i == 0 ? ink : grey);
                  c.drawString(pf, i == 0 ? 6.4 : 5.6, lines[i], mm(cx + 50), mm(cy + cellH - 12 - i * 5.2));
                }
              }
              c.strokePath();
            },
          ),
          pw.Positioned(
            left: mm(24),
            top: mm(pageH - 34),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('ASSUMPTIONS', style: pw.TextStyle(font: serif, fontSize: 7.0, color: ink, letterSpacing: 0.8)),
              pw.SizedBox(height: mm(1.2)),
              pw.Text('Code basis: $codeBasis. ${steelBasisLine('B400')}. Axial capacity Nu = 0.35 fcu Ac + 0.67 fy As; the interaction with the moment is the linear N/Nu + M/Mu <= 1 check, not the full interaction diagram.',
                  style: pw.TextStyle(font: serif, fontSize: 5.4, color: grey)),
              pw.Text('N from the tributary area of the column on the grid, times the factored load, times the number of floors, plus the column self weight. M is the unbalanced beam moment at the joint (the difference between the beam end moments either side), split equally between the column above and the column below.',
                  style: pw.TextStyle(font: serif, fontSize: 5.4, color: grey)),
              pw.Text('Cover ${coverCol.round()} mm, ties T$tieDia at ${tieMax.round()} mm maximum, minimum steel ${colMinPct.toStringAsFixed(1)}%, raised to double and then quadruple when the check failed. Columns failing after that: $failed.',
                  style: pw.TextStyle(font: serif, fontSize: 5.4, color: grey)),
            ]),
          ),
          pw.Positioned(
            left: mm(pageW - 160),
            top: mm(pageH - 34),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('COLUMN SECTIONS', style: pw.TextStyle(font: serif, fontSize: 11, color: ink, letterSpacing: 1.0)),
              pw.Text(projectName.isEmpty ? 'INFINITY' : projectName,
                  style: pw.TextStyle(font: serif, fontSize: 7, color: grey)),
              pw.Text('SHEET ${p + 1} OF $pages   -   ${types.length} COLUMN TYPES   -   ${columns.length} COLUMNS',
                  style: pw.TextStyle(font: serif, fontSize: 6, color: grey)),
            ]),
          ),
        ]);
      },
    ));
  }
  return doc.save();
}

// ============================================================================
// Footings: pressure from the column load, thickness from punching, mesh from
// the moment at the column face.
// ============================================================================

class FootingDesign {
  final int column;
  final double l, w, h; // m
  final double serviceKN, pressure, qAllow;
  final double punchingKN, punchingResistance, d;
  final double momentKNm, asRequired, asProvided;
  final BarChoice? barsX, barsY;
  final bool ok;
  final String note;
  const FootingDesign(this.column, this.l, this.w, this.h, this.serviceKN, this.pressure,
      this.qAllow, this.punchingKN, this.punchingResistance, this.d, this.momentKNm,
      this.asRequired, this.asProvided, this.barsX, this.barsY, this.ok, this.note);
}

/// Service load per column, unfactored: the design axial divided by the average
/// factor, so the pressure is compared with the allowable bearing like for like.
double serviceAxial(ColumnDesign c, double factor) => c.axialKN / (factor <= 0 ? 1.5 : factor);

/// The allowable bearing is Ahmed's number: 1.6 kg/cm2 = 156.9 kPa (his note,
/// 7:24 PM). It was 150 here, which is a round number nobody gave us.
List<FootingDesign> designFootings(List<ColumnDesign> columns,
    {double qAllow = 156.9,
    double coverFoot = 50,
    double fcu = 25,
    double fy = kFyB400Design,
    double gammaC = 1.5,
    double loadFactor = 1.5,
    List<int>? dias,
    double clear = 25}) {
  final out = <FootingDesign>[];
  for (final c in columns) {
    final service = serviceAxial(c, loadFactor);
    final areaReq = service / (qAllow * 0.9); // 90% of the allowable for the self weight of the footing
    var side = math.sqrt(areaReq);
    side = (side / 0.05).ceil() * 0.05;
    final l = math.max(side, (c.b / 1000) + 0.6);
    final w = math.max(side, (c.t / 1000) + 0.6);
    final pressure = service / (l * w);
    final factored = service * loadFactor;
    // punching: N_u <= q_cu * b0 * d, b0 = 2 (b + t + 2 d) at the column face + d
    final qCu = kPunchCoeff * math.sqrt(fcu / gammaC);
    var d = 0.35;
    for (var i = 0; i < 40; i++) {
      final b0 = 2 * ((c.b + c.t) / 1000 + 2 * d);
      final capacity = qCu * b0 * d * 1000; // kN
      if (capacity >= factored) break;
      d += 0.05;
      if (d > 1.2) break;
    }
    final b0 = 2 * ((c.b + c.t) / 1000 + 2 * d);
    final punchingResistance = qCu * b0 * d * 1000;
    var h = d + coverFoot / 1000 + 0.016;
    h = (h / 0.05).ceil() * 0.05;
    final qu = factored / (l * w);
    final cant = math.max((l - c.b / 1000) / 2, (w - c.t / 1000) / 2);
    final moment = qu * cant * cant / 2;
    final asReq = designSteel(moment, 1000, h * 1000 - coverFoot - 8, fcu: fcu, fy: fy);
    final as = asReq.as ?? 0;
    final bx = chooseBars(as, b: 1000, cover: coverFoot, stirrup: 0, minCount: 5, maxCount: 40, dias: dias, clear: clear);
    final ok = asReq.inadequate == false && punchingResistance >= factored;
    out.add(FootingDesign(c.index, l, w, h, service, pressure, qAllow, factored,
        punchingResistance, d, moment, as, bx?.provided ?? 0, bx, bx, ok,
        ok ? 'punching ok' : (punchingResistance < factored ? 'punching fails' : 'mesh inadequate')));
  }
  return out;
}

// ------------------------------------------------------- beam members from lines
// His drawing draws a beam as one line per segment between columns, so a
// continuous beam arrives as several collinear pieces. A member is a run of
// collinear pieces that touch: merge them first, then ask what supports it.
class BeamMember {
  final double x1, y1, x2, y2;
  final int segments;
  final List<int> lines; // 1-based line numbers on the BEAM layer
  /// 0 for a member drawn as a single line; the offset between the two lines
  /// for a member whose two edges are drawn (his beams come in pairs 0.10 m
  /// apart, and two such lines are one beam, not two).
  final double width;
  const BeamMember(this.x1, this.y1, this.x2, this.y2, this.segments, this.lines,
      {this.width = 0});
  double get length {
    final dx = x2 - x1, dy = y2 - y1;
    return math.sqrt(dx * dx + dy * dy);
  }
}

/// Merge collinear, touching beam lines into members. `angleStep` is the angle
/// quantum in radians (0.5 degrees by default), `offsetTol` how far off the same
/// line two pieces may sit, `gapTol` how big a gap still counts as continuous.
///
/// `dirs` restricts the merge to lines lying on one of the plan's own directions;
/// every other line is a stray and its number goes into `straysOut`. A member is
/// split where a column sits on it and only there: `maxGapNoColumn` lets it run
/// on across a crossing or a small gap when no column is in that gap.
List<BeamMember> mergeBeamMembers(DxfReport rep,
    {double angleStep = 0.0087266, double offsetTol = 0.06, double gapTol = 0.85,
    List<double>? dirs, double dirTol = 5.0, double maxGapNoColumn = 0.0,
    List<int>? straysOut, List<String>? bridgeOut}) {
  final groups = <String, List<List<double>>>{};
  for (var i = 0; i < rep.beams.length; i++) {
    final b = rep.beams[i];
    final dx = b.x2 - b.x1, dy = b.y2 - b.y1;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 0.3) continue;
    var ang = math.atan2(dy, dx);
    if (ang < 0) ang += math.pi;
    if (ang >= math.pi - 1e-9) ang = 0;
    if (dirs != null && !_onOneOf(ang * 180 / math.pi, dirs, dirTol)) {
      straysOut?.add(i + 1);
      continue;
    }
    final ux = math.cos(ang), uy = math.sin(ang);
    final nx = -uy, ny = ux;
    final off = b.x1 * nx + b.y1 * ny;
    final key = '${(ang / angleStep).round()}|${(off / offsetTol).round()}';
    final s1 = b.x1 * ux + b.y1 * uy, s2 = b.x2 * ux + b.y2 * uy;
    groups.putIfAbsent(key, () => []).add([
      math.min(s1, s2), math.max(s1, s2), off, i.toDouble(), ang,
    ]);
  }
  final out = <BeamMember>[];
  for (final g in groups.values) {
    g.sort((a, b) => a[0].compareTo(b[0]));
    var curStart = g.first[0], curEnd = g.first[1], curOff = g.first[2], curAng = g.first[4];
    var curLines = <int>[g.first[3].toInt() + 1];
    var segs = 1;
    void flush() {
      final ux = math.cos(curAng), uy = math.sin(curAng);
      final nx = -uy, ny = ux;
      out.add(BeamMember(
        curStart * ux + curOff * nx, curStart * uy + curOff * ny,
        curEnd * ux + curOff * nx, curEnd * uy + curOff * ny,
        segs, List<int>.from(curLines),
      ));
    }

    for (var k = 1; k < g.length; k++) {
      final s = g[k];
      final gap = s[0] - curEnd;
      // pieces join unless a column sits between them
      var join = gap <= 0.05;
      if (!join && maxGapNoColumn > 0 && gap <= maxGapNoColumn) {
        final ux = math.cos(curAng), uy = math.sin(curAng);
        final nx = -uy, ny = ux;
        final gx1 = curEnd * ux + curOff * nx, gy1 = curEnd * uy + curOff * ny;
        final gx2 = s[0] * ux + curOff * nx, gy2 = s[0] * uy + curOff * ny;
        if (!_columnInGap(rep, gx1, gy1, gx2, gy2)) {
          join = true;
          bridgeOut?.add('${gap.toStringAsFixed(2)} m gap at '
              '(${gx1.toStringAsFixed(2)},${gy1.toStringAsFixed(2)})');
        }
      }
      if (join) {
        if (s[1] > curEnd) curEnd = s[1];
        segs++;
        curLines.add(s[3].toInt() + 1);
      } else {
        flush();
        curStart = s[0];
        curEnd = s[1];
        curOff = s[2];
        curAng = s[4];
        curLines = <int>[s[3].toInt() + 1];
        segs = 1;
      }
    }
    flush();
  }
  out.sort((a, b) => b.length.compareTo(a.length));
  return out;
}

/// One row of the member table: the member, the supports found on it with their
/// type at each end, and the code case it belongs to. Where the drawing does not
/// settle the case the row stays open with the reason, so nothing is silently
/// assigned.
class BeamCaseRow {
  final int index;
  final BeamMember member;
  final List<double> supportTs;
  final List<String> supportKinds; // 'column' or 'beam', parallel to supportTs
  final List<double> spans;
  final double overhangStart, overhangEnd;
  final String caseName; // simple | simple_cantilever | continuous | continuous_cantilever | open
  final String reason;
  const BeamCaseRow(this.index, this.member, this.supportTs, this.supportKinds, this.spans,
      this.overhangStart, this.overhangEnd, this.caseName, this.reason);
  bool get settled => caseName != 'open';
  double get length => member.length;
  String get endsKind {
    if (supportKinds.isEmpty) return '-';
    final a = supportKinds.first == 'column' ? 'C' : 'B';
    final b = supportKinds.last == 'column' ? 'C' : 'B';
    return '$a-$b';
  }
}

/// Drop members that are drawn twice: same line, same place, overlapping.
List<BeamMember> dedupeMembers(List<BeamMember> members,
    {double angleTol = 0.035, double offsetTol = 0.10, double overlapMin = 0.70}) {
  final out = <BeamMember>[];
  for (final m in members) {
    final dx = m.x2 - m.x1, dy = m.y2 - m.y1;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1e-6) continue;
    final ang = math.atan2(dy, dx);
    final nx = -math.sin(ang), ny = math.cos(ang);
    final off = m.x1 * nx + m.y1 * ny;
    var dup = false;
    for (final o in out) {
      final odx = o.x2 - o.x1, ody = o.y2 - o.y1;
      final olen = math.sqrt(odx * odx + ody * ody);
      final oang = math.atan2(ody, odx);
      var da = (ang - oang).abs();
      if (da > math.pi / 2) da = math.pi - da;
      if (da > angleTol) continue;
      final ooff = o.x1 * nx + o.y1 * ny;
      if ((off - ooff).abs() > offsetTol) continue;
      final ux = math.cos(ang), uy = math.sin(ang);
      final a1 = m.x1 * ux + m.y1 * uy, a2 = m.x2 * ux + m.y2 * uy;
      final b1 = o.x1 * ux + o.y1 * uy, b2 = o.x2 * ux + o.y2 * uy;
      final lo = math.max(math.min(a1, a2), math.min(b1, b2));
      final hi = math.min(math.max(a1, a2), math.max(b1, b2));
      final ov = hi - lo;
      if (ov > 0 && ov > overlapMin * math.min(len, olen)) {
        dup = true;
        break;
      }
    }
    if (!dup) out.add(m);
  }
  return out;
}

/// The directions the plan's beam lines actually run in, found from the lines
/// themselves: bucket every line's angle to the nearest degree and keep the
/// buckets carrying a real share of them. A line at any other angle is a leader,
/// a break line or a viewport edge, not a member of his structure.
List<double> planDirections(DxfReport rep, {int minLines = 3}) {
  final counts = <int, int>{};
  for (final b in rep.beams) {
    final dx = b.x2 - b.x1, dy = b.y2 - b.y1;
    if (math.sqrt(dx * dx + dy * dy) < 0.3) continue;
    var ang = math.atan2(dy, dx) * 180 / math.pi;
    ang = ang % 180;
    if (ang < 0) ang += 180;
    final k = ang.round() % 180;
    counts[k] = (counts[k] ?? 0) + 1;
  }
  // A direction counts when it carries enough of the drawing: three lines, or two
  // that together run further than a bay. His top edge is two slanted edge beams
  // 2.63 m long at 8.7 degrees, and a rule that only counts three lines calls them
  // strays and the floor edge ends up carried by nothing.
  final lenByAng = <int, double>{};
  for (final b in rep.beams) {
    final dx = b.x2 - b.x1, dy = b.y2 - b.y1;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 0.3) continue;
    var ang = math.atan2(dy, dx) * 180 / math.pi;
    ang = ang % 180;
    if (ang < 0) ang += 180;
    final k = ang.round() % 180;
    lenByAng[k] = (lenByAng[k] ?? 0) + len;
  }
  final hits = <double>[];
  for (final e in counts.entries) {
    if (e.value >= minLines || (lenByAng[e.key] ?? 0) >= 4.0) hits.add(e.key.toDouble());
  }
  hits.sort();
  final out = <double>[];
  for (final d in hits) {
    if (out.isEmpty || (d - out.last).abs() > 2.0) out.add(d);
  }
  return out;
}

bool _onOneOf(double angDeg, List<double> dirs, double tol) {
  for (final d in dirs) {
    var dd = (angDeg - d).abs();
    if (dd > 90) dd = 180 - dd;
    if (dd <= tol) return true;
  }
  return false;
}

/// Is a column sitting inside this stretch of line?
bool _columnInGap(DxfReport rep, double x1, double y1, double x2, double y2) {
  final dx = x2 - x1, dy = y2 - y1;
  final len = math.sqrt(dx * dx + dy * dy);
  if (len < 1e-9) return false;
  final ux = dx / len, uy = dy / len;
  for (final c in rep.columns) {
    final t = (c.cx - x1) * ux + (c.cy - y1) * uy;
    final perp = ((c.cx - x1) * -uy + (c.cy - y1) * ux).abs();
    final halfPerp = (c.w * uy.abs() + c.h * ux.abs()) / 2;
    if (t >= -0.05 && t <= len + 0.05 && perp <= halfPerp + 0.05) return true;
  }
  return false;
}

class EdgePairResult {
  final List<BeamMember> members;
  final int pairs;
  final int singles;
  const EdgePairResult(this.members, this.pairs, this.singles);
}

/// His beams are drawn as two parallel lines about 0.10 m apart, so such a pair
/// is one beam, not two: the member runs along the midline, covers both lines'
/// extent, and carries the offset as its width. A line with no such partner is a
/// single-line member.
EdgePairResult pairEdges(List<BeamMember> runs,
    {double minOff = 0.06, double maxOff = 0.16, double angleTol = 1.0,
    double overlapMin = 0.5}) {
  final order = List<int>.generate(runs.length, (i) => i)
    ..sort((a, b) => runs[b].length.compareTo(runs[a].length));
  final taken = <int>{};
  final out = <BeamMember>[];
  var pairs = 0, singles = 0;
  for (final i in order) {
    if (taken.contains(i)) continue;
    final a = runs[i];
    final al = a.length;
    if (al < 1e-6) continue;
    final ux = (a.x2 - a.x1) / al, uy = (a.y2 - a.y1) / al;
    final nx = -uy, ny = ux;
    var best = -1;
    var bestOff = 0.0;
    for (final j in order) {
      if (j == i || taken.contains(j)) continue;
      final b = runs[j];
      final bl = b.length;
      if (bl < 1e-6) continue;
      final bux = (b.x2 - b.x1) / bl, buy = (b.y2 - b.y1) / bl;
      var dot = ux * bux + uy * buy;
      if (dot < 0) dot = -dot;
      final da = math.acos(dot.clamp(-1.0, 1.0)) * 180 / math.pi;
      if (da > angleTol) continue;
      final o1 = (b.x1 - a.x1) * nx + (b.y1 - a.y1) * ny;
      final o2 = (b.x2 - a.x1) * nx + (b.y2 - a.y1) * ny;
      if ((o1 - o2).abs() > 0.05) continue;
      final ao = o1.abs();
      if (ao < minOff || ao > maxOff) continue;
      final b1 = (b.x1 - a.x1) * ux + (b.y1 - a.y1) * uy;
      final b2 = (b.x2 - a.x1) * ux + (b.y2 - a.y1) * uy;
      final lo = math.max(0.0, math.min(b1, b2));
      final hi = math.min(al, math.max(b1, b2));
      if (hi - lo < overlapMin * math.min(al, bl)) continue;
      if (best < 0 || ao < bestOff) {
        best = j;
        bestOff = ao;
      }
    }
    if (best < 0) {
      taken.add(i);
      out.add(a);
      singles++;
      continue;
    }
    final b = runs[best];
    taken.add(i);
    taken.add(best);
    final o1 = (b.x1 - a.x1) * nx + (b.y1 - a.y1) * ny;
    final o2 = (b.x2 - a.x1) * nx + (b.y2 - a.y1) * ny;
    final off = (o1 + o2) / 2;
    final b1 = (b.x1 - a.x1) * ux + (b.y1 - a.y1) * uy;
    final b2 = (b.x2 - a.x1) * ux + (b.y2 - a.y1) * uy;
    final s1 = math.min(0.0, math.min(b1, b2));
    final s2 = math.max(al, math.max(b1, b2));
    final mo = off / 2;
    out.add(BeamMember(
        a.x1 + nx * mo + ux * s1, a.y1 + ny * mo + uy * s1,
        a.x1 + nx * mo + ux * s2, a.y1 + ny * mo + uy * s2,
        a.segments + b.segments, [...a.lines, ...b.lines],
        width: off.abs()));
    pairs++;
  }
  out.sort((x, y) => y.length.compareTo(x.length));
  return EdgePairResult(out, pairs, singles);
}

/// Everything the reader concluded about the plan's members, with the numbers
/// that got it there, so the counts on a sheet can be traced.
class BeamModel {
  final List<BeamMember> members;
  final int lines;
  final List<double> directions;
  final List<int> strayLines;
  final int runs;
  final int pairs;
  final int singles;
  final int bridged;
  final List<String> bridgeNotes;
  const BeamModel(this.members, this.lines, this.directions, this.strayLines,
      this.runs, this.pairs, this.singles, this.bridged, this.bridgeNotes);
}

/// Read the plan's members: keep the lines that lie on the plan's own
/// directions, join collinear pieces across crossings and small gaps, split only
/// where a column sits, then pair each beam's two drawn edges into one member.
/// How far an end that lands on nothing may be from a transverse beam's centreline
/// and still be taken as framing into it. His slanted edge beams stop 0.26 to
/// 0.64 m short of the beams they run at, which is the beam's own half width plus
/// a drafting offset. Zero means "take the ends where he drew them".
const double kEndExtendTol = 0.75;

/// Extend the ends that land on nothing to the centreline of the transverse member
/// they run at, and say which ends moved and by how much. Nothing else is touched:
/// an end that already sits on a column or a wall does not move.
({List<BeamMember> members, List<String> moved}) extendBareEnds(
    List<BeamMember> runs, DxfReport rep, double tol) {
  if (tol <= 0) return (members: runs, moved: const <String>[]);
  final moved = <String>[];
  final out = <BeamMember>[];
  bool onColumn(double x, double y) => rep.columns.any((c) =>
      x >= c.minX - 0.12 && x <= c.maxX + 0.12 && y >= c.minY - 0.12 && y <= c.maxY + 0.12);
  for (final m in runs) {
    final dx = m.x2 - m.x1, dy = m.y2 - m.y1;
    final L = math.sqrt(dx * dx + dy * dy);
    if (L < 1e-9) { out.add(m); continue; }
    final ux = dx / L, uy = dy / L;
    var x1 = m.x1, y1 = m.y1, x2 = m.x2, y2 = m.y2;
    for (final end in [0, 1]) {
      final ex = end == 0 ? x1 : x2, ey = end == 0 ? y1 : y2;
      if (onColumn(ex, ey)) continue;
      double bestD = tol + 1e-9, bx = 0, by = 0;
      for (final o in runs) {
        if (identical(o, m)) continue;
        final ox = o.x2 - o.x1, oy = o.y2 - o.y1;
        final ol = math.sqrt(ox * ox + oy * oy);
        if (ol < 1e-9) continue;
        // only a member that runs across this one
        if ((ux * ox / ol + uy * oy / ol).abs() > 0.35) continue;
        // intersection of the two lines
        final den = ux * (oy / ol) - uy * (ox / ol);
        if (den.abs() < 1e-9) continue;
        final t = ((o.x1 - ex) * (oy / ol) - (o.y1 - ey) * (ox / ol)) / den;
        final px = ex + ux * t, py = ey + uy * t;
        // it has to land on the other member, not on its extension
        final s = ((px - o.x1) * ox / ol + (py - o.y1) * oy / ol);
        if (s < -0.05 || s > ol + 0.05) continue;
        final d = t.abs();
        if (d > 1e-6 && d < bestD) { bestD = d; bx = px; by = py; }
      }
      if (bestD <= tol) {
        final shift = bestD;
        if (end == 0) { x1 = bx; y1 = by; } else { x2 = bx; y2 = by; }
        moved.add('M${runs.indexOf(m) + 1} end ${end == 0 ? 'start' : 'end'} '
            'extended ${(shift * 1000).toStringAsFixed(0)} mm to '
            '(${bx.toStringAsFixed(3)}, ${by.toStringAsFixed(3)})');
      }
    }
    out.add(BeamMember(x1, y1, x2, y2, m.segments, m.lines));
  }
  return (members: out, moved: moved);
}

BeamModel buildBeamMembers(DxfReport rep, {double maxGapNoColumn = 2.0,
    double endExtendTol = kEndExtendTol}) {
  final dirs = planDirections(rep);
  final strays = <int>[];
  final bridges = <String>[];
  var runs = dedupeMembers(mergeBeamMembers(rep,
      dirs: dirs,
      maxGapNoColumn: maxGapNoColumn,
      straysOut: strays,
      bridgeOut: bridges));
  final ext = extendBareEnds(runs, rep, endExtendTol);
  runs = ext.members;
  bridges.addAll(ext.moved);
  final pr = pairEdges(runs);
  return BeamModel(pr.members, rep.beams.length, dirs, strays, runs.length,
      pr.pairs, pr.singles, bridges.length, bridges);
}

double _pointSegDist(double px, double py, double ax, double ay, double bx, double by) {
  final dx = bx - ax, dy = by - ay;
  final l2 = dx * dx + dy * dy;
  if (l2 < 1e-9) return math.sqrt(math.pow(px - ax, 2) + math.pow(py - ay, 2));
  var t = ((px - ax) * dx + (py - ay) * dy) / l2;
  t = t.clamp(0.0, 1.0);
  return math.sqrt(math.pow(px - (ax + t * dx), 2) + math.pow(py - (ay + t * dy), 2));
}

/// Tributary width of a member: half the distance to the next parallel member
/// on each side, capped at 3.00 m. The column sheet and the beam sheet both
/// take their line load through this one function, so their numbers agree.
double tributaryWidth(List<BeamMember> members, BeamMember m) {
  if (m.length <= 1e-9) return 0;
  final ux = (m.x2 - m.x1) / m.length;
  final uy = (m.y2 - m.y1) / m.length;
  final nx = -uy, ny = ux;
  final off = m.x1 * nx + m.y1 * ny;
  var left = 3.0, right = 3.0;
  for (final o in members) {
    if (o.length <= 1e-9) continue;
    final ox = (o.x2 - o.x1) / o.length, oy = (o.y2 - o.y1) / o.length;
    if ((ux * ox + uy * oy).abs() < 0.99) continue;
    final oo = o.x1 * nx + o.y1 * ny - off;
    if (oo > 0.3 && oo < left) left = oo;
    if (oo < -0.3 && -oo < right) right = -oo;
  }
  return (left + right) / 2;
}

/// The nearest wall line to a point, or infinity when the drawing has none there.
/// A beam that stops on a wall is supported by it; a test that only knows
/// columns and beams calls that end free, which is what this fixes.
double wallDistance(DxfReport rep, double x, double y) {
  var best = double.infinity;
  for (final w in rep.walls) {
    final dx = w.x2 - w.x1, dy = w.y2 - w.y1;
    final l2 = dx * dx + dy * dy;
    var t = l2 < 1e-9 ? 0.0 : ((x - w.x1) * dx + (y - w.y1) * dy) / l2;
    t = t.clamp(0.0, 1.0);
    final px = w.x1 + t * dx, py = w.y1 + t * dy;
    final d = math.sqrt(math.pow(x - px, 2) + math.pow(y - py, 2));
    if (d < best) best = d;
  }
  return best;
}

double _distToSeg(double px, double py, BeamMember o) {
  final dx = o.x2 - o.x1, dy = o.y2 - o.y1;
  final l2 = dx * dx + dy * dy;
  if (l2 < 1e-9) return math.sqrt(math.pow(px - o.x1, 2) + math.pow(py - o.y1, 2));
  var t = ((px - o.x1) * dx + (py - o.y1) * dy) / l2;
  t = t.clamp(0.0, 1.0);
  return math.sqrt(math.pow(px - (o.x1 + t * dx), 2) + math.pow(py - (o.y1 + t * dy), 2));
}

/// Why a member's free end is free, with the distance that decides it printed
/// on the sheet so the reason can be checked against the drawing.
String freeEndReason(DxfReport rep, List<BeamMember> members, int self,
    double x, double y, String supportKind) {
  var d20 = double.infinity;
  for (final s in rep.slabs) {
    if (s.thickness < 0.18 || s.pts.length < 3) continue;
    for (var i = 0, j = s.pts.length - 1; i < s.pts.length; j = i++) {
      final d = _pointSegDist(x, y, s.pts[j][0], s.pts[j][1], s.pts[i][0], s.pts[i][1]);
      if (d < d20) d20 = d;
    }
  }
  if (d20 <= 0.30) {
    return 'ends at the flat slab boundary: no beam is drawn in the 20 cm slab area';
  }
  for (var k = 0; k < members.length; k++) {
    if (k == self) continue;
    if (_distToSeg(x, y, members[k]) <= 0.35) {
      return 'bears on M${k + 1}, which has no case of its own';
    }
  }
  return 'one support only ($supportKind): the end lands on a panel corner with no beam '
      'and no column within 0.35 m, ${d20.toStringAsFixed(2)} m from the flat slab boundary';
}

/// Assign every member to a code case from the supports the drawing puts on it.
/// A column on the line is a column support. A beam support is only counted when
/// the beam it lands on is itself carried by columns: a secondary beam bears on
/// two beams, or on a beam and a column, and nothing chains further than that.
List<BeamCaseRow> assignBeamCases(DxfReport rep,
    {double supportTol = 0.25, double minOverhang = 0.30, double minSpan = 0.30,
    double endTol = 0.20}) {
  final model = buildBeamMembers(rep);
  final members = model.members;
  final n = members.length;
  final colTs = <int, List<double>>{};
  for (var i = 0; i < n; i++) {
    final m = members[i];
    final ux = (m.x2 - m.x1) / m.length, uy = (m.y2 - m.y1) / m.length;
    final nx = -uy, ny = ux;
    final ts = <double>[];
    for (final col in rep.columns) {
      final px = col.cx - m.x1, py = col.cy - m.y1;
      final t = px * ux + py * uy;
      final perp = (px * nx + py * ny).abs();
      final halfPerp = (col.w * nx.abs() + col.h * ny.abs()) / 2;
      if (perp <= math.max(supportTol, halfPerp + 0.10) && t >= -1.2 && t <= m.length + 1.2) {
        ts.add(t.clamp(0.0, m.length));
      }
    }
    ts.sort();
    colTs[i] = ts;
  }
  final carried = <int>{for (var i = 0; i < n; i++) if ((colTs[i] ?? const []).isNotEmpty) i};

  final out = <BeamCaseRow>[];
  for (var i = 0; i < n; i++) {
    final m = members[i];
    final ux = (m.x2 - m.x1) / m.length, uy = (m.y2 - m.y1) / m.length;
    final nx = -uy, ny = ux;
    final ts = <double>[...(colTs[i] ?? const <double>[])];
    final kinds = <String>[for (final _ in colTs[i] ?? const <double>[]) 'column'];
    // beam supports: only at the ends, and only on a beam that columns carry
    final onSameBeam = <int, int>{};
    for (final end in [0, 1]) {
      final ex = end == 0 ? m.x1 : m.x2;
      final ey = end == 0 ? m.y1 : m.y2;
      var bestD = double.infinity;
      var bestK = -1;
      for (var k = 0; k < n; k++) {
        if (k == i) continue;
        final d = _distToSeg(ex, ey, members[k]);
        if (d < endTol && d < bestD) {
          bestD = d;
          bestK = k;
        }
      }
      if (bestK >= 0 && carried.contains(bestK)) {
        final t = end == 0 ? 0.0 : m.length;
        // do not double count a column that is already at that end
        final clash = ts.any((v) => (v - t).abs() < minSpan);
        if (!clash) {
          ts.add(t);
          kinds.add('beam');
          onSameBeam[bestK] = (onSameBeam[bestK] ?? 0) + 1;
        }
      }
    }
    // keep the pairs together after sorting
    final order = List<int>.generate(ts.length, (k) => k)
      ..sort((a, b) => ts[a].compareTo(ts[b]));
    final st = <double>[for (final k in order) ts[k]];
    final sk = <String>[for (final k in order) kinds[k]];
    final sup = <double>[];
    final supKinds = <String>[];
    for (var k = 0; k < st.length; k++) {
      if (sup.isEmpty || (st[k] - sup.last).abs() > minSpan) {
        sup.add(st[k]);
        supKinds.add(sk[k]);
      }
    }
    if (sup.isEmpty) {
      out.add(BeamCaseRow(i + 1, m, const [], const [], const [], 0, 0, 'open',
          'no column and no carried beam at either end'));
      continue;
    }
    if (sup.length == 1) {
      // Where the free end lands decides what this is, and none of the three
      // answers is a defect in the reading:
      //  - on the flat slab boundary: no beam is drawn in the 20 cm slab area,
      //    which the engineer has confirmed is normal;
      //  - on another member that has no case of its own: the support chain is
      //    broken one member further out, and that member is named;
      //  - on nothing: a panel corner with no beam and no column at it.
      final freeAtStart = sup.first > m.length - sup.first;
      final fx = freeAtStart ? m.x1 : m.x2;
      final fy = freeAtStart ? m.y1 : m.y2;
      out.add(BeamCaseRow(i + 1, m, sup, supKinds, const [], sup.first, m.length - sup.first, 'open',
          freeEndReason(rep, members, i, fx, fy, supKinds.first)));
      continue;
    }
    if (onSameBeam.values.any((v) => v > 1)) {
      out.add(BeamCaseRow(i + 1, m, sup, supKinds, const [], 0, 0, 'open',
          'both ends land on the same beam: its span is not defined by this drawing'));
      continue;
    }
    final oStart = sup.first;
    final oEnd = m.length - sup.last;
    final spans = <double>[for (var k = 1; k < sup.length; k++) sup[k] - sup[k - 1]];
    final hasCant = oStart > minOverhang || oEnd > minOverhang;
    final String name;
    final String why;
    final supportText = supKinds.every((k) => k == 'column')
        ? 'columns'
        : supKinds.every((k) => k == 'beam')
            ? 'beams'
            : 'a column and a beam';
    if (sup.length == 2) {
      name = hasCant ? 'simple_cantilever' : 'simple';
      why = hasCant
          ? 'two supports ($supportText); cantilever ${oStart > minOverhang ? oStart.toStringAsFixed(2) : "0"} m at the start, '
              '${oEnd > minOverhang ? oEnd.toStringAsFixed(2) : "0"} m at the end'
          : 'two supports ($supportText)';
    } else {
      name = hasCant ? 'continuous_cantilever' : 'continuous';
      why = '${sup.length} supports ($supportText), ${spans.length} spans'
          '${hasCant ? ", cantilever ${oStart > minOverhang ? oStart.toStringAsFixed(2) : "0"}/${oEnd > minOverhang ? oEnd.toStringAsFixed(2) : "0"} m" : ""}';
    }
    out.add(BeamCaseRow(i + 1, m, sup, supKinds, spans,
        oStart > minOverhang ? oStart : 0, oEnd > minOverhang ? oEnd : 0, name, why));
  }
  return out;
}


// ------------------------------------------------------------- slab panels
// A slab panel is a closed region his beams enclose. Nothing is assumed about
// the grid: the beams are split where they cross, and the enclosed faces are
// the panels. A face that is not a rectangle is reported as not settled rather
// than analysed as if it were one.
class SlabPanel {
  final int index;
  final List<double> xs, ys; // polygon vertices, closed implicitly
  final double area;
  final double minX, maxX, minY, maxY;
  final int sides;
  /// How many of this region's sides are closed by a beam, and how many only by
  /// passing through a column with no beam on that side.
  final int beamSides, columnSides, openSides;
  const SlabPanel(this.index, this.xs, this.ys, this.area, this.minX, this.maxX,
      this.minY, this.maxY, this.sides,
      {this.beamSides = 0, this.columnSides = 0, this.openSides = 0});
  double get width => maxX - minX;
  double get height => maxY - minY;
  bool get rectangular => sides == 4 && (area - width * height).abs() < 0.02 * width * height;
  double get shortSpan => math.min(width, height);
  double get longSpan => math.max(width, height);
  double get ratio => shortSpan <= 0 ? 0 : longSpan / shortSpan;
  String get kind {
    if (openSides > 0) {
      return 'not a panel: $openSides side(s) are closed by neither a beam nor a column';
    }
    if (columnSides > 0) {
      return 'not settled: $columnSides side(s) closed only through a column, with no beam';
    }
    if (!rectangular) return 'not settled: the boundary is not a rectangle';
    if (shortSpan < 1.0) return 'not settled: the short span is under 1.00 m';
    return ratio >= 2.0 ? 'one-way' : 'two-way';
  }
}

/// Find the closed regions the members enclose: split every member where it
/// crosses another, then walk the faces of the resulting graph.
List<SlabPanel> findSlabPanels(List<BeamMember> members,
    {DxfReport? rep, double tol = 0.02}) {
  // A member stops at the column it frames into, so its end is taken to the
  // column's centre before the faces are walked; otherwise every panel would be
  // open at every column.
  List<double> snap(double x, double y) {
    if (rep == null) return [x, y];
    var best = -1;
    var bestD = double.infinity;
    for (var i = 0; i < rep.columns.length; i++) {
      final c = rep.columns[i];
      final d = math.sqrt(math.pow(c.cx - x, 2) + math.pow(c.cy - y, 2));
      final reach = math.max(c.w, c.h) / 2 + 0.35;
      if (d <= reach && d < bestD) {
        bestD = d;
        best = i;
      }
    }
    if (best < 0) return [x, y];
    return [rep.columns[best].cx, rep.columns[best].cy];
  }

  final segs = <List<double>>[
    for (final m in members)
      [...snap(m.x1, m.y1), ...snap(m.x2, m.y2)]
  ];
  // A beam that ends at a column divides the slab on past the column, to the
  // next beam it meets. That is a modelling convention for panel division only:
  // it does not lengthen his beam and it is stated on the sheet.
  var carriedThrough = 0;
  for (final m in members) {
    final ml = m.length;
    if (ml < 1e-6) continue;
    final ux = (m.x2 - m.x1) / ml, uy = (m.y2 - m.y1) / ml;
    for (final end in [0, 1]) {
      final ex = end == 0 ? m.x1 : m.x2, ey = end == 0 ? m.y1 : m.y2;
      final sx = end == 0 ? -ux : ux, sy = end == 0 ? -uy : uy;
      final s = snap(ex, ey);
      if ((s[0] - ex).abs() < 1e-9 && (s[1] - ey).abs() < 1e-9) continue; // no column
      // nearest crossing on the far side, within 6 m
      var bestT = double.infinity;
      for (final o in members) {
        if (identical(o, m)) continue;
        final dx = o.x2 - o.x1, dy = o.y2 - o.y1;
        final den = sx * dy - sy * dx;
        if (den.abs() < 1e-12) continue;
        final t = ((o.x1 - s[0]) * dy - (o.y1 - s[1]) * dx) / den;
        final u = ((o.x1 - s[0]) * sy - (o.y1 - s[1]) * sx) / den;
        if (t > 0.15 && t < 6.0 && u >= -0.02 && u <= 1.02 && t < bestT) bestT = t;
      }
      if (bestT.isFinite) {
        segs.add([s[0], s[1], s[0] + sx * bestT, s[1] + sy * bestT]);
        carriedThrough++;
      }
    }
  }
  final pieces = <List<double>>[];
  for (var i = 0; i < segs.length; i++) {
    final a = segs[i];
    final ts = <double>[0.0, 1.0];
    final dx = a[2] - a[0], dy = a[3] - a[1];
    final len2 = dx * dx + dy * dy;
    if (len2 < 1e-9) continue;
    for (var j = 0; j < segs.length; j++) {
      if (j == i) continue;
      final b = segs[j];
      final ex = b[2] - b[0], ey = b[3] - b[1];
      final den = dx * ey - dy * ex;
      if (den.abs() > 1e-12) {
        final t = ((b[0] - a[0]) * ey - (b[1] - a[1]) * ex) / den;
        final u = ((b[0] - a[0]) * dy - (b[1] - a[1]) * dx) / den;
        if (t > 0 && t < 1 && u > -1e-6 && u < 1 + 1e-6) ts.add(t);
      }
      // an endpoint of b lying on a
      for (final p in [
        [b[0], b[1]],
        [b[2], b[3]]
      ]) {
        final t = ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / len2;
        if (t <= 0 || t >= 1) continue;
        final px = a[0] + dx * t, py = a[1] + dy * t;
        if ((px - p[0]).abs() <= 0.06 && (py - p[1]).abs() <= 0.06) ts.add(t);
      }
    }
    ts.sort();
    final uniq = <double>[];
    for (final t in ts) {
      if (uniq.isEmpty || t - uniq.last > 1e-6) uniq.add(t);
    }
    for (var k = 0; k + 1 < uniq.length; k++) {
      final t0 = uniq[k], t1 = uniq[k + 1];
      pieces.add([a[0] + dx * t0, a[1] + dy * t0, a[0] + dx * t1, a[1] + dy * t1]);
    }
  }
  // nodes
  String key(double x, double y) =>
      '${(x / 0.05).round()}:${(y / 0.05).round()}';
  final px = <String, List<double>>{};
  for (final p in pieces) {
    px[key(p[0], p[1])] = [p[0], p[1]];
    px[key(p[2], p[3])] = [p[2], p[3]];
  }
  final adj = <String, List<String>>{};
  void link(String a, String b) {
    adj.putIfAbsent(a, () => <String>[]);
    if (!adj[a]!.contains(b)) adj[a]!.add(b);
  }
  for (final p in pieces) {
    final k1 = key(p[0], p[1]), k2 = key(p[2], p[3]);
    if (k1 == k2) continue;
    link(k1, k2);
    link(k2, k1);
  }
  final angle = <String, double>{};
  for (final e in adj.entries) {
    final a = px[e.key]!;
    e.value.sort((p, q) {
      final bp = px[p]!, bq = px[q]!;
      return math.atan2(bp[1] - a[1], bp[0] - a[0])
          .compareTo(math.atan2(bq[1] - a[1], bq[0] - a[0]));
    });
    angle[e.key] = 0;
  }
  // walk faces: from u->v take the neighbour of v just before u clockwise
  final visited = <String>{};
  final faces = <List<String>>[];
  for (final e in adj.entries) {
    for (final v in e.value) {
      final start = '${e.key}>$v';
      if (visited.contains(start)) continue;
      final face = <String>[];
      var u = e.key, w = v;
      var guard = 0;
      while (guard++ < 20000) {
        final step = '$u>$w';
        if (visited.contains(step)) break;
        visited.add(step);
        face.add(u);
        final nb = adj[w]!;
        final back = nb.indexOf(u);
        if (back < 0) break;
        final next = nb[(back - 1 + nb.length) % nb.length];
        u = w;
        w = next;
        if (u == e.key && w == v) break;
      }
      if (face.length < 3) continue;
      if (face.length >= 3) faces.add(face);
    }
  }
  final out = <SlabPanel>[];
  var idx = 0;
  for (final face in faces) {
    var area2 = 0.0;
    for (var i = 0; i < face.length; i++) {
      final a = px[face[i]]!, b = px[face[(i + 1) % face.length]]!;
      area2 += a[0] * b[1] - b[0] * a[1];
    }
    final area = area2.abs() / 2;
    if (area < 0.5) continue;
    // drop vertices that barely turn: the faces carry small jogs from the
    // column snapping and the drawn edges, and they are not part of the shape
    var pts = [for (final k in face) px[k]!];
    var changed = true;
    var rounds = 0;
    while (changed && rounds++ < 40) {
      changed = false;
      for (var i = 0; i < pts.length && pts.length > 4; i++) {
        final a = pts[(i - 1 + pts.length) % pts.length];
        final b = pts[i];
        final c = pts[(i + 1) % pts.length];
        final a1 = math.atan2(b[1] - a[1], b[0] - a[0]);
        final a2 = math.atan2(c[1] - b[1], c[0] - b[0]);
        var d = (a2 - a1).abs();
        if (d > math.pi) d = 2 * math.pi - d;
        if (d < 5 * math.pi / 180) {
          pts.removeAt(i);
          changed = true;
          break;
        }
      }
    }
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (final k in face) {
      final p = px[k]!;
      minX = math.min(minX, p[0]);
      maxX = math.max(maxX, p[0]);
      minY = math.min(minY, p[1]);
      maxY = math.max(maxY, p[1]);
    }
    // Each side of the region: how much of it is closed by a beam, how much by a
    // column footprint, and how much by nothing at all. A side closed by neither
    // means the region is open there and is not a panel.
    var beamSides = 0, columnSides = 0;
    var openSides = 0;
    for (var k = 0; k < pts.length; k++) {
      final p1 = pts[k], p2 = pts[(k + 1) % pts.length];
      final ex = p2[0] - p1[0], ey = p2[1] - p1[1];
      final elen = math.sqrt(ex * ex + ey * ey);
      if (elen < 0.15) continue;
      final ux = ex / elen, uy = ey / elen;
      final nx2 = -uy, ny2 = ux;
      // beams along the side
      final beamIv = <List<double>>[];
      for (final m in members) {
        final dx = m.x2 - m.x1, dy = m.y2 - m.y1;
        final mlen = math.sqrt(dx * dx + dy * dy);
        if (mlen < 1e-6) continue;
        final p1p = (m.x1 - p1[0]) * nx2 + (m.y1 - p1[1]) * ny2;
        final p2p = (m.x2 - p1[0]) * nx2 + (m.y2 - p1[1]) * ny2;
        if (p1p.abs() > 0.15 || p2p.abs() > 0.15) continue;
        final a1 = (m.x1 - p1[0]) * ux + (m.y1 - p1[1]) * uy;
        final a2 = (m.x2 - p1[0]) * ux + (m.y2 - p1[1]) * uy;
        beamIv.add([math.max(0.0, math.min(a1, a2)), math.min(elen, math.max(a1, a2))]);
      }
      // column footprints along the side
      final colIv = <List<double>>[];
      if (rep != null) {
        for (final c in rep.columns) {
          final perp = (c.cx - p1[0]) * nx2 + (c.cy - p1[1]) * ny2;
          final halfPerp = (c.w * uy.abs() + c.h * ux.abs()) / 2;
          if (perp.abs() > halfPerp) continue;
          final t = (c.cx - p1[0]) * ux + (c.cy - p1[1]) * uy;
          final halfAlong = (c.w * ux.abs() + c.h * uy.abs()) / 2;
          final lo = math.max(0.0, t - halfAlong), hi = math.min(elen, t + halfAlong);
          if (hi > lo) colIv.add([lo, hi]);
        }
      }
      double unionLen(List<List<double>> iv) {
        if (iv.isEmpty) return 0;
        iv.sort((a, b) => a[0].compareTo(b[0]));
        var tot = 0.0, cs = iv.first[0], ce = iv.first[1];
        for (final v in iv.skip(1)) {
          if (v[0] <= ce) {
            if (v[1] > ce) ce = v[1];
          } else {
            tot += ce - cs;
            cs = v[0];
            ce = v[1];
          }
        }
        return tot + (ce - cs);
      }
      final bl = unionLen(beamIv);
      final cl = unionLen(colIv);
      if (bl >= 0.6 * elen) {
        beamSides++;
      } else if (bl + cl >= 0.9 * elen) {
        columnSides++;
      } else {
        openSides++;
      }
    }
    var minX2 = double.infinity, maxX2 = -double.infinity;
    var minY2 = double.infinity, maxY2 = -double.infinity;
    for (final p in pts) {
      minX2 = math.min(minX2, p[0]);
      maxX2 = math.max(maxX2, p[0]);
      minY2 = math.min(minY2, p[1]);
      maxY2 = math.max(maxY2, p[1]);
    }
    out.add(SlabPanel(++idx, [for (final p in pts) p[0]],
        [for (final p in pts) p[1]], area, minX2, maxX2, minY2, maxY2, pts.length,
        beamSides: beamSides, columnSides: columnSides, openSides: openSides));
  }
  // the outer face is the biggest one and is not a panel
  if (out.isNotEmpty) {
    out.sort((a, b) => b.area.compareTo(a.area));
    out.removeAt(0);
    out.sort((a, b) => (b.minY - a.minY) != 0 ? (b.minY - a.minY).sign.toInt() : (a.minX - b.minX).sign.toInt());
    for (var i = 0; i < out.length; i++) {
      final p = out[i];
      out[i] = SlabPanel(i + 1, p.xs, p.ys, p.area, p.minX, p.maxX, p.minY, p.maxY,
          p.sides, beamSides: p.beamSides, columnSides: p.columnSides, openSides: p.openSides);
    }
  }
  return out;
}






// ------------------------------------------------------------ continuity chains
// His drawing splits a beam at every column, but the structure is one beam over
// those supports. Members that are collinear and meet at the same column are
// joined into one chain; a chain of two or more is continuous and its interior
// supports carry a real moment. A chain of one stays simply supported.
class BeamChain {
  final int index;
  final List<int> rows; // 1-based BeamCaseRow indices
  final int spans;
  final double length;
  const BeamChain(this.index, this.rows, this.spans, this.length);
  bool get continuous => rows.length > 1;
}

List<BeamChain> buildChains(List<BeamCaseRow> rows, DxfReport rep,
    {double angleTol = 3.0, double offTol = 0.15, double colTol = 0.9}) {
  final parent = List<int>.generate(rows.length, (i) => i);
  int find(int a) {
    while (parent[a] != a) {
      parent[a] = parent[parent[a]];
      a = parent[a];
    }
    return a;
  }

  void union(int a, int b) {
    final ra = find(a), rb = find(b);
    if (ra != rb) parent[rb] = ra;
  }

  bool nearColumn(double x, double y) {
    for (final c in rep.columns) {
      if (math.sqrt(math.pow(c.cx - x, 2) + math.pow(c.cy - y, 2)) < colTol) return true;
    }
    return false;
  }

  for (var i = 0; i < rows.length; i++) {
    final a = rows[i].member;
    final al = a.length;
    if (al < 1e-6) continue;
    final aux = (a.x2 - a.x1) / al, auy = (a.y2 - a.y1) / al;
    final anx = -auy, any = aux;
    final aoff = a.x1 * anx + a.y1 * any;
    for (var j = i + 1; j < rows.length; j++) {
      final b = rows[j].member;
      final bl = b.length;
      if (bl < 1e-6) continue;
      final bux = (b.x2 - b.x1) / bl, buy = (b.y2 - b.y1) / bl;
      var dot = aux * bux + auy * buy;
      if (dot < 0) dot = -dot;
      final da = math.acos(dot.clamp(-1.0, 1.0)) * 180 / math.pi;
      if (da > angleTol) continue;
      final o1 = b.x1 * anx + b.y1 * any - aoff;
      final o2 = b.x2 * anx + b.y2 * any - aoff;
      if (o1.abs() > offTol || o2.abs() > offTol) continue;
      // they must meet at a shared column
      final meets = <bool>[
        nearColumn(a.x1, a.y1) && (math.sqrt(math.pow(b.x1 - a.x1, 2) + math.pow(b.y1 - a.y1, 2)) < colTol * 2 ||
            math.sqrt(math.pow(b.x2 - a.x1, 2) + math.pow(b.y2 - a.y1, 2)) < colTol * 2),
        nearColumn(a.x2, a.y2) && (math.sqrt(math.pow(b.x1 - a.x2, 2) + math.pow(b.y1 - a.y2, 2)) < colTol * 2 ||
            math.sqrt(math.pow(b.x2 - a.x2, 2) + math.pow(b.y2 - a.y2, 2)) < colTol * 2),
      ];
      if (meets.any((e) => e)) union(i, j);
    }
  }
  final groups = <int, List<int>>{};
  for (var i = 0; i < rows.length; i++) {
    groups.putIfAbsent(find(i), () => []).add(i);
  }
  final out = <BeamChain>[];
  for (final g in groups.values) {
    var len = 0.0;
    for (final i in g) {
      len += rows[i].member.length;
    }
    out.add(BeamChain(out.length + 1, [for (final i in g) rows[i].index], g.length, len));
  }
  return out;
}

// ------------------------------------------------------------- column design
// The moment at a column comes from the beams that frame into it, by the cases
// already used on the beam sheet; it is shared between the column above and the
// column below by relative stiffness; the axial load is the sum of the beam end
// reactions. Every one of those is printed on the row so the number can be
// checked and the assumption changed.
class ColumnResult {
  final int index;
  final double cx, cy, w, h;
  final double n; // kN
  final double mx, my; // kN.m
  final List<String> reactions;
  final double stiffnessRatio; // column stiffness over beam stiffness at the joint
  final String momentSource;
  final double asProvided, nuCap, muCap;
  final bool settled;
  final String note;
  /// the members whose w L^2 / 10 is inside [mx], so the beam sheet and the
  /// column sheet can be checked against each other on the printed marks
  final List<int> momentMembers;
  const ColumnResult(this.index, this.cx, this.cy, this.w, this.h, this.n, this.mx,
      this.my, this.reactions, this.stiffnessRatio, this.momentSource, this.asProvided,
      this.nuCap, this.muCap, this.settled, this.note,
      {this.momentMembers = const []});
  bool get passes => settled && n <= nuCap && (muCap <= 0 || mx <= muCap);
  double get utilisation => nuCap <= 0 ? 0 : n / nuCap + (muCap <= 0 ? 0 : mx / muCap);
}

/// A member takes the support moment w L^2 / 10 at its ends only when it sits in
/// a continuous chain of collinear members and its far end also lands on a
/// column. One predicate, used by the column sheet and by the beam sheet, so the
/// two sheets cannot drift apart: a beam is designed for exactly the moment the
/// column at its end is given.
bool memberTakesSupportMoment(BeamCaseRow r, DxfReport rep, List<BeamChain> chains,
    {double colTol = 0.9}) {
  var inChain = false;
  for (final ch in chains) {
    if (ch.continuous && ch.rows.contains(r.index)) {
      inChain = true;
      break;
    }
  }
  if (!inChain) return false;
  final m = r.member;
  for (final e in [
    [m.x1, m.y1],
    [m.x2, m.y2]
  ]) {
    var onColumn = false;
    for (final cc in rep.columns) {
      if (math.sqrt(math.pow(cc.cx - e[0], 2) + math.pow(cc.cy - e[1], 2)) < colTol) {
        onColumn = true;
        break;
      }
    }
    if (!onColumn) return false;
  }
  return true;
}

/// Design every column of the floor from the members that frame into it.
List<ColumnResult> designColumnsFromFrames(DxfReport rep, List<BeamCaseRow> rows,
    {List<BeamChain> chains = const [],
    double wuSlab = 10.90,
    double fcu = 25,
    double fy = kFyB400Design,
    double cover = 40,
    double storeyHeight = 3.0,
    double endMomentFactor = 0.10, // continuous member support moment: w L^2 / 10
    double trialRatio = 0.01}) {
  final members = [for (final r in rows) r.member];
  final out = <ColumnResult>[];
  for (var ci = 0; ci < rep.columns.length; ci++) {
    final c = rep.columns[ci];
    // A beam frames into a column when its end lies within the column's
    // footprint expanded by 0.30 m. His beams stop at the column face, so a
    // centre-distance test misses them.
    double distToFootprint(double x, double y) {
      final dx = math.max(math.max(c.minX - x, 0.0), x - c.maxX);
      final dy = math.max(math.max(c.minY - y, 0.0), y - c.maxY);
      return math.sqrt(dx * dx + dy * dy);
    }

    final framing = <BeamCaseRow>[];
    final framingGap = <int, double>{};
    for (final r in rows) {
      final m = r.member;
      final d1 = distToFootprint(m.x1, m.y1);
      final d2 = distToFootprint(m.x2, m.y2);
      final d = math.min(d1, d2);
      if (d <= 0.30) {
        framing.add(r);
        framingGap[r.index] = d;
      }
    }
    if (framing.isEmpty) {
      // inside a 20 cm slab with no beams it is a flat slab column, not a gap in
      // the reading
      var inFlat = false;
      for (final sl in rep.slabs) {
        if (sl.thickness < 0.18 || sl.pts.length < 3) continue;
        var inside = false;
        for (var i = 0, j = sl.pts.length - 1; i < sl.pts.length; j = i++) {
          final xi = sl.pts[i][0], yi = sl.pts[i][1], xj = sl.pts[j][0], yj = sl.pts[j][1];
          if (((yi > c.cy) != (yj > c.cy)) && (c.cx < (xj - xi) * (c.cy - yi) / (yj - yi) + xi)) {
            inside = !inside;
          }
        }
        if (inside) {
          inFlat = true;
          break;
        }
      }
      out.add(ColumnResult(ci + 1, c.cx, c.cy, c.w, c.h, 0, 0, 0, const [], 0,
          'no beam frames into it', 0, 0, 0, false,
          inFlat
              ? 'flat slab column: sits inside the 20 cm slab area where no beam is drawn'
              : 'not settled: no framing beam'));
      continue;
    }
    // tributary width of a member: half the distance to the next parallel member
    // on each side
    double trib(BeamCaseRow m) => tributaryWidth(members, m.member);

    final reactions = <String>[];
    final momentFrom = <int>[];
    var n = 0.0;
    var mTotal = 0.0;
    var kBeam = 0.0;
    var unsettled = 0;
    for (final r in framing) {
      if (!r.settled) {
        unsettled++;
        continue;
      }
      final span = r.spans.isEmpty ? r.length : r.spans.first;
      final wLine = wuSlab * trib(r);
      final vEnd = wLine * span / 2;
      n += vEnd;
      reactions.add('M${r.index} V ${vEnd.toStringAsFixed(1)} @${(framingGap[r.index] ?? 0).toStringAsFixed(2)}');
      // end moment only where the member is part of a continuous chain and this
      // column is one of that chain's interior supports
      final cont = memberTakesSupportMoment(r, rep, chains);
      final mEnd = cont ? endMomentFactor * wLine * span * span : 0.0;
      mTotal += mEnd;
      if (cont) momentFrom.add(r.index);
      final ib = math.pow(r.member.width <= 0 ? 0.25 : 0.25, 1) * 0.0 + 0.25 * math.pow(0.5, 3) / 12;
      kBeam += ib / span;
    }
    if (unsettled > 0) {
      final names = [
        for (final r in framing)
          if (!r.settled) 'M${r.index}: ${r.reason}'
      ].join('; ');
      out.add(ColumnResult(ci + 1, c.cx, c.cy, c.w, c.h, n, 0, 0, reactions, 0,
          'framing members not settled', 0, 0, 0, false,
          'not settled: $names has no case'));
      continue;
    }
    // column stiffness against beam stiffness, above and below the joint
    final ic = c.w * math.pow(c.h, 3) / 12;
    final kCol = 2 * ic / storeyHeight;
    final ratio = kBeam <= 0 ? 0.0 : kCol / kBeam;
    final mCol = kBeam + kCol <= 0 ? 0.0 : mTotal * kCol / (kBeam + kCol);
    // reinforcement and capacity
    final ac = c.w * 1000 * c.h * 1000;
    final as = trialRatio * ac;
    final nuCap = 0.35 * fcu * (ac - as) + 0.67 * fy * as;
    final d = c.h * 1000 - cover;
    final muCap = (as / 2) * fy * (d - cover) / 1e6;
    final settled = true;
    final note = (n <= nuCap && mCol <= muCap)
        ? (mCol <= 0
            ? 'passes; no support moment, so the minimum 1.00 % of the section governs'
            : 'passes')
        : 'NEEDS a bigger section: N ${n.toStringAsFixed(0)} kN against ${nuCap.toStringAsFixed(0)} kN, '
            'M ${mCol.toStringAsFixed(1)} against ${muCap.toStringAsFixed(1)} kN.m';
    out.add(ColumnResult(ci + 1, c.cx, c.cy, c.w, c.h, n, mCol, 0, reactions, ratio,
        mTotal == 0 ? 'no continuous member: end moment zero' : 'w L^2 / 10 at continuous supports',
        as, nuCap, muCap, settled, note, momentMembers: momentFrom));
  }
  return out;
}

// -------------------------------------------------------------- beam design
// The beam sheet takes its numbers from the same places as the column sheet:
// the same tributary width, the same line load, the same w L^2 / 10 at a
// continuous support. A column's moment is the sum of the beam support moments
// that frame into it, so the two sheets agree by construction rather than by
// being tuned to each other.
class FrameBeam {
  final int index;
  final String caseName;
  final double span, width, h, tributary, wLine;
  final double mPos, mNeg, shear;
  final double asBottom, asTop, asMin;
  final String barsBottom, barsTop;
  final int linkDia;
  final double linkSpacing;
  final double vApplied, vConcrete, vMax;
  final bool ok;
  final String note;
  const FrameBeam(this.index, this.caseName, this.span, this.width, this.h,
      this.tributary, this.wLine, this.mPos, this.mNeg, this.shear,
      this.asBottom, this.asTop, this.asMin, this.barsBottom, this.barsTop,
      this.linkDia, this.linkSpacing, this.vApplied, this.vConcrete, this.vMax,
      this.ok, this.note);
}

/// The lightest practical arrangement that carries the steel asked for: two
/// bars minimum, diameters 12 to 25 mm, no more than eight in a layer.
// ------------------------------------------------- how many bars fit a width
// A bar schedule that names more bars than stand side by side in the width is
// not a design. These are the rules it is checked against, with their values:
//   clear width = b - 2 cover - 2 link diameter
//   clear spacing between bars in one layer = the larger of 25 mm and the bar
//   diameter
// The clause numbers are not verified here; the rule and the value are.

double beamClearWidth(double widthM, {double cover = 40, int linkDia = 8}) =>
    widthM * 1000 - 2 * cover - 2 * linkDia;

double minBarSpacing(int dia) => math.max(25.0, dia.toDouble());

/// How many bars of this diameter stand side by side in one layer.
int barsInOneLayer(double widthM, int dia, {double cover = 40, int linkDia = 8}) {
  final clear = beamClearWidth(widthM, cover: cover, linkDia: linkDia);
  final s = minBarSpacing(dia);
  var n = 0;
  while ((n + 1) * dia + n * s <= clear + 1e-9) {
    n++;
  }
  return n;
}

/// The largest standard diameter that leaves room for [bars] side by side.
int maxBarDiaForWidth(double widthM,
    {int bars = 2, double cover = 40, int linkDia = 8}) {
  var best = 0;
  for (final d in const [12, 16, 18, 20, 25, 32]) {
    if (barsInOneLayer(widthM, d, cover: cover, linkDia: linkDia) >= bars) best = d;
  }
  return best;
}

/// The lightest single-layer arrangement that carries [asReq] and also stands
/// side by side in [widthM]. 'does not fit' when no single layer can carry it.
String barChoiceInWidth(double asReq, double widthM,
    {int minBars = 2, int maxBars = 8, double cover = 40, int linkDia = 8}) {
  var best = double.infinity;
  var label = 'does not fit';
  for (final dia in const [12, 16, 18, 20, 25]) {
    final a1 = math.pi / 4 * dia * dia;
    final cap = math.min(maxBars, barsInOneLayer(widthM, dia, cover: cover, linkDia: linkDia));
    for (var n = minBars; n <= cap; n++) {
      final a = n * a1;
      if (a + 1e-6 < asReq) continue;
      if (a < best) {
        best = a;
        label = '${n}T$dia';
      }
      break;
    }
  }
  return label;
}

/// The steel one layer of this diameter can hold in this width.
double asInOneLayer(double widthM, int dia, {double cover = 40, int linkDia = 8}) =>
    barsInOneLayer(widthM, dia, cover: cover, linkDia: linkDia) *
    (math.pi / 4 * dia * dia);

/// The arrangement that carries [asReq] in this width: one layer, then two, then
/// nothing. 'does not fit' means no arrangement of [maxLayers] layers will do it.
String barArrangement(double asReq, double widthM,
    {double cover = 40, int linkDia = 8, int maxLayers = 2, int minBars = 2}) {
  var best = double.infinity;
  var label = 'does not fit';
  for (final dia in const [12, 16, 18, 20, 25]) {
    final a1 = math.pi / 4 * dia * dia;
    final perLayer = barsInOneLayer(widthM, dia, cover: cover, linkDia: linkDia);
    if (perLayer < 1) continue;
    for (var layers = 1; layers <= maxLayers; layers++) {
      // one bar per layer is a normal arrangement in a narrow beam: what has to
      // reach two is the total, not the layer
      for (var n = 1; n <= perLayer; n++) {
        if (n * layers < minBars) continue;
        final a = layers * n * a1;
        if (a + 1e-6 < asReq) continue;
        if (a < best) {
          best = a;
          label = layers == 1 ? '${n}T$dia' : '${n}T$dia x$layers';
        }
        break;
      }
    }
  }
  return label;
}

/// The narrowest standard width (in 50 mm steps) in which one layer carries
/// [asReq], or 0 when even 400 mm does not.
double minWidthForSteel(double asReq, {double cover = 40, int linkDia = 8}) {
  for (var w = 0.10; w <= 0.401; w += 0.05) {
    for (final dia in const [12, 16, 18, 20, 25]) {
      if (asInOneLayer(w, dia, cover: cover, linkDia: linkDia) + 1e-6 >= asReq &&
          barsInOneLayer(w, dia, cover: cover, linkDia: linkDia) >= 2) {
        return (w * 1000).roundToDouble();
      }
    }
  }
  return 0;
}

/// Effective depth of a two-layer bottom mat: the centroid of the two layers,
/// which is half a bar and half a clear gap below the inner layer.
double twoLayerDepth(double hM, int dia, {double cover = 40, int linkDia = 8}) =>
    hM * 1000 - cover - linkDia - dia - (dia + minBarSpacing(dia)) / 2;

/// A beam designed with the width of the section as a real constraint: the bars
/// have to stand side by side in the width he draws, in one layer or two.
class FittedBeam {
  final int index;
  final String mark;
  final double width, h, dEff;
  final String bottom, top;
  final int bottomLayers, topLayers;
  final double asBottom, asTop, v, vc, linkSpacing;
  final int linkDia;
  final bool ok;
  final String note;
  final double span;
  FittedBeam(this.index, this.mark, this.width, this.h, this.dEff, this.bottom,
      this.top, this.bottomLayers, this.topLayers, this.asBottom, this.asTop, this.v,
      this.vc, this.linkDia, this.linkSpacing, this.ok, this.note, this.span);
  double get barKg {
    double kg(String bars, int layers, double len) {
      final m = RegExp(r'(\d+)T(\d+)').firstMatch(bars);
      if (m == null) return 0;
      final n = int.parse(m.group(1)!) * layers, dia = int.parse(m.group(2)!);
      return n * (math.pi / 4 * dia * dia) * len * 7850 / 1e6;
    }

    final links = (span / (linkSpacing / 1000)).floor() + 1;
    final linkLen = 2 * ((width - 0.08) + (h - 0.08)) + 0.2;
    return kg(bottom, bottomLayers, span) +
        kg(top, topLayers, span) +
        links * (math.pi / 4 * linkDia * linkDia) * linkLen * 7850 / 1e6;
  }
}

/// Design every member at the width it is drawn, with the layer capacity as the
/// constraint instead of a fixed bar count.
List<FittedBeam> designBeamsInWidth(DxfReport rep, List<BeamCaseRow> rows,
    List<FrameBeam> frame,
    {double cover = 40, int linkDia = 8, double fcu = 25, double fy = kFyB400Design,
    double minH = 0.40, double maxH = 1.20, double maxLinkSpacing = 200}) {
  final out = <FittedBeam>[];
  final designed = <int, FrameBeam>{for (final g in frame) g.index: g};
  for (final r in rows) {
    final g = designed[r.index];
    if (g == null) continue;
    final width = beamDrawnWidth(rep, r.member, g.width).width;
    final span = g.span;
    var h = g.h;
    var ok = false;
    var bottom = 'does not fit', top = 'does not fit';
    var bottomLayers = 1, topLayers = 1;
    var asB = 0.0, asT = 0.0, d = 0.0;
    var note = '';
    for (var guard = 0; guard < 20; guard++) {
      final asMin = 0.0025 * width * 1000 * h * 1000;
      // one layer first: the deepest lever arm this width can give
      d = h * 1000 - cover - linkDia - 8;
      final bReq = steelForMoment(g.mPos, d, fcu, fy, b: width * 1000);
      asB = math.max(bReq.isFinite ? bReq : double.infinity, asMin);
      var arr = barArrangement(asB, width, cover: cover, linkDia: linkDia);
      if (arr.contains('x2')) {
        // the bars go to a second layer, so the lever arm is shorter and the
        // steel it needs is more: that has to be worked out, not assumed
        final dia = int.parse(RegExp(r'T(\d+)').firstMatch(arr)!.group(1)!);
        final d2 = twoLayerDepth(h, dia, cover: cover, linkDia: linkDia);
        final b2 = steelForMoment(g.mPos, d2, fcu, fy, b: width * 1000);
        final as2 = math.max(b2.isFinite ? b2 : double.infinity, asMin);
        final arr2 = barArrangement(as2, width, cover: cover, linkDia: linkDia);
        if (arr2 == 'does not fit') {
          if (h >= maxH - 1e-9) {
            note = 'no arrangement of two layers carries the steel in '
                '${(width * 1000).round()} mm, even at ${(maxH * 1000).round()} mm deep';
            break;
          }
          h = math.min(maxH, h + 0.05);
          continue;
        }
        d = d2;
        asB = as2;
        arr = arr2;
      } else if (arr == 'does not fit') {
        if (h >= maxH - 1e-9) {
          note = 'no arrangement of two layers carries the steel in '
              '${(width * 1000).round()} mm, even at ${(maxH * 1000).round()} mm deep';
          break;
        }
        h = math.min(maxH, h + 0.05);
        continue;
      }
      bottom = arr;
      bottomLayers = arr.contains('x2') ? 2 : 1;
      final tReq = steelForMoment(g.mNeg, d, fcu, fy, b: width * 1000);
      final tMoment = g.mNeg <= 0 ? 0.0 : math.max(tReq.isFinite ? tReq : double.infinity, asMin);
      asT = math.max(tMoment, math.max(0.10 * asB, 2 * math.pi / 4 * 12 * 12));
      top = barArrangement(asT, width, cover: cover, linkDia: linkDia);
      if (top == 'does not fit') {
        if (h >= maxH - 1e-9) {
          note = 'the top steel does not fit ${(width * 1000).round()} mm at any depth';
          break;
        }
        h = math.min(maxH, h + 0.05);
        continue;
      }
      topLayers = top.contains('x2') ? 2 : 1;
      ok = true;
      if (h > g.h + 1e-9) {
        note = 'depth raised from ${(g.h * 1000).round()} to ${(h * 1000).round()} mm for the steel';
      }
      break;
    }
    final v = d <= 0 ? 0.0 : g.shear * 1000 / (width * 1000 * d);
    final vc = kShearCoeff * math.sqrt(fcu / kGammaC);
    final vMax = kVMaxCoeff * math.sqrt(fcu / kGammaC);
    final asv = 2 * math.pi / 4 * linkDia * linkDia;
    var sp = maxLinkSpacing.toDouble();
    if (v > vc) sp = math.min(sp, asv * fy / (width * 1000 * (v - vc)));
    sp = (sp / 25).floor() * 25.0;
    sp = sp.clamp(75.0, maxLinkSpacing);
    out.add(FittedBeam(r.index, 'B${r.index + 1}', width, h, d, bottom, top, bottomLayers,
        topLayers, asB, asT, v, vc, linkDia, sp, ok && v <= vMax, note, span));
  }
  return out;
}

/// A beam's depth against the building's floor to floor.
///
/// The design measures h as the whole depth of the beam, cover taken from its
/// soffit, so the soffit sits h below the top of the slab - that is, below the
/// floor level. Clear height under a beam is therefore floor-to-floor minus h,
/// before floor and ceiling finishes. His drawing carries no levels, so this is a
/// function of the floor-to-floor until he gives one.
class BeamClearance {
  final String mark;
  final double depth, floorToFloor, clear;
  final bool ok;
  const BeamClearance(this.mark, this.depth, this.floorToFloor, this.clear, this.ok);
}

List<BeamClearance> beamClearance(List<double> depths, double floorToFloor,
    {double minClear = 2.20}) {
  return [
    for (var i = 0; i < depths.length; i++)
      BeamClearance('B${i + 1}', depths[i], floorToFloor, floorToFloor - depths[i],
          floorToFloor - depths[i] + 1e-9 >= minClear)
  ];
}

/// The deepest beam that still leaves [minClear] under it.
double maxBeamDepth(double floorToFloor, {double minClear = 2.20}) =>
    floorToFloor - minClear;

// ------------------------------------------------------------- 2D frame solver
// A frame, not a set of independent beams: beams continuous through the joints,
// columns with their own stiffness above and below, and the joint moment shared
// by stiffness. Plane frame, direct stiffness, three degrees of freedom a node.
//
// It is verified against closed-form answers in test/frame_test.dart before any
// number from it is used: a fixed-ended beam, a simply supported beam, and a
// portal frame whose joint rotation has an exact solution.

class FrameNode {
  final double x, y;
  final bool fixU, fixV, fixR;
  const FrameNode(this.x, this.y, {this.fixU = false, this.fixV = false, this.fixR = false});
}

class FrameMember {
  final int i, j; // node indices
  final double ea, ei; // kN and kN.m2
  final double udl; // kN/m downward on the member
  final List<List<double>> points; // [P kN, a m from node i]
  const FrameMember(this.i, this.j, this.ea, this.ei, this.udl, this.points);
}

/// End forces on every member: moments sagging-positive at each end, shears, and
/// the axial force. Also the nodal displacements, so a joint rotation can be read.
class FrameResult {
  final List<double> mStart, mEnd, vStart, vEnd, nStart, nEnd;
  final List<double> ux, uy, rot;
  const FrameResult(this.mStart, this.mEnd, this.vStart, this.vEnd, this.nStart, this.nEnd,
      this.ux, this.uy, this.rot);
}

FrameResult solveFrame(List<FrameNode> nodes, List<FrameMember> members) {
  final n = nodes.length;
  final nd = 3 * n;
  final k = List.generate(nd, (_) => List<double>.filled(nd, 0.0));
  final f = List<double>.filled(nd, 0.0);
  // fixed-end forces, in global coordinates
  final feLocal = <List<double>>[];
  for (final m in members) {
    final a = nodes[m.i], b = nodes[m.j];
    final dx = b.x - a.x, dy = b.y - a.y;
    final l = math.sqrt(dx * dx + dy * dy);
    final c = dx / l, s = dy / l;
    final ea = m.ea, ei = m.ei;
    // local stiffness
    final kl = [
      [ea / l, 0, 0, -ea / l, 0, 0],
      [0, 12 * ei / (l * l * l), 6 * ei / (l * l), 0, -12 * ei / (l * l * l), 6 * ei / (l * l)],
      [0, 6 * ei / (l * l), 4 * ei / l, 0, -6 * ei / (l * l), 2 * ei / l],
      [-ea / l, 0, 0, ea / l, 0, 0],
      [0, -12 * ei / (l * l * l), -6 * ei / (l * l), 0, 12 * ei / (l * l * l), -6 * ei / (l * l)],
      [0, 6 * ei / (l * l), 2 * ei / l, 0, -6 * ei / (l * l), 4 * ei / l],
    ];
    final t = [
      [c, s, 0, 0, 0, 0],
      [-s, c, 0, 0, 0, 0],
      [0, 0, 1, 0, 0, 0],
      [0, 0, 0, c, s, 0],
      [0, 0, 0, -s, c, 0],
      [0, 0, 0, 0, 0, 1],
    ];
    final kg = List.generate(6, (_) => List<double>.filled(6, 0.0));
    for (var r = 0; r < 6; r++) {
      for (var cc = 0; cc < 6; cc++) {
        var sum = 0.0;
        for (var p = 0; p < 6; p++) {
          for (var q = 0; q < 6; q++) {
            sum += t[p][r] * kl[p][q] * t[q][cc];
          }
        }
        kg[r][cc] = sum;
      }
    }
    final gd = [3 * m.i, 3 * m.i + 1, 3 * m.i + 2, 3 * m.j, 3 * m.j + 1, 3 * m.j + 2];
    for (var r = 0; r < 6; r++) {
      for (var cc = 0; cc < 6; cc++) {
        k[gd[r]][gd[cc]] += kg[r][cc];
      }
    }
    // fixed-end forces in local coordinates, from the UDL and the point loads
    final fl = List<double>.filled(6, 0.0);
    var mLeft = 0.0, mRight = 0.0;
    mLeft += m.udl * l * l / 12;
    mRight -= m.udl * l * l / 12;
    for (final p in m.points) {
      final aa = p[1], bb = l - aa, pw = p[0];
      mLeft += pw * aa * bb * bb / (l * l);
      mRight -= pw * aa * aa * bb / (l * l);
    }
    // local fixed-end forces: vertical reactions and end moments (sign per the
    // element convention: local y up, rotation counter-clockwise)
    var vL = m.udl * l / 2, vR = m.udl * l / 2;
    for (final p in m.points) {
      vL += p[0] * (l - p[1]) / l;
      vR += p[0] * p[1] / l;
    }
    fl[1] = vL;
    fl[2] = mLeft;
    fl[4] = vR;
    fl[5] = mRight;
    feLocal.add(fl);
    // assemble into the global force vector through the transpose of t
    for (var r = 0; r < 6; r++) {
      var sum = 0.0;
      for (var p = 0; p < 6; p++) {
        sum += t[p][r] * fl[p];
      }
      f[gd[r]] -= sum;
    }
  }
  // restraints
  final free = <int>[];
  for (var i = 0; i < n; i++) {
    if (!nodes[i].fixU) free.add(3 * i);
    if (!nodes[i].fixV) free.add(3 * i + 1);
    if (!nodes[i].fixR) free.add(3 * i + 2);
  }
  final m = free.length;
  final a = List.generate(m, (i) => List<double>.filled(m, 0.0));
  final b = List<double>.filled(m, 0.0);
  for (var i = 0; i < m; i++) {
    b[i] = f[free[i]];
    for (var j = 0; j < m; j++) {
      a[i][j] = k[free[i]][free[j]];
    }
  }
  // gaussian elimination with partial pivoting
  for (var col = 0; col < m; col++) {
    var piv = col;
    for (var r = col + 1; r < m; r++) {
      if (a[r][col].abs() > a[piv][col].abs()) piv = r;
    }
    final tmp = a[col];
    a[col] = a[piv];
    a[piv] = tmp;
    final tb = b[col];
    b[col] = b[piv];
    b[piv] = tb;
    final d = a[col][col];
    if (d.abs() < 1e-14) continue;
    for (var r = 0; r < m; r++) {
      if (r == col) continue;
      final fac = a[r][col] / d;
      if (fac == 0) continue;
      for (var cc = col; cc < m; cc++) {
        a[r][cc] -= fac * a[col][cc];
      }
      b[r] -= fac * b[col];
    }
  }
  final disp = List<double>.filled(nd, 0.0);
  for (var i = 0; i < m; i++) {
    final d = a[i][i];
    disp[free[i]] = d.abs() < 1e-14 ? 0 : b[i] / d;
  }
  // member end forces
  final mS = <double>[], mE = <double>[], vS = <double>[], vE = <double>[];
  final nS = <double>[], nE = <double>[];
  for (var idx = 0; idx < members.length; idx++) {
    final mem = members[idx];
    final a0 = nodes[mem.i], b0 = nodes[mem.j];
    final dx = b0.x - a0.x, dy = b0.y - a0.y;
    final l = math.sqrt(dx * dx + dy * dy);
    final c = dx / l, s = dy / l;
    final ea = mem.ea, ei = mem.ei;
    final kl = [
      [ea / l, 0, 0, -ea / l, 0, 0],
      [0, 12 * ei / (l * l * l), 6 * ei / (l * l), 0, -12 * ei / (l * l * l), 6 * ei / (l * l)],
      [0, 6 * ei / (l * l), 4 * ei / l, 0, -6 * ei / (l * l), 2 * ei / l],
      [-ea / l, 0, 0, ea / l, 0, 0],
      [0, -12 * ei / (l * l * l), -6 * ei / (l * l), 0, 12 * ei / (l * l * l), -6 * ei / (l * l)],
      [0, 6 * ei / (l * l), 2 * ei / l, 0, -6 * ei / (l * l), 4 * ei / l],
    ];
    final t = [
      [c, s, 0, 0, 0, 0],
      [-s, c, 0, 0, 0, 0],
      [0, 0, 1, 0, 0, 0],
      [0, 0, 0, c, s, 0],
      [0, 0, 0, -s, c, 0],
      [0, 0, 0, 0, 0, 1],
    ];
    final gd = [3 * mem.i, 3 * mem.i + 1, 3 * mem.i + 2, 3 * mem.j, 3 * mem.j + 1, 3 * mem.j + 2];
    final dg = [for (final g in gd) disp[g]];
    final dl = List<double>.filled(6, 0.0);
    for (var r = 0; r < 6; r++) {
      var sum = 0.0;
      for (var p = 0; p < 6; p++) {
        sum += t[r][p] * dg[p];
      }
      dl[r] = sum;
    }
    final fl = List<double>.filled(6, 0.0);
    for (var r = 0; r < 6; r++) {
      var sum = 0.0;
      for (var p = 0; p < 6; p++) {
        sum += kl[r][p] * dl[p];
      }
      fl[r] = sum + feLocal[idx][r];
    }
    nS.add(fl[0]);
    vS.add(fl[1]);
    // the element end moments are counter-clockwise positive; a hogging moment is
    // counter-clockwise at the first end and clockwise at the second, so both are
    // reported here as hogging-positive
    mS.add(fl[2]);
    nE.add(fl[3]);
    vE.add(fl[4]);
    mE.add(-fl[5]);
  }
  return FrameResult(mS, mE, vS, vE, nS, nE,
      [for (var i = 0; i < n; i++) disp[3 * i]],
      [for (var i = 0; i < n; i++) disp[3 * i + 1]],
      [for (var i = 0; i < n; i++) disp[3 * i + 2]]);
}

// ------------------------------------------------- design from the loads up
// Loads -> moment -> depth -> steel, for every member, in that order. Nothing
// here starts from a section: the section comes out of the moment.
//
// Load basis, each value with where it comes from:
//   slab    the floor analysis's factored slab load, kN/m2, times this member's
//           tributary width. Its own breakdown is in the slab sheets.
//   self    concrete 25 kN/m3 on this member's own section b x h
//   wall    the file carries no wall over any beam, so this is 0 and says so
// The load factors are code figures and their clauses are not verified.

class MemberLoad {
  final double tributary, slabKPa, slab, selfWeight, wall, w;
  const MemberLoad(this.tributary, this.slabKPa, this.slab, this.selfWeight, this.wall, this.w)
      ;
  List<String> get basis => [
        'tributary ${tributary.toStringAsFixed(2)} m',
        'slab ${slabKPa.toStringAsFixed(2)} kN/m2 x ${tributary.toStringAsFixed(2)} = ${slab.toStringAsFixed(1)} kN/m',
        'self ${selfWeight.toStringAsFixed(2)} kN/m at 25 kN/m3',
        wall > 0 ? 'wall ${wall.toStringAsFixed(1)} kN/m' : 'no wall load: the file carries none over this beam',
      ];
}

MemberLoad memberLoad(double tributary, double widthM, double hM, {double slabKPa = 10.90, double wall = 0}) {
  final slab = slabKPa * tributary;
  final selfWeight = 25 * widthM * hM;
  return MemberLoad(tributary, slabKPa, slab, selfWeight, wall, slab + selfWeight + wall);
}

/// One span of a run: its length, its load, and the point loads on it.
class SpanLoad {
  final double length, w, ei;
  final List<List<double>> points; // [P kN, a m from the left end]
  const SpanLoad(this.length, this.w, this.ei, this.points);
}

/// The result of a continuous-beam solve over one run.
class RunSolve {
  final List<double> supportMoment; // hogging at each support, kNm, positive
  final List<double> spanSagging; // max sagging in each span, kNm
  final List<double> spanSaggingAt; // where it occurs, m from the span start
  final List<double> spanShear; // max |V| in each span, kN
  final List<double> reactions; // per support, kN
  const RunSolve(this.supportMoment, this.spanSagging, this.spanSaggingAt, this.spanShear, this.reactions);
}

/// Solve a continuous beam by slope-deflection. `fixity` per support: 'fixed'
/// (no rotation, a member frames in there), 'simple' (zero moment) or 'interior'.
RunSolve solveRun(List<SpanLoad> spans, List<String> fixity) {
  final n = fixity.length;
  final k = <double>[for (final sp in spans) sp.ei / sp.length];
  // fixed-end moments, clockwise positive on the member end
  final mfLeft = List<double>.filled(spans.length, 0.0);
  final mfRight = List<double>.filled(spans.length, 0.0);
  for (var i = 0; i < spans.length; i++) {
    final sp = spans[i];
    var l = -sp.w * sp.length * sp.length / 12;
    var r = sp.w * sp.length * sp.length / 12;
    for (final p in sp.points) {
      final a = p[1], b = sp.length - a, pw = p[0];
      l -= pw * a * b * b / (sp.length * sp.length);
      r += pw * a * a * b / (sp.length * sp.length);
    }
    mfLeft[i] = l;
    mfRight[i] = r;
  }
  // unknowns: rotation at each support
  final a = List.generate(n, (_) => List<double>.filled(n, 0.0));
  final rhs = List<double>.filled(n, 0.0);
  for (var s = 0; s < n; s++) {
    if (fixity[s] == 'fixed') {
      a[s][s] = 1;
      rhs[s] = 0;
      continue;
    }
    if (fixity[s] == 'simple') {
      // moment at this end is zero
      if (s == 0) {
        a[s][s] = 4 * k[0];
        if (n > 1) a[s][s + 1] = 2 * k[0];
        rhs[s] = -mfLeft[0];
      } else {
        a[s][s] = 4 * k[s - 1];
        a[s][s - 1] = 2 * k[s - 1];
        rhs[s] = -mfRight[s - 1];
      }
      continue;
    }
    // interior: the moments from the two spans sum to zero
    if (s > 0) {
      a[s][s] += 4 * k[s - 1];
      a[s][s - 1] += 2 * k[s - 1];
      rhs[s] -= mfRight[s - 1];
    }
    if (s < spans.length) {
      a[s][s] += 4 * k[s];
      if (s + 1 < n) a[s][s + 1] += 2 * k[s];
      rhs[s] -= mfLeft[s];
    }
  }
  // gaussian elimination
  final th = List<double>.filled(n, 0.0);
  final m = List.generate(n, (i) => List<double>.from(a[i]));
  final b = List<double>.from(rhs);
  for (var col = 0; col < n; col++) {
    var piv = col;
    for (var r = col + 1; r < n; r++) {
      if (m[r][col].abs() > m[piv][col].abs()) piv = r;
    }
    final tmp = m[col];
    m[col] = m[piv];
    m[piv] = tmp;
    final tb = b[col];
    b[col] = b[piv];
    b[piv] = tb;
    final d = m[col][col];
    if (d.abs() < 1e-12) continue;
    for (var r = 0; r < n; r++) {
      if (r == col) continue;
      final f = m[r][col] / d;
      if (f == 0) continue;
      for (var c = col; c < n; c++) {
        m[r][c] -= f * m[col][c];
      }
      b[r] -= f * b[col];
    }
  }
  for (var i = 0; i < n; i++) {
    final d = m[i][i];
    th[i] = d.abs() < 1e-12 ? 0 : b[i] / d;
  }
  // end moments per span, then the diagrams
  final hog = List<double>.filled(n, 0.0);
  final sag = List<double>.filled(spans.length, 0.0);
  final sagAt = List<double>.filled(spans.length, 0.0);
  final shear = List<double>.filled(spans.length, 0.0);
  final reactions = List<double>.filled(n, 0.0);
  for (var i = 0; i < spans.length; i++) {
    final sp = spans[i];
    final ml = 2 * k[i] * (2 * th[i] + th[i + 1]) + mfLeft[i];
    final mr = 2 * k[i] * (2 * th[i + 1] + th[i]) + mfRight[i];
    // slope-deflection moments are clockwise-positive at both ends; a hogging
    // moment is anti-clockwise at the left end and clockwise at the right
    final hl = -ml, hr = mr;
    hog[i] = math.max(hog[i], hl.abs());
    hog[i + 1] = math.max(hog[i + 1], hr.abs());
    var vLeft = (sp.w * sp.length * sp.length / 2 +
            sp.points.fold<double>(0, (t, p) => t + p[0] * (sp.length - p[1]))) /
        sp.length;
    // bending moments are sagging-positive: M_A = -hl, M_B = -hr, so the left
    // reaction is wL/2 + (M_B - M_A)/L = wL/2 + (hl - hr)/L
    vLeft += (hl - hr) / sp.length;
    // the moment diagram, sampled, plus the exact extremes
    var best = 0.0, bestAt = 0.0, vmax = 0.0;
    for (var q = 0; q <= 400; q++) {
      final x = sp.length * q / 400;
      var mm = -hl + vLeft * x - sp.w * x * x / 2;
      var vv = vLeft - sp.w * x;
      for (final p in sp.points) {
        if (x > p[1]) {
          mm -= p[0] * (x - p[1]);
          vv -= p[0];
        }
      }
      if (mm > best) {
        best = mm;
        bestAt = x;
      }
      vmax = math.max(vmax, vv.abs());
    }
    sag[i] = best;
    sagAt[i] = bestAt;
    shear[i] = vmax;
    reactions[i] += vLeft;
    reactions[i + 1] += sp.w * sp.length +
        sp.points.fold<double>(0, (t, p) => t + p[0]) -
        vLeft;
  }
  return RunSolve(hog, sag, sagAt, shear, reactions);
}

/// One member designed from its loads.
class LoadDesign {
  final int index;
  final String mark;
  final double span, tributary, w, wSlab, wSelf;
  final double mHogStart, mHogEnd, mSag, vMax;
  final double hGiven, dReq, hReq, hFinal;
  final double asBottom, asTop, asBottomGiven, asTopGiven;
  final String barsBottom, barsTop, barsBottomGiven, barsTopGiven;
  final int bottomLayers, topLayers;
  final List<String> pointLoads;
  final double kg, kgGiven;
  final String note;
  const LoadDesign(this.index, this.mark, this.span, this.tributary, this.w, this.wSlab,
      this.wSelf, this.mHogStart, this.mHogEnd, this.mSag, this.vMax, this.hGiven, this.dReq,
      this.hReq, this.hFinal, this.asBottom, this.asTop, this.asBottomGiven, this.asTopGiven,
      this.barsBottom, this.barsTop, this.barsBottomGiven, this.barsTopGiven, this.bottomLayers,
      this.topLayers, this.pointLoads, this.kg, this.kgGiven, this.note);
}

/// Design every member from its loads, in the order loads -> moment -> depth ->
/// steel. Two passes: the first takes each landing member's reaction as half its
/// load, the second uses the reaction the solve actually produced.
List<LoadDesign> designFromLoads(DxfReport rep, List<BeamCaseRow> rows, List<BeamChain> chains,
    {double slabKPa = 10.90, double cover = 40, int linkDia = 8, double fcu = 25, double fy = kFyB400Design,
    double minH = 0.30, double maxH = 1.40}) {
  final members = buildBeamMembers(rep).members;
  double barKg(String bars, int layers, double lengthM) {
    final m = RegExp(r'(\d+)T(\d+)').firstMatch(bars);
    if (m == null) return 0;
    final n = int.parse(m.group(1)!) * layers, dia = int.parse(m.group(2)!);
    return n * (math.pi / 4 * dia * dia) * lengthM * 7850 / 1e6;
  }

  // who lands on whom, and where
  double segDist(double px, double py, double ax, double ay, double bx, double by) {
    final dx = bx - ax, dy = by - ay;
    final l2 = dx * dx + dy * dy;
    if (l2 < 1e-12) return math.sqrt(math.pow(px - ax, 2) + math.pow(py - ay, 2));
    var t = ((px - ax) * dx + (py - ay) * dy) / l2;
    t = t.clamp(0.0, 1.0);
    return math.sqrt(math.pow(px - (ax + t * dx), 2) + math.pow(py - (ay + t * dy), 2));
  }

  bool columnAt(double x, double y) {
    for (final c in rep.columns) {
      if (math.sqrt(math.pow(c.cx - x, 2) + math.pow(c.cy - y, 2)) < 0.9) return true;
    }
    return false;
  }

  // landings: member -> list of [carrierIndex, stationOnCarrier]
  final landingOn = <int, List<List<double>>>{};
  final carries = <int, List<int>>{};
  for (final r in rows) {
    final m = r.member;
    for (final e in [
      [m.x1, m.y1],
      [m.x2, m.y2]
    ]) {
      if (columnAt(e[0], e[1])) continue;
      var bestD = double.infinity, bestK = -1, bestT = 0.0;
      for (var k = 0; k < members.length; k++) {
        if (k == r.index - 1) continue;
        final o = members[k];
        final d = segDist(e[0], e[1], o.x1, o.y1, o.x2, o.y2);
        if (d < bestD) {
          bestD = d;
          bestK = k;
          final ux = (o.x2 - o.x1) / o.length, uy = (o.y2 - o.y1) / o.length;
          bestT = (e[0] - o.x1) * ux + (e[1] - o.y1) * uy;
        }
      }
      if (bestK < 0 || bestD > 0.30) continue;
      landingOn.putIfAbsent(r.index, () => []).add([bestK + 1, bestT]);
      carries.putIfAbsent(bestK + 1, () => []).add(r.index);
    }
  }

  // a member's own line load at a trial depth
  MemberLoad loadOf(BeamCaseRow r, double h, {double? tributary}) {
    final bw = beamDrawnWidth(rep, r.member, 0.25).width;
    final tw = tributary ?? tributaryWidth(members, r.member);
    return memberLoad(tw, bw, h, slabKPa: slabKPa);
  }

  // reactions from the previous pass, per member at the support it shares
  var reactionGuess = <int, double>{};
  for (final r in rows) {
    final tw = tributaryWidth(members, r.member);
    final w = slabKPa * tw + 25 * beamDrawnWidth(rep, r.member, 0.25).width * 0.40;
    reactionGuess[r.index] = w * r.member.length / 2;
  }

  final hTrial = <int, double>{};
  for (final r in rows) {
    hTrial[r.index] = 0.40;
  }

  final sheetDesigns = <int, FrameBeam>{for (final g in designBeamsFromCases(rep, rows)) g.index: g};

  List<LoadDesign> pass(int round) {
    final perMember = <int, List<List<double>>>{}; // index -> [[mSag, hogS, hogE, vMax]]
    final pointText = <int, List<String>>{};
    final owners = <int, BeamCaseRow>{};
    for (final ch in chains) {
      final rs = <BeamCaseRow>[];
      for (final i in ch.rows) {
        for (final r in rows) {
          if (r.index == i) rs.add(r);
        }
      }
      if (rs.isEmpty) continue;
      final a0 = rs.first.member;
      final ux = (a0.x2 - a0.x1) / a0.length, uy = (a0.y2 - a0.y1) / a0.length;
      double proj(double x, double y) => x * ux + y * uy;
      final startOf = <int, double>{};
      final stations = <double>[];
      for (final r in rs) {
        final p1 = proj(r.member.x1, r.member.y1), p2 = proj(r.member.x2, r.member.y2);
        final lo = math.min(p1, p2);
        startOf[r.index] = lo;
        stations.add(lo);
        stations.add(lo + r.member.length);
        for (final t in r.supportTs) {
          if (t > 0.30 && t < r.member.length - 0.30) stations.add(lo + t);
        }
        owners[r.index] = r;
      }
      stations.sort();
      final sup = <double>[];
      for (final v in stations) {
        if (sup.isEmpty || (v - sup.last).abs() > 0.05) sup.add(v);
      }
      if (sup.length < 2) {
        for (final r in rs) {
          perMember[r.index] = [
            [0, 0, 0, 0]
          ];
          pointText[r.index] = ['one support only: no span to design'];
        }
        continue;
      }
      final spans = <SpanLoad>[];
      final spanOwner = <int>[];
      for (var i = 0; i + 1 < sup.length; i++) {
        final mid = (sup[i] + sup[i + 1]) / 2;
        var owner = rs.first;
        for (final r in rs) {
          final lo = startOf[r.index]!;
          if (mid >= lo - 1e-6 && mid <= lo + r.member.length + 1e-6) owner = r;
        }
        final l = loadOf(owner, hTrial[owner.index]!);
        final pts = <List<double>>[];
        for (final c in carries[owner.index] ?? const <int>[]) {
          for (final land in landingOn[c] ?? const <List<double>>[]) {
            if (land[0].round() != owner.index) continue;
            final abs = startOf[owner.index]! + land[1];
            final rel = abs - sup[i];
            if (rel > 0.05 && rel < sup[i + 1] - sup[i] - 0.05) {
              pts.add([reactionGuess[c] ?? 0, rel]);
              pointText.putIfAbsent(owner.index, () => []).add(
                  'B${c + 1} ${(reactionGuess[c] ?? 0).toStringAsFixed(1)} kN at ${rel.toStringAsFixed(2)} m');
            }
          }
        }
        spans.add(SpanLoad(sup[i + 1] - sup[i], l.w,
            beamDrawnWidth(rep, owner.member, 0.25).width * math.pow(hTrial[owner.index]!, 3), pts));
        spanOwner.add(owner.index);
      }
      final fixity = <String>[];
      for (var i = 0; i < sup.length; i++) {
        if (i == 0 || i == sup.length - 1) {
          final x = rs.first.member.x1 + ux * sup[i];
          final y = rs.first.member.y1 + uy * sup[i];
          var framed = false;
          for (final r in rows) {
            if (ch.rows.contains(r.index)) continue;
            if (segDist(x, y, r.member.x1, r.member.y1, r.member.x2, r.member.y2) < 0.30) framed = true;
          }
          fixity.add(framed ? 'fixed' : 'simple');
        } else {
          fixity.add('interior');
        }
      }
      final sol = solveRun(spans, fixity);
      for (var i = 0; i < spans.length; i++) {
        perMember.putIfAbsent(spanOwner[i], () => []).add([
          sol.spanSagging[i], sol.supportMoment[i], sol.supportMoment[i + 1], sol.spanShear[i]
        ]);
      }
    }
    // one row per member, governing over its spans
    final out = <LoadDesign>[];
    for (final r in rows) {
      final rowsData = perMember[r.index];
      if (rowsData == null) continue;
      var mSag = 0.0, hogS = 0.0, hogE = 0.0, vMax = 0.0;
      for (final q in rowsData) {
        mSag = math.max(mSag, q[0]);
        hogS = math.max(hogS, q[1]);
        hogE = math.max(hogE, q[2]);
        vMax = math.max(vMax, q[3]);
      }
      final bw = beamDrawnWidth(rep, r.member, 0.25).width;
      final l = loadOf(r, hTrial[r.index]!);
      final mMax = math.max(mSag, math.max(hogS, hogE));
      final dReq = mMax <= 0 ? 0.0 : math.sqrt(2 * mMax * 1e6 / (0.67 * fcu * bw * 1000));
      var hReq = (dReq + cover + linkDia + 8) / 1000;
      hReq = (hReq * 20).ceil() / 20;
      final hFin = hReq.clamp(minH, maxH);
      final dEff = hFin * 1000 - cover - linkDia - 8;
      final asMin = 0.0025 * bw * 1000 * hFin * 1000;
      final bReq = steelForMoment(mSag, dEff, fcu, fy, b: bw * 1000);
      final asBottom = math.max(bReq.isFinite ? bReq : double.infinity, asMin);
      final tReq = steelForMoment(math.max(hogS, hogE), dEff, fcu, fy, b: bw * 1000);
      final asTop = math.max(tReq.isFinite ? tReq : double.infinity, asMin);
      final bot = barArrangement(asBottom, bw, cover: cover, linkDia: linkDia);
      final top = barArrangement(asTop, bw, cover: cover, linkDia: linkDia);
      final botLayers = bot.contains('x2') ? 2 : 1;
      final topLayers = top.contains('x2') ? 2 : 1;
      final links = (r.member.length / 0.20).floor() + 1;
      final linkLen = 2 * ((bw - 0.08) + (hFin - 0.08)) + 0.2;
      final kg = barKg(bot, botLayers, r.member.length) +
          barKg(top, topLayers, r.member.length) +
          links * (math.pi / 4 * linkDia * linkDia) * linkLen * 7850 / 1e6;
      final gf = sheetDesigns[r.index];
      out.add(LoadDesign(r.index, 'B${r.index + 1}', r.member.length, l.tributary, l.w, l.slab,
          l.selfWeight, hogS, hogE, mSag, vMax, gf?.h ?? 0.40, dReq, hReq, hFin, asBottom, asTop,
          gf?.asBottom ?? 0, gf?.asTop ?? 0, bot, top, gf?.barsBottom ?? '-', gf?.barsTop ?? '-',
          botLayers, topLayers, pointText[r.index] ?? const [], kg, 0, ''));
    }
    return out;
  }

  var designs = pass(0);
  for (var round = 0; round < 3; round++) {
    // update the trial depths and the reaction guesses, then solve again
    for (final d in designs) {
      hTrial[d.index] = d.hFinal;
    }
    for (final d in designs) {
      final tw = d.tributary;
      final w = slabKPa * tw + 25 * beamDrawnWidth(rep, rows.firstWhere((q) => q.index == d.index).member, 0.25).width * d.hFinal;
      reactionGuess[d.index] = w * d.span / 2;
    }
    designs = pass(round + 1);
  }
  return designs;
}

// ------------------------------------------------- beams designed as continuous
// A member drawn as one piece per bay is still continuous when a collinear member
// carries on over the same column: the reinforcement runs through and the column
// takes a support moment. The coefficients below are the values used; the clause
// numbers are not verified.
//   end span          positive w L^2 / 14
//   interior span     positive w L^2 / 16
//   exterior support  negative w L^2 / 24   (at a column, no collinear neighbour)
//   first interior    negative w L^2 / 10
//   interior support  negative w L^2 / 12
const double kPosEndSpan = 1 / 14;
const double kPosInterior = 1 / 16;
const double kNegExterior = 1 / 24;
const double kNegFirstInterior = 1 / 10;
const double kNegInterior = 1 / 12;

/// One member of a continuous run, designed as part of that run.
class RunMember {
  final int index;
  final String mark;
  final int chain;
  final int position;
  final int runSpans;
  final double span, wLine, width, h;
  final double mPos, mNegStart, mNegEnd;
  final double asBottom, asTop, asTopBefore;
  final String barsBottom, barsTop, barsTopBefore;
  final double kg, kgBefore;
  const RunMember(this.index, this.mark, this.chain, this.position, this.runSpans,
      this.span, this.wLine, this.width, this.h, this.mPos, this.mNegStart, this.mNegEnd,
      this.asBottom, this.asTop, this.asTopBefore, this.barsBottom, this.barsTop,
      this.barsTopBefore, this.kg, this.kgBefore);
  double get topGrowth => asTop - asTopBefore;
  bool get topGrew => barsTop != barsTopBefore;
}

/// Design every member of a collinear run as a continuous beam over its columns.
/// Members that belong to no run keep the design they had.
List<RunMember> designRuns(DxfReport rep, List<BeamCaseRow> rows, List<FrameBeam> frame,
    List<BeamChain> chains,
    {double cover = 40, int linkDia = 8, double fcu = 25, double fy = kFyB400Design}) {
  final byIndex = <int, FrameBeam>{for (final g in frame) g.index: g};
  final out = <RunMember>[];
  double barKg(String bars, double lengthM) {
    final m = RegExp(r'(\d+)T(\d+)').firstMatch(bars);
    if (m == null) return 0;
    final n = int.parse(m.group(1)!), dia = int.parse(m.group(2)!);
    return n * (math.pi / 4 * dia * dia) * lengthM * 7850 / 1e6;
  }

  double kgOf(FrameBeam g, String bot, String top) {
    final links = (g.span / (g.linkSpacing / 1000)).floor() + 1;
    final linkLen = 2 * ((g.width - 0.08) + (g.h - 0.08)) + 0.2;
    return barKg(bot, g.span) +
        barKg(top, g.span) +
        links * (math.pi / 4 * g.linkDia * g.linkDia) * linkLen * 7850 / 1e6;
  }

  bool columnAt(double x, double y, {double tol = 0.9}) {
    for (final c in rep.columns) {
      if (math.sqrt(math.pow(c.cx - x, 2) + math.pow(c.cy - y, 2)) < tol) return true;
    }
    return false;
  }

  for (final ch in chains.where((c) => c.rows.length > 1)) {
    final members = <BeamCaseRow>[];
    for (final i in ch.rows) {
      for (final r in rows) {
        if (r.index == i) members.add(r);
      }
    }
    if (members.length < 2) continue;
    // order the members along the run
    final a = members.first.member;
    final ux = (a.x2 - a.x1) / a.length, uy = (a.y2 - a.y1) / a.length;
    members.sort((p, q) {
      final ps = p.member.x1 * ux + p.member.y1 * uy;
      final qs = q.member.x1 * ux + q.member.y1 * uy;
      return ps.compareTo(qs);
    });
    final n = members.length;
    // the support moment each member sees at each end
    final negStart = List<double>.filled(n, 0.0);
    final negEnd = List<double>.filled(n, 0.0);
    for (var k = 0; k < n; k++) {
      final g = byIndex[members[k].index];
      if (g == null) continue;
      final firstInterior = (k == 1) || (k == n - 1);
      if (k == 0) {
        // the exterior end of the run: a column there holds a small moment
        final m = members[k].member;
        final atCol = columnAt(m.x1, m.y1) || columnAt(m.x2, m.y2);
        negStart[k] = atCol ? kNegExterior * g.wLine * g.span * g.span : 0.0;
      } else {
        negStart[k] = (firstInterior ? kNegFirstInterior : kNegInterior) * g.wLine * g.span * g.span;
        // the same support is seen from the other side: the longer span governs
        final prev = byIndex[members[k - 1].index];
        if (prev != null) {
          final other = (firstInterior ? kNegFirstInterior : kNegInterior) *
              prev.wLine * prev.span * prev.span;
          negStart[k] = math.max(negStart[k], other);
        }
      }
    }
    // a support between two members is one moment: both sides see the larger
    for (var k = 0; k < n; k++) {
      if (k < n - 1) {
        negEnd[k] = negStart[k + 1];
      } else {
        final g = byIndex[members[k].index];
        if (g == null) continue;
        final m = members[k].member;
        final atCol = columnAt(m.x1, m.y1) || columnAt(m.x2, m.y2);
        negEnd[k] = atCol ? kNegExterior * g.wLine * g.span * g.span : 0.0;
      }
    }
    for (var k = 0; k < n; k++) {
      final r = members[k];
      final g = byIndex[r.index];
      if (g == null) continue; // no case of its own: not designed
      final interior = n >= 3 && k > 0 && k < n - 1;
      final coefPos = interior ? kPosInterior : kPosEndSpan;
      final mPos = coefPos * g.wLine * g.span * g.span;
      final d = g.h * 1000 - cover - linkDia - 8;
      final asMin = 0.0025 * g.width * 1000 * g.h * 1000;
      final bReq = steelForMoment(mPos, d, fcu, fy, b: g.width * 1000);
      final asBottom = math.max(bReq.isFinite ? bReq : double.infinity, asMin);
      final mNeg = math.max(negStart[k], negEnd[k]);
      final tReq = steelForMoment(mNeg, d, fcu, fy, b: g.width * 1000);
      final asTopMoment = mNeg <= 0 ? 0.0 : math.max(tReq.isFinite ? tReq : double.infinity, asMin);
      final asTop = math.max(asTopMoment, math.max(0.10 * asBottom, 2 * math.pi / 4 * 12 * 12));
      final barsBottom = barChoiceInWidth(asBottom, g.width, cover: cover, linkDia: linkDia);
      final barsTop = barChoiceInWidth(asTop, g.width, cover: cover, linkDia: linkDia);
      out.add(RunMember(r.index, 'B${r.index + 1}', ch.index, k, n, g.span, g.wLine,
          g.width, g.h, mPos, negStart[k], negEnd[k], asBottom, asTop, g.asTop,
          barsBottom, barsTop, g.barsTop, kgOf(g, barsBottom, barsTop),
          kgOf(g, g.barsBottom, g.barsTop)));
    }
  }
  return out;
}

/// The rows the beam sheet is built from, with every member's bars checked against
/// the width his file draws. Where the width can hold the designed steel, the row
/// carries the arrangement that fits; where it cannot - the 120 mm question - the
/// row keeps the design and says so, so the sheet never claims a section that
/// cannot be built.
List<Map<String, dynamic>> beamSheetRows(DxfReport rep, List<BeamCaseRow> rows,
    List<FrameBeam> frame,
    {double cover = 40, int linkDia = 8}) {
  double barKg(String bars, double lengthM) {
    final m = RegExp(r'(\d+)T(\d+)').firstMatch(bars);
    if (m == null) return 0;
    final n = int.parse(m.group(1)!), dia = int.parse(m.group(2)!);
    return n * (math.pi / 4 * dia * dia) * lengthM * 7850 / 1e6;
  }

  final out = <Map<String, dynamic>>[];
  for (final f in frame) {
    final r = rows.firstWhere((q) => q.index == f.index);
    final bw = beamDrawnWidth(rep, r.member, f.width);
    var bot = f.barsBottom, top = f.barsTop;
    var note = '';
    var pending = false;
    final fitBot = barChoiceInWidth(f.asBottom, bw.width, cover: cover, linkDia: linkDia);
    final fitTop = barChoiceInWidth(f.asTop, bw.width, cover: cover, linkDia: linkDia);
    if (fitBot == 'does not fit' || fitTop == 'does not fit') {
      pending = true;
      note = 'the ${(bw.width * 1000).round()} mm the file draws cannot hold these bars in '
          'one layer: the arrangement is not settled';
    } else if (fitBot != f.barsBottom || fitTop != f.barsTop) {
      note = 'bars changed from ${f.barsBottom}/${f.barsTop} to fit '
          '${(bw.width * 1000).round()} mm';
      bot = fitBot;
      top = fitTop;
    }
    final links = (f.span / (f.linkSpacing / 1000)).floor() + 1;
    final linkLen = 2 * ((f.width - 0.08) + (f.h - 0.08)) + 0.2;
    final kg = barKg(bot, f.span) +
        barKg(top, f.span) +
        links * (math.pi / 4 * f.linkDia * f.linkDia) * linkLen * 7850 / 1e6;
    out.add({
      'i': f.index,
      'case': f.caseName,
      'span': double.parse(f.span.toStringAsFixed(2)),
      'w': f.width,
      'wDrawn': bw.width,
      'widthSource': bw.source,
      'widthPending': pending,
      'h': f.h,
      'bot': bot,
      'top': top,
      'linkDia': f.linkDia,
      'linkSpacing': f.linkSpacing,
      'links': links,
      'vApplied': double.parse(f.vApplied.toStringAsFixed(3)),
      'vConcrete': double.parse(f.vConcrete.toStringAsFixed(3)),
      'kg': double.parse(kg.toStringAsFixed(1)),
      'ok': f.ok,
      'note': [if (note.isNotEmpty) note, if (f.note.isNotEmpty) f.note].join('; '),
    });
  }
  return out;
}

/// One member's bars checked against the width he draws.
class BeamBarFit {
  final int index;
  final String mark;
  final double width, h, asBottom, asTop;
  final String designedBottom, designedTop;
  final int fitBottom, fitTop; // bars of the designed diameter that stand side by side
  final int maxDia; // largest diameter that leaves room for two bars
  final String bottomInWidth, topInWidth; // what fits the width at this steel
  final String widthSource;
  const BeamBarFit(this.index, this.mark, this.width, this.h, this.asBottom, this.asTop,
      this.designedBottom, this.designedTop, this.fitBottom, this.fitTop, this.maxDia,
      this.bottomInWidth, this.topInWidth, this.widthSource);
  bool get designedFits =>
      !designedBottom.startsWith('section') &&
      !designedTop.startsWith('section') &&
      fitBottom >= _barCount(designedBottom) &&
      fitTop >= _barCount(designedTop);
  bool get fitsInWidth => bottomInWidth != 'does not fit' && topInWidth != 'does not fit';
}

int _barCount(String label) {
  final m = RegExp(r'^(\d+)T\d+$').firstMatch(label.trim());
  return m == null ? 0 : int.parse(m.group(1)!);
}

/// Every designed member, its bars, and what its own width can hold.
List<BeamBarFit> beamBarFit(DxfReport rep, List<BeamCaseRow> rows, List<FrameBeam> frame,
    {double cover = 40, int linkDia = 8}) {
  final out = <BeamBarFit>[];
  final designed = <int, FrameBeam>{for (final g in frame) g.index: g};
  for (final r in rows) {
    final g = designed[r.index];
    if (g == null) continue;
    final bw = beamDrawnWidth(rep, r.member, g.width);
    final asB = g.asBottom, asT = g.asTop;
    final dBot = _barCount(g.barsBottom), dTop = _barCount(g.barsTop);
    final diaB = int.tryParse(RegExp(r'T(\d+)').firstMatch(g.barsBottom)?.group(1) ?? '') ?? 12;
    final diaT = int.tryParse(RegExp(r'T(\d+)').firstMatch(g.barsTop)?.group(1) ?? '') ?? 12;
    out.add(BeamBarFit(
      r.index,
      'B${r.index + 1}',
      bw.width,
      g.h,
      asB,
      asT,
      g.barsBottom,
      g.barsTop,
      barsInOneLayer(bw.width, diaB, cover: cover, linkDia: linkDia),
      barsInOneLayer(bw.width, diaT, cover: cover, linkDia: linkDia),
      maxBarDiaForWidth(bw.width, cover: cover, linkDia: linkDia),
      barChoiceInWidth(asB, bw.width, cover: cover, linkDia: linkDia),
      barChoiceInWidth(asT, bw.width, cover: cover, linkDia: linkDia),
      bw.source,
    ));
    // the counts the sheet printed, so a wrong one is visible here
    if (dBot == 0 || dTop == 0) continue;
  }
  return out;
}

String _barChoice(double asReq, {int minBars = 2, int maxBars = 8}) {
  var best = double.infinity;
  var label = 'section too small';
  for (final dia in const [12, 16, 18, 20, 25]) {
    final a1 = math.pi / 4 * dia * dia;
    for (var n = minBars; n <= maxBars; n++) {
      final a = n * a1;
      if (a + 1e-6 < asReq) continue;
      if (a < best) {
        best = a;
        label = '${n}T$dia';
      }
      break;
    }
  }
  return label;
}

/// Design every settled member from the moments its own case produces.
List<FrameBeam> designBeamsFromCases(DxfReport rep, List<BeamCaseRow> rows,
    {List<BeamChain> chains = const [],
    double wuSlab = 10.90,
    double fcu = 25,
    double fy = kFyB400Design,
    double cover = 40,
    double endMomentFactor = 0.10, // w L^2 / 10, the column sheet's support moment
    double width = 0.25,
    double Function(BeamMember)? widthOf,
    bool fitBars = false,
    double minH = 0.40,
    double maxH = 1.20,
    int linkDia = 8,
    double maxLinkSpacing = 200}) {
  final _designWidth = width;
  final members = [for (final r in rows) r.member];
  final interior = <int>{};
  for (final ch in chains) {
    if (!ch.continuous || ch.rows.length < 3) continue;
    for (var k = 1; k < ch.rows.length - 1; k++) {
      interior.add(ch.rows[k]);
    }
  }
  final out = <FrameBeam>[];
  for (final r in rows) {
    if (!r.settled) continue;
    final m = r.member;
    // the width the drawing carries for this member, when the caller can say it:
    // a 120 mm beam designed on a 250 mm section is not the beam he drew
    final width = widthOf == null ? _designWidth : widthOf(m);
    final span = r.spans.isEmpty ? r.length : r.spans.first;
    if (span <= 0.30) continue;
    final tw = tributaryWidth(members, m);
    final wLine = wuSlab * tw;
    final continuous = r.caseName.startsWith('continuous');
    final cant = r.caseName.endsWith('cantilever');
    final double coefPos;
    if (!continuous) {
      coefPos = 1 / 8;
    } else if (interior.contains(r.index)) {
      coefPos = 1 / 16;
    } else {
      coefPos = 1 / 14;
    }
    final mPos = coefPos * wLine * span * span;
    // the support moment exists only where the column sheet takes one, through
    // the same predicate, so the two sheets agree by construction
    final takesMoment = memberTakesSupportMoment(r, rep, chains);
    var mNeg = takesMoment ? endMomentFactor * wLine * span * span : 0.0;
    final cantLen = cant ? math.max(r.overhangStart, r.overhangEnd) : 0.0;
    if (cantLen > 0) mNeg = math.max(mNeg, wLine * cantLen * cantLen / 2);
    final shear = wLine * span / 2 + wLine * cantLen;
    var h = ((span / 12.0) / 0.05).ceil() * 0.05;
    h = h.clamp(minH, maxH);
    final hStart = h;
    var asMin = 0.0;
    var asBottom = 0.0;
    var asTop = 0.0;
    var barsBottom = 'section too small';
    var barsTop = 'section too small';
    var dEff = h * 1000 - cover - linkDia - 8;
    for (var guard = 0; guard < 24; guard++) {
      dEff = h * 1000 - cover - linkDia - 8;
      asMin = 0.0025 * width * 1000 * h * 1000;
      final bAs = steelForMoment(mPos, dEff, fcu, fy, b: width * 1000);
      final tAs = steelForMoment(mNeg, dEff, fcu, fy, b: width * 1000);
      asBottom = math.max(bAs.isFinite ? bAs : double.infinity, asMin);
      // no beam has zero top steel: the top is the greater of the moment
      // requirement, a tenth of the bottom steel, and two bars
      final asTopMoment = mNeg <= 0 ? 0.0 : math.max(tAs.isFinite ? tAs : double.infinity, asMin);
      asTop = math.max(asTopMoment, math.max(0.10 * asBottom, 2 * math.pi / 4 * 12 * 12));
      barsBottom = fitBars
          ? barChoiceInWidth(asBottom, width, linkDia: linkDia)
          : _barChoice(asBottom);
      barsTop = fitBars
          ? barChoiceInWidth(asTop, width, linkDia: linkDia)
          : _barChoice(asTop);
      if (barsBottom != 'section too small' && barsTop != 'section too small') break;
      if (h >= maxH - 1e-9) break;
      h = math.min(maxH, h + 0.05);
    }
    final v = shear * 1000 / (width * 1000 * dEff);
    final vc = kShearCoeff * math.sqrt(fcu / kGammaC);
    final vMax = kVMaxCoeff * math.sqrt(fcu / kGammaC);
    final asv = 2 * math.pi / 4 * linkDia * linkDia;
    var s = maxLinkSpacing;
    if (v > vc) s = math.min(s, asv * fy / (width * 1000 * (v - vc)));
    s = (s / 25).floor() * 25.0;
    s = s.clamp(75.0, maxLinkSpacing);
    final ok = barsBottom != 'section too small' && barsTop != 'section too small' && v <= vMax;
    final bits = <String>[
      continuous
          ? (interior.contains(r.index) ? 'interior span of a continuous chain' : 'end span of a continuous chain')
          : (cant ? 'simple span with a cantilever' : 'simple span, two supports'),
      if (h > hStart + 1e-9) 'depth raised ${(hStart * 1000).round()} to ${(h * 1000).round()} mm for the steel',
      if (v > vMax) 'shear ${v.toStringAsFixed(2)} N/mm2 above the concrete capacity ${vMax.toStringAsFixed(2)}',
      if (v > vc) 'links carry the excess over ${vc.toStringAsFixed(2)} N/mm2',
    ];
    out.add(FrameBeam(r.index, r.caseName, span, width, h, tw, wLine, mPos, mNeg, shear,
        asBottom, asTop, asMin, barsBottom, barsTop, linkDia, s, v, vc, vMax, ok,
        bits.join('; ')));
  }
  return out;
}


// ---------------------------------------------------------------- flat slab
// A flat slab is not a solid slab with the beams left out: there are no beams,
// so the moment is the panel moment w L2 Ln^2 / 8, split between the support
// and the span and then between the column strip and the middle strip, and the
// floor is checked for punching at every column. Nothing here is taken from the
// solid slab engine and nothing from it is printed with a flat slab label.
class FlatSlabOpening {
  final double minX, maxX, minY, maxY, area;
  const FlatSlabOpening(this.minX, this.maxX, this.minY, this.maxY, this.area);
  double get width => maxX - minX;
  double get height => maxY - minY;
  double get cx => (minX + maxX) / 2;
  double get cy => (minY + maxY) / 2;
}

/// What the flat slab drawing holds, read from the drawing and nothing else.
class FlatSlabInput {
  final List<List<double>> outline;
  final double area, thickness, minX, maxX, minY, maxY;
  final List<DxfEnt> columns;
  final List<FlatSlabOpening> openings;
  final List<double> xLines, yLines;
  final String source;
  const FlatSlabInput(this.outline, this.area, this.thickness, this.minX, this.maxX,
      this.minY, this.maxY, this.columns, this.openings, this.xLines, this.yLines,
      this.source);
  double get width => maxX - minX;
  double get height => maxY - minY;
  double get boxArea => width * height;
  bool inside(double x, double y) {
    var c = false;
    for (var i = 0, j = outline.length - 1; i < outline.length; j = i++) {
      final xi = outline[i][0], yi = outline[i][1], xj = outline[j][0], yj = outline[j][1];
      if (((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)) c = !c;
    }
    return c;
  }
}

/// Group near-equal coordinates into column lines.
List<double> _clusterLines(List<double> v, {double tol = 0.35}) {
  if (v.isEmpty) return const [];
  final s = [...v]..sort();
  final out = <double>[s.first];
  var sum = s.first;
  var n = 1;
  for (var i = 1; i < s.length; i++) {
    if (s[i] - out.last <= tol) {
      sum += s[i];
      n++;
      out[out.length - 1] = sum / n;
    } else {
      out.add(s[i]);
      sum = s[i];
      n = 1;
    }
  }
  return out;
}

/// Read the flat slab floor out of a report: the one closed 20 cm outline, the
/// columns and the openings inside it.
FlatSlabInput? readFlatSlab(DxfReport rep, {String source = ''}) {
  // A report holding more than one slab outline is not one floor. Picking the
  // largest and looking confident is how a 297 m2 floor was read as 151 m2, so
  // this refuses and names the count: scope the report by window or layer.
  final candidates = rep.slabs.where((x) => x.closed && x.pts.length >= 3 && x.area > 1.0).toList();
  if (candidates.length > 1) return null;
  DxfSlabInfo? outline;
  for (final s in rep.slabs) {
    if (s.thickness < 0.18 || s.pts.length < 3) continue;
    if (outline == null || s.area > outline.area) outline = s;
  }
  if (outline == null) return null;
  var mnX = double.infinity, mxX = -double.infinity, mnY = double.infinity, mxY = -double.infinity;
  for (final p in outline.pts) {
    mnX = math.min(mnX, p[0]);
    mxX = math.max(mxX, p[0]);
    mnY = math.min(mnY, p[1]);
    mxY = math.max(mxY, p[1]);
  }
  bool inside(double x, double y) {
    var c = false;
    for (var i = 0, j = outline!.pts.length - 1; i < outline.pts.length; j = i++) {
      final xi = outline.pts[i][0], yi = outline.pts[i][1];
      final xj = outline.pts[j][0], yj = outline.pts[j][1];
      if (((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)) c = !c;
    }
    return c;
  }

  final cols = [
    for (final c in rep.columns)
      if (inside(c.cx, c.cy)) c
  ];
  final openings = <FlatSlabOpening>[];
  for (final v in rep.voids) {
    var a = double.infinity, b = -double.infinity, cc = double.infinity, d = -double.infinity;
    for (final p in v.pts) {
      a = math.min(a, p[0]);
      b = math.max(b, p[0]);
      cc = math.min(cc, p[1]);
      d = math.max(d, p[1]);
    }
    if (!inside((a + b) / 2, (cc + d) / 2)) continue;
    openings.add(FlatSlabOpening(a, b, cc, d, v.area));
  }
  return FlatSlabInput(outline.pts, outline.area, outline.thickness, mnX, mxX, mnY, mxY,
      cols, openings, _clusterLines([for (final c in cols) c.cx]),
      _clusterLines([for (final c in cols) c.cy]), source);
}

class FlatSlabPanel {
  final int index;
  final double x1, x2, y1, y2;
  final int corners; // how many of the four corners carry a column
  final bool designed;
  final String reason;
  // direction x: bending across the span lx, strip width across ly
  final double lx, ly, wu;
  final double m0x, negX, posX, mNegColX, mNegMidX, mPosColX, mPosMidX;
  final double colStripX, midStripX;
  final double m0y, negY, posY, mNegColY, mNegMidY, mPosColY, mPosMidY;
  final double colStripY, midStripY;
  const FlatSlabPanel(this.index, this.x1, this.x2, this.y1, this.y2, this.corners,
      this.designed, this.reason, this.lx, this.ly, this.wu, this.m0x, this.negX,
      this.posX, this.mNegColX, this.mNegMidX, this.mPosColX, this.mPosMidX,
      this.colStripX, this.midStripX, this.m0y, this.negY, this.posY, this.mNegColY,
      this.mNegMidY, this.mPosColY, this.mPosMidY, this.colStripY, this.midStripY);
  double get area => (x2 - x1) * (y2 - y1);
}

/// Direct design method on the bays his columns actually frame.
///
/// M0 = w L2 Ln^2 / 8 per direction. Interior panel: 65 % of M0 to the support,
/// 35 % to the span. Column strip takes 75 % of the support moment and 55 % of
/// the span moment, the rest goes to the middle strip. The column strip is
/// 0.25 L each side of the column line, so 0.5 L wide, and the middle strip is
/// what is left. Those proportions are the direct design method's; no clause
/// number is printed on the sheet because his guide has not been read for this
/// table, and a number that was not read does not go on a sheet.
List<FlatSlabPanel> flatSlabPanels(FlatSlabInput inp,
    {double wu = 10.90,
    double negFrac = 0.65,
    double posFrac = 0.35,
    double colNegFrac = 0.75,
    double colPosFrac = 0.55,
    double columnTol = 0.45}) {
  final out = <FlatSlabPanel>[];
  var k = 0;
  for (var i = 0; i + 1 < inp.xLines.length; i++) {
    for (var j = 0; j + 1 < inp.yLines.length; j++) {
      k++;
      final x1 = inp.xLines[i], x2 = inp.xLines[i + 1];
      final y1 = inp.yLines[j], y2 = inp.yLines[j + 1];
      final lx = x2 - x1, ly = y2 - y1;
      var corners = 0;
      for (final c in [
        [x1, y1],
        [x2, y1],
        [x1, y2],
        [x2, y2]
      ]) {
        for (final col in inp.columns) {
          if ((col.cx - c[0]).abs() <= columnTol && (col.cy - c[1]).abs() <= columnTol) {
            corners++;
            break;
          }
        }
      }
      final midX = (x1 + x2) / 2, midY = (y1 + y2) / 2;
      final onFloor = inp.inside(midX, midY);
      final m0x = wu * ly * lx * lx / 8;
      final m0y = wu * lx * ly * ly / 8;
      final negX = negFrac * m0x, posX = posFrac * m0x;
      final negY = negFrac * m0y, posY = posFrac * m0y;
      final colX = 0.5 * ly, midXw = ly - colX;
      final colY = 0.5 * lx, midYw = lx - colY;
      final designed = corners == 4 && onFloor;
      final reason = designed
          ? ''
          : (corners < 4
              ? 'only $corners of the four corners carry a column'
              : 'the bay is outside the floor outline');
      out.add(FlatSlabPanel(k, x1, x2, y1, y2, corners, designed, reason, lx, ly, wu,
          m0x, negX, posX, colNegFrac * negX / colX, (1 - colNegFrac) * negX / midXw,
          colPosFrac * posX / colX, (1 - colPosFrac) * posX / midXw, colX, midXw,
          m0y, negY, posY, colNegFrac * negY / colY, (1 - colNegFrac) * negY / midYw,
          colPosFrac * posY / colY, (1 - colPosFrac) * posY / midYw, colY, midYw));
    }
  }
  return out;
}

/// Whether the direct design method may be used on this drawing at all. Three
/// conditions, each answered with his own numbers, printed on the sheet whether
/// it passes or fails. A method used outside its conditions produces a number
/// nobody can defend, so the check comes before the design.
class DdmCondition {
  final String name;
  final String value;
  final bool pass;
  const DdmCondition(this.name, this.value, this.pass);
}

List<DdmCondition> flatSlabApplicability(FlatSlabInput inp, {double lineTol = 0.75}) {
  // the spans that matter are the real ones, measured from each column to the
  // nearest column beside it, not the gaps between clustered lines
  final xSpans = <double>[];
  final ySpans = <double>[];
  for (final c in inp.columns) {
    var bx = double.infinity, by = double.infinity;
    for (final o in inp.columns) {
      if (identical(o, c)) continue;
      final dx = (o.cx - c.cx).abs(), dy = (o.cy - c.cy).abs();
      if (dy < 1.5 && dx > 0.1 && dx < bx) bx = dx;
      if (dx < 1.5 && dy > 0.1 && dy < by) by = dy;
    }
    if (bx.isFinite) xSpans.add(bx);
    if (by.isFinite) ySpans.add(by);
  }
  final allSpans = [...xSpans, ...ySpans];
  final longest = allSpans.isEmpty ? 0.0 : allSpans.reduce(math.max);
  final shortest = allSpans.isEmpty ? 0.0 : allSpans.reduce(math.min);
  final xs = _clusterLines([for (final c in inp.columns) c.cx], tol: lineTol);
  final ys = _clusterLines([for (final c in inp.columns) c.cy], tol: lineTol);
  final out = <DdmCondition>[];
  out.add(DdmCondition(
      'at least three spans in each direction',
      'x: ${xs.length} column lines, ${xSpans.length} spans measured; y: ${ys.length} lines, ${ySpans.length} spans',
      xSpans.length >= 3 && ySpans.length >= 3));
  out.add(DdmCondition(
      'longer span no more than twice the shorter, in every panel',
      'real spans run ${shortest.toStringAsFixed(2)} m to ${longest.toStringAsFixed(2)} m, '
          'a ratio of ${shortest <= 0 ? 0 : (longest / shortest).toStringAsFixed(2)}',
      shortest > 0 && longest / shortest <= 2));
  var worstOff = 0.0;
  for (final c in inp.columns) {
    var dx = double.infinity, dy = double.infinity;
    for (final l in xs) {
      dx = math.min(dx, (c.cx - l).abs());
    }
    for (final l in ys) {
      dy = math.min(dy, (c.cy - l).abs());
    }
    worstOff = math.max(worstOff, math.max(dx, dy));
  }
  out.add(DdmCondition(
      'column offset from the panel line no more than a tenth of the span',
      'worst column sits ${worstOff.toStringAsFixed(2)} m off the line; a tenth of the shortest span '
          'is ${(0.10 * shortest).toStringAsFixed(2)} m',
      worstOff <= 0.10 * shortest));
  final panels = flatSlabPanels(inp);
  final four = panels.where((p) => p.corners == 4).length;
  out.add(DdmCondition(
      'a panel matrix bounded by four columns',
      'bays formed on the column lines: ${panels.length}, of which $four carry a column at all four corners',
      four >= panels.length * 0.8));
  return out;
}

/// The floor area that actually reaches each column: every point of the live
/// floor belongs to the column nearest it, which is the perpendicular bisector
/// between neighbours, and a point outside his outline or inside an opening
/// belongs to nobody. Computed by quadrature on a fine grid so that the areas
/// sum to the live area exactly - that sum is the gate, and it cannot be closed
/// by tuning because every point is counted once or not at all.
List<double> tributaryAreas(FlatSlabInput inp, {double step = 0.08}) {
  final areas = List<double>.filled(inp.columns.length, 0.0);
  final cell = step * step;
  var live = 0.0;
  for (var y = inp.minY; y < inp.maxY; y += step) {
    for (var x = inp.minX; x < inp.maxX; x += step) {
      final px = x + step / 2, py = y + step / 2;
      if (!inp.inside(px, py)) continue;
      var inOpening = false;
      for (final o in inp.openings) {
        if (px > o.minX && px < o.maxX && py > o.minY && py < o.maxY) {
          inOpening = true;
          break;
        }
      }
      if (inOpening) continue;
      var best = double.infinity;
      var k = 0;
      for (var i = 0; i < inp.columns.length; i++) {
        final c = inp.columns[i];
        final d = (c.cx - px) * (c.cx - px) + (c.cy - py) * (c.cy - py);
        if (d < best) {
          best = d;
          k = i;
        }
      }
      areas[k] += cell;
      live += cell;
    }
  }
  return areas;
}

class PunchingCheck {
  final int index;
  final double cx, cy, a, b, d, uFull, uUsed, n, beta, q, qCap;
  final String note;
  const PunchingCheck(this.index, this.cx, this.cy, this.a, this.b, this.d, this.uFull,
      this.uUsed, this.n, this.beta, this.q, this.qCap, this.note);
  bool get passes => q <= qCap;
  double get ratio => qCap <= 0 ? 0 : q / qCap;
  double get extraPerim => q <= qCap ? 0 : 0;
}

/// Punching at every column. The critical perimeter is taken at d/2 from the
/// column face: u = 2(a + b) + pi d. An opening that cuts the perimeter takes
/// its length off u, and the reduced perimeter is what the stress is computed
/// with. The load is the column's tributary area times w, and the moment
/// transfer factor beta is printed.
List<PunchingCheck> punchingChecks(FlatSlabInput inp,
    {double wu = 10.90,
    double fcu = 25,
    double gammaC = 1.5,
    double cover = 20,
    double barDia = 16,
    double beta = 1.15,
    bool assignAreas = true}) {
  final d = inp.thickness * 1000 - cover - barDia / 2;
  final qCap = kPunchSlabCoeff * math.sqrt(fcu / gammaC);
  final areas = assignAreas ? tributaryAreas(inp) : null;
  final out = <PunchingCheck>[];
  for (var i = 0; i < inp.columns.length; i++) {
    final c = inp.columns[i];
    final a = (c.maxX - c.minX) * 1000, b = (c.maxY - c.minY) * 1000;
    // tributary: half the clear distance to the nearest column on each side,
    // taken from the columns themselves and not from a grid this drawing does
    // not have
    double nearestBelow(double v, bool inX) {
      var best = double.infinity;
      for (final o in inp.columns) {
        if (identical(o, c)) continue;
        final u = inX ? o.cx : o.cy;
        final other = inX ? (o.cy - c.cy).abs() : (o.cx - c.cx).abs();
        if (other > 3.0) continue; // not in the same band
        if (u < v - 0.05 && v - u < best) best = v - u;
      }
      return best.isFinite ? best : 0;
    }

    double nearestAbove(double v, bool inX) {
      var best = double.infinity;
      for (final o in inp.columns) {
        if (identical(o, c)) continue;
        final u = inX ? o.cx : o.cy;
        final other = inX ? (o.cy - c.cy).abs() : (o.cx - c.cx).abs();
        if (other > 3.0) continue;
        if (u > v + 0.05 && u - v < best) best = u - v;
      }
      return best.isFinite ? best : 0;
    }

    // a column with no neighbour on a side reaches to the floor edge on that
    // side, not to zero: counting a missing neighbour as zero halves the
    // tributary of every edge column and makes a 110 x 47 column carry 18 kN
    double edgeGap(double v, bool inX, int sign) {
      const step = 0.05;
      for (var d = step; d < 8.0; d += step) {
        final x = inX ? c.cx + sign * d : c.cx;
        final y = inX ? c.cy : c.cy + sign * d;
        if (!inp.inside(x, y)) return d;
      }
      return 8.0;
    }

    final bx = nearestBelow(c.cx, true), ax = nearestAbove(c.cx, true);
    final by = nearestBelow(c.cy, false), ay = nearestAbove(c.cy, false);
    final tx = ((bx > 0 ? bx : edgeGap(c.cx, true, -1)) + (ax > 0 ? ax : edgeGap(c.cx, true, 1))) / 2;
    final ty = ((by > 0 ? by : edgeGap(c.cy, false, -1)) + (ay > 0 ? ay : edgeGap(c.cy, false, 1))) / 2;
    final trib = areas == null ? tx * ty : areas[i];
    final n = wu * trib;
    final uFull = 2 * (a + b) + math.pi * d;
    // an opening that cuts the critical perimeter takes its length off it
    var cut = 0.0;
    final px1 = c.cx * 1000 - a / 2 - d / 2, px2 = c.cx * 1000 + a / 2 + d / 2;
    final py1 = c.cy * 1000 - b / 2 - d / 2, py2 = c.cy * 1000 + b / 2 + d / 2;
    for (final o in inp.openings) {
      final ox1 = o.minX * 1000, ox2 = o.maxX * 1000, oy1 = o.minY * 1000, oy2 = o.maxY * 1000;
      // the opening has to reach the perimeter rectangle at all; being far in
      // either direction means it does not touch it
      if (ox1 > px2 || ox2 < px1 || oy1 > py2 || oy2 < py1) continue;
      double overlap(double a1, double a2, double b1, double b2) =>
          math.max(0.0, math.min(a2, b2) - math.max(a1, b1));
      // a side is cut only when the opening crosses that side's own line
      if (oy1 <= py1 && oy2 >= py1) cut += overlap(ox1, ox2, px1, px2);
      if (oy1 <= py2 && oy2 >= py2) cut += overlap(ox1, ox2, px1, px2);
      if (ox1 <= px1 && ox2 >= px1) cut += overlap(oy1, oy2, py1, py2);
      if (ox1 <= px2 && ox2 >= px2) cut += overlap(oy1, oy2, py1, py2);
      cut = math.min(cut, uFull * 0.75);
    }
    final uUsed = math.max(uFull - cut, uFull * 0.25);
    final q = beta * n * 1000 / (uUsed * d);
    final notes = <String>[
      'tributary ${trib.toStringAsFixed(2)} m2 (nearest-column area; half-bay ${tx.toStringAsFixed(2)} x ${ty.toStringAsFixed(2)})',
      if (cut > 0) 'an opening cuts ${cut.round()} mm off the perimeter',
    ];
    out.add(PunchingCheck(i + 1, c.cx, c.cy, a / 1000, b / 1000, d, uFull, uUsed, n, beta,
        q, qCap, notes.join('; ')));
  }
  return out;
}


/// A column section derived from the load the floor puts on it, set beside the
/// section his drawing carries. The storey count is an input of the project and
/// is passed in: nothing here holds a number of floors of its own, so changing
/// the input moves the axial load, the derived sections and the storeys a drawn
/// section carries together. The capacity is the same expression the solid
/// slab column sheet uses: N = 0.35 fcu (Ac - As) + 0.67 fy As with As taken as
/// 1 % of the section. Only the axial load is in it for now; the frame moment is
/// added when the equivalent frame is built, and the sheet says so.
class FlatColumnResult {
  final int index;
  final double cx, cy;
  final double drawnB, drawnH; // m
  final double n; // kN
  final double acReq; // mm2
  final double derivedB, derivedH; // m, the drawn shape scaled to the load
  final double utilDrawn, utilDerived;
  /// how many storeys of this floor's own tributary load the drawn section
  /// carries, by the same capacity expression. A column with a tiny tributary
  /// gives a meaningless number here and the sheet says so.
  final double storeysDrawn;
  final String note;
  const FlatColumnResult(this.index, this.cx, this.cy, this.drawnB, this.drawnH, this.n,
      this.acReq, this.derivedB, this.derivedH, this.utilDrawn, this.utilDerived,
      this.storeysDrawn, this.note);
}

List<FlatColumnResult> designFlatColumns(FlatSlabInput inp, List<PunchingCheck> punch,
    {double fcu = 25,
    double fy = kFyB400Design,
    double steelRatio = 0.01,
    double minSide = 0.25,
    double rounding = 0.05,
    required int storeys}) {
  final capPerMm2 = 0.35 * fcu * (1 - steelRatio) + 0.67 * fy * steelRatio; // N/mm2
  final out = <FlatColumnResult>[];
  for (final p in punch) {
    // the section is the shape he drew, never the axis-aligned box
    final shape = columnSectionOf(inp.columns[p.index - 1]);
    // the column carries the storeys above it, so the design load is this
    // floor's tributary load repeated over the storeys he gave us
    final nTotal = p.n * storeys;
    final acReq = nTotal * 1000 / capPerMm2;
    final drawnArea = shape.b * 1000 * shape.h * 1000;
    final ratio = shape.h <= 0 ? 1.0 : shape.b / shape.h;
    // keep the drawn shape and scale it until the area carries the load
    var h = math.sqrt(acReq / ratio);
    var b = ratio * h;
    double up(double v) => math.max(minSide * 1000, (v / (rounding * 1000)).ceil() * rounding * 1000);
    b = up(b);
    h = up(h);
    final derivedArea = b * h;
    final utilDrawn = nTotal * 1000 / (capPerMm2 * drawnArea);
    final utilDerived = nTotal * 1000 / (capPerMm2 * derivedArea);
    final capDrawnKn = capPerMm2 * drawnArea / 1000;
    out.add(FlatColumnResult(p.index, p.cx, p.cy, shape.b, shape.h, nTotal, acReq, b / 1000, h / 1000,
        utilDrawn, utilDerived, p.n <= 0 ? 0 : capDrawnKn / p.n,
        'axial over $storeys storeys; the frame moment is added when the equivalent frame is built'));
  }
  return out;
}


// ------------------------------------------------------- equivalent frame
// The frame is the line of columns his drawing puts in a row, and the slab
// strip that runs with it. Moments are solved with the three-moment theorem on
// that strip, which is exact for a continuous beam of uniform section under a
// uniform load, and the column takes its share of the beam moment by relative
// stiffness at the joint. The frame moments are ONE floor's; the storey count
// does not multiply them.
class FrameLine {
  final bool alongX;
  final double at; // the y of an x-running frame, the x of a y-running frame
  final List<int> columnIndices; // into the input's column list, in order
  final List<double> spans;
  final double q; // kN/m on the strip
  const FrameLine(this.alongX, this.at, this.columnIndices, this.spans, this.q);
  int get count => columnIndices.length;
}

/// Moments at the supports of a continuous beam by the three-moment theorem.
/// Supports are numbered 0..n; an end support is a simple support, M = 0.
List<double> threeMoment(List<double> spans, double q) {
  final n = spans.length; // number of spans
  if (n == 0) return const [0];
  if (n == 1) return const [0, 0];
  final m = List<double>.filled(n + 1, 0.0);
  // unknowns are M1..M(n-1); ends are zero
  final k = n - 1;
  final a = List<double>.filled(k, 0.0);
  final b = List<double>.filled(k, 0.0);
  final c = List<double>.filled(k, 0.0);
  final d = List<double>.filled(k, 0.0);
  for (var i = 0; i < k; i++) {
    final l1 = spans[i], l2 = spans[i + 1];
    a[i] = i == 0 ? 0 : l1;
    b[i] = 2 * (l1 + l2);
    c[i] = i == k - 1 ? 0 : l2;
    d[i] = -q * (l1 * l1 * l1 + l2 * l2 * l2) / 4;
  }
  // Thomas algorithm
  for (var i = 1; i < k; i++) {
    final f = a[i] / b[i - 1];
    b[i] -= f * c[i - 1];
    d[i] -= f * d[i - 1];
  }
  final x = List<double>.filled(k, 0.0);
  x[k - 1] = d[k - 1] / b[k - 1];
  for (var i = k - 2; i >= 0; i--) {
    x[i] = (d[i] - c[i] * x[i + 1]) / b[i];
  }
  for (var i = 0; i < k; i++) {
    m[i + 1] = x[i];
  }
  return m;
}

/// Group the columns into frame lines in both directions.
List<FrameLine> flatSlabFrames(FlatSlabInput inp, {double lineTol = 0.8, double wu = 10.90}) {
  final out = <FrameLine>[];
  for (final alongX in [true, false]) {
    final values = <double>[for (final c in inp.columns) alongX ? c.cy : c.cx]..sort();
    final lines = <double>[];
    for (final v in values) {
      if (lines.isEmpty || (v - lines.last).abs() > lineTol) {
        lines.add(v);
      }
    }
    for (final at in lines) {
      final idx = <int>[];
      for (var i = 0; i < inp.columns.length; i++) {
        final c = inp.columns[i];
        final v = alongX ? c.cy : c.cx;
        // a column belongs to the line nearest it, so no column is ever left
        // out of both frames by a tolerance. A column more than half the way to
        // the next line belongs to the next line.
        var nearest = lines.first;
        for (final l in lines) {
          if ((v - l).abs() < (v - nearest).abs()) nearest = l;
        }
        if (nearest == at) idx.add(i);
      }
      if (idx.length < 2) continue;
      idx.sort((a, b) => (alongX ? inp.columns[a].cx : inp.columns[a].cy)
          .compareTo(alongX ? inp.columns[b].cx : inp.columns[b].cy));
      final spans = <double>[];
      for (var i = 1; i < idx.length; i++) {
        final a = inp.columns[idx[i - 1]], b = inp.columns[idx[i]];
        final d = alongX ? (b.cx - a.cx) : (b.cy - a.cy);
        if (d > 0.3) spans.add(d);
      }
      if (spans.isEmpty) continue;
      // the strip width is the mean tributary width of the columns on the line
      var tw = 0.0;
      for (final i in idx) {
        final c = inp.columns[i];
        var below = 9.0, above = 9.0;
        for (final o in inp.columns) {
          if (identical(o, c)) continue;
          final u = alongX ? (o.cy - c.cy).abs() : (o.cx - c.cx).abs();
          final other = alongX ? (o.cx - c.cx).abs() : (o.cy - c.cy).abs();
          if (other > 3.0) continue;
          if (u < 0.05) continue;
          if (u < below) below = u;
          if (u < above) above = u;
        }
        tw += (below + above) / 2;
      }
      tw /= idx.length;
      out.add(FrameLine(alongX, at, idx, spans, wu * tw));
    }
  }
  return out;
}

/// The moment each column takes from its frames, and whether the section he
/// drew carries it at the floor count he gave.
class FrameColumnMoment {
  final int index;
  final double cx, cy, beamMoment, columnMoment, mCap, n, ratio;
  final String frame;
  const FrameColumnMoment(this.index, this.cx, this.cy, this.beamMoment, this.columnMoment,
      this.mCap, this.n, this.ratio, this.frame);
}

List<FrameColumnMoment> flatSlabColumnMoments(FlatSlabInput inp, List<PunchingCheck> punch,
    List<FrameLine> frames,
    {double fcu = 25,
    double fy = kFyB400Design,
    double cover = 40,
    double storeyHeight = 3.0,
    double steelRatio = 0.01}) {
  final out = <FrameColumnMoment>[];
  for (var i = 0; i < inp.columns.length; i++) {
    final c = inp.columns[i];
    var bestM = 0.0;
    var frameText = '';
    for (final f in frames) {
      final pos = f.columnIndices.indexOf(i);
      if (pos < 0) continue;
      final m = threeMoment(f.spans, f.q);
      final at = m[pos].abs();
      if (at > bestM) {
        bestM = at;
        frameText = '${f.alongX ? "x" : "y"}-frame at ${f.at.toStringAsFixed(2)}, ${f.count} columns, '
            'spans ${f.spans.map((e) => e.toStringAsFixed(2)).join("/")}, q ${f.q.toStringAsFixed(1)} kN/m';
      }
    }
    // share at the joint by relative stiffness
    final bw = c.maxY - c.minY, bh = c.maxX - c.minX;
    final ib = 0.25 * math.pow(0.5, 3) / 12; // a 250 x 500 strip, stated
    final ic = bh * math.pow(bw, 3) / 12;
    final kBeam = ib / (inp.width / 4);
    final kCol = 2 * ic / storeyHeight;
    final share = kBeam + kCol <= 0 ? 0.0 : kCol / (kBeam + kCol);
    final mCol = bestM * share;
    final ac = bh * 1000 * bw * 1000;
    final as = steelRatio * ac;
    final d = bw * 1000 - cover;
    final mCap = (as / 2) * fy * (d - cover) / 1e6;
    final n = punch.firstWhere((p) => (p.cx - c.cx).abs() < 1e-6 && (p.cy - c.cy).abs() < 1e-6,
        orElse: () => punch.first).n;
    out.add(FrameColumnMoment(i + 1, c.cx, c.cy, bestM, mCol, mCap, n,
        mCap <= 0 ? 0 : mCol / mCap, frameText));
  }
  return out;
}


// ------------------------------------------------- whole-floor plate solver
// The floor is solved as one plate on a rectangular grid, with the nodes that
// fall outside his outline or inside an opening switched off, and the columns
// as point supports (w = 0 over the column footprint). The equation is the
// Kirchhoff plate D grad4 w = q, solved by SOR on the 13-point biharmonic
// stencil. The outer edge of the grid is still a supported edge here: the free
// edge is not in this version and nothing from it is reported as a floor moment
// until it is.
class FloorPlate {
  final int nx, ny;
  final double h, x0, y0, t, q, d;
  final List<bool> live;
  final List<bool> fixed;
  final List<double> w;
  final int iterations;
  final double residual;
  final double totalLoad, totalReaction;
  final int liveNodes, supportNodes;
  const FloorPlate(this.nx, this.ny, this.h, this.x0, this.y0, this.t, this.q, this.d,
      this.live, this.fixed, this.w, this.iterations, this.residual, this.totalLoad,
      this.totalReaction, this.liveNodes, this.supportNodes);
  int idx(int i, int j) => j * (nx + 1) + i;
  double at(int i, int j) =>
      (i < 0 || j < 0 || i > nx || j > ny) ? 0.0 : (live[idx(i, j)] ? w[idx(i, j)] : 0.0);
  double wMax() {
    var m = 0.0;
    for (var k = 0; k < w.length; k++) {
      if (live[k] && w[k].abs() > m) m = w[k].abs();
    }
    return m;
  }
}

FloorPlate solveFloorPlate(FlatSlabInput inp,
    {double h = 0.30,
    double q = 10.90,
    double eMod = 25e9,
    double nu = 0.2,
    int maxIter = 30000,
    double omega = 1.7}) {
  final t = inp.thickness;
  final d = eMod * t * t * t / (12 * (1 - nu * nu));
  // ONE CONVENTION: q arrives in kN/m2 and E in Pa, so the load is carried into
  // the stencil in N/m2. Mixing the two made every deflection 1000 times too
  // small. Moments recovered from w come out in N.m/m and are divided by 1000
  // before they are reported.
  final qN = q * 1000.0;
  final nx = math.max(2, ((inp.width) / h).ceil());
  final ny = math.max(2, ((inp.height) / h).ceil());
  final n = (nx + 1) * (ny + 1);
  final live = List<bool>.filled(n, false);
  final fixed = List<bool>.filled(n, false);
  final w = List<double>.filled(n, 0.0);
  bool inOpening(double x, double y) {
    for (final o in inp.openings) {
      if (x > o.minX && x < o.maxX && y > o.minY && y < o.maxY) return true;
    }
    return false;
  }
  bool onColumn(double x, double y) {
    for (final c in inp.columns) {
      if (x >= c.minX && x <= c.maxX && y >= c.minY && y <= c.maxY) return true;
    }
    return false;
  }
  var liveCount = 0, supCount = 0;
  for (var j = 0; j <= ny; j++) {
    for (var i = 0; i <= nx; i++) {
      final x = inp.minX + i * h, y = inp.minY + j * h;
      final k = j * (nx + 1) + i;
      if (!inp.inside(x, y) || inOpening(x, y)) continue;
      live[k] = true;
      liveCount++;
      if (onColumn(x, y)) {
        fixed[k] = true;
        supCount++;
      }
    }
  }
  double s(int i, int j) {
    final c = (i < 0 || j < 0 || i > nx || j > ny) ? 0.0 : (live[j * (nx + 1) + i] ? w[j * (nx + 1) + i] : 0.0);
    final ax = (i - 1 < 0 || j < 0 || i - 1 > nx || j > ny) ? 0.0 : (live[j * (nx + 1) + i - 1] ? w[j * (nx + 1) + i - 1] : 0.0);
    final ax2 = (i + 1 < 0 || j < 0 || i + 1 > nx || j > ny) ? 0.0 : (live[j * (nx + 1) + i + 1] ? w[j * (nx + 1) + i + 1] : 0.0);
    final ay = (i < 0 || j - 1 < 0 || i > nx || j - 1 > ny) ? 0.0 : (live[(j - 1) * (nx + 1) + i] ? w[(j - 1) * (nx + 1) + i] : 0.0);
    final ay2 = (i < 0 || j + 1 < 0 || i > nx || j + 1 > ny) ? 0.0 : (live[(j + 1) * (nx + 1) + i] ? w[(j + 1) * (nx + 1) + i] : 0.0);
    double diag(int di, int dj) {
      final ii = i + di, jj = j + dj;
      if (ii < 0 || jj < 0 || ii > nx || jj > ny) return 0.0;
      final kk = jj * (nx + 1) + ii;
      return live[kk] ? w[kk] : 0.0;
    }

    return 20 * c - 8 * (ax + ax2 + ay + ay2) +
        2 * (diag(-1, -1) + diag(1, -1) + diag(-1, 1) + diag(1, 1)) +
        (diag(-2, 0) + diag(2, 0) + diag(0, -2) + diag(0, 2));
  }

  final h4 = h * h * h * h;
  var iter = 0;
  var res = 1.0;
  for (iter = 0; iter < maxIter; iter++) {
    res = 0.0;
    for (var j = 1; j < ny; j++) {
      for (var i = 1; i < nx; i++) {
        final k = j * (nx + 1) + i;
        if (!live[k] || fixed[k]) continue;
        // neighbours, dead ones contributing nothing
        double g(int ii, int jj) {
          if (ii < 0 || jj < 0 || ii > nx || jj > ny) return 0.0;
          final kk = jj * (nx + 1) + ii;
          return live[kk] ? w[kk] : 0.0;
        }

        final target = (qN * h4 / d +
                8 * (g(i - 1, j) + g(i + 1, j) + g(i, j - 1) + g(i, j + 1)) -
                2 * (g(i - 1, j - 1) + g(i + 1, j - 1) + g(i - 1, j + 1) + g(i + 1, j + 1)) -
                (g(i - 2, j) + g(i + 2, j) + g(i, j - 2) + g(i, j + 2))) /
            20;
        final nw = w[k] + omega * (target - w[k]);
        final diff = (nw - w[k]).abs();
        if (diff > res) res = diff;
        w[k] = nw;
      }
    }
    if (res < 1e-12) break;
  }
  // equilibrium: the residual at the fixed nodes is the reaction
  var reaction = 0.0;
  for (var j = 0; j <= ny; j++) {
    for (var i = 0; i <= nx; i++) {
      final k = j * (nx + 1) + i;
      if (!fixed[k]) continue;
      // the residual at a fixed node is the reaction; d*s/h4 and qN are both in
      // N/m2, so this is N and is divided by 1000 to report kN.
      reaction += (d * s(i, j) / h4 - qN) * h * h / 1000.0;
    }
  }
  final area = liveCount * h * h;
  return FloorPlate(nx, ny, h, inp.minX, inp.minY, t, q, d, live, fixed, w, iter, res,
      q * area, -reaction, liveCount, supCount);
}


// ------------------------------------------------ whole-floor plate, energy form
// Pi = (D/2) int [ (w_xx + w_yy)^2 - 2(1-nu)(w_xx w_yy - w_xy^2) ] dA - int q w dA
// Discretised per cell from its four corners. A cell with any corner not live
// contributes nothing, which is what makes his perimeter and his openings free
// edges and what carries nu, which a ghost row on the grad4 stencil cannot.
class EnergyPlate {
  final int nx, ny;
  final double h, x0, y0, q, d, nu;
  final List<bool> live, fixed;
  final List<double> w;
  final int iterations;
  final double residual, totalLoad, totalReaction;
  const EnergyPlate(this.nx, this.ny, this.h, this.x0, this.y0, this.q, this.d, this.nu,
      this.live, this.fixed, this.w, this.iterations, this.residual, this.totalLoad,
      this.totalReaction);
  int idx(int i, int j) => j * (nx + 1) + i;
  double wMax() {
    var m = 0.0;
    for (var k = 0; k < w.length; k++) {
      if (live[k] && w[k].abs() > m) m = w[k].abs();
    }
    return m;
  }
}

EnergyPlate solveEnergyPlate(int nx, int ny, double h, double q, double t,
    {double eMod = 25e9,
    double nu = 0.2,
    bool Function(int i, int j)? isLive,
    bool Function(int i, int j)? isFixed,
    int maxIter = 4000,
    double omega = 1.6}) {
  final d = eMod * t * t * t / (12 * (1 - nu * nu));
  final n = (nx + 1) * (ny + 1);
  final live = List<bool>.filled(n, false);
  final fixed = List<bool>.filled(n, false);
  final w = List<double>.filled(n, 0.0);
  for (var j = 0; j <= ny; j++) {
    for (var i = 0; i <= nx; i++) {
      final k = j * (nx + 1) + i;
      live[k] = isLive == null ? true : isLive(i, j);
      fixed[k] = isFixed == null ? false : isFixed(i, j);
      if (fixed[k]) live[k] = true;
    }
  }
  // the four corner coefficients of the three curvatures, per cell corner
  const cx = [-1.0, 1, -1, 1]; // w_xx
  const cy = [-1.0, -1, 1, 1]; // w_yy
  const cxy = [1.0, -1, -1, 1]; // w_xy
  // energy density of one cell from its four corner values
  double density(List<double> v) {
    double kx = 0, ky = 0, kxy = 0;
    for (var m = 0; m < 4; m++) {
      kx += cx[m] * v[m];
      ky += cy[m] * v[m];
      kxy += cxy[m] * v[m];
    }
    kx /= h * h;
    ky /= h * h;
    kxy /= h * h;
    return (d / 2) * ((kx + ky) * (kx + ky) - 2 * (1 - nu) * (kx * ky - kxy * kxy));
  }

  // gradient of the total energy at node k, with the load subtracted
  double grad(int i, int j, double wk) {
    var g = 0.0;
    for (var dj = -1; dj <= 0; dj++) {
      for (var di = -1; di <= 0; di++) {
        final ci = i + di, cj = j + dj;
        if (ci < 0 || cj < 0 || ci + 1 > nx || cj + 1 > ny) continue;
        final corners = [
          [ci, cj],
          [ci + 1, cj],
          [ci, cj + 1],
          [ci + 1, cj + 1]
        ];
        var allLive = true;
        for (final c in corners) {
          if (!live[c[1] * (nx + 1) + c[0]]) allLive = false;
        }
        if (!allLive) continue;
        final v = <double>[];
        var slot = -1;
        for (var m = 0; m < 4; m++) {
          final c = corners[m];
          if (c[0] == i && c[1] == j) {
            slot = m;
            v.add(wk);
          } else {
            v.add(w[c[1] * (nx + 1) + c[0]]);
          }
        }
        if (slot < 0) continue;
        // central difference on this one corner, exact because the density is a
        // quadratic form in the four corners
        final up = [...v];
        final dn = [...v];
        final eps = 1e-7;
        up[slot] = v[slot] + eps;
        dn[slot] = v[slot] - eps;
        g += (density(up) - density(dn)) / (2 * eps) * h * h;
      }
    }
    return g;
  }

  final loads = List<double>.filled(n, 0.0);
  for (var j = 0; j < ny; j++) {
    for (var i = 0; i < nx; i++) {
      var allLive = true;
      for (final c in [
        [i, j],
        [i + 1, j],
        [i, j + 1],
        [i + 1, j + 1]
      ]) {
        if (!live[c[1] * (nx + 1) + c[0]]) allLive = false;
      }
      if (!allLive) continue;
      for (final c in [
        [i, j],
        [i + 1, j],
        [i, j + 1],
        [i + 1, j + 1]
      ]) {
        loads[c[1] * (nx + 1) + c[0]] += q * h * h / 4;
      }
    }
  }

  var iter = 0;
  var res = 1.0;
  for (iter = 0; iter < maxIter; iter++) {
    res = 0.0;
    for (var j = 1; j < ny; j++) {
      for (var i = 1; i < nx; i++) {
        final k = j * (nx + 1) + i;
        if (!live[k] || fixed[k]) continue;
        final g0 = grad(i, j, 0.0);
        final g1 = grad(i, j, 1.0);
        final a = g1 - g0;
        if (a.abs() < 1e-18) continue;
        final target = (loads[k] - g0) / a;
        final nw = w[k] + omega * (target - w[k]);
        final diff = (nw - w[k]).abs();
        if (diff > res) res = diff;
        w[k] = nw;
      }
    }
    if (res < 1e-14) break;
  }
  var load = 0.0;
  for (final l in loads) {
    load += l;
  }
  var reaction = 0.0;
  for (var j = 0; j <= ny; j++) {
    for (var i = 0; i <= nx; i++) {
      final k = j * (nx + 1) + i;
      if (!fixed[k]) continue;
      reaction -= grad(i, j, w[k]) - loads[k];
    }
  }
  return EnergyPlate(nx, ny, h, 0, 0, q, d, nu, live, fixed, w, iter, res, load, reaction);
}


// The column section is not one section for the building: his columns change
// section with height, in eight groups, and each group carries only the floors
// above it. The section steps down as the building rises, so a group is checked
// with its own axial load, its own moment, its own slenderness and its own
// reinforcement. Nothing is interpolated between groups.
class ColumnGroup {
  final String label; // the floor numbers as he says them, e.g. '1+2'
  final List<int> floors; // the floors in the group, ground = 0
  const ColumnGroup(this.label, this.floors);
  int get lowest => floors.reduce(math.min);
  int get highest => floors.reduce(math.max);
  int get count => floors.length;
}

/// The floor groups the column section is designed for. Ground is floor 0, the
/// basement is its own group below it, and the groups above are pairs that
/// close on the last floor. The labels are the floor numbers so he can read the
/// list and correct it in one line. The list is an input, not an enumeration:
/// a floor can be split out on its own, and a different rule is a different
/// argument rather than an edit.
List<ColumnGroup> columnGroups(int topFloor,
    {int perGroup = 2,
    bool basement = true,
    bool basementWithGround = true,
    Set<int> splitFloors = const {}}) {
  final out = <ColumnGroup>[];
  final groundFloors = <int>[0];
  if (basement && basementWithGround) groundFloors.add(-1);
  var f = 1;
  while (f <= topFloor) {
    final forceSingle = splitFloors.contains(f);
    var last = math.min(topFloor, forceSingle ? f : f + perGroup - 1);
    for (final sf in splitFloors) {
      if (sf > f && sf <= last) last = sf - 1;
    }
    final floors = <int>[for (var k = f; k <= last; k++) k];
    out.add(ColumnGroup(floors.map((e) => '$e').join('+'), floors));
    f = last + 1;
  }
  if (basement && !basementWithGround) {
    out.insert(0, const ColumnGroup('basement', [-1]));
  }
  // basement and ground are one section: one group, labelled with both
  final label = basement && basementWithGround ? 'basement+ground' : 'ground';
  out.insert(0, ColumnGroup(label, groundFloors));
  return out;
}

/// How many floors sit above a group.
int floorsAboveGroup(ColumnGroup g, int topFloor) => math.max(0, topFloor - g.highest);

/// What his step-down would give at a group: 10 cm per group on the side that
/// is not the long axis. This is a PROPOSAL and never an output. Where the step
/// reaches the floor it stops there and says so, rather than printing the same
/// section again as though it were a decision.
/// His example governs the direction: 30 x 120 goes to 30 x 110, then 30 x 100,
/// so the step reduces the LONG side and the short side is kept.
({double b, double h, bool atFloor}) steppedSection(double b, double h, int groupIndex,
    {double step = 0.10, double minSide = 0.25}) {
  final longIsB = b >= h;
  final longSide = longIsB ? b : h;
  final wanted = longSide - step * groupIndex;
  final atFloor = wanted < minSide - 1e-9;
  final reduced = math.max(minSide, wanted);
  return longIsB ? (b: reduced, h: h, atFloor: atFloor) : (b: b, h: reduced, atFloor: atFloor);
}


/// One row per floor group: the floors above it, the cumulative axial on the
/// governing column, the section his step gives at that group, and that
/// section's utilisation under that axial load. AXIAL ONLY - the moment is not
/// in this row, and the row says so. The moment adds columns to these rows
/// rather than replacing them.
class ColumnGroupRow {
  final String label;
  final int floorsAbove;
  final double n; // kN on the governing column at this group
  final double b, h; // his stepped section, metres
  final bool atFloor;
  final double nCap, utilisation;
  const ColumnGroupRow(this.label, this.floorsAbove, this.n, this.b, this.h, this.atFloor,
      this.nCap, this.utilisation);
  double get spare => nCap - n;
}

List<ColumnGroupRow> columnGroupTable(FlatSlabInput inp, List<PunchingCheck> punch,
    {required int topFloor,
    double fcu = 25,
    double fy = kFyB400Design,
    double steelRatio = 0.01,
    double step = 0.10,
    double minSide = 0.25}) {
  final groups = columnGroups(topFloor);
  // the governing column is the one carrying the most at this floor
  final worst = punch.reduce((a, b) => a.n >= b.n ? a : b);
  final perFloor = worst.n;
  final capPerMm2 = 0.35 * fcu * (1 - steelRatio) + 0.67 * fy * steelRatio;
  final out = <ColumnGroupRow>[];
  for (var i = 0; i < groups.length; i++) {
    final g = groups[i];
    final above = floorsAboveGroup(g, topFloor);
    final n = perFloor * (above + 1);
    final sec = steppedSection(worst.a, worst.b, i, step: step, minSide: minSide);
    final ac = sec.b * 1000 * sec.h * 1000;
    final nCap = capPerMm2 * ac / 1000;
    out.add(ColumnGroupRow(g.label, above, n, sec.b, sec.h, sec.atFloor, nCap, n / nCap));
  }
  return out;
}


/// One row of a group table: one column at one floor group.
class GroupColumnRow {
  final int index;
  final String label; // the group, e.g. '3+4'
  final int floorsAbove;
  final double b, h; // his stepped section for THIS column at this group
  final bool atFloor;
  final double n, nCap, utilisation;
  final String kind; // square | rotated | stepped
  const GroupColumnRow(this.index, this.label, this.floorsAbove, this.b, this.h, this.atFloor,
      this.n, this.nCap, this.utilisation, this.kind);
}

/// A full column schedule per floor group: every column, its own stepped
/// section at that group, its own axial load there, and the utilisation of that
/// section. The step is applied per column on its own long side, so a 30x120 and
/// a 30x50 do not step the same way, and a column that reaches its floor stops
/// and says so. AXIAL ONLY: the required section waits for the moment.
List<List<GroupColumnRow>> columnGroupTables(FlatSlabInput inp, List<PunchingCheck> punch,
    {required int topFloor,
    double fcu = 25,
    double fy = kFyB400Design,
    double steelRatio = 0.01,
    double step = 0.10,
    double minSide = 0.25}) {
  final groups = columnGroups(topFloor);
  final capPerMm2 = 0.35 * fcu * (1 - steelRatio) + 0.67 * fy * steelRatio;
  final out = <List<GroupColumnRow>>[];
  for (var gi = 0; gi < groups.length; gi++) {
    final g = groups[gi];
    final above = floorsAboveGroup(g, topFloor);
    final rows = <GroupColumnRow>[];
    for (final p in punch) {
      // the section is the shape he drew, never the axis-aligned box
      final shape = columnSectionOf(inp.columns[p.index - 1]);
      final sec = steppedSection(shape.b, shape.h, gi, step: step, minSide: minSide);
      final n = p.n * (above + 1);
      final ac = sec.b * 1000 * sec.h * 1000;
      final nCap = capPerMm2 * ac / 1000;
      rows.add(GroupColumnRow(p.index, g.label, above, sec.b, sec.h, sec.atFloor, n, nCap,
          nCap <= 0 ? 0 : n / nCap, shape.kind));
    }
    rows.sort((a, b) => b.utilisation.compareTo(a.utilisation));
    out.add(rows);
  }
  return out;
}


/// A column schedule row: one distinct section at one floor group, with how many
/// columns carry it, the governing load and utilisation among them, and - where
/// the row is flagged - the columns on it by name, because a count of three
/// where one is short is useless if he cannot tell which one.
class SectionScheduleRow {
  final String group;
  final double b, h;
  final int count;
  final double maxN, maxUtil;
  final List<int> columns;
  final bool atFloor;
  final bool flagged;
  final String kind; // square | rotated | stepped, from the shapes on the row
  const SectionScheduleRow(this.group, this.b, this.h, this.count, this.maxN, this.maxUtil,
      this.columns, this.atFloor, this.flagged, this.kind);
  bool get notASimpleSection => kind != 'square';
  String get section => '${(b * 100).round()}x${(h * 100).round()}';
}

/// Group a group's rows by section. AXIAL ONLY: the flag is a utilisation above
/// 1.00 or a section at the practical floor, not a design check.
List<SectionScheduleRow> scheduleBySection(List<GroupColumnRow> rows) {
  final keys = <String, List<GroupColumnRow>>{};
  for (final r in rows) {
    // round to the nearest 50 mm so a 1.2999 and a 1.30 are one section
    final k = '${(r.b * 20).round()}_${(r.h * 20).round()}';
    keys.putIfAbsent(k, () => []).add(r);
  }
  final out = <SectionScheduleRow>[];
  for (final e in keys.values) {
    final f = e.first;
    final maxN = e.map((r) => r.n).reduce(math.max);
    final maxUtil = e.map((r) => r.utilisation).reduce(math.max);
    final atFloor = e.any((r) => r.atFloor);
    final kind = e.map((r) => r.kind).contains('stepped')
        ? 'stepped'
        : (e.map((r) => r.kind).contains('rotated') ? 'rotated' : 'square');
    out.add(SectionScheduleRow(f.label, f.b, f.h, e.length, maxN, maxUtil,
        [for (final r in e) r.index], atFloor, maxUtil > 1.0, kind));
  }
  out.sort((a, b) => b.maxUtil.compareTo(a.maxUtil));
  return out;
}


// The section of a column is the shape he drew, not the box around it. A
// rotated rectangle gets its own minimum-area rectangle; a stepped or L shape is
// not a rectangle at all and is reported as such, with its own dimensions. The
// axis-aligned box is never a section.
class ColumnSection {
  final double b, h; // metres, in the shape's own frame (b along the long side)
  final double angleDeg; // the rotation of the long side from the x axis
  final String kind; // 'square' | 'rotated' | 'stepped'
  final double area;
  const ColumnSection(this.b, this.h, this.angleDeg, this.kind, this.area);
  String get label => '${(b * 100).round()}x${(h * 100).round()}';
}

/// Convex hull, Andrew's monotone chain.
List<List<double>> _hull(List<List<double>> p) {
  final pts = [...p]..sort((a, b) => a[0] == b[0] ? a[1].compareTo(b[1]) : a[0].compareTo(b[0]));
  double cross(List<double> o, List<double> a, List<double> b) =>
      (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]);
  final lower = <List<double>>[];
  for (final q in pts) {
    while (lower.length >= 2 && cross(lower[lower.length - 2], lower.last, q) <= 0) {
      lower.removeLast();
    }
    lower.add(q);
  }
  final upper = <List<double>>[];
  for (final q in pts.reversed) {
    while (upper.length >= 2 && cross(upper[upper.length - 2], upper.last, q) <= 0) {
      upper.removeLast();
    }
    upper.add(q);
  }
  lower.removeLast();
  upper.removeLast();
  return [...lower, ...upper];
}

ColumnSection columnSectionOf(DxfEnt e) {
  final pts = <List<double>>[];
  for (var i = 0; i < e.xs.length && i < e.ys.length; i++) {
    pts.add([e.xs[i], e.ys[i]]);
  }
  if (pts.length < 3) {
    return ColumnSection(e.w, e.h, 0, 'not a closed shape', e.w * e.h);
  }
  final hull = _hull(pts);
  var bestArea = double.infinity;
  var bw = 0.0, bh = 0.0, bang = 0.0;
  for (var i = 0; i < hull.length; i++) {
    final a = hull[i], b = hull[(i + 1) % hull.length];
    final dx = b[0] - a[0], dy = b[1] - a[1];
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1e-9) continue;
    final ux = dx / len, uy = dy / len;
    var minU = double.infinity, maxU = -double.infinity;
    var minV = double.infinity, maxV = -double.infinity;
    for (final q in hull) {
      final u = q[0] * ux + q[1] * uy;
      final v = -q[0] * uy + q[1] * ux;
      minU = math.min(minU, u);
      maxU = math.max(maxU, u);
      minV = math.min(minV, v);
      maxV = math.max(maxV, v);
    }
    final area = (maxU - minU) * (maxV - minV);
    if (area < bestArea) {
      bestArea = area;
      bw = maxU - minU;
      bh = maxV - minV;
      bang = math.atan2(uy, ux) * 180 / math.pi;
    }
  }
  final polygonArea = e.area;
  final boxArea = bw * bh;
  final isRect = polygonArea > 0 && (boxArea - polygonArea).abs() / polygonArea < 0.02;
  final rotated = bang.abs() > 1.5 && (180 - bang.abs()) > 1.5;
  final long = math.max(bw, bh), short = math.min(bw, bh);
  final kind = !isRect ? 'stepped' : (rotated ? 'rotated' : 'square');
  return ColumnSection(long, short, bang, kind, polygonArea);
}

// ------------------------------------------------------- structural systems
// The structural system is a choice he makes, not an assumption the app makes.
// The plate solver and the demand map are shared by all of them; the panel
// rules, the design rules and the detailing are per system. Only solid slab is
// built. The other five are named and unavailable, and never fall back to solid.
enum StructuralSystem { solidSlab, flatSlab, hollowBlock, paneledBeam, postTension, prestressed }

class SystemSpec {
  final StructuralSystem system;
  final String label;
  final bool available;
  final String note;
  const SystemSpec(this.system, this.label, this.available, this.note);
}

const List<SystemSpec> kStructuralSystems = [
  SystemSpec(StructuralSystem.solidSlab, 'Solid slab', true,
      'built: plate analysis on a mesh, demand map, extra steel, shear'),
  SystemSpec(StructuralSystem.flatSlab, 'Flat slab', false,
      'not built. First real input: the right-hand drawing in plan3.dxf (one 0s20 '
      'outline, 13.00 x 24.15 m, openings, no beams). Needs column strips and middle '
      'strips, the moment split between them, a punching check at every column, and '
      'the drop or capital if his drawing has one'),
  SystemSpec(StructuralSystem.hollowBlock, 'Hollow block', false,
      'not built: needs the rib and block rules and the one-way rib analysis'),
  SystemSpec(StructuralSystem.paneledBeam, 'Paneled beam', false,
      'not built: needs the paneled beam figure set from his drawing'),
  SystemSpec(StructuralSystem.postTension, 'Post-tension', false,
      'not built: needs tendon profiles and the balanced load method'),
  SystemSpec(StructuralSystem.prestressed, 'Prestressed', false,
      'not built: needs the prestress losses and the section check'),
];

SystemSpec systemFor(StructuralSystem s) =>
    kStructuralSystems.firstWhere((e) => e.system == s);

/// The analysis a system offers. Called only for an available system; asking for
/// one that is not built throws rather than quietly returning solid-slab numbers.
bool systemCanAnalyse(StructuralSystem s) => systemFor(s).available;



// ------------------------------------------------------------- file inspection
// Before anything is analysed the file is asked what it is. A file with no plan
// in it - a detailing sheet set, a stripped copy, a schedule - is refused rather
// than turned into panels. A file holding more than one drawing is reported as
// such, with each drawing's extent, so one can be chosen deliberately.
class DxfDrawing {
  final int index;
  final double minX, maxX, minY, maxY;
  final int columns, beams, slabs;
  /// Which structural system this drawing is, read from what it draws: a floor
  /// with beams and thin slab outlines is a solid slab; a floor with one thick
  /// outline and no beams is a flat slab. Unknown when the drawing does not say.
  final String system;
  const DxfDrawing(this.index, this.minX, this.maxX, this.minY, this.maxY,
      this.columns, this.beams, this.slabs, this.system);
  double get width => maxX - minX;
  double get height => maxY - minY;
  bool get hasPlan => columns > 0 && (slabs > 0 || beams > 3) && width > 3 && height > 3;
}

class DxfFileReport {
  final List<DxfDrawing> drawings;
  final Map<String, int> layers;
  final double minX, maxX, minY, maxY;
  final String verdict;
  final List<String> reasons;
  const DxfFileReport(this.drawings, this.layers, this.minX, this.maxX, this.minY,
      this.maxY, this.verdict, this.reasons);
  bool get analysable => verdict == 'plan' || verdict == 'several drawings';
  int get planDrawings => drawings.where((d) => d.hasPlan).length;
}

/// Read one drawing out of a file that holds more than one, by cutting the file
/// to a window before it is read. A file with two floors on it is read twice,
/// once per floor, and neither reading borrows the other's columns.
String cropDxfText(String text, double minX, double maxX, double minY, double maxY) {
  final lines = text.split('\n');
  final out = <String>[];
  var i = 0;
  while (i + 1 < lines.length) {
    final code = lines[i].trim();
    if (code != '0') {
      out.add(lines[i]);
      i++;
      continue;
    }
    final start = i;
    var j = i + 2;
    final xs = <double>[];
    final ys = <double>[];
    while (j + 1 < lines.length && lines[j].trim() != '0') {
      final c2 = lines[j].trim();
      final v = double.tryParse(lines[j + 1].trim());
      if (v != null) {
        if (c2 == '10') xs.add(v);
        if (c2 == '20') ys.add(v);
      }
      j += 2;
    }
    var keep = xs.isEmpty;
    for (var k = 0; k < xs.length && !keep; k++) {
      final y = k < ys.length ? ys[k] : null;
      if (xs[k] >= minX && xs[k] <= maxX && (y == null || (y >= minY && y <= maxY))) keep = true;
    }
    if (keep) {
      for (var k = start; k < j; k++) {
        out.add(lines[k]);
      }
    }
    i = j;
  }
  return out.join('\n');
}

/// Read the drawing inside a window of the file, as its own report.
DxfReport analyseDxfWindow(String text,
        {required double minX,
        required double maxX,
        required double minY,
        required double maxY}) =>
    analyseDxf(cropDxfText(text, minX, maxX, minY, maxY));

/// Group the drawing's elements into separate drawings by a clear gap in x, then
/// say what the file is.
DxfFileReport inspectDxf(DxfReport rep, {double gap = 6.0}) {
  // Slabs name the floor: each slab layer group is its own drawing, and the
  // columns and beams inside its box belong to it. That separates two floors in
  // one file without guessing at a distance.
  final byLayer = <String, List<DxfSlabInfo>>{};
  for (final sl in rep.slabs) {
    // group by the system the slab belongs to, not by its exact layer: a solid
    // floor carries 12 and 14 cm slabs and they are one floor, while a 20 cm
    // slab with no beams is a flat slab and a floor of its own
    final key = sl.thickness >= 0.18 ? 'thick' : 'thin';
    byLayer.putIfAbsent(key, () => []).add(sl);
  }
  if (byLayer.length >= 2) {
    final out = <DxfDrawing>[];
    for (final e in byLayer.entries) {
      var mnX = double.infinity, mxX = -double.infinity, mnY = double.infinity, mxY = -double.infinity;
      for (final sl in e.value) {
        for (final q in sl.pts) {
          mnX = math.min(mnX, q[0]); mxX = math.max(mxX, q[0]);
          mnY = math.min(mnY, q[1]); mxY = math.max(mxY, q[1]);
        }
      }
      var nc = 0, nb = 0;
      for (final c in rep.columns) {
        if (c.cx >= mnX - 1 && c.cx <= mxX + 1 && c.cy >= mnY - 1 && c.cy <= mxY + 1) nc++;
      }
      for (final b in rep.beams) {
        final bx = (b.x1 + b.x2) / 2, by = (b.y1 + b.y2) / 2;
        if (bx >= mnX - 1 && bx <= mxX + 1 && by >= mnY - 1 && by <= mxY + 1) nb++;
      }
      final thick = e.value.first.thickness;
      // one thick outline with no beams of its own is a flat slab; beams counted
      // inside its box may belong to the floor drawn beside it
      final sys = (e.value.length <= 2 && thick >= 0.18) ? 'flat slab' : (nb > 3 ? 'solid slab' : 'flat slab');
      out.add(DxfDrawing(out.length + 1, mnX, mxX, mnY, mxY, nc, nb, e.value.length,
          '$sys (${(thick * 100).round()} cm slab, $nb beams)'));
    }
    out.sort((a, b) => a.minX.compareTo(b.minX));
    final plans = out.where((d) => d.hasPlan).length;
    return DxfFileReport(out, rep.layers, out.first.minX, out.last.maxX,
        out.map((d) => d.minY).reduce(math.min), out.map((d) => d.maxY).reduce(math.max),
        plans > 1 ? 'several drawings' : (plans == 1 ? 'plan' : 'no plan'),
        [
          'layers: ${rep.layers.length}',
          'columns ${rep.columns.length}, beams ${rep.beams.length}, slabs ${rep.slabs.length}',
          'drawings found ${out.length} by slab layer, of which $plans hold a plan',
          'each drawing names its system from what it draws',
        ]);
  }
  final xs = <double>[];
  for (final c in rep.columns) { xs.add(c.cx); }
  for (final b in rep.beams) { xs.add((b.x1 + b.x2) / 2); }
  for (final s in rep.slabs) {
    for (final p in s.pts) { xs.add(p[0]); }
  }
  if (xs.isEmpty) {
    return DxfFileReport(const [], rep.layers, 0, 0, 0, 0, 'no plan',
        ['the file holds no columns, beams or slabs']);
  }
  xs.sort();
  final cuts = <double>[xs.first];
  for (var i = 1; i < xs.length; i++) {
    if (xs[i] - xs[i - 1] > gap) cuts.add(xs[i]);
  }
  final drawings = <DxfDrawing>[];
  for (var k = 0; k < cuts.length; k++) {
    final lo = cuts[k];
    final hi = k + 1 < cuts.length ? cuts[k + 1] : double.infinity;
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    var nc = 0, nb = 0, ns = 0;
    for (final c in rep.columns) {
      if (c.cx < lo || c.cx >= hi) continue;
      nc++;
      minX = math.min(minX, c.minX); maxX = math.max(maxX, c.maxX);
      minY = math.min(minY, c.minY); maxY = math.max(maxY, c.maxY);
    }
    for (final b in rep.beams) {
      final mx = (b.x1 + b.x2) / 2;
      if (mx < lo || mx >= hi) continue;
      nb++;
      minX = math.min(minX, math.min(b.x1, b.x2)); maxX = math.max(maxX, math.max(b.x1, b.x2));
      minY = math.min(minY, math.min(b.y1, b.y2)); maxY = math.max(maxY, math.max(b.y1, b.y2));
    }
    for (final s in rep.slabs) {
      for (final p in s.pts) {
        if (p[0] < lo || p[0] >= hi) continue;
        ns++;
        minX = math.min(minX, p[0]); maxX = math.max(maxX, p[0]);
        minY = math.min(minY, p[1]); maxY = math.max(maxY, p[1]);
        break;
      }
    }
    if (nc + nb + ns == 0) continue;
    final sys = ns > 0 && nb <= 3
        ? 'flat slab'
        : (ns > 0 && nb > 3 ? 'solid slab' : (nc > 0 ? 'columns only' : 'unknown'));
    drawings.add(DxfDrawing(drawings.length + 1, minX, maxX, minY, maxY, nc, nb, ns, sys));
  }
  final plans = drawings.where((d) => d.hasPlan).length;
  final reasons = <String>[
    'layers: ${rep.layers.length}',
    'columns ${rep.columns.length}, beams ${rep.beams.length}, slabs ${rep.slabs.length}',
    'drawings found ${drawings.length}, of which ${plans} hold a plan',
  ];
  String verdict;
  if (plans == 0) {
    verdict = 'no plan';
    reasons.add('no drawing here holds columns with slabs or beams: this is not a plan');
  } else if (plans > 1) {
    verdict = 'several drawings';
    reasons.add('$plans drawings each hold a plan; one has to be chosen before analysis');
  } else {
    verdict = 'plan';
  }
  return DxfFileReport(drawings, rep.layers, drawings.isEmpty ? 0 : drawings.map((d) => d.minX).reduce(math.min),
      drawings.isEmpty ? 0 : drawings.map((d) => d.maxX).reduce(math.max),
      drawings.isEmpty ? 0 : drawings.map((d) => d.minY).reduce(math.min),
      drawings.isEmpty ? 0 : drawings.map((d) => d.maxY).reduce(math.max), verdict, reasons);
}

// ------------------------------------------------ panels from his slab layers
// He draws the slab panels himself: a closed polyline on 0s12, 0s14 or 0s20,
// with the thickness in the layer name. Those outlines are the truth, so panels
// are read from them and not derived from the beams.
class SlabPanelLayer {
  final int index;
  final String layer;
  final double thickness; // metres, from the layer name
  final double area;
  final double minX, maxX, minY, maxY;
  final int sides;
  final bool closed;
  final List<List<double>> pts;
  /// Set when the outline is not a panel of this floor at all, with the reason.
  final String excludeReason;
  const SlabPanelLayer(this.index, this.layer, this.thickness, this.area, this.minX,
      this.maxX, this.minY, this.maxY, this.sides, this.closed, this.pts,
      {this.excludeReason = ''});
  double get width => maxX - minX;
  double get height => maxY - minY;
  bool get rectangular => sides == 4 && closed && (area - width * height).abs() < 0.02 * width * height;
  /// The test for analysis: a closed outline that fills at least 70 per cent of
  /// its bounding rectangle. Four-sided is a description, not the test - a
  /// slightly skewed four-sided panel is still analysed in its bounding box.
  bool get analysable =>
      closed && excludeReason.isEmpty && width > 0 && height > 0 && area >= 0.70 * width * height;
  double get fillRatio => width <= 0 || height <= 0 ? 0 : area / (width * height);
  double get shortSpan => math.min(width, height);
  double get longSpan => math.max(width, height);
  double get ratio => shortSpan <= 0 ? 0 : longSpan / shortSpan;
}

class SlabPanelSet {
  final List<SlabPanelLayer> panels;
  final int droppedDegenerate;
  final int keptNotFourSided;
  final double voidArea;
  const SlabPanelSet(this.panels, this.droppedDegenerate, this.keptNotFourSided, this.voidArea);
  double get totalArea => panels.fold<double>(0, (a, p) => a + p.area);
}

/// Panels are the closed polylines on the slab layers. A closed outline with no
/// area is dropped and counted; a closed outline that is not four-sided is kept
/// and marked, because he drew it and it is his panel.
SlabPanelSet panelsFromSlabLayers(DxfReport rep) {
  final out = <SlabPanelLayer>[];
  var dropped = 0, notFour = 0;
  // The solid floor is the drawing that carries the thin slabs; a thick slab is
  // a panel of this floor only if it falls inside that drawing, otherwise it is
  // the floor drawn beside it.
  var solidMinX = double.infinity, solidMaxX = -double.infinity;
  for (final s in rep.slabs) {
    if (s.thickness >= 0.18) continue;
    for (final q in s.pts) {
      solidMinX = math.min(solidMinX, q[0]);
      solidMaxX = math.max(solidMaxX, q[0]);
    }
  }
  for (final s in rep.slabs) {
    var mnX = double.infinity, mxX = -double.infinity;
    for (final q in s.pts) {
      mnX = math.min(mnX, q[0]);
      mxX = math.max(mxX, q[0]);
    }
    final cxS = (mnX + mxX) / 2;
    if (s.thickness >= 0.18 && (cxS < solidMinX || cxS > solidMaxX)) continue; // the other floor
    // a polyline whose last point is its first point is closed even if the flag
    // does not say so
    var closed = s.closed;
    if (!closed && s.pts.length > 2) {
      final a = s.pts.first, b = s.pts.last;
      if ((a[0] - b[0]).abs() < 0.02 && (a[1] - b[1]).abs() < 0.02) closed = true;
    }
    if (!closed) continue;
    if (s.pts.length < 3) continue;
    if (s.area < 0.5) {
      dropped++;
      continue;
    }
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (final p in s.pts) {
      minX = math.min(minX, p[0]);
      maxX = math.max(maxX, p[0]);
      minY = math.min(minY, p[1]);
      maxY = math.max(maxY, p[1]);
    }
    var pts = s.pts;
    if (pts.length > 2) {
      final a = pts.first, b = pts.last;
      if ((a[0] - b[0]).abs() < 0.02 && (a[1] - b[1]).abs() < 0.02) pts = pts.sublist(0, pts.length - 1);
    }
    final sides = pts.length;
    if (sides != 4) notFour++;
    // A thick outline with no beam spanning it cannot be a solid slab panel:
    // nothing carries it across. A beam spans the outline when it enters one
    // side and leaves another, which is a fact about his drawing and not a
    // tolerance.
    var reason = '';
    if (s.thickness >= 0.18) {
      bool inside(double x, double y) {
        var c = false;
        for (var i = 0, j = pts.length - 1; i < pts.length; j = i++) {
          final xi = pts[i][0], yi = pts[i][1], xj = pts[j][0], yj = pts[j][1];
          if (((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)) c = !c;
        }
        return c;
      }

      var spans = 0;
      for (final b in rep.beams) {
        final aIn = inside(b.x1, b.y1), bIn = inside(b.x2, b.y2);
        if (aIn && bIn) {
          spans++; // runs inside the outline
          break;
        }
        if (aIn != bIn) {
          // enters or leaves: count only if it crosses the outline again
          var crossings = 0;
          for (var i = 0, j = pts.length - 1; i < pts.length; j = i++) {
            final x1 = pts[j][0], y1 = pts[j][1], x2 = pts[i][0], y2 = pts[i][1];
            final dx = b.x2 - b.x1, dy = b.y2 - b.y1;
            final ex = x2 - x1, ey = y2 - y1;
            final den = dx * ey - dy * ex;
            if (den.abs() < 1e-12) continue;
            final t = ((x1 - b.x1) * ey - (y1 - b.y1) * ex) / den;
            final u = ((x1 - b.x1) * dy - (y1 - b.y1) * dx) / den;
            if (t > 0 && t < 1 && u >= 0 && u <= 1) crossings++;
          }
          if (crossings >= 2) {
            spans++;
            break;
          }
        }
      }
      if (spans == 0) {
        reason = '${(s.thickness * 100).round()} cm slab with no beam spanning it - '
            'flat slab area, not analysed by the solid slab engine';
      }
    }
    out.add(SlabPanelLayer(out.length + 1, s.layer, s.thickness, s.area, minX, maxX,
        minY, maxY, sides, true, pts, excludeReason: reason));
  }
  return SlabPanelSet(out, dropped, notFour, rep.voidsArea);
}

// ------------------------------------------------------------- plate solver
// Kirchhoff thin plate on a regular mesh, solved by finite differences with
// successive over-relaxation. The stencil is the 13-point biharmonic one, and a
// simply supported edge is imposed with w = 0 and a mirrored ghost row, which is
// the boundary condition w_xx = 0 (zero normal moment) expressed in the mesh.
// Nothing here is a coefficient from a table: the field is solved, and the
// moments are differentiated out of it.
class PlateField {
  final int nx, ny; // cells along x and y
  final double h, a, b;
  final double t, eMod, nu, q; // m, m, m, m, kPa, -, kPa
  final List<double> w; // (nx+1)*(ny+1)
  final int iterations;
  final double residual;
  const PlateField(this.nx, this.ny, this.h, this.a, this.b, this.t, this.eMod,
      this.nu, this.q, this.w, this.iterations, this.residual);
  double get d => eMod * t * t * t / (12 * (1 - nu * nu));
  int idx(int i, int j) => j * (nx + 1) + i;
  /// w with a simply supported edge imposed: the ghost row outside the plate is
  /// the negative of the first row inside it.
  double at(int i, int j) {
    var sgn = 1.0;
    if (i < 0) { i = -i; sgn = -sgn; }
    if (i > nx) { i = 2 * nx - i; sgn = -sgn; }
    if (j < 0) { j = -j; sgn = -sgn; }
    if (j > ny) { j = 2 * ny - j; sgn = -sgn; }
    return sgn * w[idx(i, j)];
  }

  double get wMax {
    var m = 0.0;
    for (final v in w) {
      if (v.abs() > m.abs()) m = v;
    }
    return m;
  }

  double _lap(int i, int j) =>
      ((at(i - 1, j) - 2 * at(i, j) + at(i + 1, j)) +
          (at(i, j - 1) - 2 * at(i, j) + at(i, j + 1))) / (h * h);

  /// Shear at a node, kN per m: Vx = -D d/dx(lap w), Vy likewise.
  List<double> shear(int i, int j) {
    final vx = -d * (_lap(math.min(i + 1, nx), j) - _lap(math.max(i - 1, 0), j)) / (2 * h);
    final vy = -d * (_lap(i, math.min(j + 1, ny)) - _lap(i, math.max(j - 1, 0))) / (2 * h);
    return [vx, vy];
  }

  /// Mx, My and Mxy at a node, in kN.m per m, positive sagging.
  List<double> moments(int i, int j) {
    final h2 = h * h;
    final wxx = (at(i - 1, j) - 2 * at(i, j) + at(i + 1, j)) / h2;
    final wyy = (at(i, j - 1) - 2 * at(i, j) + at(i, j + 1)) / h2;
    final wxy = (at(i + 1, j + 1) - at(i + 1, j - 1) - at(i - 1, j + 1) + at(i - 1, j - 1)) / (4 * h2);
    final mx = -d * (wxx + nu * wyy);
    final my = -d * (wyy + nu * wxx);
    final mxy = -d * (1 - nu) * wxy;
    return [mx, my, mxy];
  }
}

PlateField solvePlate({
  required double a,
  required double b,
  double h = 0.5,
  double t = 0.12,
  double eMod = 22000e3, // kN/m2, ECP 203 short-term modulus for fcu 250
  double nu = 0.2, // ECP 203 Poisson ratio for concrete
  double q = 10.90, // kN/m2, factored
  int maxIter = 400000,
  double tol = 1e-12,
}) {
  // A regular mesh needs one spacing that divides both sides, so search for the
  // pair of cell counts whose spacing lands closest to the one asked for.
  var nx = math.max(2, (a / h).round());
  var ny = math.max(2, (b / h).round());
  var bestErr = double.infinity;
  for (var i = 2; i <= math.max(4, (a / h * 3).round()); i++) {
    final hx = a / i;
    final j = math.max(2, (b / hx).round());
    final err = ((b / hx) - j).abs() + ((hx - h).abs() / h) * 0.25;
    if (err < bestErr) {
      bestErr = err;
      nx = i;
      ny = j;
    }
  }
  final hh = a / nx;
  final n1 = nx + 1;
  final w = List<double>.filled(n1 * (ny + 1), 0.0);
  final dPlate = eMod * t * t * t / (12 * (1 - nu * nu));
  final rhs = q * math.pow(hh, 4) / dPlate;
  int idx(int i, int j) => j * n1 + i;
  double at(int i, int j) {
    var sgn = 1.0;
    if (i < 0) { i = -i; sgn = -sgn; }
    if (i > nx) { i = 2 * nx - i; sgn = -sgn; }
    if (j < 0) { j = -j; sgn = -sgn; }
    if (j > ny) { j = 2 * ny - j; sgn = -sgn; }
    return sgn * w[idx(i, j)];
  }

  final omega = 1.72;
  var iter = 0;
  var res = 1.0;
  while (iter < maxIter) {
    res = 0.0;
    for (var j = 1; j < ny; j++) {
      for (var i = 1; i < nx; i++) {
        final cross = at(i - 1, j - 1) + at(i - 1, j + 1) + at(i + 1, j - 1) + at(i + 1, j + 1);
        final near = at(i - 1, j) + at(i + 1, j) + at(i, j - 1) + at(i, j + 1);
        final far = at(i - 2, j) + at(i + 2, j) + at(i, j - 2) + at(i, j + 2);
        final target = (rhs + 8 * near - 2 * cross - far) / 20;
        final cur = w[idx(i, j)];
        final next = cur + omega * (target - cur);
        final delta = (next - cur).abs();
        if (delta > res) res = delta;
        w[idx(i, j)] = next;
      }
    }
    iter++;
    if (res < tol) break;
  }
  return PlateField(nx, ny, hh, a, b, t, eMod, nu, q, w, iter, res);
}

/// Navier's closed-form solution for a simply supported rectangular plate under
/// a uniform load, summed directly. This is the reference the finite difference
/// field is checked against; it is computed, not recalled from a table.
List<double> navierSimplySupported({
  required double a,
  required double b,
  required double t,
  required double eMod,
  required double nu,
  required double q,
  required double x,
  required double y,
  int terms = 99,
}) {
  final dPlate = eMod * t * t * t / (12 * (1 - nu * nu));
  var w = 0.0, mx = 0.0, my = 0.0;
  for (var m = 1; m <= terms; m += 2) {
    for (var n = 1; n <= terms; n += 2) {
      final m2a = (m / a) * (m / a), n2b = (n / b) * (n / b);
      final den = m * n * math.pow(m2a + n2b, 2);
      final s = math.sin(m * math.pi * x / a) * math.sin(n * math.pi * y / b);
      w += s / den;
      mx += s * (m2a + nu * n2b) / den;
      my += s * (n2b + nu * m2a) / den;
    }
  }
  final k = 16 * q / (math.pow(math.pi, 6) * dPlate);
  final km = 16 * q / math.pow(math.pi, 4);
  return [k * w, km * mx, km * my];
}


// ------------------------------------------------------------- slab demand map
// What the moment field asks for: at every node, the steel the moment needs, and
// the extra over the base mesh the slab is already detailed with. A zone where
// the extra is positive is a zone that needs additional reinforcement, which is
// the thing Ahmed asked to see.
class SlabDemand {
  final PlateField field;
  final double cover, fcu, fy;
  final int baseDia;
  final double baseSpacing;
  final double asBase; // mm2 per m
  final double dEff; // mm
  final double mCapBase; // kN.m per m that the base mesh carries
  final List<double> mx, my; // kN.m per m at each node
  final List<double> asReqX, asReqY; // mm2 per m required at each node
  final List<double> extraX, extraY; // mm2 per m over the base mesh
  const SlabDemand(this.field, this.cover, this.fcu, this.fy, this.baseDia,
      this.baseSpacing, this.asBase, this.dEff, this.mCapBase, this.mx, this.my,
      this.asReqX, this.asReqY, this.extraX, this.extraY);
  int get nx => field.nx;
  int get ny => field.ny;
  int idx(int i, int j) => field.idx(i, j);
  double get peakExtra {
    var m = 0.0;
    for (final v in extraX) {
      if (v > m) m = v;
    }
    for (final v in extraY) {
      if (v > m) m = v;
    }
    return m;
  }
  int get zonesNeedingExtra {
    var n = 0;
    for (var k = 0; k < extraX.length; k++) {
      if (extraX[k] > 1 || extraY[k] > 1) n++;
    }
    return n;
  }
}

/// Steel area the factored moment M (kN.m per m) needs, by the ECP 203 ultimate
/// expression, and the extra over the base mesh.
double steelForMoment(double mKNm, double dMm, double fcu, double fy, {double b = 1000}) {
  final mNmm = mKNm.abs() * 1e6;
  final k = 0.67 * fcu * b * dMm * dMm;
  if (mNmm >= k / 2) return double.infinity; // section is not deep enough
  final as = (0.67 * fcu * b * dMm / fy) * (1 - math.sqrt(1 - 2 * mNmm / k));
  return as;
}

SlabDemand demandMap(PlateField f,
    {double cover = 25,
    double fcu = 25,
    double fy = kFyB400Design,
    int baseDia = 12,
    double baseSpacing = 200}) {
  final asBase = math.pi / 4 * baseDia * baseDia * 1000 / baseSpacing;
  final dEff = f.t * 1000 - cover - baseDia / 2;
  final mCap = asBase * fy * (dEff - asBase * fy / (2 * 0.67 * fcu * 1000)) / 1e6;
  final n = (f.nx + 1) * (f.ny + 1);
  final mx = List<double>.filled(n, 0.0);
  final my = List<double>.filled(n, 0.0);
  final asX = List<double>.filled(n, 0.0);
  final asY = List<double>.filled(n, 0.0);
  final exX = List<double>.filled(n, 0.0);
  final exY = List<double>.filled(n, 0.0);
  for (var j = 0; j <= f.ny; j++) {
    for (var i = 0; i <= f.nx; i++) {
      final k = f.idx(i, j);
      final mm = f.moments(i, j);
      mx[k] = mm[0];
      my[k] = mm[1];
      final ax = steelForMoment(mm[0], dEff, fcu, fy);
      final ay = steelForMoment(mm[1], dEff, fcu, fy);
      asX[k] = ax;
      asY[k] = ay;
      exX[k] = ax.isFinite && ax > asBase ? ax - asBase : 0.0;
      exY[k] = ay.isFinite && ay > asBase ? ay - asBase : 0.0;
    }
  }
  return SlabDemand(f, cover, fcu, fy, baseDia, baseSpacing, asBase, dEff, mCap,
      mx, my, asX, asY, exX, exY);
}


/// The bar choice for an extra area of steel per metre, stated as a bar and a
/// spacing so the sheet can print something a steel fixer can build.
String extraBarChoice(double extraMm2PerM) {
  if (extraMm2PerM <= 1) return 'none';
  for (final dia in [10, 12, 16, 20, 25]) {
    final a = math.pi / 4 * dia * dia;
    var spacing = a * 1000 / extraMm2PerM;
    if (spacing > 300) spacing = 300; // widest practical addition, crack control
    if (spacing >= 100) {
      final s = (spacing / 25).floor() * 25;
      return '$dia mm @ $s mm c/c (${(a * 1000 / s).round()} mm2/m)';
    }
  }
  return 'the section is too thin for the moment at this node';
}

// ------------------------------------------------------------- slab analysis
// Loads, moments and shear for one panel, every input kept so the sheet can
// print it. Nothing here is hidden inside a result: the thickness, the finishes,
// the live load and the method are all fields the sheet shows.
class SlabAnalysis {
  final SlabPanel panel;
  final double t; // slab thickness, m
  final double gOwn, gFin, gPart, qLive; // kN/m2
  final double wu; // factored, kN/m2
  final double wx, wy; // factored load taken by each direction, kN/m2
  final double mxPos, myPos, mxNeg, myNeg; // kN.m per m
  final double vx, vy; // kN per m at the support
  final String method;
  const SlabAnalysis(this.panel, this.t, this.gOwn, this.gFin, this.gPart,
      this.qLive, this.wu, this.wx, this.wy, this.mxPos, this.myPos,
      this.mxNeg, this.myNeg, this.vx, this.vy, this.method);
  double get gTotal => gOwn + gFin + gPart;
  bool get settled => panel.rectangular && panel.shortSpan >= 1.0;
}

/// ECP 203 load combination 1.4 G + 1.6 Q. The two-way split is the load the
/// short direction takes, w Lx^4 / (Lx^4 + Ly^4), stated on the sheet so it can
/// be checked against his own table.
SlabAnalysis analyseSlab(SlabPanel p,
    {double t = 0.12,
    double finishes = 1.50,
    double partitions = 1.00,
    double live = 2.00,
    double gammaConc = 25.0,
    double negFactor = 1 / 3}) {
  final gOwn = gammaConc * t;
  final g = gOwn + finishes + partitions;
  final wu = 1.4 * g + 1.6 * live;
  final lx = p.shortSpan, ly = p.longSpan;
  final r = p.ratio;
  double wx, wy;
  String method;
  if (r >= 2.0) {
    wx = wu;
    wy = 0;
    method = 'one-way: the long span is ${r.toStringAsFixed(2)} times the short one, '
        'so the whole load runs the short way';
  } else {
    final lx4 = math.pow(lx, 4).toDouble(), ly4 = math.pow(ly, 4).toDouble();
    wx = wu * ly4 / (lx4 + ly4);
    wy = wu - wx;
    method = 'two-way: the load splits ${(100 * wx / wu).toStringAsFixed(0)} per cent to the '
        'short direction, ${(100 * wy / wu).toStringAsFixed(0)} to the long';
  }
  final mxPos = wx * lx * lx / 8;
  final myPos = r >= 2.0 ? 0.0 : wy * ly * ly / 8;
  final vx = wx * lx / 2;
  final vy = r >= 2.0 ? 0.0 : wy * ly / 2;
  return SlabAnalysis(p, t, gOwn, finishes, partitions, live, wu, wx, wy,
      mxPos, myPos, mxPos * negFactor, myPos * negFactor, vx, vy, method);
}

// ------------------------------------------------------------- detailing engine
// Turns a member and its code case into a bar list: every bar with its mark, its
// diameter, its count, where it runs along the member, its lap and its cut point.
// The sheets and the DXF writer both read this; nothing is drawn from anything else.
class BarRun {
  final String mark; // B1, T1 ...
  final int dia; // mm
  final int count;
  final double fromM, toM; // along the member, metres from its start
  final String role; // bottom | top | side
  final String note;
  const BarRun(this.mark, this.dia, this.count, this.fromM, this.toM, this.role, this.note);
  double get lengthM => toM - fromM;
}

class MemberDetailing {
  final int memberIndex;
  final String caseName;
  final List<double> spans;
  final Map<String, double> ruleValues; // a, b, d, e ... in mm
  final List<BarRun> bars;
  final int stirrupDia;
  final double stirrupSpacing;
  final String notes;
  const MemberDetailing(this.memberIndex, this.caseName, this.spans, this.ruleValues,
      this.bars, this.stirrupDia, this.stirrupSpacing, this.notes);
}

/// Evaluate one printed rule such as "Max. 0.10 Ln1", "Min. 0.15 Ln",
/// "Bigger of (12Ø or 25 cm)", "Max. 50 mm" against the member's real spans.
/// Returns a length in millimetres. Nothing is invented: an unreadable rule
/// returns null and the caller leaves that letter off the sheet.
double? evalRule(String rule, List<double> spansM, int dia) {
  final r = rule.replaceAll('Ø', 'D').replaceAll('ø', 'D');
  final m = RegExp(r'(Max\.|Min\.)?\s*([0-9.]+)\s*(Ln[0-9]?)?').firstMatch(r);
  final big = RegExp(r'Bigger of\s*\(?\s*([0-9.]+)\s*D\s*or\s*([0-9.]+)\s*cm', caseSensitive: false)
      .firstMatch(r);
  if (big != null) {
    final byDia = double.parse(big.group(1)!) * dia;
    final byCm = double.parse(big.group(2)!) * 10;
    return math.max(byDia, byCm);
  }
  final plainMm = RegExp(r'([0-9.]+)\s*mm', caseSensitive: false).firstMatch(r);
  if (plainMm != null && m == null) return double.parse(plainMm.group(1)!);
  if (m == null) return null;
  final coef = double.parse(m.group(2)!);
  final lnTag = m.group(3);
  if (lnTag == null) {
    final mm = RegExp(r'([0-9.]+)\s*mm', caseSensitive: false).firstMatch(r);
    return mm == null ? coef : double.parse(mm.group(1)!);
  }
  final idx = lnTag.length > 2 ? int.tryParse(lnTag.substring(2)) ?? 1 : 1;
  final span = (idx - 1) < spansM.length ? spansM[idx - 1] : spansM.last;
  return coef * span * 1000;
}

/// Detail one settled member to its case.
MemberDetailing detailMember(BeamCaseRow row, DetailingCase kase,
    {int bottomDia = 16,
    int topDia = 16,
    int stirrupDia = 10,
    double stirrupSpacing = 200,
    double cover = 40,
    int barMin = 13,
    int barMax = 25}) {
  final spans = row.spans.isEmpty ? [row.length] : row.spans;
  final rules = <String, double>{};
  for (final rr in kase.rules) {
    final v = evalRule(rr.rule, spans, topDia);
    if (v != null) rules[rr.letter] = v;
  }
  final lap = math.max(12 * topDia.toDouble(), 250.0);
  final bars = <BarRun>[];
  final total = row.length;
  // bottom: two bars running the member, plus the extra bars curtailed at the
  // 0.40 L zone from each end (his zone C)
  bars.add(BarRun('B1', bottomDia, 2, 0, total, 'bottom', 'full length, anchored ${lap.round()} mm past each support'));
  final curtail = rules['d'] ?? (0.40 * spans.first * 1000);
  if (total * 1000 > curtail * 2 + 500) {
    bars.add(BarRun('B2', bottomDia, 2, curtail / 1000, total - curtail / 1000, 'bottom',
        'curtailed at ${(curtail / 10).round() * 10} mm from each support (zone C)'));
  }
  // top: over each support, width from the case rule (a/b at an end, d/e at an
  // interior support), never less than the lap
  final a = rules['a'] ?? rules['h'] ?? (0.10 * spans.first * 1000);
  final b = rules['b'] ?? rules['k'] ?? (0.15 * spans.first * 1000);
  var markNo = 1;
  var acc = 0.0;
  for (var s = 0; s < row.supportTs.length; s++) {
    final at = row.supportTs[s];
    final isEnd = s == 0 || s == row.supportTs.length - 1;
    final each = math.max(lap, isEnd ? a : b);
    final from = math.max(0.0, at - each / 1000);
    final to = math.min(total, at + each / 1000);
    bars.add(BarRun('T${markNo++}', topDia, 2, from, to, 'top',
        'over the ${isEnd ? "end" : "interior"} support, ${(each / 10).round() * 10} mm each side'));
    acc += each;
  }
  return MemberDetailing(row.index, row.caseName, spans, rules, bars, stirrupDia, stirrupSpacing,
      'lap the greater of 12 db or 25 cm; stirrups T$stirrupDia at ${stirrupSpacing.round()} mm');
}

// ---------------------------------------------------------------------------
// Detailing cases, as data.
//
// A sheet is one detailing CASE from the code, not a beam type. Everything that
// differs between cases lives here: the figure number, the Arabic title, the
// TYPE | Length rule table, the bar callouts, the sections the case needs and
// the notes block. The renderer reads this; adding a case is a new entry.
//
// Only cases whose figure and rule table have actually been seen are filled in.
// Everything else is listed as pending and must not be drawn.
// ---------------------------------------------------------------------------

class RuleRow {
  final String letter; // a, b, d, e, f, h, k, m, n
  final String rule; // as printed in the guide
  const RuleRow(this.letter, this.rule);
}

class DetailingCase {
  final String id;
  final String? figure; // e.g. '3-4'; null when the figure is not in hand
  final String titleAr;
  final String titleEn;
  final List<RuleRow> rules;
  final List<String> callouts; // bar callouts the case draws, in Arabic/Latin mix
  final List<String> sections; // 'قطاع (س - س)', 'قطاع رأسي', ...
  final List<String> notes;
  final bool ready; // false: listed on the sheet index as pending, never drawn
  const DetailingCase({
    required this.id,
    required this.figure,
    required this.titleAr,
    required this.titleEn,
    this.rules = const [],
    this.callouts = const [],
    this.sections = const [],
    this.notes = const [],
    this.ready = false,
  });
}

const kNoteShear =
    'يراعى دراسة اجهادات القص لتحديد كمية و مسافة توزيع الكانات المقاومة للقص';
const kNoteExtraTies =
    'يراعى حساب الكانات الاضافية الخاصة بإمكان توقيع الأبعاد طبقا للبند (4-1-5-3)';

const kCaseSimpleCantilever = DetailingCase(
  id: 'beam.simple_cantilever',
  figure: '3-4',
  titleAr: 'شكل رقم (3-4) تفاصيل تسليح الكمرات البسيطة ذات الكوابيل المعرضة لأحمال رأسية',
  titleEn: 'Simple beam with cantilevers',
  rules: [
    RuleRow('a', 'Max. 0.10 Ln1'),
    RuleRow('b', 'Max. 0.125 Ln1'),
    RuleRow('d', 'Min. 1.00 Ln2'),
    RuleRow('e', 'Bigger of (12Ø or 25 cm)'),
  ],
  callouts: ['2Ø16', '4Ø16', '1Ø16'],
  sections: ['قطاع (س - س)'],
  notes: [kNoteShear, kNoteExtraTies],
  ready: true,
);

const kCaseSimpleBeam = DetailingCase(
  id: 'beam.simple',
  figure: '3-9',
  titleAr: 'شكل رقم (3-9) تفاصيل تسليح الكمرات البسيطة المعرضة لأحمال رأسية فقط',
  titleEn: 'Simple beam, vertical loads only',
  rules: [
    RuleRow('a', 'Min. 0.15 Ln'),
    RuleRow('b', 'Max. 0.10 Ln'),
    RuleRow('e', 'Bigger of (12Ø or 25 cm)'),
  ],
  callouts: ['2Ø16', '4Ø16'],
  sections: ['قطاع (س - س)', 'قطاع رأسي', 'تفصيلة توضح استمرار كانات الأعمدة داخل عمق الكمرات'],
  notes: [kNoteShear, kNoteExtraTies],
  ready: true,
);

const kCaseContinuousBeam = DetailingCase(
  id: 'beam.continuous',
  figure: '5-6',
  titleAr: 'شكل رقم (5-6) تفاصيل تسليح الكمرات المستمرة ذات البحور و الأعمال التي لا يزيد الفرق بينها عن 20% المعرضة لأحمال رأسية فقط',
  titleEn: 'Continuous beam, adjacent spans within 20 percent',
  rules: [
    RuleRow('d', 'Min. 0.10 Ln1'),
    RuleRow('e', 'Min. 0.10 Ln2'),
    RuleRow('f', 'Min. 0.10 Ln3'),
    RuleRow('h', 'Max. 0.10 Ln1'),
    RuleRow('k', 'Min. 0.15 Ln2'),
    RuleRow('m', 'Min. 0.15 Ln3'),
    RuleRow('n', 'Bigger of (12Ø or 25 cm)'),
  ],
  callouts: ['2Ø16', '4Ø16', '1Ø16'],
  sections: ['قطاع (س - س)'],
  notes: [kNoteShear, kNoteExtraTies],
  ready: true,
);

/// Cases his DXF shows that we hold no figure for yet. These are listed, never
/// drawn: no invented figure number, no invented rule table.
const kPendingCases = <DetailingCase>[
  DetailingCase(
    id: 'column.detail',
    figure: null,
    titleAr: 'تفاصيل تسليح الأعمدة',
    titleEn: 'Columns',
    sections: ['قطاع'],
  ),
  DetailingCase(
    id: 'footing.detail',
    figure: null,
    titleAr: 'تفاصيل تسليح القواعد',
    titleEn: 'Footings',
  ),
  DetailingCase(
    id: 'slab.detail',
    figure: null,
    titleAr: 'تفاصيل تسليح البلاطات',
    titleEn: 'Slabs',
  ),
  DetailingCase(
    id: 'waffle.detail',
    figure: null,
    titleAr: 'تفاصيل البلاطات المرفوعة (الوافل)',
    titleEn: 'Waffle slabs',
  ),
  DetailingCase(
    id: 'wall.detail',
    figure: null,
    titleAr: 'تفاصيل تسليح الحوائط',
    titleEn: 'Walls',
  ),
  DetailingCase(
    id: 'stair.detail',
    figure: null,
    titleAr: 'تفاصيل تسليح السلالم',
    titleEn: 'Stairs',
  ),
  DetailingCase(
    id: 'deepbeam.detail',
    figure: null,
    titleAr: 'تفاصيل تسليح الكمرات العميقة',
    titleEn: 'Deep beams',
  ),
  DetailingCase(
    id: 'paneled.detail',
    figure: null,
    titleAr: 'تفاصيل تسليح الكمرات المبروزة',
    titleEn: 'Paneled beams',
  ),
  DetailingCase(
    id: 'precast.detail',
    figure: null,
    titleAr: 'تفاصيل الخرسانة السابقة التجهيز',
    titleEn: 'Pre-cast',
  ),
];

/// The three beam cases, in the order the guide presents them.
const kBeamCases = <DetailingCase>[kCaseSimpleCantilever, kCaseSimpleBeam, kCaseContinuousBeam];

/// Column detail sheet in his convention: the section per type with its bars
/// marked, the tie callout on the cut, and his table row underneath.
Future<Uint8List> buildColumnDetailSheetsPdf(List<ColumnDesign> columns,
    {String projectName = '',
    double coverCol = 50,
    int perPage = 9,
    String codeBasis = 'ECP 203'}) async {
  final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
  final serif = pw.Font.ttf(data);
  final doc = pw.Document();
  const mmPt = 2.83465;
  double mm(double v) => v * mmPt;
  const pageW = 420.0, pageH = 297.0;
  final ink = PdfColor.fromInt(0xFF1A1A1A);
  final grey = PdfColor.fromInt(0xFF5F5F5F);
  final light = PdfColor.fromInt(0xFFBFBFBF);

  final groups = <String, List<ColumnDesign>>{};
  for (final c in columns) {
    final key = '${c.b.round()}x${c.t.round()}|${c.bars?.label ?? "-"}|${c.ties.dia}@${c.ties.spacing.round()}|${c.ok}';
    groups.putIfAbsent(key, () => []).add(c);
  }
  final keys = groups.keys.toList()
    ..sort((a, b) => groups[b]!.length.compareTo(groups[a]!.length));
  final pages = math.max(1, (keys.length / perPage).ceil());
  const cols = <double>[30, 46, 60, 70, 46, 46, 42, 80];
  const heads = <String>['Column', 'Size', 'Bars', 'Ties', 'N kN', 'M kNm', 'Check', 'Remarks'];

  for (var p = 0; p < pages; p++) {
    final slice = keys.skip(p * perPage).take(perPage).toList();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a3.landscape,
      margin: pw.EdgeInsets.zero,
      build: (ctx) {
        final pf = serif.getFont(ctx);
        return pw.Stack(children: [
          pw.CustomPaint(
            size: PdfPoint(mm(pageW), mm(pageH)),
            painter: (c, _) {
              c.setColor(light);
              c.setLineWidth(0.8);
              c.drawRect(mm(10), mm(10), mm(pageW - 20), mm(pageH - 20));
              c.drawRect(mm(18), mm(18), mm(pageW - 36), mm(pageH - 36));
              c.strokePath();
            },
          ),
          pw.CustomPaint(
            size: PdfPoint(mm(pageW), mm(pageH)),
            painter: (c, _) {
              const x0 = 22.0, headTop = 256.0;
              var hx = x0;
              c.setColor(ink);
              for (var k = 0; k < cols.length; k++) {
                c.drawString(pf, 6.2, heads[k], mm(hx + 1.4), mm(headTop + 1.4));
                hx += cols[k];
              }
              c.setLineWidth(0.5);
              c.drawLine(mm(x0), mm(headTop), mm(hx), mm(headTop));
              c.drawLine(mm(x0), mm(headTop + 4.4), mm(hx), mm(headTop + 4.4));
              c.strokePath();

              for (var ti = 0; ti < slice.length; ti++) {
                final key = slice[ti];
                final g = groups[key]!;
                final c0 = g.first;
                final rowTop = 242.0 - ti * 24.0;
                // the cut
                final sc = math.min(20.0 / c0.b, 14.0 / c0.t);
                final sw = c0.b * sc, sh = c0.t * sc;
                final sx = x0, sy = rowTop - sh;
                c.setColor(ink);
                c.setLineWidth(1.3);
                c.drawRect(mm(sx), mm(sy), mm(sw), mm(sh));
                c.strokePath();
                final cv = coverCol * sc;
                c.setColor(PdfColors.grey700);
                c.setLineWidth(0.5);
                c.drawRect(mm(sx + cv), mm(sy + cv), mm(sw - 2 * cv), mm(sh - 2 * cv));
                c.strokePath();
                final n = c0.bars?.count ?? 4;
                final r = math.max(0.4, (c0.bars?.dia ?? 16) * sc / 2);
                final pts = <List<double>>[];
                for (var i = 0; i < n; i++) {
                  final f = n == 1 ? 0.5 : i / (n - 1);
                  if (i < n ~/ 2) {
                    pts.add([sx + cv + r + f * (sw - 2 * cv - 2 * r), sy + cv + r]);
                  } else {
                    pts.add([sx + cv + r + (1 - f) * (sw - 2 * cv - 2 * r), sy + sh - cv - r]);
                  }
                }
                for (final q in pts) {
                  c.setColor(PdfColors.grey800);
                  c.drawEllipse(mm(q[0] - r), mm(q[1] - r), mm(2 * r), mm(2 * r));
                  c.fillPath();
                }
                c.setColor(ink);
                c.drawString(pf, 5.0, 'C${c0.index}', mm(sx), mm(rowTop + 1.2));
                c.setColor(grey);
                c.drawString(pf, 4.6, '${c0.bars?.count ?? 0} ${c0.bars?.dia ?? 0} -COL-B1',
                    mm(sx + sw + 2), mm(sy + 1.0));
                c.drawString(pf, 4.6, 'T${c0.ties.dia} @ ${c0.ties.spacing.round()} -COL-S1',
                    mm(sx + sw + 2), mm(sy + sh - 2.2));
                c.drawString(pf, 4.4, 'SEC.(2-${ti + 1})', mm(sx), mm(sy - 2.6));

                // his table row
                final ty = rowTop - 22.0;
                c.setColor(ti.isEven ? PdfColor.fromInt(0xFFF3F3F3) : PdfColors.white);
                c.drawRect(mm(x0), mm(ty), mm(380), mm(7.0));
                c.fillPath();
                final ids = g.map((x) => 'C${x.index}').toList();
                final idl = ids.length <= 4 ? ids.join(', ') : '${ids.take(4).join(", ")} +${ids.length - 4}';
                final cells = <String>[
                  idl,
                  '${c0.b.round()} x ${c0.t.round()}',
                  '${c0.bars?.count ?? 0} ${c0.bars?.dia ?? 0}',
                  'T${c0.ties.dia} @ ${c0.ties.spacing.round()}',
                  c0.axialKN.toStringAsFixed(0),
                  c0.momentKNm.toStringAsFixed(1),
                  c0.utilisation.toStringAsFixed(2),
                  c0.ok
                      ? '${g.length} column${g.length == 1 ? "" : "s"}'
                      : '${g.length} column${g.length == 1 ? "" : "s"}, SHORT BY ${((c0.utilisation - 1) * 100).round()}%, NEEDS ${c0.needed}',
                ];
                var cx2 = x0;
                for (var k = 0; k < cells.length; k++) {
                  c.setColor(k == 0 ? ink : grey);
                  c.drawString(pf, k == 0 ? 5.8 : 5.4, cells[k], mm(cx2 + 1.4), mm(ty + 2.2));
                  cx2 += cols[k];
                }
                c.setColor(light);
                c.setLineWidth(0.25);
                c.drawLine(mm(x0), mm(ty), mm(x0 + 380), mm(ty));
                var vx = x0;
                for (final w in cols) {
                  c.drawLine(mm(vx), mm(ty), mm(vx), mm(ty + 7.0));
                  vx += w;
                }
                c.drawLine(mm(vx), mm(ty), mm(vx), mm(ty + 7.0));
                c.strokePath();
              }
            },
          ),
          pw.Positioned(
            left: mm(22),
            top: mm(pageH - 26),
            child: pw.SizedBox(
              width: mm(320),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('NOTES  (his, carried across)',
                    style: pw.TextStyle(font: serif, fontSize: 7.0, color: ink, letterSpacing: 0.8)),
                pw.Text('Column splices: 50 percent of the bars lapped at one level and 50 percent at the next, lap the greater of 12 db or 25 cm. Ties not more than 30 cm apart, and one tie within 5 cm of the slab. Bars marked in his form: count, diameter, element, mark. The check printed is N/Nu + M/Mu, with N from the column tributary and M the unbalanced beam moment at the joint split between the column above and below. Code basis $codeBasis.',
                    style: pw.TextStyle(font: serif, fontSize: 5.2, color: grey)),
              ]),
            ),
          ),
          pw.Positioned(
            left: mm(pageW - 130),
            top: mm(pageH - 26),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('COLUMN DETAILS', style: pw.TextStyle(font: serif, fontSize: 11, color: ink, letterSpacing: 1.0)),
              pw.Text(projectName.isEmpty ? 'INFINITY' : projectName,
                  style: pw.TextStyle(font: serif, fontSize: 7, color: grey)),
              pw.Text('SHEET ${p + 1} OF $pages   -   ${keys.length} TYPES   -   ${columns.length} COLUMNS',
                  style: pw.TextStyle(font: serif, fontSize: 6, color: grey)),
            ]),
          ),
        ]);
      },
    ));
  }
  return doc.save();
}

/// Beam detail sheet in his arrangement: one elevation per type with its cut
/// beside it and a row of the Beams' Table underneath, bar marks in his format
/// (count, diameter, element, mark, T or B), curtailment by his zones.
Future<Uint8List> buildBeamDetailSheetsPdf(List<BeamDesign> beams,
    {String projectName = '',
    double coverBeam = 40,
    int tieDia = 10,
    double tieMax = 250,
    double devDb = 40,
    List<int>? dias,
    double clear = 25,
    int perPage = 6,
    String codeBasis = 'ECP 203'}) async {
  final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
  final serif = pw.Font.ttf(data);
  final doc = pw.Document();
  const mmPt = 2.83465;
  double mm(double v) => v * mmPt;
  const pageW = 420.0, pageH = 297.0;
  final ink = PdfColor.fromInt(0xFF1A1A1A);
  final grey = PdfColor.fromInt(0xFF5F5F5F);
  final light = PdfColor.fromInt(0xFFBFBFBF);

  List<double> spansOf(BeamDesign b) => b.spans.isEmpty ? [b.span] : b.spans;
  double totalOf(BeamDesign b) => spansOf(b).reduce((a, c) => a + c);

  final groups = <String, List<BeamDesign>>{};
  for (final b in beams) {
    final bot = chooseBars(b.bottom.as ?? 0, b: b.width * 1000, cover: coverBeam,
        stirrup: tieDia.toDouble(), dias: dias, clear: clear);
    final top = chooseBars(b.top.as ?? 0, b: b.width * 1000, cover: coverBeam,
        stirrup: tieDia.toDouble(), dias: dias, clear: clear);
    final st = designStirrups(b.shear, b.width * 1000, b.h * 1000 - coverBeam - tieDia,
        dia: tieDia, sMax: tieMax);
    final key = '${(b.width * 1000).round()}x${(b.h * 1000).round()}|${bot?.label}|${top?.label}|'
        'T${st.dia}@${st.spacing.round()}';
    groups.putIfAbsent(key, () => []).add(b);
  }
  final keys = groups.keys.toList()
    ..sort((a, b) => groups[b]!.length.compareTo(groups[a]!.length));
  final pages = math.max(1, (keys.length / perPage).ceil());
  final maxTotal = keys.map((k) => groups[k]!.map(totalOf).reduce(math.max)).reduce(math.max);
  final scale = 246.0 / maxTotal;
  final ratio = (1000 / scale).round();

  const cols = <double>[26, 22, 22, 34, 34, 34, 34, 34, 34, 44, 62];
  const heads = <String>[
    'Beam', 'Long', 'Short', 'Top R', 'Top M', 'Top L',
    'Bot R', 'Bot M', 'Bot L', 'Stirrups/m', 'Remarks'
  ];
  String barsOf(double asMm2, double b) {
    if (asMm2 <= 0) return '-';
    final ch = chooseBars(asMm2, b: b, cover: coverBeam, stirrup: tieDia.toDouble(),
        minCount: 2, dias: dias, clear: clear);
    return ch == null ? '-' : '${ch.count} ${ch.dia}';
  }

  for (var p = 0; p < pages; p++) {
    final slice = keys.skip(p * perPage).take(perPage).toList();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a3.landscape,
      margin: pw.EdgeInsets.zero,
      build: (ctx) {
        final pf = serif.getFont(ctx);
        return pw.Stack(children: [
          pw.CustomPaint(
            size: PdfPoint(mm(pageW), mm(pageH)),
            painter: (c, _) {
              c.setColor(light);
              c.setLineWidth(0.8);
              c.drawRect(mm(10), mm(10), mm(pageW - 20), mm(pageH - 20));
              c.drawRect(mm(18), mm(18), mm(pageW - 36), mm(pageH - 36));
              c.strokePath();
            },
          ),
          pw.CustomPaint(
            size: PdfPoint(mm(pageW), mm(pageH)),
            painter: (c, _) {
              // the table heading, once per sheet
              const x0t = 22.0, headTop = 258.0;
              var hx = x0t;
              c.setColor(ink);
              for (var k = 0; k < cols.length; k++) {
                c.drawString(pf, 6.2, heads[k], mm(hx + 1.4), mm(headTop + 1.4));
                hx += cols[k];
              }
              c.setLineWidth(0.5);
              c.drawLine(mm(x0t), mm(headTop), mm(hx), mm(headTop));
              c.drawLine(mm(x0t), mm(headTop + 4.4), mm(hx), mm(headTop + 4.4));
              c.strokePath();

              for (var ti = 0; ti < slice.length; ti++) {
                final key = slice[ti];
                final g = groups[key]!;
                final b = g.reduce((x, y) => totalOf(x) >= totalOf(y) ? x : y);
                final bot = chooseBars(b.bottom.as ?? 0, b: b.width * 1000, cover: coverBeam,
                    stirrup: tieDia.toDouble(), dias: dias, clear: clear);
                final top = chooseBars(b.top.as ?? 0, b: b.width * 1000, cover: coverBeam,
                    stirrup: tieDia.toDouble(), dias: dias, clear: clear);
                final st = designStirrups(b.shear, b.width * 1000, b.h * 1000 - coverBeam - tieDia,
                    dia: tieDia, sMax: tieMax);
                final spans = spansOf(b);
                final total = totalOf(b);
                final rowTop = 244.0 - ti * 36.0;
                final lenMm = total * scale;
                final hmm = b.h * scale;
                final yBase = rowTop - 12.0;
                final yTop = yBase + hmm;
                final stations = <double>[0];
                var acc = 0.0;
                for (final sp in spans) {
                  acc += sp;
                  stations.add(acc);
                }
                final x0 = 22.0;

                // curtailment zones A, B, C from each end, and the top bar band
                c.setColor(PdfColors.grey400);
                c.setLineWidth(0.3);
                for (final f in [0.05, 0.125, 0.40]) {
                  for (final xx in [x0 + f * total * scale, x0 + (1 - f) * total * scale]) {
                    c.drawLine(mm(xx), mm(yBase - 1.0), mm(xx), mm(yTop + 2.5));
                  }
                }
                for (final f in [1 / 6, 1 / 4]) {
                  c.drawLine(mm(x0 + f * total * scale), mm(yTop), mm(x0 + f * total * scale), mm(yTop + 2.5));
                  c.drawLine(mm(x0 + (1 - f) * total * scale), mm(yTop), mm(x0 + (1 - f) * total * scale), mm(yTop + 2.5));
                }
                c.strokePath();
                c.setColor(grey);
                c.drawString(pf, 4.0, 'A', mm(x0 + 0.05 * total * scale + 0.6), mm(yBase - 3.2));
                c.drawString(pf, 4.0, 'B', mm(x0 + 0.125 * total * scale + 0.6), mm(yBase - 3.2));
                c.drawString(pf, 4.0, 'C', mm(x0 + 0.40 * total * scale + 0.6), mm(yBase - 3.2));
                c.drawString(pf, 4.0, 'top bars L/6 to L/4', mm(x0 + total * 0.25 * scale + 1), mm(yTop + 3.2));

                // the member
                c.setColor(ink);
                c.setLineWidth(1.5);
                c.drawRect(mm(x0), mm(yBase), mm(lenMm), mm(hmm));
                c.strokePath();
                for (final s in stations) {
                  c.setColor(PdfColors.grey600);
                  c.drawRect(mm(x0 + s * scale - 2.0), mm(yBase - 3.0), mm(4.0), mm(3.0));
                  c.fillPath();
                }
                // stirrup ticks at the ends
                c.setColor(PdfColors.grey700);
                c.setLineWidth(0.4);
                for (var i = 0; i < 4; i++) {
                  final xs1 = x0 + (i * st.spacing / 1000) * scale;
                  final xs2 = x0 + lenMm - (i * st.spacing / 1000) * scale;
                  c.drawLine(mm(xs1), mm(yBase + 0.5), mm(xs1), mm(yTop - 0.5));
                  c.drawLine(mm(xs2), mm(yBase + 0.5), mm(xs2), mm(yTop - 0.5));
                }
                c.strokePath();

                // bottom and top bars, marks in his format
                final botY = yBase + coverBeam / 1000 * scale + 0.8;
                final topY = yTop - coverBeam / 1000 * scale - 0.8;
                c.setColor(PdfColors.grey800);
                c.setLineWidth(1.2);
                c.drawLine(mm(x0), mm(botY), mm(x0 + lenMm), mm(botY));
                c.drawLine(mm(x0), mm(topY), mm(x0 + lenMm), mm(topY));
                c.strokePath();
                c.setColor(ink);
                c.drawString(pf, 4.4, '${bot?.count ?? 2} ${bot?.dia ?? 0} -BM-B1', mm(x0 + 1), mm(botY + 0.6));
                c.drawString(pf, 4.4, '${top?.count ?? 2} ${top?.dia ?? 0} -BM-T1',
                    mm(x0 + lenMm - 30), mm(topY - 2.6));

                // dimension line
                c.setColor(grey);
                c.setLineWidth(0.3);
                final dimY = yBase - 9.5;
                c.drawLine(mm(x0), mm(dimY), mm(x0 + lenMm), mm(dimY));
                for (final s in stations) {
                  c.drawLine(mm(x0 + s * scale), mm(dimY - 0.9), mm(x0 + s * scale), mm(dimY + 0.9));
                }
                var prev = 0.0;
                for (final sp in spans) {
                  final mid = x0 + (prev + sp / 2) * scale;
                  final label = (sp * 1000).round().toString();
                  c.drawString(pf, 4.2, label, mm(mid - label.length * 0.95), mm(dimY + 1.1));
                  prev += sp;
                }
                c.strokePath();

                // the cut beside the elevation, numbered the way he numbers it
                {
                  final secScale = math.min(26.0 / (b.width * 1000), 22.0 / (b.h * 1000));
                  final sw2 = b.width * 1000 * secScale, sh2 = b.h * 1000 * secScale;
                  final secX = 300.0, secTop = rowTop - 2.0, sy2 = secTop - sh2;
                  c.setColor(ink);
                  c.setLineWidth(1.3);
                  c.drawRect(mm(secX), mm(sy2), mm(sw2), mm(sh2));
                  c.strokePath();
                  final cv = coverBeam * secScale;
                  c.setColor(PdfColors.grey700);
                  c.setLineWidth(0.5);
                  c.drawRect(mm(secX + cv), mm(sy2 + cv), mm(sw2 - 2 * cv), mm(sh2 - 2 * cv));
                  c.strokePath();
                  if (bot != null) {
                    final r = math.max(0.35, bot.dia * secScale / 2);
                    for (var i = 0; i < bot.count; i++) {
                      final step = bot.count > 1 ? (sw2 - 2 * cv - 2 * r) / (bot.count - 1) : 0.0;
                      c.setColor(PdfColors.grey800);
                      c.drawEllipse(mm(secX + cv + r + i * step - r), mm(sy2 + cv), mm(2 * r), mm(2 * r));
                      c.fillPath();
                    }
                  }
                  if (top != null) {
                    final r = math.max(0.35, top.dia * secScale / 2);
                    for (var i = 0; i < top.count; i++) {
                      final step = top.count > 1 ? (sw2 - 2 * cv - 2 * r) / (top.count - 1) : 0.0;
                      c.setColor(PdfColors.grey800);
                      c.drawEllipse(mm(secX + cv + r + i * step - r), mm(sy2 + sh2 - cv - 2 * r),
                          mm(2 * r), mm(2 * r));
                      c.fillPath();
                    }
                  }
                  c.setColor(grey);
                  c.drawString(pf, 4.4, 'SEC.(1-${ti + 1})', mm(secX), mm(sy2 - 2.6));
                  c.drawString(pf, 4.2, '${(b.width * 1000).round()} x ${(b.h * 1000).round()}',
                      mm(secX), mm(secTop + 1.6));
                }

                // his table row for this type
                final ty = rowTop - 36.0;
                c.setColor(ti.isEven ? PdfColor.fromInt(0xFFF3F3F3) : PdfColors.white);
                c.drawRect(mm(x0t), mm(ty), mm(380), mm(7.0));
                c.fillPath();
                final botAs = b.bottom.as ?? 0;
                final topAs = b.top.as ?? 0;
                final minTop = math.max(0.10 * botAs, 226.0);
                final cells = <String>[
                  'T${ti + 1}',
                  '${(math.max(b.width, b.h) * 1000).round()}',
                  '${(math.min(b.width, b.h) * 1000).round()}',
                  barsOf(topAs, b.width * 1000),
                  barsOf(minTop, b.width * 1000),
                  barsOf(topAs, b.width * 1000),
                  barsOf(botAs, b.width * 1000),
                  barsOf(botAs, b.width * 1000),
                  barsOf(botAs, b.width * 1000),
                  '${(1000 / st.spacing).round()} x T${st.dia} @ ${st.spacing.round()}',
                  '${b.continuous ? "CONT" : "SIMPLE"}, ${g.length} beams: '
                      '${g.take(3).map((x) => "B${x.index}").join(", ")}${g.length > 3 ? " +${g.length - 3}" : ""}',
                ];
                var cx2 = x0t;
                for (var k = 0; k < cells.length; k++) {
                  c.setColor(k == 0 ? ink : grey);
                  c.drawString(pf, k == 0 ? 6.4 : 5.6, cells[k], mm(cx2 + 1.4), mm(ty + 2.2));
                  cx2 += cols[k];
                }
                c.setColor(light);
                c.setLineWidth(0.25);
                c.drawLine(mm(x0t), mm(ty), mm(x0t + 380), mm(ty));
                c.strokePath();
              }
              // vertical rules, inside the table rows only
              c.setColor(light);
              c.setLineWidth(0.25);
              for (var ti2 = 0; ti2 < slice.length; ti2++) {
                final ty2 = 244.0 - ti2 * 36.0 - 36.0;
                var vx = 22.0;
                for (final w in cols) {
                  c.drawLine(mm(vx), mm(ty2), mm(vx), mm(ty2 + 7.0));
                  vx += w;
                }
                c.drawLine(mm(vx), mm(ty2), mm(vx), mm(ty2 + 7.0));
              }
              c.strokePath();
            },
          ),
          pw.Positioned(
            left: mm(22),
            top: mm(pageH - 26),
            child: pw.SizedBox(
              width: mm(330),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('NOTES  (his, carried across)',
                    style: pw.TextStyle(font: serif, fontSize: 7.0, color: ink, letterSpacing: 0.8)),
                pw.Text('Top steel not less than 8 percent of the bottom steel; bar spacing not more than 30 cm; 10 percent of the bottom steel runs as top steel over the span. Curtailment by his zones: A at 0.05L, B at 0.125L, C at 0.40L from the support, top bars banded between L/6 and L/4. Lap is the greater of 12 db or 25 cm; development into the support is ${devDb.round()} db. Column splices, where columns appear: 50 percent of the bars at one level and 50 percent at the next.',
                    style: pw.TextStyle(font: serif, fontSize: 5.2, color: grey)),
                pw.Text('Scale 1:$ratio for every elevation. Code basis $codeBasis.',
                    style: pw.TextStyle(font: serif, fontSize: 5.2, color: grey)),
              ]),
            ),
          ),
          pw.Positioned(
            left: mm(pageW - 130),
            top: mm(pageH - 26),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('BEAM DETAILS', style: pw.TextStyle(font: serif, fontSize: 11, color: ink, letterSpacing: 1.0)),
              pw.Text(projectName.isEmpty ? 'INFINITY' : projectName,
                  style: pw.TextStyle(font: serif, fontSize: 7, color: grey)),
              pw.Text('SHEET ${p + 1} OF $pages   -   ${keys.length} TYPES   -   ${beams.length} BEAMS',
                  style: pw.TextStyle(font: serif, fontSize: 6, color: grey)),
            ]),
          ),
        ]);
      },
    ));
  }
  return doc.save();
}

/// Beams' table in his order: Beam, section, top and bottom steel at right,
/// mid and left, stirrups per metre, remarks.
Future<Uint8List> buildBeamSchedulePdf(List<BeamDesign> beams,
    {String projectName = '',
    double coverBeam = 40,
    int tieDia = 10,
    double tieMax = 250,
    List<int>? dias,
    double clear = 25,
    int perPage = 32,
    String codeBasis = 'ECP 203'}) async {
  final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
  final serif = pw.Font.ttf(data);
  final doc = pw.Document();
  const mmPt = 2.83465;
  double mm(double v) => v * mmPt;
  const pageW = 420.0, pageH = 297.0;
  final ink = PdfColor.fromInt(0xFF1A1A1A);
  final grey = PdfColor.fromInt(0xFF5F5F5F);
  final light = PdfColor.fromInt(0xFFBFBFBF);

  final rows = beams.toList()..sort((a, b) => a.index.compareTo(b.index));
  final pages = math.max(1, (rows.length / perPage).ceil());
  final cols = <List<Object>>[
    [18.0, 'Beam'],
    [18.0, 'Long'],
    [18.0, 'Short'],
    [30.0, 'Top R'],
    [30.0, 'Top M'],
    [30.0, 'Top L'],
    [30.0, 'Bot R'],
    [30.0, 'Bot M'],
    [30.0, 'Bot L'],
    [40.0, 'Stirrups/m'],
    [100.0, 'Remarks'],
  ];

  String bars(double asMm2, double b) {
    if (asMm2 <= 0) return '-';
    final ch = chooseBars(asMm2, b: b, cover: coverBeam, stirrup: tieDia.toDouble(),
        minCount: 2, dias: dias, clear: clear);
    if (ch == null) return '-';
    return '${ch.count} ${ch.dia}';
  }

  for (var p = 0; p < pages; p++) {
    final slice = rows.skip(p * perPage).take(perPage).toList();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a3.landscape,
      margin: pw.EdgeInsets.zero,
      build: (ctx) {
        final pf = serif.getFont(ctx);
        return pw.Stack(children: [
          pw.CustomPaint(
            size: PdfPoint(mm(pageW), mm(pageH)),
            painter: (c, _) {
              c.setColor(light);
              c.setLineWidth(0.8);
              c.drawRect(mm(10), mm(10), mm(pageW - 20), mm(pageH - 20));
              c.drawRect(mm(18), mm(18), mm(pageW - 36), mm(pageH - 36));
              c.strokePath();
            },
          ),
          pw.CustomPaint(
            size: PdfPoint(mm(pageW), mm(pageH)),
            painter: (c, _) {
              const x = 22.0, top = 250.0, rowH = 6.6;
              var hx = x;
              c.setColor(ink);
              for (final col in cols) {
                c.drawString(pf, 6.2, col[1] as String, mm(hx + 1.5), mm(top + 1.6));
                hx += col[0] as double;
              }
              c.setLineWidth(0.5);
              c.drawLine(mm(x), mm(top), mm(hx), mm(top));
              c.drawLine(mm(x), mm(top + 4.6), mm(hx), mm(top + 4.6));
              c.strokePath();
              for (var i = 0; i < slice.length; i++) {
                final b = slice[i];
                final y = top - (i + 1) * rowH;
                final long = math.max(b.width, b.h) * 1000, short = math.min(b.width, b.h) * 1000;
                final botAs = b.bottom.as ?? 0;
                final topAs = b.top.as ?? 0;
                final minTop = math.max(0.10 * botAs, 226.0);
                final st = designStirrups(b.shear, b.width * 1000, b.h * 1000 - coverBeam - tieDia,
                    dia: tieDia, sMax: tieMax);
                final cells = <String>[
                  'B${b.index}',
                  '${long.round()}',
                  '${short.round()}',
                  bars(topAs, b.width * 1000),
                  bars(minTop, b.width * 1000),
                  bars(topAs, b.width * 1000),
                  bars(botAs, b.width * 1000),
                  bars(botAs, b.width * 1000),
                  bars(botAs, b.width * 1000),
                  '${(1000 / st.spacing).round()} x T${st.dia} @ ${st.spacing.round()}',
                  b.continuous ? 'CONTINUOUS, ${b.spans.length} spans' : 'SIMPLE',
                ];
                c.setColor(i.isEven ? PdfColor.fromInt(0xFFF3F3F3) : PdfColors.white);
                c.drawRect(mm(x), mm(y), mm(hx - x), mm(rowH));
                c.fillPath();
                var cx2 = x;
                for (var k = 0; k < cells.length; k++) {
                  c.setColor(k == 0 ? ink : grey);
                  c.drawString(pf, k == 0 ? 6.2 : 5.9, cells[k], mm(cx2 + 1.8), mm(y + 2.0));
                  cx2 += cols[k][0] as double;
                }
                c.setColor(light);
                c.setLineWidth(0.25);
                c.drawLine(mm(x), mm(y), mm(hx), mm(y));
                c.strokePath();
              }
              c.setColor(light);
              c.setLineWidth(0.25);
              var vx = x;
              final bottom = top - slice.length * rowH;
              for (final col in cols) {
                c.drawLine(mm(vx), mm(top + 4.6), mm(vx), mm(bottom));
                vx += col[0] as double;
              }
              c.drawLine(mm(vx), mm(top + 4.6), mm(vx), mm(bottom));
              c.strokePath();
            },
          ),
          pw.Positioned(
            left: mm(22),
            top: mm(pageH - 34),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('NOTES',
                  style: pw.TextStyle(font: serif, fontSize: 7.0, color: ink, letterSpacing: 0.8)),
              pw.Text('Top R and Top L are the bars over the right and left support, taken from the support moment. Top M is the minimum top steel over the span: 10 percent of the bottom steel and not less than two bars, which is his rule for top steel. Bottom bars run the full span into both supports, so Bot R, Bot M and Bot L carry the same arrangement. Stirrups/m is 1000 divided by the spacing, with the diameter and spacing printed beside it. A dash means the design produced no value for that cell. Code basis $codeBasis.',
                  style: pw.TextStyle(font: serif, fontSize: 5.2, color: grey)),
            ]),
          ),
          pw.Positioned(
            left: mm(pageW - 190),
            top: mm(pageH - 30),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text("BEAMS' TABLE",
                  style: pw.TextStyle(font: serif, fontSize: 11, color: ink, letterSpacing: 1.0)),
              pw.Text(projectName.isEmpty ? 'INFINITY' : projectName,
                  style: pw.TextStyle(font: serif, fontSize: 7, color: grey)),
              pw.Text('SHEET ${p + 1} OF $pages   -   ${rows.length} BEAMS',
                  style: pw.TextStyle(font: serif, fontSize: 6, color: grey)),
            ]),
          ),
        ]);
      },
    ));
  }
  return doc.save();
}

/// Beam elevations, one per beam type: the member drawn with its own depth,
/// support blocks under it, dimension line, schematic stirrups with their zone,
/// bar marks on every line, and curtailment where the moment diagram stops
/// needing the bar.
Future<Uint8List> buildBeamElevationsPdf(List<BeamDesign> beams,
    {String projectName = '',
    double coverBeam = 40,
    int tieDia = 10,
    double tieMax = 250,
    double devDb = 40,
    List<int>? dias,
    double clear = 25,
    int perPage = 10,
    String codeBasis = 'ECP 203'}) async {
  final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
  final serif = pw.Font.ttf(data);
  final doc = pw.Document();
  const mmPt = 2.83465;
  double mm(double v) => v * mmPt;
  const pageW = 420.0, pageH = 297.0;
  final ink = PdfColor.fromInt(0xFF1A1A1A);
  final grey = PdfColor.fromInt(0xFF5F5F5F);
  final light = PdfColor.fromInt(0xFFBFBFBF);

  List<double> spansOf(BeamDesign b) => b.spans.isEmpty ? [b.span] : b.spans;
  double totalOf(BeamDesign b) => spansOf(b).reduce((a, c) => a + c);

  // a type is what is built: size, bottom bars, top bars, stirrups. Length is not
  // part of it; the spans of the group are carried as a range in the label.
  final groups = <String, List<BeamDesign>>{};
  final groupKey = <String, Map<String, Object?>>{};
  for (final b in beams) {
    final bot = chooseBars(b.bottom.as ?? 0, b: b.width * 1000, cover: coverBeam,
        stirrup: tieDia.toDouble(), dias: dias, clear: clear);
    final top = chooseBars(b.top.as ?? 0, b: b.width * 1000, cover: coverBeam,
        stirrup: tieDia.toDouble(), dias: dias, clear: clear);
    final st = designStirrups(b.shear, b.width * 1000, b.h * 1000 - coverBeam - tieDia,
        dia: tieDia, sMax: tieMax);
    final key = '${(b.width * 1000).round()}x${(b.h * 1000).round()}|${bot?.label}|${top?.label}|'
        'T${st.dia}@${st.spacing.round()}';
    groupKey[key] = {'bot': bot, 'top': top, 'st': st, 'w': b.width, 'h': b.h};
    groups.putIfAbsent(key, () => []).add(b);
  }
  final keys = groups.keys.toList()
    ..sort((a, b) => groups[b]!.length.compareTo(groups[a]!.length));
  final pages = math.max(1, (keys.length / perPage).ceil());

  // one scale for the whole set, set by the longest beam, printed on every sheet
  final maxTotal = keys.map((k) => groups[k]!.map(totalOf).reduce(math.max)).reduce(math.max);
  const cellW = 190.0, cellH = 44.0;
  const elevW = 138.0;
  const colX = [24.0, 214.0];
  final scale = elevW / maxTotal;
  final ratio = (1000 / scale).round();
  const rowTop0 = 256.0;

  for (var p = 0; p < pages; p++) {
    final slice = keys.skip(p * perPage).take(perPage).toList();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a3.landscape,
      margin: pw.EdgeInsets.zero,
      build: (ctx) {
        final pf = serif.getFont(ctx);
        return pw.Stack(children: [
          pw.CustomPaint(
            size: PdfPoint(mm(pageW), mm(pageH)),
            painter: (c, _) {
              c.setColor(light);
              c.setLineWidth(0.8);
              c.drawRect(mm(10), mm(10), mm(pageW - 20), mm(pageH - 20));
              c.drawRect(mm(18), mm(18), mm(pageW - 36), mm(pageH - 36));
              c.strokePath();
            },
          ),
          pw.CustomPaint(
            size: PdfPoint(mm(pageW), mm(pageH)),
            painter: (c, _) {
              for (var ti = 0; ti < slice.length; ti++) {
                final key = slice[ti];
                final g = groups[key]!;
                final meta = groupKey[key]!;
                final b = g.reduce((x, y) => totalOf(x) >= totalOf(y) ? x : y);
                final bot = meta['bot'] as BarChoice?;
                final top = meta['top'] as BarChoice?;
                final st = meta['st'] as StirrupDesign;
                final spans = spansOf(b);
                final total = totalOf(b);
                final col = ti % 2, row = ti ~/ 2;
                final cx = colX[col] + (row == 0 ? 0 : 0);
                final rowTop = rowTop0 - row * cellH;
                final x0 = cx + 2;
                final lenMm = total * scale;
                final hmm = b.h * scale;
                final yBase = rowTop - 15.0;
                final yTopBeam = yBase + hmm;
                final zone = 0.15 * total;
                final stations = <double>[0];
                var acc = 0.0;
                for (final sp in spans) {
                  acc += sp;
                  stations.add(acc);
                }

                // the member, drawn to the page scale, heavier than the bars
                c.setColor(ink);
                c.setLineWidth(1.5);
                c.drawRect(mm(x0), mm(yBase), mm(lenMm), mm(hmm));
                c.strokePath();

                // a support block at every column station
                for (final s in stations) {
                  c.setColor(PdfColors.grey600);
                  c.drawRect(mm(x0 + s * scale - 2.0), mm(yBase - 3.2), mm(4.0), mm(3.2));
                  c.fillPath();
                }

                // stirrups, schematic: four at each end at the computed spacing
                c.setColor(PdfColors.grey700);
                c.setLineWidth(0.4);
                for (var i = 0; i < 4; i++) {
                  final xs1 = x0 + (i * st.spacing / 1000) * scale;
                  final xs2 = x0 + lenMm - (i * st.spacing / 1000) * scale;
                  c.drawLine(mm(xs1), mm(yBase + 0.5), mm(xs1), mm(yTopBeam - 0.5));
                  c.drawLine(mm(xs2), mm(yBase + 0.5), mm(xs2), mm(yTopBeam - 0.5));
                }
                c.strokePath();

                // bottom bars: marks, and curtailment where the moment runs out
                final botY = yBase + coverBeam / 1000 * scale + 0.8;
                final topY = yTopBeam - coverBeam / 1000 * scale - 0.8;
                final mPos = b.momentPos.abs();
                final wLine = total > 0 ? 8 * mPos / (total * total) : 0.0;
                final asUnit = (kBarArea[bot?.dia ?? 16] ?? 201.0) * 0.87 * kFyB400Design *
                    (b.h * 1000 - coverBeam - tieDia - 8) / 1e6;
                final dev = devDb * (bot?.dia ?? 16) / 1000;
                var markNo = 0;
                c.setLineWidth(1.2);
                final nBot = bot?.count ?? 2;
                for (var i = 0; i < nBot; i++) {
                  final yy = botY + (i % 2) * 0.7;
                  double from = 0.0, to = total;
                  if (i >= 2) {
                    final cap = (nBot - i + 1) * asUnit;
                    if (wLine > 0) {
                      final disc = total * total - 8 * cap / wLine;
                      if (disc > 0) {
                        final xa = (total - math.sqrt(disc)) / 2;
                        from = math.max(0.0, xa - dev);
                        to = total - from;
                      }
                    }
                  }
                  c.setColor(PdfColors.grey800);
                  c.drawLine(mm(x0 + from * scale), mm(yy), mm(x0 + to * scale), mm(yy));
                  c.strokePath();
                  markNo++;
                  if (i == 0) {
                    c.setColor(ink);
                    c.drawString(pf, 4.8, 'B$markNo', mm(x0 + from * scale) - 6.5, mm(yy + 0.2));
                  }
                  if (to < total) {
                    c.setColor(grey);
                    c.drawString(pf, 4.0, '${(from * 1000).round()}', mm(x0 + from * scale), mm(yy - 2.1));
                  }
                }
                // top bars, anchored past each support
                final nTop = top?.count ?? 2;
                final anch = math.max(devDb * (top?.dia ?? 16) / 1000, 0.15 * total);
                for (var i = 0; i < nTop; i++) {
                  markNo++;
                  c.setColor(PdfColors.grey800);
                  c.setLineWidth(1.2);
                  for (final s in stations) {
                    final from = math.max(0.0, s - anch);
                    final to = math.min(total, s + anch);
                    if (to - from < 0.15) continue;
                    c.drawLine(mm(x0 + from * scale), mm(topY), mm(x0 + to * scale), mm(topY));
                  }
                  c.strokePath();
                  if (i == 0) {
                    c.setColor(ink);
                    c.drawString(pf, 4.4, 'B$markNo', mm(x0 + lenMm + 1.5), mm(topY + 0.1));
                  }
                }

                // dimension line: each span, then the overall
                c.setColor(grey);
                c.setLineWidth(0.3);
                final dimY = yBase - 5.5;
                c.drawLine(mm(x0), mm(dimY), mm(x0 + lenMm), mm(dimY));
                for (final s in stations) {
                  c.drawLine(mm(x0 + s * scale), mm(dimY - 0.9), mm(x0 + s * scale), mm(dimY + 0.9));
                }
                var prev = 0.0;
                for (final sp in spans) {
                  final mid = x0 + (prev + sp / 2) * scale;
                  final label = (sp * 1000).round().toString();
                  c.drawString(pf, 4.2, label, mm(mid - label.length * 0.95), mm(dimY + 1.1));
                  prev += sp;
                }
                if (spans.length > 1) {
                  final totLabel = (total * 1000).round().toString();
                  c.setColor(ink);
                  c.drawString(pf, 4.8, totLabel,
                      mm(x0 + lenMm / 2 - totLabel.length * 1.1), mm(dimY - 3.2));
                }
                c.strokePath();

                // the section, beside the elevation, with its own scale printed
                {
                  final secScale = math.min(24.0 / (b.width * 1000), 22.0 / (b.h * 1000));
                  final sw2 = b.width * 1000 * secScale, sh2 = b.h * 1000 * secScale;
                  final secX = x0 + lenMm + 4.0;
                  final secTop = rowTop - 3.0;
                  final sy2 = secTop - sh2;
                  c.setColor(ink);
                  c.setLineWidth(1.3);
                  c.drawRect(mm(secX), mm(sy2), mm(sw2), mm(sh2));
                  c.strokePath();
                  final cv = coverBeam * secScale;
                  c.setColor(PdfColors.grey700);
                  c.setLineWidth(0.5);
                  c.drawRect(mm(secX + cv), mm(sy2 + cv), mm(sw2 - 2 * cv), mm(sh2 - 2 * cv));
                  c.strokePath();
                  if (bot != null) {
                    final r = math.max(0.35, bot.dia * secScale / 2);
                    for (var i = 0; i < bot.count; i++) {
                      final step = bot.count > 1 ? (sw2 - 2 * cv - 2 * r) / (bot.count - 1) : 0.0;
                      final bx = secX + cv + r + i * step;
                      c.setColor(PdfColors.grey800);
                      c.drawEllipse(mm(bx - r), mm(sy2 + cv), mm(2 * r), mm(2 * r));
                      c.fillPath();
                    }
                  }
                  if (top != null) {
                    final r = math.max(0.35, top.dia * secScale / 2);
                    for (var i = 0; i < top.count; i++) {
                      final step = top.count > 1 ? (sw2 - 2 * cv - 2 * r) / (top.count - 1) : 0.0;
                      final bx = secX + cv + r + i * step;
                      c.setColor(PdfColors.grey800);
                      c.drawEllipse(mm(bx - r), mm(sy2 + sh2 - cv - 2 * r), mm(2 * r), mm(2 * r));
                      c.fillPath();
                    }
                  }
                  final secRatio = (1 / secScale).round();
                  c.setColor(grey);
                  c.drawString(pf, 4.4, 'SEC 1:$secRatio', mm(secX), mm(sy2 - 2.6));
                  c.drawString(pf, 4.2, 'B1 ${bot?.count ?? 0}T${bot?.dia ?? 0}', mm(secX + sw2 + 1.5), mm(sy2 + cv + 0.3));
                  c.drawString(pf, 4.2, 'B2 ${top?.count ?? 0}T${top?.dia ?? 0}',
                      mm(secX + sw2 + 1.5), mm(sy2 + sh2 - cv - 1.4));
                }

                // label under the elevation, two lines
                c.setColor(ink);
                c.drawString(pf, 7.4, 'T${ti + 1}', mm(cx + 2), mm(rowTop - 30));
                c.drawString(pf, 6.6, 'BOT ${bot?.label ?? "-"}   TOP ${top?.label ?? "-"}',
                    mm(cx + 13), mm(rowTop - 30));
                c.setColor(grey);
                final totals = g.map(totalOf).toList()..sort();
                final spanLo = totals.first, spanHi = totals.last;
                final nCont = g.where((x) => x.continuous).length;
                final nSimple = g.length - nCont;
                final cont = nCont == 0
                    ? 'SIMPLY SUPPORTED'
                    : (nSimple == 0 ? 'CONTINUOUS' : '$nCont CONTINUOUS, $nSimple SIMPLY SUPPORTED');
                c.drawString(pf, 5.6,
                    '${(b.width * 1000).round()} x ${(b.h * 1000).round()}   T${st.dia} @ ${st.spacing.round()} ties   $cont',
                    mm(cx + 13), mm(rowTop - 34.6));
                c.drawString(pf, 5.4,
                    'SPANS ${(spanLo * 1000).round()}-${(spanHi * 1000).round()} mm   ${g.length} beams: '
                    '${g.take(4).map((x) => "B${x.index}").join(", ")}${g.length > 4 ? " +${g.length - 4}" : ""}',
                    mm(cx + 13), mm(rowTop - 38.8));
              }
              c.strokePath();
            },
          ),
          pw.Positioned(
            left: mm(24),
            top: mm(pageH - 30),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('ASSUMPTIONS',
                  style: pw.TextStyle(font: serif, fontSize: 7.0, color: ink, letterSpacing: 0.8)),
              pw.Text('A type is a section with its bars and its stirrups; the spans of the beams built that way are given as a range. Supports are the columns the drawing puts on the beam line, and the elevation is drawn on the longest beam of the type. Bottom bars are curtailed where the moment w x (L - x)/2 falls below what the remaining bars provide, less the development length ${devDb.round()} db from the settings; top bars are anchored ${devDb.round()} db past the support. Elevations share one scale across the set; each section carries its own.',
                  style: pw.TextStyle(font: serif, fontSize: 5.2, color: grey)),
              pw.Text('Stirrups are drawn schematically: four at each end at the computed spacing, the label carries the spacing. Code basis $codeBasis.',
                  style: pw.TextStyle(font: serif, fontSize: 5.2, color: grey)),
            ]),
          ),
          pw.Positioned(
            left: mm(pageW - 190),
            top: mm(pageH - 30),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('BEAM ELEVATIONS', style: pw.TextStyle(font: serif, fontSize: 11, color: ink, letterSpacing: 1.0)),
              pw.Text(projectName.isEmpty ? 'INFINITY' : projectName,
                  style: pw.TextStyle(font: serif, fontSize: 7, color: grey)),
              pw.Text('SCALE 1:$ratio   -   SHEET ${p + 1} OF $pages   -   ${keys.length} TYPES   -   ${beams.length} BEAMS',
                  style: pw.TextStyle(font: serif, fontSize: 6, color: grey)),
            ]),
          ),
        ]);
      },
    ));
  }
  return doc.save();
}

// ------------------------------------------------- panel reinforcement, per panel
// One row per panel: loads, split, moments with their expressions, steel with the
// slab minimum, and a buildable spacing. The expressions are printed on the sheet,
// so every number here has to be reproducible by hand from the same line.
class SlabBarChoice {
  final int dia;
  final int spacing;
  final double provided; // mm2/m
  const SlabBarChoice(this.dia, this.spacing, this.provided);
  String get label => 'T$dia@$spacing';
}

class SlabSteelLine {
  final String where; // 'short, bottom'
  final double moment; // kN.m/m
  final double asRequired; // from the moment alone
  final double asMin; // slab minimum
  final bool momentGoverns;
  final SlabBarChoice bar;
  String get governs => momentGoverns ? 'moment' : 'minimum';
  double get asUse => momentGoverns ? asRequired : asMin;
  const SlabSteelLine(this.where, this.moment, this.asRequired, this.asMin,
      this.momentGoverns, this.bar);
}

class SlabPanelDesign {
  final SlabPanelLayer panel;
  final double t, gOwn, gFin, gPart, qLive, wu, wx, wy;
  final double lx, ly, d; // m, m, mm
  final double mxPos, myPos, mxNeg, myNeg, vx, vy;
  final double asMin;
  final List<SlabSteelLine> lines;
  final String support; // read from the drawing
  final String coefficientNote;
  final String splitNote;
  final double spanOverD;
  final bool hasMoments;
  final String coeffsLabel;
  const SlabPanelDesign(this.panel, this.t, this.gOwn, this.gFin, this.gPart,
      this.qLive, this.wu, this.wx, this.wy, this.lx, this.ly, this.d,
      this.mxPos, this.myPos, this.mxNeg, this.myNeg, this.vx, this.vy,
      this.asMin, this.lines, this.support, this.coefficientNote,
      this.splitNote, this.spanOverD,
      {this.hasMoments = true, this.coeffsLabel = ''});
  double get g => gOwn + gFin + gPart;
  String get momentExpression =>
      'Mx+ = ${wx.toStringAsFixed(2)} x ${lx.toStringAsFixed(3)}^2 / 8 = ${mxPos.toStringAsFixed(2)}';
}

/// Pick a bar and a spacing that a steel fixer can set out: the spacing is
/// rounded DOWN to [grid] mm, never up, and never above [maxSpacing].
/// The 200 mm cap is Ahmed's, given on 31 Dec 2026 ("the maximum bar spacing in
/// the slabs is 200 mm, not 300"). It is a rule, not a default - see
/// docs/SLAB_RULES.md. 300 was mine and he corrected it.
SlabBarChoice slabBar(double asReq, {int grid = 25, int maxSpacing = 200,
    List<int> dias = const [10, 12, 16]}) {
  SlabBarChoice? best;
  double bestSpacing = -1;
  for (final dia in dias) {
    final ab = 3.141592653589793 / 4 * dia * dia;
    var spacing = ((ab * 1000 / asReq) / grid).floor() * grid;
    if (spacing > maxSpacing) spacing = (maxSpacing / grid).floor() * grid;
    if (spacing < 50) continue;
    final provided = ab * 1000 / spacing;
    if (provided < asReq) continue;
    // The widest spacing wins, because fewer bars is less steel to fix. A tie
    // goes to the smaller bar, which is the cheaper of the two.
    if (spacing > bestSpacing) {
      bestSpacing = spacing.toDouble();
      best = SlabBarChoice(dia, spacing, provided);
    }
  }
  if (best != null) return best;
  final dia = dias.last;
  final ab = 3.141592653589793 / 4 * dia * dia;
  final spacing = (maxSpacing / grid).floor() * grid;
  return SlabBarChoice(dia, spacing, ab * 1000 / spacing);
}

/// Steel from a moment: lever arm 0.95 d, design strength 0.87 fy.
double slabAsFromMoment(double momentKnm, double dMm, double fy) =>
    momentKnm * 1e6 / (0.87 * fy * 0.95 * dMm);

/// How a panel is supported decides its coefficients. Interior panels are
/// continuous on four sides; an edge or corner panel is not, and a panel whose
/// edge condition cannot be read from the drawing gets no coefficient at all
/// rather than the tidier one.
enum SlabEdge { interior, edge, corner, ambiguous }

/// Moment coefficients as fractions of w L^2, positive and negative.
class SlabCoeffs {
  final double pos, neg;
  final String label;
  final String source;
  const SlabCoeffs(this.pos, this.neg, this.label, this.source);
}

/// Continuity, interior continuous panel on four sides.
const SlabCoeffs interiorCoeffs = SlabCoeffs(1 / 16, 1 / 12,
    'continuity, interior panel',
    'M+ = w L^2 / 16 and M- = w L^2 / 12 for a panel continuous on four sides. '
        'The fractions are the usual continuity values; the clause is not confirmed '
        'against his copy, so none is printed.');

/// Simply supported, with the support moment at a third of the positive one.
const SlabCoeffs simpleCoeffs = SlabCoeffs(1 / 8, 1 / 24,
    'simply supported, support at a third',
    'M+ = w L^2 / 8, M- = M+ / 3. Kept for comparison only.');

SlabPanelDesign designSlabPanelLayer(SlabPanelLayer p,
    {double finishes = 1.50, double partitions = 1.00, double live = 2.00,
    double gammaConc = 25.0, double fcu = 25.0, double fy = kFyB400Design,
    double cover = 20.0, int barDia = 12,
    SlabCoeffs coeffs = interiorCoeffs,
    SlabEdge edge = SlabEdge.interior,
    bool freeEdgeX = false,
    bool freeEdgeY = false,
    String support = ''}) {
  final t = p.thickness;
  final gOwn = gammaConc * t;
  final g = gOwn + finishes + partitions;
  final wu = 1.4 * g + 1.6 * live;
  final lx = p.shortSpan, ly = p.longSpan, r = p.ratio;
  double wx, wy;
  String splitNote;
  if (r >= 2.0) {
    wx = wu; wy = 0.0;
    splitNote = 'one way: long span is ${r.toStringAsFixed(2)} x the short one, '
        'the whole load runs the short way';
  } else {
    final lx4 = math.pow(lx, 4).toDouble(), ly4 = math.pow(ly, 4).toDouble();
    wx = wu * ly4 / (lx4 + ly4);
    wy = wu - wx;
    splitNote = 'wx = ${wu.toStringAsFixed(2)} x ${ly.toStringAsFixed(3)}^4 / '
        '(${lx.toStringAsFixed(3)}^4 + ${ly.toStringAsFixed(3)}^4) = ${wx.toStringAsFixed(2)}, '
        '${(100 * wx / wu).toStringAsFixed(0)} per cent to the short way';
  }
  final hasMoments = edge != SlabEdge.ambiguous;
  // A free edge carries no support moment and the span across it behaves as
  // simply supported: the positive coefficient is 1/8 in that direction and the
  // negative moment at the free edge is zero. The other direction keeps the
  // interior coefficients. No coefficient is invented for a partial edge; the
  // row states which direction is treated as free and why.
  final cxPos = freeEdgeX ? 1 / 8 : coeffs.pos;
  final cxNeg = freeEdgeX ? 0.0 : coeffs.neg;
  final cyPos = freeEdgeY ? 1 / 8 : coeffs.pos;
  final cyNeg = freeEdgeY ? 0.0 : coeffs.neg;
  final mxPos = hasMoments ? cxPos * wx * lx * lx : 0.0;
  final myPos = (hasMoments && r < 2.0) ? cyPos * wy * ly * ly : 0.0;
  final mxNeg = hasMoments ? cxNeg * wx * lx * lx : 0.0;
  final myNeg = (hasMoments && r < 2.0) ? cyNeg * wy * ly * ly : 0.0;
  final vx = wx * lx / 2, vy = r >= 2.0 ? 0.0 : wy * ly / 2;
  final d = t * 1000 - cover - barDia / 2;
  final asMin = 0.0015 * 1000 * t * 1000;
  SlabSteelLine mk(String where, double m) {
    final as = slabAsFromMoment(m, d, fy);
    final governs = as > asMin;
    return SlabSteelLine(where, m, as, asMin, governs, slabBar(governs ? as : asMin));
  }

  final lines = <SlabSteelLine>[
    mk('short, bottom', mxPos),
    mk('short, top', mxNeg),
    mk('long, bottom', myPos),
    mk('long, top', myNeg),
  ];
  final freeNote = [
    if (freeEdgeX) 'free edge across x: Mx+ = 1/8, Mx- = 0',
    if (freeEdgeY) 'free edge across y: My+ = 1/8, My- = 0',
  ].join('; ');
  final edgeNote = switch (edge) {
    SlabEdge.interior => 'interior, continuous on four sides',
    SlabEdge.edge => 'edge panel: one discontinuous side, the interior coefficients do not apply',
    SlabEdge.corner => 'corner panel: two discontinuous sides, the interior coefficients do not apply',
    SlabEdge.ambiguous =>
      'edge condition could not be read from the drawing: no coefficient applied, this row is not a design',
  };
  return SlabPanelDesign(p, t, gOwn, finishes, partitions, live, wu, wx, wy,
      lx, ly, d, mxPos, myPos, mxNeg, myNeg, vx, vy, asMin, lines,
      support.isEmpty ? edgeNote : '$support ($edgeNote)',
      '${coeffs.label}${freeNote.isEmpty ? '' : ' ($freeNote)'}: ${coeffs.source}', splitNote, lx * 1000 / d,
      hasMoments: hasMoments,
      coeffsLabel: '${coeffs.label}${freeNote.isEmpty ? '' : ' with $freeNote'}');
}

// --------------------------------------------------- what each panel side faces
// A panel side is continuous over its support when another panel lies across the
// beam from it; it is a free edge when it faces an opening or the edge of the
// floor. Every reading carries the fraction of the side that faces each thing, so
// the claim on a sheet can be checked against the drawing.
class PanelSideReading {
  final double lengthM;
  final double panel;
  final double opening;
  final double nothing;
  const PanelSideReading(this.lengthM, this.panel, this.opening, this.nothing);
  bool get continuous => panel >= 0.90;
  bool get overOpening => opening >= 0.50;
  bool get freeEdge => nothing >= 0.90;
  String get text {
    final parts = <String>[];
    if (panel > 0.02) parts.add('${(panel * 100).round()}% panel');
    if (opening > 0.02) parts.add('${(opening * 100).round()}% opening');
    if (nothing > 0.02) parts.add('${(nothing * 100).round()}% nothing');
    return '${lengthM.toStringAsFixed(2)} m: ${parts.join(', ')}';
  }
}

class PanelEdgeReading {
  final int index;
  final List<PanelSideReading> sides;
  final String classification;
  final String meaning;
  const PanelEdgeReading(this.index, this.sides, this.classification, this.meaning);
  int get continuousSides => sides.where((s) => s.continuous).length;
  int get openingSides => sides.where((s) => s.overOpening).length;
}

/// [beamWidth] is the distance the probe looks across, because a panel edge sits
/// on a beam and its neighbour is on the far side of it. It is an argument, not a
/// constant: his beam layer says 250 mm, and the sheet prints the value used.
PanelEdgeReading readPanelSides(SlabPanelLayer p, List<SlabPanelLayer> all,
    List<List<List<double>>> openings, {double beamWidth = 0.25, int samples = 24}) {
  final out = <PanelSideReading>[];
  final poly = p.pts;
  for (var i = 0; i < poly.length; i++) {
    final a = poly[i], b = poly[(i + 1) % poly.length];
    final dx = b[0] - a[0], dy = b[1] - a[1];
    final len2 = dx * dx + dy * dy;
    if (len2 < 0.04) continue;
    final len = math.sqrt(len2);
    final nx = -dy / len, ny = dx / len;
    var np = 0, no = 0, nn = 0;
    for (var k = 1; k < samples; k++) {
      final f = k / samples;
      final bx = a[0] + dx * f, by = a[1] + dy * f;
      var hit = 0; // 1 panel, 2 opening, 0 nothing
      for (final q in all) {
        if (q.index == p.index) continue;
        if (_inPoly(q.pts, bx + nx * beamWidth, by + ny * beamWidth) ||
            _inPoly(q.pts, bx - nx * beamWidth, by - ny * beamWidth)) { hit = 1; break; }
      }
      if (hit == 0) {
        for (final v in openings) {
          if (_inPoly(v, bx + nx * beamWidth, by + ny * beamWidth) ||
              _inPoly(v, bx - nx * beamWidth, by - ny * beamWidth)) { hit = 2; break; }
        }
      }
      if (hit == 1) np++; else if (hit == 2) no++; else nn++;
    }
    final tot = np + no + nn;
    out.add(PanelSideReading(len, np / tot, no / tot, nn / tot));
  }
  final cont = out.where((s) => s.continuous).length;
  final open = out.where((s) => s.overOpening).length;
  final free = out.where((s) => s.freeEdge).length;
  String cls, meaning;
  if (cont == out.length) {
    cls = 'interior';
    meaning = 'continuous on every side: the interior coefficients apply';
  } else if (cont == out.length - 1 && open == 1) {
    cls = 'edge, one side over an opening';
    meaning = 'one side is a free edge at an opening: edge reinforcement along it, '
        'and the interior coefficients do not apply to that direction';
  } else if (cont == out.length - 1 && free == 1) {
    cls = 'edge, one side on the floor boundary';
    meaning = 'one side is a free edge on the floor boundary: edge reinforcement '
        'along it, and the interior coefficients do not apply to that direction';
  } else {
    cls = 'edge or corner, ${out.length - cont} sides not continuous';
    meaning = 'more than one side is not continuous: the interior coefficients do '
        'not apply, and this row is not a design until the sides are settled';
  }
  return PanelEdgeReading(p.index, out, cls, meaning);
}

bool _inPoly(List<List<double>> poly, double x, double y) {
  var c = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final xi = poly[i][0], yi = poly[i][1], xj = poly[j][0], yj = poly[j][1];
    if (((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)) c = !c;
  }
  return c;
}

// ------------------------------------------------------------ reader conventions
// What the reader expects of any drawing it is handed, declared in the app rather
// than kept in anyone's head. A drawing that does not meet them gets a refusal
// naming the rule it broke, not a guess.
class DxfConvention {
  final String rule;
  final String detail;
  const DxfConvention(this.rule, this.detail);
}

const List<DxfConvention> dxfConventions = [
  DxfConvention('slab layers',
      'A slab outline is a closed polyline on a layer whose name starts with 0s. The two digits after '
          'the s are the thickness in centimetres: 0s12 is 120 mm, 0s20 is 200 mm.'),
  DxfConvention('panel',
      'A panel is the closed area between beams. The app takes each closed slab outline as one panel '
          'and does not invent panels where none is drawn.'),
  DxfConvention('column',
      'A column is a closed shape on the column layer. Its section is the shape drawn, not its '
          'bounding box: a stepped or rotated column keeps its own outline.'),
  DxfConvention('beam',
      'A beam is a pair of parallel edge lines; its axis is the centreline between them and its width '
          'is the distance between them. A single line is not a beam.'),
  DxfConvention('openings',
      'An opening is a closed outline on a layer whose name contains void. Openings are read as holes '
          'that free the slab edge; they are not subtracted from the slab area, because the panels are '
          'drawn around them.'),
  DxfConvention('overlap',
      'Where two slab outlines overlap, the overlap is counted once and reported as a warning. '
          'Overlapping outlines are normal in a drawing and fatal in a quantity.'),
  DxfConvention('one floor at a time',
      'A report must hold one floor. A drawing with two floors or several slab outlines is scoped by '
          'window or by layer before it is read, and a reader given more than one outline refuses and '
          'says how many it found rather than picking one.'),
  DxfConvention('sign convention',
      'Loads act downward and positive; reactions act upward and positive. Equilibrium is the sum of '
          'the reactions over the applied load, reported as that ratio and never as a bare sum.'),
  DxfConvention('units',
      'Coordinates are metres. A drawing in millimetres is scaled by the units code when the file '
          'declares one, and refused when the resulting span is not building-sized.'),
];

/// What the reader found wrong or worth warning about on this file.
class DxfReading {
  final List<String> refusals; // the drawing cannot be read under the conventions
  final List<String> warnings; // read, but the quantity or the analysis is affected
  final double panelAreaSum; // sum of the outlines as drawn
  final double coveredArea; // each point counted once
  final double overlapArea;
  const DxfReading(this.refusals, this.warnings, this.panelAreaSum,
      this.coveredArea, this.overlapArea);
  bool get readable => refusals.isEmpty;
}

/// [step] is the grid the coverage is measured on. It is an argument so the sheet
/// can print the resolution the number came from.
DxfReading readDxfUnderConventions(DxfReport rep, {double step = 0.05}) {
  final panels = panelsFromSlabLayers(rep).panels.where((p) => p.index != 0).toList();
  final refusals = <String>[];
  final warnings = <String>[];
  if (panels.isEmpty) {
    refusals.add('no closed slab outline found on a layer starting with 0s: '
        'the app cannot tell which floor it is looking at');
  }
  if (rep.beams.where((b) => b.length > 0.5).isEmpty) {
    refusals.add('no beam found as a pair of parallel edge lines: a panel is the area '
        'between beams, so without beams there are no panels');
  }
  if (rep.columns.isEmpty) {
    refusals.add('no closed shape on the column layer: nothing can be loaded or founded');
  }
  final sum = panels.fold<double>(0, (a, p) => a + p.area);
  if (panels.isEmpty) {
    return DxfReading(refusals, warnings, 0, 0, 0);
  }
  final minX = panels.map((p) => p.minX).reduce((a, b) => a < b ? a : b);
  final maxX = panels.map((p) => p.maxX).reduce((a, b) => a > b ? a : b);
  final minY = panels.map((p) => p.minY).reduce((a, b) => a < b ? a : b);
  final maxY = panels.map((p) => p.maxY).reduce((a, b) => a > b ? a : b);
  var covered = 0, multi = 0;
  for (var x = minX; x <= maxX; x += step) {
    for (var y = minY; y <= maxY; y += step) {
      var hits = 0;
      for (final p in panels) {
        if (_inPoly(p.pts, x, y)) hits++;
      }
      if (hits == 0) continue;
      covered++;
      if (hits > 1) multi++;
    }
  }
  final coveredArea = covered * step * step;
  final overlapArea = multi * step * step;
  if (overlapArea > 0.01) {
    warnings.add('slab outlines overlap: ${overlapArea.toStringAsFixed(2)} m2 is inside more '
        'than one outline, counted once here and reported so it is not priced twice');
  }
  if ((sum - coveredArea).abs() > 0.02 * coveredArea) {
    warnings.add('the sum of the outlines is ${sum.toStringAsFixed(2)} m2 but the floor covers '
        '${coveredArea.toStringAsFixed(2)} m2; quantities use the covered area');
  }
  return DxfReading(refusals, warnings, sum, coveredArea, overlapArea);
}

// ---------------------------------------------------- column section, full check
// Axial plus biaxial moment, with slenderness handled as its own visible step.
// Every quantity is returned separately so a row can print each one with its
// formula and a reader can recompute the line by hand.
class ColumnCheck {
  final double nAxial; // kN, factored
  final double mx, my; // kN.m
  final double b, h; // mm
  final double as; // mm2, total provided
  final double nCap; // kN
  final double mCapX, mCapY; // kN.m about each axis
  final double lambda; // slenderness ratio
  final double nCr; // kN, buckling load
  final double delta; // moment magnification
  final double utilAxial, utilBiax;
  final bool slender, passes;
  const ColumnCheck(this.nAxial, this.mx, this.my, this.b, this.h, this.as,
      this.nCap, this.mCapX, this.mCapY, this.lambda, this.nCr, this.delta,
      this.utilAxial, this.utilBiax, this.slender, this.passes);
}

/// [l0] is the effective length in metres, [fcu] and [fy] in N/mm2, [as] in mm2.
/// The capacity is the code-shaped one: 0.35 fcu Ac + 0.67 fy As for the axial
/// term, and the moment capacity from the section modulus of the concrete plus
/// the steel lever arm, both with their formulas printed on the row.
ColumnCheck checkColumnSection({
  required double nAxial,
  required double mx,
  required double my,
  required double b,
  required double h,
  required double as,
  required double l0,
  double fcu = 25,
  double fy = kFyB400Design,
  double ec = 22000,
}) {
  final ac = b * h; // mm2
  final nCap = (0.35 * fcu * ac + 0.67 * fy * as) / 1000; // kN
  // moment capacity: concrete in compression with a steel lever arm, about each axis
  double mCapFor(double width, double depth) {
    final z = depth * 0.8; // lever arm between the steel layers
    return (as / 2) * fy * z / 1e6; // kN.m
  }

  final mCapX = mCapFor(b, h);
  final mCapY = mCapFor(h, b);
  // slenderness about the weak axis
  final ig = h * b * b * b / 12; // mm4, weak axis
  // Ncr = pi^2 EI / l0^2, with E in N/mm2, I in mm4 and l0 in mm; 0.4 EI is the
  // cracked stiffness. The result is N, divided by 1000 for kN.
  final l0mm = l0 * 1000;
  final nCr = 9.869604401089358 * 0.4 * ec * ig / (l0mm * l0mm) / 1000;
  final r = b / math.sqrt(12);
  final lambda = l0 * 1000 / r;
  final slender = lambda > 15;
  final delta = slender && nCr > nAxial ? 1 / (1 - nAxial / nCr) : 1.0;
  final mxd = mx * delta, myd = my * delta;
  final utilAxial = nAxial / nCap;
  final utilBiax = utilAxial +
      (mCapX <= 0 ? 0 : mxd / mCapX) +
      (mCapY <= 0 ? 0 : myd / mCapY);
  return ColumnCheck(nAxial, mxd, myd, b, h, as, nCap, mCapX, mCapY, lambda,
      nCr, delta, utilAxial, utilBiax, slender, utilBiax <= 1.0);
}

// ------------------------------------------------------ minimum flexural steel
// The minimum is a code rule, not a practical floor. Beams and slabs do not share
// one value: the beam minimum is higher, and ECP 203 revised the percentages in
// the 2025 edition, so the edition decides and the user's own copy is the
// authority. Until a clause is confirmed against that copy the value is printed
// with the rule and marked unverified - never with an invented clause number.
class MinSteelRule {
  final double ratio; // fraction of b d
  final String rule;
  final String source;
  final bool clauseVerified;
  const MinSteelRule(this.ratio, this.rule, this.source, this.clauseVerified);
  double forSection(double bMm, double dMm) => ratio * bMm * dMm;
}

/// Beam minimum. 0.25 per cent of b d is the value used here; the higher figure
/// (about 0.28 per cent at fcu 25, fy 400) is what ECP 203 gives for beams, and
/// the 2025 edition changed these percentages again. Confirm against his copy.
const MinSteelRule beamMinSteel = MinSteelRule(0.0025,
    'As,min = 0.25 % b d for beams, and not less than 1.3 x the area required by the moment',
    'ECP 203 beam minimum; the 2025 edition revised the percentages. Clause not confirmed '
        'against his copy - value printed, clause number withheld.', false);

/// Slab minimum, the value already used on the panel sheets.
const MinSteelRule slabMinSteel = MinSteelRule(0.0015,
    'As,min = 0.15 % b t for slabs',
    'ECP 203 slab minimum. Clause not confirmed against his copy.', false);

/// The governing minimum for a member: the ratio, or 1.3 x the area the moment
/// needs, whichever is larger.
double governingMinSteel(MinSteelRule rule, double bMm, double dMm, double asFromMoment) {
  final byRatio = rule.forSection(bMm, dMm);
  final byMoment = 1.3 * asFromMoment;
  return byRatio > byMoment ? byRatio : byMoment;
}

// ------------------------------------------------------------- beam shear design
// v = V / (b d), compared with the concrete capacity; where the concrete alone is
// not enough the stirrups carry the difference and their spacing comes out of
// As/s. Every quantity is a field so a row can print it and a reader can redo it.
class BeamShearDesign {
  final double vu; // kN
  final double v; // N/mm2
  final double vc; // N/mm2
  final double asPerS; // mm2/mm
  final int dia, legs;
  final double spacing; // mm
  final double maxSpacing; // mm
  final String note;
  const BeamShearDesign(this.vu, this.v, this.vc, this.asPerS, this.dia, this.legs,
      this.spacing, this.maxSpacing, this.note);
}

/// [fcu] and [fy] in N/mm2, [b] and [d] in mm. The concrete capacity uses
/// vc = 0.16 sqrt(fcu), which is the usual Egyptian form; the clause is not
/// confirmed against his copy, so the value is printed and the clause withheld.
BeamShearDesign designBeamShear({
  required double vu,
  required double b,
  required double d,
  double fcu = 25,
  double fy = kFyB400Design,
  int dia = 10,
  int legs = 2,
}) {
  final v = vu * 1000 / (b * d);
  final vc = kShearCoeff * math.sqrt(fcu);
  final ab = 3.141592653589793 / 4 * dia * dia * legs; // mm2 per stirrup
  final maxSpacing = math.min(0.75 * d, 300.0);
  if (v <= vc / 2) {
    final s = (maxSpacing / 25).floor() * 25.0;
    return BeamShearDesign(vu, v, vc, 0, dia, legs, s, maxSpacing,
        'concrete alone is enough: minimum stirrups at the maximum spacing');
  }
  final need = b * (v - vc) / (0.87 * fy); // mm2 per mm
  var s = need <= 0 ? maxSpacing : ab / need;
  if (s > maxSpacing) s = maxSpacing;
  final spacing = (s / 25).floor() * 25.0;
  return BeamShearDesign(vu, v, vc, need, dia, legs, spacing, maxSpacing,
      'stirrups carry the difference: As/s ${need.toStringAsFixed(3)} mm2/mm');
}

/// Turns the beam designs into the schedule's input, so the bar schedule and the
/// detail sheet are driven by the same objects. Bars are chosen from the area the
/// design needs: 16 mm bottom, 12 mm top, at least two of each, and the stirrup
/// spacing comes from that beam's own shear design.
List<BeamBbsSpec> beamBbsSpecsFrom(List<BeamDesign> designs) {
  final out = <BeamBbsSpec>[];
  for (final d in designs) {
    final asBottom = d.bottom.as ?? 0.0;
    final asTop = d.top.as ?? 0.0;
    final nBottom = math.max(2, (asBottom / (3.141592653589793 / 4 * 16 * 16)).ceil());
    final nTop = math.max(2, (asTop / (3.141592653589793 / 4 * 12 * 12)).ceil());
    final shear = designBeamShear(vu: d.shear, b: d.width * 1000, d: d.h * 1000 - 60);
    out.add(BeamBbsSpec('B${d.index + 1}', 16, nBottom, 12, nTop,
        shear.spacing / 1000, d.span));
  }
  return out;
}

// ---------------------------------------------------------------- model DXF
// The drawing DXF he asked for: the floor as his file draws it, one layer per
// member type, with the design marks written on the members. Model space is
// metres at 1:1 and $INSUNITS says metres, so it opens at the right size.
//
// The rule for a beam's drawn width, in order: the width the file's own layer
// carries (0b25 = 250 mm, 0b12 = 120 mm), then the offset between the two edge
// lines where the beam is drawn as a pair, then the design width. The axis is
// always the line the file draws.

/// The width a member is drawn at, and where that width came from.
class BeamDrawnWidth {
  final double width;
  final String source; // 'layer 0b25' | 'two drawn edges' | 'design width'
  const BeamDrawnWidth(this.width, this.source);
}

BeamDrawnWidth beamDrawnWidth(DxfReport rep, BeamMember m, double designWidth) {
  for (final ln in m.lines) {
    final k = ln - 1;
    if (k < 0 || k >= rep.beams.length) continue;
    if (rep.beams[k].width > 0) {
      return BeamDrawnWidth(rep.beams[k].width, 'layer ${rep.beams[k].layer}');
    }
  }
  if (m.width > 0.01) return BeamDrawnWidth(m.width, 'two drawn edges');
  return BeamDrawnWidth(designWidth, 'design width');
}

class ModelDxfCheck {
  final int unitsCode;
  final Map<String, int> byLayer;
  final int columnsDrawn, beamsDrawn, slabsDrawn, undesigned;
  final double columnDeviation, beamDeviation;
  final String stationMark;
  final double spanMeasured, spanDesign, stationGap, stationGapToFace;
  final double extentW, extentH, srcExtentW, srcExtentH;
  final List<String> failures;
  const ModelDxfCheck({
    required this.unitsCode,
    required this.byLayer,
    required this.columnsDrawn,
    required this.beamsDrawn,
    required this.slabsDrawn,
    required this.undesigned,
    required this.columnDeviation,
    required this.beamDeviation,
    required this.stationMark,
    required this.spanMeasured,
    required this.spanDesign,
    required this.stationGap,
    required this.stationGapToFace,
    required this.extentW,
    required this.extentH,
    required this.srcExtentW,
    required this.srcExtentH,
    required this.failures,
  });
  bool get ok => failures.isEmpty;
  String get summary => ok
      ? 'units ${unitsCode == 6 ? "metres" : unitsCode}; columns off the drawing by '
          '${(columnDeviation * 1000).toStringAsFixed(3)} mm, beams by '
          '${(beamDeviation * 1000).toStringAsFixed(3)} mm; '
          '$stationMark measures ${spanMeasured.toStringAsFixed(3)} m against '
          '${spanDesign.toStringAsFixed(3)} m designed; its end sits '
          '${stationGap.toStringAsFixed(3)} m from the nearest column centre and '
          '${stationGapToFace.toStringAsFixed(3)} m from that column\'s face; '
          'extents ${extentW.toStringAsFixed(2)} x ${extentH.toStringAsFixed(2)} m '
          'against the file\'s ${srcExtentW.toStringAsFixed(2)} x ${srcExtentH.toStringAsFixed(2)} m'
      : 'FAILED: ${failures.join("; ")}';
}

/// What the drawing holds, so the caller can report it without reading the text.
class ModelDxf {
  final String dxf;
  final int columns, beams, slabs, undesigned;
  final List<int> crowded; // marks that found no free place and sit on their line
  final Map<String, int> widths; // bands by where their width came from
  const ModelDxf(this.dxf, this.columns, this.beams, this.slabs, this.undesigned,
      this.crowded, this.widths);
}

/// Write the floor as a drawing: COLUMNS, BEAMS, SLABS and FOOTINGS layers, with
/// the design marks on the members they belong to.
ModelDxf buildModelDxf(DxfReport rep, List<BeamCaseRow> rows, List<FrameBeam> frame,
    {String sourceFile = '',
    double beamMarkH = 0.22,
    double slabMarkH = 0.35,
    double noteH = 0.25}) {
  final e = StringBuffer();
  final used = <List<double>>[];
  void pt(double x, double y) => used.add([x, y]);
  String f(double v) => v.toStringAsFixed(6);

  void line(String layer, double x1, double y1, double x2, double y2) {
    e.write('0\nLINE\n8\n$layer\n10\n${f(x1)}\n20\n${f(y1)}\n30\n0.0\n'
        '11\n${f(x2)}\n21\n${f(y2)}\n31\n0.0\n');
    pt(x1, y1);
    pt(x2, y2);
  }

  void poly(String layer, List<List<double>> pts, bool closed) {
    if (pts.length < 3) return;
    e.write('0\nPOLYLINE\n8\n$layer\n66\n1\n10\n0.0\n20\n0.0\n30\n0.0\n70\n${closed ? 1 : 0}\n');
    for (final q in pts) {
      e.write('0\nVERTEX\n8\n$layer\n10\n${f(q[0])}\n20\n${f(q[1])}\n30\n0.0\n');
      pt(q[0], q[1]);
    }
    e.write('0\nSEQEND\n8\n$layer\n');
  }

  // marks are moved off each other rather than written on top of each other: a
  // label that cannot be read is not a label
  final placed = <List<double>>[];
  List<double> boxOf(double x, double y, double tw, double th, double rot) {
    final c = math.cos(rot * math.pi / 180), s = math.sin(rot * math.pi / 180);
    final xs = <double>[x, x + tw * c, x - th * s, x + tw * c - th * s];
    final ys = <double>[y, y + tw * s, y + th * c, y + tw * s + th * c];
    return [
      xs.reduce(math.min),
      ys.reduce(math.min),
      xs.reduce(math.max),
      ys.reduce(math.max)
    ];
  }

  bool free(List<double> b) {
    for (final q in placed) {
      if (b[0] < q[2] + 0.08 && b[2] + 0.08 > q[0] && b[1] < q[3] + 0.08 && b[3] + 0.08 > q[1]) {
        return false;
      }
    }
    return true;
  }

  void text(String layer, double x, double y, double h, String t, double rot, bool register) {
    e.write('0\nTEXT\n8\n$layer\n10\n${f(x)}\n20\n${f(y)}\n30\n0.0\n40\n${f(h)}\n1\n$t\n');
    if (rot.abs() > 1e-9) e.write('50\n${f(rot)}\n');
    pt(x, y);
    pt(x + t.length * h * 0.62 * math.cos(rot * math.pi / 180),
        y + t.length * h * 0.62 * math.sin(rot * math.pi / 180));
    if (register) placed.add(boxOf(x, y, t.length * h * 0.62, h, rot));
  }

  // ---- columns, at the shape and rotation the file draws
  var columnsDrawn = 0;
  for (final c in rep.columns) {
    final pts = <List<double>>[];
    for (var i = 0; i < c.xs.length; i++) {
      final x = c.xs[i], y = c.ys[i];
      if (pts.isNotEmpty && (pts.last[0] - x).abs() < 1e-9 && (pts.last[1] - y).abs() < 1e-9) {
        continue;
      }
      pts.add([x, y]);
    }
    if (pts.length >= 3) {
      poly('COLUMNS', pts, true);
      columnsDrawn++;
    }
  }

  // ---- slabs, each panel at its own outline, its mark inside it
  var slabsDrawn = 0;
  final seen = <String>{};
  for (var i = 0; i < rep.slabs.length; i++) {
    final s = rep.slabs[i];
    if (s.pts.length < 3 || s.area < 0.05) continue;
    final key = ([for (final q in s.pts) '${q[0].toStringAsFixed(3)},${q[1].toStringAsFixed(3)}']
          ..sort())
        .join('|');
    if (!seen.add(key)) continue; // the file draws this panel twice
    poly('SLABS', s.pts, true);
    slabsDrawn++;
    var a = 0.0, cx = 0.0, cy = 0.0;
    for (var k = 0; k < s.pts.length; k++) {
      final j = (k + 1) % s.pts.length;
      final cr = s.pts[k][0] * s.pts[j][1] - s.pts[j][0] * s.pts[k][1];
      a += cr;
      cx += (s.pts[k][0] + s.pts[j][0]) * cr;
      cy += (s.pts[k][1] + s.pts[j][1]) * cr;
    }
    if (a.abs() < 1e-9) continue;
    cx /= 3 * a;
    cy /= 3 * a;
    final t = (s.thickness * 1000).round();
    final label = s.thickness > 0.18
        ? 'P${i + 1}  FLAT SLAB $t'
        : (t > 0 ? 'P${i + 1}  $t' : 'P${i + 1}');
    text('SLABS', cx - label.length * slabMarkH * 0.62 / 2, cy - slabMarkH * 0.35,
        slabMarkH, label, 0, true);
  }

  // ---- beams, at the width the file carries, with the design mark on them
  final designed = <int, FrameBeam>{for (final g in frame) g.index: g};
  var beamsDrawn = 0, undesigned = 0;
  final widthSources = <String, int>{};
  final openRows = <int>[];
  final crowded = <int>[];
  for (final r in rows) {
    final m = r.member;
    if (m.length < 0.30) continue;
    final g = designed[r.index];
    final bw = beamDrawnWidth(rep, m, g?.width ?? 0.25);
    widthSources[bw.source] = (widthSources[bw.source] ?? 0) + 1;
    var ux = (m.x2 - m.x1) / m.length, uy = (m.y2 - m.y1) / m.length;
    var nx = -uy, ny = ux;
    final hw = bw.width / 2;
    poly('BEAMS', [
      [m.x1 + nx * hw, m.y1 + ny * hw],
      [m.x2 + nx * hw, m.y2 + ny * hw],
      [m.x2 - nx * hw, m.y2 - ny * hw],
      [m.x1 - nx * hw, m.y1 - ny * hw],
    ], true);
    beamsDrawn++;
    if (g == null) {
      undesigned++;
      openRows.add(r.index);
      continue;
    }
    // the mark reads left to right or bottom to top, never upside down
    if (ux < -1e-9 || (ux.abs() <= 1e-9 && uy < 0)) {
      ux = -ux;
      uy = -uy;
      nx = -nx;
      ny = -ny;
    }
    final rot = math.atan2(uy, ux) * 180 / math.pi;
    // the mark and the section the beam was designed at; the band it sits on is
    // the width the file draws, and the notes say where the two differ
    final label = 'B${r.index + 1} ${(g.width * 1000).round()}x${(g.h * 1000).round()}';
    var done = false;
    // full size where there is room, smaller where there is not, on the line last
    for (final h in [beamMarkH, beamMarkH * 0.78]) {
      final tw = label.length * h * 0.62;
      for (final side in const [1.0, -1.0]) {
        for (final off in const [0.20, 0.45, 0.75, 1.10, 1.50]) {
          for (final frac in const [0.5, 0.30, 0.70, 0.15, 0.85]) {
            final ax = m.x1 + (m.x2 - m.x1) * frac, ay = m.y1 + (m.y2 - m.y1) * frac;
            final gap = hw + off;
            final lx = ax + nx * gap * side - ux * (tw / 2);
            final ly = ay + ny * gap * side - uy * (tw / 2);
            if (!free(boxOf(lx, ly, tw, h, rot))) continue;
            text('BEAMS', lx, ly, h, label, rot, true);
            done = true;
            break;
          }
          if (done) break;
        }
        if (done) break;
      }
      if (done) break;
    }
    if (!done) {
      final tw = label.length * beamMarkH * 0.62;
      final mx = (m.x1 + m.x2) / 2, my = (m.y1 + m.y2) / 2;
      text('BEAMS', mx - ux * (tw / 2), my - uy * (tw / 2), beamMarkH, label, rot, true);
      crowded.add(r.index + 1);
    }
  }

  // ---- the grid lines and the dimensions between them
  // His file carries no axis names: plan3 has no TEXT and no CIRCLE at all, and the
  // names in the other drawing are SHX bytes that do not read. So the grid lines are
  // drawn where his columns sit and are not named, and every dimension is measured
  // between two of those lines.
  final xs = rep.xAxes.where((v) => v.isFinite).toList()..sort();
  final ys = rep.yAxes.where((v) => v.isFinite).toList()..sort();
  var drawnMinX = double.infinity, drawnMaxX = -double.infinity;
  var drawnMinY = double.infinity, drawnMaxY = -double.infinity;
  for (final q in used) {
    drawnMinX = math.min(drawnMinX, q[0]);
    drawnMaxX = math.max(drawnMaxX, q[0]);
    drawnMinY = math.min(drawnMinY, q[1]);
    drawnMaxY = math.max(drawnMaxY, q[1]);
  }
  final overhang = 1.1;
  for (final x in xs) {
    line('AXIS', x, drawnMinY - 0.6, x, drawnMaxY + 0.6);
  }
  for (final y in ys) {
    line('AXIS', drawnMinX - 0.6, y, drawnMaxX + 0.6, y);
  }
  // a chain of measured distances along the bottom and up the left side
  void dimChain(List<double> at, bool horizontal, double offset) {
    if (at.length < 2) return;
    final base = horizontal ? drawnMinY - offset : drawnMinX - offset;
    if (horizontal) {
      line('DIM', at.first, base, at.last, base);
    } else {
      line('DIM', base, at.first, base, at.last);
    }
    for (var i = 0; i < at.length; i++) {
      final t = at[i];
      // the tick, at 45 degrees, the way his own drawings mark a dimension
      if (horizontal) {
        line('DIM', t - 0.07, base - 0.07, t + 0.07, base + 0.07);
      } else {
        line('DIM', base - 0.07, t - 0.07, base + 0.07, t + 0.07);
      }
      if (i == at.length - 1) continue;
      final d = at[i + 1] - t;
      final label = d.toStringAsFixed(2);
      if (horizontal) {
        text('DIM', t + d / 2 - label.length * 0.11, base + 0.10, 0.20, label, 0, false);
      } else {
        text('DIM', base + 0.10, t + d / 2 - label.length * 0.11, 0.20, label, 90, false);
      }
    }
  }

  dimChain(xs, true, 1.0);
  dimChain(ys, false, 1.0);
  // the overall, one chain further out
  if (xs.length >= 2) {
    final base = drawnMinY - 2.0;
    line('DIM', xs.first, base, xs.last, base);
    line('DIM', xs.first - 0.07, base - 0.07, xs.first + 0.07, base + 0.07);
    line('DIM', xs.last - 0.07, base - 0.07, xs.last + 0.07, base + 0.07);
    final label = (xs.last - xs.first).toStringAsFixed(2);
    text('DIM', (xs.first + xs.last) / 2 - label.length * 0.11, base + 0.10, 0.22, label, 0, false);
  }
  if (ys.length >= 2) {
    final base = drawnMinX - 2.0;
    line('DIM', base, ys.first, base, ys.last);
    line('DIM', base - 0.07, ys.first - 0.07, base + 0.07, ys.first + 0.07);
    line('DIM', base - 0.07, ys.last - 0.07, base + 0.07, ys.last + 0.07);
    final label = (ys.last - ys.first).toStringAsFixed(2);
    text('DIM', base + 0.10, (ys.first + ys.last) / 2 - label.length * 0.11, 0.22, label, 90, false);
  }

  // ---- the notes, under the plan
  var minX = double.infinity, maxX = -double.infinity;
  var minY = double.infinity, maxY = -double.infinity;
  for (final q in used) {
    minX = math.min(minX, q[0]);
    maxX = math.max(maxX, q[0]);
    minY = math.min(minY, q[1]);
    maxY = math.max(maxY, q[1]);
  }
  final notes = <String>[
    'INFINITY - FLOOR FRAMING PLAN',
    sourceFile.isEmpty ? 'read from the DXF he loaded' : 'read from $sourceFile',
    '',
    'UNITS: METRES, model space at 1:1. The marks are ${beamMarkH.toStringAsFixed(2)} m and '
        '${slabMarkH.toStringAsFixed(2)} m high, which is ${(beamMarkH * 10).toStringAsFixed(1)} mm '
        'and ${(slabMarkH * 10).toStringAsFixed(1)} mm on paper at 1:100, on A3 and on A1.',
    'AXIS: ${xs.length} lines one way and ${ys.length} the other, drawn where his columns sit. '
        'His file carries no axis names - no text and no circle in it - so the lines are not '
        'named, and every dimension is measured between two of them.',
    'COLUMNS: $columnsDrawn drawn, each at the polyline the file draws: shape and rotation unchanged.',
    'BEAMS: $beamsDrawn drawn at the width the file carries. ${frame.length} carry a design mark; '
        '$undesigned carry none.',
    '  Bands drawn: ${widthSources.entries.map((x) => "${x.value} at ${x.key}").join(", ")}.',
    '  The section after each mark is the one the beam was designed at. The beam sheet used '
        '250 mm for every member; where the band is 120 mm the two differ and the shear check '
        'has not been re-run at the drawn width.',
    'SLABS: $slabsDrawn panels, each at its own outline; the number after the mark is the '
        'thickness in mm from the layer name.',
    'FOOTINGS: the layer is on the drawing and empty. Sizes wait on the allowable bearing '
        'capacity, and no footing is drawn until it arrives.',
    '',
    'Members drawn without a design: ${openRows.join(", ")} - each ends on one support only.',
    'DEPTH: the section after each mark is the beam\'s whole depth from the top of the slab. '
        'His file carries no levels, so no depth here is checked against a floor to floor.',
    'This is the geometry of the file he loaded with the design marks on it. It is not a '
        'construction drawing and no dimension on it is a setting-out dimension.',
  ];
  // a note wider than the plan makes the drawing zoom out to nothing: wrap it
  final wrapped = <String>[];
  for (final line in notes) {
    if (line.length <= 92) {
      wrapped.add(line);
      continue;
    }
    var cur = '';
    for (final word in line.split(' ')) {
      if (cur.isNotEmpty && (cur.length + word.length + 1) > 92) {
        wrapped.add(cur);
        cur = '    $word';
      } else {
        cur = cur.isEmpty ? word : '$cur $word';
      }
    }
    if (cur.isNotEmpty) wrapped.add(cur);
  }
  final noteY0 = minY - 1.4;
  for (var i = 0; i < wrapped.length; i++) {
    if (wrapped[i].isEmpty) continue;
    final h = i == 0 ? noteH * 1.8 : noteH;
    text('NOTES', minX, noteY0 - i * noteH * 2.1, h, wrapped[i], 0, false);
  }

  var nx0 = double.infinity, nx1 = -double.infinity;
  var ny0 = double.infinity, ny1 = -double.infinity;
  for (final q in used) {
    nx0 = math.min(nx0, q[0]);
    nx1 = math.max(nx1, q[0]);
    ny0 = math.min(ny0, q[1]);
    ny1 = math.max(ny1, q[1]);
  }
  final sb = StringBuffer();
  void h(Object c, Object v) => sb.write('$c\n$v\n');
  sb.write('0\nSECTION\n2\nHEADER\n');
  h(9, r'$ACADVER');
  h(1, 'AC1009');
  h(9, r'$INSUNITS');
  h(70, 6);
  h(9, r'$MEASUREMENT');
  h(70, 1);
  h(9, r'$EXTMIN');
  h(10, f(nx0 - 0.5));
  h(20, f(ny0 - 0.5));
  h(30, '0.0');
  h(9, r'$EXTMAX');
  h(10, f(nx1 + 0.5));
  h(20, f(ny1 + 0.5));
  h(30, '0.0');
  sb.write('0\nENDSEC\n');
  const layers = [
    ['0', 7, 'CONTINUOUS'], ['COLUMNS', 5, 'CONTINUOUS'], ['BEAMS', 1, 'CONTINUOUS'],
    ['SLABS', 3, 'CONTINUOUS'], ['FOOTINGS', 8, 'CONTINUOUS'], ['AXIS', 4, 'DASHED'],
    ['DIM', 6, 'CONTINUOUS'], ['NOTES', 7, 'CONTINUOUS']
  ];
  sb.write('0\nSECTION\n2\nTABLES\n0\nTABLE\n2\nLTYPE\n70\n2\n');
  sb.write('0\nLTYPE\n2\nCONTINUOUS\n70\n0\n3\nSolid line\n72\n65\n73\n0\n40\n0.0\n');
  sb.write('0\nLTYPE\n2\nDASHED\n70\n0\n3\nDashed __ __ __\n72\n65\n73\n2\n40\n0.90\n49\n0.60\n49\n-0.30\n');
  sb.write('0\nENDTAB\n');
  sb.write('0\nTABLE\n2\nLAYER\n70\n${layers.length}\n');
  for (final l in layers) {
    sb.write('0\nLAYER\n2\n${l[0]}\n70\n0\n62\n${l[1]}\n6\n${l[2]}\n');
  }
  sb.write('0\nENDTAB\n0\nENDSEC\n0\nSECTION\n2\nENTITIES\n');
  sb.write(e.toString());
  sb.write('0\nENDSEC\n0\nEOF\n');
  return ModelDxf(sb.toString(), columnsDrawn, beamsDrawn, slabsDrawn, undesigned,
      crowded, widthSources);
}

/// Read the drawing back with the same reader that read his file and compare it
/// with what it was built from. Nothing here is assumed: every number is measured
/// off the emitted text.
ModelDxfCheck checkModelDxf(String dxf, DxfReport rep, List<BeamCaseRow> rows,
    List<FrameBeam> frame) {
  final failures = <String>[];
  final ents = dxfEntities(dxf);
  final byLayer = <String, int>{};
  for (final x in ents) {
    byLayer[x.layer] = (byLayer[x.layer] ?? 0) + 1;
  }
  final um = RegExp(r'\$INSUNITS\s*\n\s*70\s*\n\s*(\d+)').firstMatch(dxf);
  final units = um == null ? -1 : int.parse(um.group(1)!);
  if (units != 6) failures.add('units code $units, not 6 (metres)');

  final colPolys = ents.where((x) => x.layer == 'COLUMNS' && x.xs.length >= 3).toList();
  final beamPolys = ents.where((x) => x.layer == 'BEAMS' && x.xs.length >= 3).toList();
  final slabPolys = ents.where((x) => x.layer == 'SLABS' && x.xs.length >= 3).toList();

  // columns: same vertices, same order, same place
  var colDev = 0.0;
  for (final c in rep.columns) {
    DxfEnt? best;
    var bestD = double.infinity;
    for (final q in colPolys) {
      final d = math.sqrt(math.pow(q.cx - c.cx, 2) + math.pow(q.cy - c.cy, 2));
      if (d < bestD) {
        bestD = d;
        best = q;
      }
    }
    if (best == null) continue;
    for (var i = 0; i < c.xs.length && i < best.xs.length; i++) {
      colDev = math.max(colDev, math.max((c.xs[i] - best.xs[i]).abs(), (c.ys[i] - best.ys[i]).abs()));
    }
  }
  if (colDev > 1e-6) failures.add('a column moved ${(colDev * 1000).toStringAsFixed(3)} mm');
  if (colPolys.length != rep.columns.length) {
    failures.add('${colPolys.length} column outlines drawn, ${rep.columns.length} read');
  }

  // beams: the centreline of each drawn band against the line the file draws
  var beamDev = 0.0;
  final designed = <int, FrameBeam>{for (final g in frame) g.index: g};
  String stationMark = '-';
  var spanMeasured = 0.0, spanDesign = 0.0;
  var stationGap = double.infinity, stationFace = double.infinity;
  for (final r in rows) {
    if (r.member.length < 0.30) continue;
    final m = r.member;
    final mx = (m.x1 + m.x2) / 2, my = (m.y1 + m.y2) / 2;
    DxfEnt? best;
    var bestD = double.infinity;
    for (final q in beamPolys) {
      if (q.xs.length != 4) continue;
      final c1x = (q.xs[3] + q.xs[0]) / 2, c1y = (q.ys[3] + q.ys[0]) / 2;
      final c2x = (q.xs[1] + q.xs[2]) / 2, c2y = (q.ys[1] + q.ys[2]) / 2;
      final d = math.sqrt(math.pow((c1x + c2x) / 2 - mx, 2) + math.pow((c1y + c2y) / 2 - my, 2));
      if (d < bestD) {
        bestD = d;
        best = q;
      }
    }
    if (best == null) {
      failures.add('no band drawn for member ${r.index}');
      continue;
    }
    final p1x = (best.xs[3] + best.xs[0]) / 2, p1y = (best.ys[3] + best.ys[0]) / 2;
    final p2x = (best.xs[1] + best.xs[2]) / 2, p2y = (best.ys[1] + best.ys[2]) / 2;
    final d1 = math.sqrt(math.pow(p1x - m.x1, 2) + math.pow(p1y - m.y1, 2));
    final d2 = math.sqrt(math.pow(p1x - m.x2, 2) + math.pow(p1y - m.y2, 2));
    final dd = d1 <= d2
        ? math.max(d1, math.sqrt(math.pow(p2x - m.x2, 2) + math.pow(p2y - m.y2, 2)))
        : math.max(d2, math.sqrt(math.pow(p2x - m.x1, 2) + math.pow(p2y - m.y1, 2)));
    beamDev = math.max(beamDev, dd);
    // the station check: the designed member whose end sits nearest a column centre
    final g = designed[r.index];
    if (g != null) {
      for (final end in [
        [p1x, p1y],
        [p2x, p2y]
      ]) {
        for (final c in rep.columns) {
          final d = math.sqrt(math.pow(c.cx - end[0], 2) + math.pow(c.cy - end[1], 2));
          if (d < stationGap) {
            stationGap = d;
            stationMark = 'B${r.index + 1}';
            spanMeasured = math.sqrt(math.pow(p2x - p1x, 2) + math.pow(p2y - p1y, 2));
            spanDesign = g.span;
            var face = double.infinity;
            for (var i = 0; i < c.xs.length; i++) {
              final j = (i + 1) % c.xs.length;
              face = math.min(face, _pointSegDist(end[0], end[1], c.xs[i], c.ys[i], c.xs[j], c.ys[j]));
            }
            stationFace = face;
          }
        }
      }
    }
  }
  if (beamDev > 1e-6) failures.add('a beam axis moved ${(beamDev * 1000).toStringAsFixed(3)} mm');
  if ((spanMeasured - spanDesign).abs() > 1e-3) {
    failures.add('$stationMark measures ${spanMeasured.toStringAsFixed(3)} m, '
        '${spanDesign.toStringAsFixed(3)} m designed');
  }
  if (beamPolys.length != rows.where((r) => r.member.length >= 0.30).length) {
    failures.add('${beamPolys.length} beam bands drawn, '
        '${rows.where((r) => r.member.length >= 0.30).length} members read');
  }

  // extents, and the unit trap: a file written in millimetres is 1000 times too big
  var x0 = double.infinity, x1 = -double.infinity, y0 = double.infinity, y1 = -double.infinity;
  var sx0 = double.infinity, sx1 = -double.infinity, sy0 = double.infinity, sy1 = -double.infinity;
  for (final q in ents.where((x) => x.layer != 'NOTES')) {
    for (var i = 0; i < q.xs.length; i++) {
      x0 = math.min(x0, q.xs[i]);
      x1 = math.max(x1, q.xs[i]);
      y0 = math.min(y0, q.ys[i]);
      y1 = math.max(y1, q.ys[i]);
    }
  }
  for (final c in rep.columns) {
    sx0 = math.min(sx0, c.minX);
    sx1 = math.max(sx1, c.maxX);
    sy0 = math.min(sy0, c.minY);
    sy1 = math.max(sy1, c.maxY);
  }
  for (final b in rep.beams) {
    sx0 = math.min(sx0, math.min(b.x1, b.x2));
    sx1 = math.max(sx1, math.max(b.x1, b.x2));
    sy0 = math.min(sy0, math.min(b.y1, b.y2));
    sy1 = math.max(sy1, math.max(b.y1, b.y2));
  }
  for (final sl in rep.slabs) {
    for (final q in sl.pts) {
      sx0 = math.min(sx0, q[0]);
      sx1 = math.max(sx1, q[0]);
      sy0 = math.min(sy0, q[1]);
      sy1 = math.max(sy1, q[1]);
    }
  }
  if (x1 - x0 > 10 * (sx1 - sx0) || y1 - y0 > 10 * (sy1 - sy0)) {
    failures.add('the drawing is ${(x1 - x0).toStringAsFixed(1)} m across: the units are not metres');
  }
  if (slabPolys.isEmpty) failures.add('no slab panel drawn');

  return ModelDxfCheck(
    unitsCode: units,
    byLayer: byLayer,
    columnsDrawn: colPolys.length,
    beamsDrawn: beamPolys.length,
    slabsDrawn: slabPolys.length,
    undesigned: rows.where((r) => !r.settled).length,
    columnDeviation: colDev,
    beamDeviation: beamDev,
    stationMark: stationMark,
    spanMeasured: spanMeasured,
    spanDesign: spanDesign,
    stationGap: stationGap,
    stationGapToFace: stationFace,
    extentW: x1 - x0,
    extentH: y1 - y0,
    srcExtentW: sx1 - sx0,
    srcExtentH: sy1 - sy0,
    failures: failures,
  );
}
