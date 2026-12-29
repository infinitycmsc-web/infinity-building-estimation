import 'dart:convert';
import 'dart:math' as math;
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

const double kFloorHeight = 3.0;
const double kOpeningAllowance = 0.15; // نسبة الفتحات من مساحة الواجهات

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

double _sqrt(double v) => math.sqrt(v);

String _thinGroup(String s) => s.replaceAll('\u066C', '\u2009');
String money(num v) => '${_thinGroup(kNum.format(v.round()))} ج.م';
String qty(num v) => _thinGroup(kNum.format(v.round()));
String qty2(num v) => _thinGroup(kNum2.format(v));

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
  final Map<String, double> lineQty;
  final Map<String, String> lineUnit;
  final Map<String, double> unitPrices;
  final Map<String, String> lineNotes;
  final Set<String> includedLines;
  final double perimeter;
  final double wallAreaGross;
  final double facadeArea;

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
    required this.lineQty,
    required this.lineUnit,
    required this.unitPrices,
    required this.lineNotes,
    required this.includedLines,
    required this.perimeter,
    required this.wallAreaGross,
    required this.facadeArea,
  });

  double get perM2 => totalArea == 0 ? 0 : total / totalArea;
  double get side => _sqrt(area);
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
  final perimeter = 4 * _sqrt(area);
  final wallAreaGross = perimeter * kFloorHeight * floors;
  final facadeArea = wallAreaGross * (1 - kOpeningAllowance);
  final q = <String, double>{
    'concrete_m3': total * kCoefficients['concrete_m3_per_m2']!,
    'steel_kg': total * kCoefficients['steel_kg_per_m2']!,
    'cement_bag': total * kCoefficients['cement_bag_per_m2']!,
    'sand_m3': total * kCoefficients['sand_m3_per_m2']!,
    'aggregate_m3': total * kCoefficients['aggregate_m3_per_m2']!,
  };
  final multiplier = kFinishingMultiplier[finishing] ?? 1.0;
  final lineQty = <String, double>{
    'concrete': q['concrete_m3']!,
    'steel': q['steel_kg']!,
    'cement': q['cement_bag']!,
    'sand': q['sand_m3']!,
    'aggregate': q['aggregate_m3']!,
    'labor': total,
    'finishing': total,
    'facade': facadeArea,
  };
  final lineUnit = <String, String>{
    'concrete': 'م³',
    'steel': 'كجم',
    'cement': 'شيكارة',
    'sand': 'م³',
    'aggregate': 'م³',
    'labor': 'م²',
    'finishing': 'م²',
    'facade': 'م²',
  };
  final unitPrices = <String, double>{
    'concrete': prices['concrete']!,
    'steel': prices['steel']!,
    'cement': prices['cement']!,
    'sand': prices['sand']!,
    'aggregate': prices['aggregate']!,
    'labor': prices['labor']!,
    'finishing': prices['finishing_per_m2']! * multiplier,
    'facade': prices['facade_per_m2']!,
  };
  final lineNotes = <String, String>{
    'concrete': 'سعر الخرسانة الجاهزة يشمل الأسمنت والرمل والزلط',
    'steel': 'كمية الحديد = المسطح × معامل الحديد',
    'cement': 'كمية استرشادية — داخل بند الخرسانة، لا تُضاف مرة ثانية',
    'sand': 'كمية استرشادية — داخل بند الخرسانة، لا تُضاف مرة ثانية',
    'aggregate': 'كمية استرشادية — داخل بند الخرسانة، لا تُضاف مرة ثانية',
    'labor': 'المصنعية × إجمالي المسطح',
    'finishing': 'السعر بعد معامل مستوى التشطيب (${kNum.format(multiplier)}×)',
    'facade': 'المحيط × ${kNum.format(kFloorHeight)} م × الأدوار − ${kNum.format(kOpeningAllowance * 100)}٪ فتحات',
  };
  const included = <String>{'cement', 'sand', 'aggregate'};
  final c = <String, double>{
    'concrete': lineQty['concrete']! * unitPrices['concrete']!,
    'steel': lineQty['steel']! * unitPrices['steel']!,
    'cement': 0,
    'sand': 0,
    'aggregate': 0,
    'labor': lineQty['labor']! * unitPrices['labor']!,
    'finishing': lineQty['finishing']! * unitPrices['finishing']!,
    'facade': lineQty['facade']! * unitPrices['facade']!,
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
    lineQty: lineQty,
    lineUnit: lineUnit,
    unitPrices: unitPrices,
    lineNotes: lineNotes,
    includedLines: included,
    perimeter: perimeter,
    wallAreaGross: wallAreaGross,
    facadeArea: facadeArea,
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

  final _projectNotes = TextEditingController();
  final _qtyNotes = TextEditingController();
  final _costNotes = TextEditingController();
  final _resultNotes = TextEditingController();

  double _yaw = -0.7;
  double _pitch = 0.32;
  double _zoom = 1.0;
  double _baseZoom = 1.0;
  Offset _lastFocal = Offset.zero;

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
    _projectNotes.dispose();
    _qtyNotes.dispose();
    _costNotes.dispose();
    _resultNotes.dispose();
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

  Widget _notesField(TextEditingController c, String hint) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          controller: c,
          minLines: 1,
          maxLines: null,
          style: _cairo(fontSize: 12.5, color: kInk),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: const Color(0xFFFAFBFD),
            hintText: hint,
            hintStyle: _cairo(fontSize: 12, color: const Color(0xFF9AA5B4)),
            prefixIcon: const Icon(Icons.edit_note, size: 18, color: kGold),
            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE3E8EF))),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE3E8EF))),
          ),
        ),
      );

  Widget _massingCard(Estimate r) {
    final w = _sqrt(r.area);
    final h = r.floors * 3.0;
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
          Row(children: [
            Text('تصور كتلي ثلاثي الأبعاد',
                style: _cairo(fontSize: 16, fontWeight: FontWeight.w700, color: kInk)),
            const Spacer(),
            Text('${qty(r.floors)} أدوار',
                style: _cairo(fontSize: 12, color: const Color(0xFF718096))),
          ]),
          const SizedBox(height: 4),
          Text('تصور كتلي لما أدخلته، وليس تصميمًا معماريًا — اسحب للتدوير، واقرص للتكبير.',
              style: _cairo(fontSize: 11, color: const Color(0xFF718096))),
          const SizedBox(height: 10),
          AspectRatio(
            aspectRatio: 1.15,
            child: GestureDetector(
              onScaleStart: (d) {
                _baseZoom = _zoom;
                _lastFocal = d.focalPoint;
              },
              onScaleUpdate: (d) {
                setState(() {
                  _yaw += (d.focalPoint.dx - _lastFocal.dx) * 0.012;
                  _pitch = (_pitch + (d.focalPoint.dy - _lastFocal.dy) * 0.008).clamp(0.05, 1.25);
                  if (d.pointerCount > 1) {
                    _zoom = (_baseZoom * d.scale).clamp(0.5, 3.0);
                  }
                  _lastFocal = d.focalPoint;
                });
              },
              child: CustomPaint(
                painter: MassingPainter(
                  widthM: w,
                  depthM: w,
                  heightM: h,
                  floors: r.floors,
                  yaw: _yaw,
                  pitch: _pitch,
                  zoom: _zoom,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Text('العرض ${qty(w)} م × العمق ${qty(w)} م × الارتفاع ${qty(h)} م',
                  style: _cairo(fontSize: 12, color: kInk)),
            ),
            TextButton(
              onPressed: () => setState(() {
                _yaw = -0.7;
                _pitch = 0.32;
                _zoom = 1.0;
              }),
              child: Text('إعادة الضبط', style: _cairo(fontSize: 12, color: kNavy)),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _drawingsCard(Estimate r) {
    final w = _sqrt(r.area);
    final h = r.floors * 3.0;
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
          Text('الواجهة والقطاع',
              style: _cairo(fontSize: 16, fontWeight: FontWeight.w700, color: kInk)),
          const SizedBox(height: 10),
          AspectRatio(
            aspectRatio: 1.6,
            child: CustomPaint(
              painter: ElevationPainter(
                  widthM: w, heightM: h, floors: r.floors, areaPerFloor: r.area),
            ),
          ),
          const SizedBox(height: 14),
          AspectRatio(
            aspectRatio: 1.6,
            child: CustomPaint(
              painter: SectionPainter(
                  widthM: w, heightM: h, floors: r.floors, areaPerFloor: r.area),
            ),
          ),
          const SizedBox(height: 6),
          Text('الرسمان من الأبعاد التي أدخلتها، للتوضيح فقط.',
              style: _cairo(fontSize: 11, color: const Color(0xFF718096))),
        ],
      ),
    );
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
                const SizedBox(height: 18),
                _massingCard(_result!),
                const SizedBox(height: 18),
                _drawingsCard(_result!),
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
          _notesField(_projectNotes, 'ملاحظات على بيانات المشروع'),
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
            Expanded(child: _stat('إجمالي المسطح', '${qty(r.totalArea)} م²')),
            const SizedBox(width: 10),
            Expanded(child: _stat('تكلفة المتر', money(r.perM2))),
          ]),
          const SizedBox(height: 10),
          _stat('التكلفة التقديرية', money(r.total), highlight: true),
          const SizedBox(height: 18),
          Text('حصر الكميات التقريبي',
              style: _cairo(fontSize: 14, fontWeight: FontWeight.w700, color: kNavy)),
          const SizedBox(height: 8),
          _row('خرسانة', '${qty2(r.quantities['concrete_m3']!)} م³'),
          _row('حديد تسليح', '${qty(r.quantities['steel_kg']!)} كجم'),
          _row('أسمنت (داخل بند الخرسانة)', '${qty(r.quantities['cement_bag']!)} شيكارة'),
          _row('رمل (داخل بند الخرسانة)', '${qty2(r.quantities['sand_m3']!)} م³'),
          _row('زلط / سن (داخل بند الخرسانة)', '${qty2(r.quantities['aggregate_m3']!)} م³'),
          _notesField(_qtyNotes, 'ملاحظات على الكميات'),
          const SizedBox(height: 18),
          Text('تفصيل التكلفة',
              style: _cairo(fontSize: 14, fontWeight: FontWeight.w700, color: kNavy)),
          const SizedBox(height: 8),
          _costLine('خرسانة جاهزة', r, 'concrete'),
          _costLine('حديد تسليح', r, 'steel'),
          _costLine('أسمنت', r, 'cement'),
          _costLine('رمل', r, 'sand'),
          _costLine('زلط / سن', r, 'aggregate'),
          _costLine('مصنعية', r, 'labor'),
          _costLine('تشطيب — ${r.finishing}', r, 'finishing'),
          _costLine('واجهات', r, 'facade'),
          _notesField(_costNotes, 'ملاحظات على بنود التكلفة'),
          const Divider(height: 22),
          _row('التكلفة المباشرة', money(r.direct), bold: true),
          _row('مصروفات إدارية (${kNum.format(r.adminPercent)}%)', money(r.admin)),
          _row('احتياطي (${kNum.format(r.contingencyPercent)}%)', money(r.contingency)),
          _row('الإجمالي التقديري', money(r.total), bold: true, big: true),
          _notesField(_resultNotes, 'ملاحظات على النتيجة'),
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
              'سعر الخرسانة الجاهزة يشمل الأسمنت والرمل والزلط، لذلك لا تُضاف تكلفتها مرة ثانية. '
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

  Widget _row(String label, String value, {bool bold = false, bool big = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(label,
                  softWrap: true,
                  style: _cairo(
                      fontSize: big ? 15 : 13,
                      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                      color: kInk)),
            ),
            const SizedBox(width: 10),
            Text(value,
                softWrap: false,
                style: _cairo(
                    fontSize: big ? 16 : 14,
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                    color: bold ? kNavy : kInk)),
          ],
        ),
      );

  Widget _costLine(String label, Estimate r, String key) {
    final q = r.lineQty[key] ?? 0;
    final unit = r.lineUnit[key] ?? '';
    final price = r.unitPrices[key] ?? 0;
    final cost = r.costs[key] ?? 0;
    final note = r.lineNotes[key] ?? '';
    final included = r.includedLines.contains(key);
    final basis = '${qty2(q)} $unit × ${money(price)}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(label,
                    softWrap: true,
                    style: _cairo(fontSize: 13, color: kInk)),
              ),
              const SizedBox(width: 10),
              Text(included ? '٠' : money(cost),
                  softWrap: false,
                  style: _cairo(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: included ? const Color(0xFF9AA5B4) : kInk)),
            ],
          ),
          const SizedBox(height: 2),
          Text(note.isEmpty ? basis : '$basis · $note',
              style: _cairo(
                  fontSize: 10.5,
                  color: const Color(0xFF718096),
                  height: 1.5)),
        ],
      ),
    );
  }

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
      ..writeln('تفصيل التكلفة:')
      ..writeln('خرسانة جاهزة: ${qty2(r.lineQty['concrete']!)} م³ × ${money(r.unitPrices['concrete']!)} = ${money(r.costs['concrete']!)}')
      ..writeln('حديد تسليح: ${qty(r.lineQty['steel']!)} كجم × ${money(r.unitPrices['steel']!)} = ${money(r.costs['steel']!)}')
      ..writeln('أسمنت: ${qty(r.lineQty['cement']!)} شيكارة — داخل بند الخرسانة (٠)')
      ..writeln('رمل: ${qty2(r.lineQty['sand']!)} م³ — داخل بند الخرسانة (٠)')
      ..writeln('زلط / سن: ${qty2(r.lineQty['aggregate']!)} م³ — داخل بند الخرسانة (٠)')
      ..writeln('مصنعية: ${qty(r.lineQty['labor']!)} م² × ${money(r.unitPrices['labor']!)} = ${money(r.costs['labor']!)}')
      ..writeln('تشطيب — ${r.finishing}: ${qty(r.lineQty['finishing']!)} م² × ${money(r.unitPrices['finishing']!)} = ${money(r.costs['finishing']!)}')
      ..writeln('واجهات: ${qty(r.facadeArea)} م² × ${money(r.unitPrices['facade']!)} = ${money(r.costs['facade']!)}')
      ..writeln('———————————————')
      ..writeln('التكلفة المباشرة: ${money(r.direct)}')
      ..writeln('مصروفات إدارية (${kNum.format(r.adminPercent)}%): ${money(r.admin)}')
      ..writeln('احتياطي (${kNum.format(r.contingencyPercent)}%): ${money(r.contingency)}')
      ..writeln('الإجمالي التقديري: ${money(r.total)}')
      ..writeln('تكلفة المتر: ${money(r.perM2)}')
      ..writeln('———————————————')
      ..writeln('ملاحظات المشروع: ${_projectNotes.text.trim().isEmpty ? '—' : _projectNotes.text.trim()}')
      ..writeln('ملاحظات الكميات: ${_qtyNotes.text.trim().isEmpty ? '—' : _qtyNotes.text.trim()}')
      ..writeln('ملاحظات التكلفة: ${_costNotes.text.trim().isEmpty ? '—' : _costNotes.text.trim()}')
      ..writeln('ملاحظات النتيجة: ${_resultNotes.text.trim().isEmpty ? '—' : _resultNotes.text.trim()}')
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

      pw.Widget noteLine(String label, String text) {
        final t = text.trim();
        return pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('$label:', style: head),
              pw.SizedBox(height: 2),
              pw.Text(t.isEmpty ? '—' : t, style: base),
            ],
          ),
        );
      }

      pw.Widget costLine(String label, String key) {
        final q = r.lineQty[key] ?? 0;
        final unit = r.lineUnit[key] ?? '';
        final price = r.unitPrices[key] ?? 0;
        final cost = r.costs[key] ?? 0;
        final note = r.lineNotes[key] ?? '';
        final included = r.includedLines.contains(key);
        final small = pw.TextStyle(font: font, fontSize: 8.5, color: PdfColors.grey700);
        return pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(label, style: base),
                  pw.Text(included ? '٠' : money(cost), style: head),
                ],
              ),
              pw.Text('${qty2(q)} $unit × ${money(price)}${note.isEmpty ? '' : ' · $note'}', style: small),
            ],
          ),
        );
      }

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
            kv('إجمالي المسطح', '${qty(r.totalArea)} م²'),
            kv('مستوى التشطيب', r.finishing),
            pw.Divider(),
            pw.Text('حصر الكميات التقريبي', style: head),
            pw.SizedBox(height: 4),
            kv('خرسانة', '${qty2(r.quantities['concrete_m3']!)} م³'),
            kv('حديد تسليح', '${qty(r.quantities['steel_kg']!)} كجم'),
            kv('أسمنت', '${qty(r.quantities['cement_bag']!)} شيكارة'),
            kv('رمل', '${qty2(r.quantities['sand_m3']!)} م³'),
            kv('زلط / سن', '${qty2(r.quantities['aggregate_m3']!)} م³'),
            pw.Divider(),
            pw.Text('تفصيل التكلفة', style: head),
            pw.SizedBox(height: 4),
            costLine('خرسانة جاهزة', 'concrete'),
            costLine('حديد تسليح', 'steel'),
            costLine('أسمنت', 'cement'),
            costLine('رمل', 'sand'),
            costLine('زلط / سن', 'aggregate'),
            costLine('مصنعية', 'labor'),
            costLine('تشطيب — ${r.finishing}', 'finishing'),
            costLine('واجهات', 'facade'),
            pw.Divider(),
            kv('التكلفة المباشرة', money(r.direct)),
            kv('مصروفات إدارية (${kNum.format(r.adminPercent)}%)', money(r.admin)),
            kv('احتياطي (${kNum.format(r.contingencyPercent)}%)', money(r.contingency)),
            kv('الإجمالي التقديري', money(r.total)),
            kv('تكلفة المتر', money(r.perM2)),
            noteLine('ملاحظات المشروع', _projectNotes.text),
            noteLine('ملاحظات الكميات', _qtyNotes.text),
            noteLine('ملاحظات التكلفة', _costNotes.text),
            noteLine('ملاحظات النتيجة', _resultNotes.text),
            pw.SizedBox(height: 10),
            pw.Text(
              'تنبيه: هذا تقدير مبدئي بمعاملات حصر افتراضية، وليس حصرًا تنفيذيًا ولا مقايسة معتمدة. '
              'سعر الخرسانة الجاهزة يشمل الأسمنت والرمل والزلط، لذلك لا تُضاف تكلفتها مرة ثانية. '
              'الأسعار بتاريخ $_priceDate، وأي تغير في السوق بعدها غير مشمول.',
              style: pw.TextStyle(font: font, fontSize: 9, color: PdfColors.grey800),
            ),
          ],
        ),
      );
      final sideM = _sqrt(r.area);
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          textDirection: pw.TextDirection.rtl,
          margin: const pw.EdgeInsets.all(28),
          build: (ctx) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Text('الواجهة والقطاع', style: head),
              pw.SizedBox(height: 4),
              pw.Text('من الأبعاد المدخلة (${qty(sideM)} م × ${qty(sideM)} م، ${qty(r.floors.toDouble())} أدوار) — للتوضيح فقط وليس تصميمًا معماريًا.', style: base),
              pw.SizedBox(height: 10),
              pw.Text('الواجهة', style: head),
              pw.SizedBox(height: 4),
              pw.Container(
                height: 300,
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600, width: 1.2)),
                child: pw.Column(
                  children: [
                    for (var f = 0; f < r.floors; f++)
                      pw.Expanded(
                        child: pw.Container(
                          decoration: pw.BoxDecoration(
                            border: pw.Border(
                              bottom: pw.BorderSide(color: PdfColors.grey500, width: 0.6),
                            ),
                          ),
                          child: pw.Center(
                            child: pw.Text(
                              'الدور ${qty((r.floors - f).toDouble())} — ${qty(r.area)} م²',
                              style: base,
                            ),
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
                  pw.Text('العرض ${qty(sideM)} م', style: base),
                  pw.Text('الارتفاع ${qty(r.floors * 3.0)} م', style: base),
                ],
              ),
              pw.SizedBox(height: 14),
              pw.Text('القطاع', style: head),
              pw.SizedBox(height: 4),
              pw.Container(
                height: 34.0 * r.floors + 8,
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600, width: 1.2)),
                child: pw.Column(
                  children: [
                    for (var f = 0; f < r.floors; f++)
                      pw.Container(
                        height: 34,
                        decoration: pw.BoxDecoration(
                          border: pw.Border(
                            bottom: pw.BorderSide(color: PdfColors.grey500, width: 0.6),
                          ),
                        ),
                        child: pw.Center(
                          child: pw.Text('الدور ${qty((r.floors - f).toDouble())} — ارتفاع ٣ م', style: base),
                        ),
                      ),
                  ],
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Text('ارتفاع الدور ${qty(3)} م — السماكات توضيحية.', style: base),
            ],
          ),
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

