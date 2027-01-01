import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../data/adhkar_data.dart';
import '../services/app_locale_service.dart';
import '../services/hijri_calendar_service.dart';
import '../services/native_bridge_service.dart';
import '../services/prayer_times_service.dart';
import '../services/storage_service.dart';
import 'notifications_hub_screen.dart';

/// شاشة «زاد رمضان» المستقلة (100% دون إنترنت):
/// 1) الختمة (عدد الختمات رقماً + إنجاز اليوم والزيادة)
/// 2) الإمساكية والعدّاد التنازلي (+ خيار الويدجت الاختياري)
/// 3) الأدعية الموثّقة + فقه الصيام الميسّر + قضاء الصيام والست من شوال + محاسبة اليوم + بطاقات التهنئة + زكاة الفطر
/// 4) منبّهات رمضان المستقلة
class RamadanScreen extends StatefulWidget {
  final String readingTheme;
  final int currentMushafPage;
  final void Function(int page) onOpenPage;

  const RamadanScreen({
    super.key,
    required this.readingTheme,
    required this.currentMushafPage,
    required this.onOpenPage,
  });

  @override
  State<RamadanScreen> createState() => _RamadanScreenState();
}

class _RamadanDua {
  final String title;
  final String text;
  final String source;
  const _RamadanDua({
    required this.title,
    required this.text,
    required this.source,
  });
}

const List<_RamadanDua> _kAuthenticRamadanDuas = [
  _RamadanDua(
    title: 'دعاء رؤية الهلال',
    text:
        'اللَّهُ أَكْبَرُ، اللَّهُمَّ أَهِلَّهُ عَلَيْنَا بِالأَمْنِ وَالإِيمَانِ، وَالسَّلَامَةِ وَالإِسْلَامِ، وَالتَّوْفِيقِ لِمَا يُحِبُّ رَبُّنَا وَيَرْضَى، رَبُّنَا وَرَبُّكَ اللَّهُ.',
    source: 'سنن الدارمي (1729) وصححه ابن حبان، ونحوه في الترمذي (3451)',
  ),
  _RamadanDua(
    title: 'دعاء الإفطار الصحيح',
    text: 'ذَهَبَ الظَّمَأُ، وَابْتَلَّتِ الْعُرُوقُ، وَثَبَتَ الأَجْرُ إِنْ شَاءَ اللَّهُ.',
    source: 'سنن أبي داود (2357) وحسّنه الألباني',
  ),
  _RamadanDua(
    title: 'دعاء الصائم إذا أفطر عند قوم',
    text:
        'أَفْطَرَ عِنْدَكُمُ الصَّائِمُونَ، وَأَكَلَ طَعَامَكُمُ الأَبْرَارُ، وَصَلَّتْ عَلَيْكُمُ الْمَلَائِكَةُ.',
    source: 'سنن أبي داود (3854) وصححه الألباني',
  ),
  _RamadanDua(
    title: 'دعاء ليلة القدر والعشر الأواخر',
    text: 'اللَّهُمَّ إِنَّكَ عَفُوٌّ تُحِبُّ الْعَفْوَ فَاعْفُ عَنِّي.',
    source: 'سنن الترمذي (3513) وابن ماجه (3850) عن عائشة رضي الله عنها وصححه الألباني',
  ),
  _RamadanDua(
    title: 'دعاء القنوت في الوتر',
    text:
        'اللَّهُمَّ اهْدِنِي فِيمَنْ هَدَيْتَ، وَعَافِنِي فِيمَنْ عَافَيْتَ، وَتَوَلَّنِي فِيمَنْ تَوَلَّيْتَ، وَبَارِكْ لِي فِيمَا أَعْطَيْتَ، وَقِنِي شَرَّ مَا قَضَيْتَ، فَإِنَّكَ تَقْضِي وَلَا يُقْضَى عَلَيْكَ، وَإِنَّهُ لَا يَذِلُّ مَنْ وَالَيْتَ، وَلَا يَعِزُّ مَنْ عَادَيْتَ، تَبَارَكْتَ رَبَّنَا وَتَعَالَيْتَ.',
    source: 'سنن أبي داود (1425) والترمذي (464) وصححه الألباني',
  ),
  _RamadanDua(
    title: 'ما يقوله الصائم إذا سابّه أحد',
    text: 'إِنِّي صَائِمٌ، إِنِّي صَائِمٌ.',
    source: 'متفق عليه: صحيح البخاري (1894) وصحيح مسلم (1151)',
  ),
  _RamadanDua(
    title: 'جوامع الدعاء القرآني (أكثر دعاء النبي ﷺ)',
    text:
        'رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ.',
    source: 'سورة البقرة (201) — متفق عليه: البخاري (6389) ومسلم (2690)',
  ),
];

const List<(String q, String a)> _kFastingFiqhFaq = [
  (
    'ما هي مفسدات الصيام الرئيسية؟',
    'الأكل والشرب عمداً، والجماع في نهار رمضان، وإنزال المني عمداً، والقيء عمداً، والحقن المغذية التي تقوم مقام الطعام والشراب، وخروج دم الحيض أو النفاس.',
  ),
  (
    'ما الأمور التي لا تُفطر الصائم؟',
    'السواك، والمضمضة والاستنشاق دون مبالغة، وقطرة العين والأذن، والحقن العلاجية غير المغذية (كالأنسولين والعضل والوريد غير المغذي)، وسحب عينة دم يسيرة للتحليل، والقيء غير المتعمد، وبلع الريق المعتاد.',
  ),
  (
    'ما حكم من أكل أو شرب ناسياً؟',
    'صيامه صحيح تام ولا قضاء عليه ولا كفارة، لقول النبي ﷺ: «مَنْ نَسِيَ وَهُوَ صَائِمٌ فَأَكَلَ أَوْ شَرِبَ فَلْيُتِمَّ صَوْمَهُ، فَإِنَّمَا أَطْعَمَهُ اللَّهُ وَسَقَاهُ» (متفق عليه).',
  ),
  (
    'أحكام القضاء والفدية للمعذورين',
    'المريض مرضاً يُرجى برؤه والمسافر والحائض والنفساء يقضون الأيام التي أفطروها بعد رمضان. أما الكبير العاجز عن الصيام أو المريض مرضاً مزمناً لا يُرجى برؤه، فيُطعم عن كل يوم مسكيناً (فدية) ولا قضاء عليه.',
  ),
  (
    'سنن السحور والإفطار المستحبة',
    'تأخير السحور إلى قبيل الفجر، وتعجيل الإفطار فور تحقق غروب الشمس على رطب أو تمر أو ماء، والدعاء عند الإفطار، والإكثار من تلاوة القرآن وقيام الليل.',
  ),
  (
    'سنن يوم عيد الفطر وصيغة التكبير',
    'إخراج زكاة الفطر قبل صلاة العيد، والاغتسال والتطيب ولبس أحسن الثياب، والإفطار على تمرات وتراً قبل الخروج للصلاة، والتكبير من ليلة العيد حتى صلاته: «الله أكبر الله أكبر، لا إله إلا الله، والله أكبر الله أكبر، ولله الحمد».',
  ),
];

const List<(String id, String title, String subtitle)> _kDailyRamadanDeeds = [
  ('prayers', 'الصلوات الخمس في وقتها', 'المحافظة على الفرائض والسنن الرواتب'),
  ('quran', 'تلاوة ورد القرآن الكريم', 'تلاوة متدبّرة ومراجعة ما تيسّر من كتاب الله'),
  ('qiyam', 'صلاة التراويح / قيام الليل والوتر', 'من قام رمضان إيماناً واحتساباً غُفر له ما تقدّم من ذنبه'),
  ('adhkar', 'أذكار الصباح والمساء والنوم', 'المحافظة على الأذكار اليومية المأثورة'),
  ('dua', 'الدعاء قبل الإفطار والاستغفار', 'للصائم عند فطره دعوة لا تُردّ'),
  ('sadaqah', 'صدقة أو صلة رحم أو تفطير صائم', 'ولو بشق تمرة أو كلمة طيبة'),
];

class _RamadanScreenState extends State<RamadanScreen>
    with SingleTickerProviderStateMixin {
  static const Color _kGreen = Color(0xFF0B3B2E);
  static const Color _kGold = Color(0xFFD4AF37);
  static const String _kSuhoorLabel = 'منبّه السحور (رمضان)';
  static const String _kIftarDuaLabel = 'ساعة الدعاء قبل الإفطار (رمضان)';
  static const String _kQiyamLabel = 'قيام الليل والليالي الوترية (رمضان)';

  late TabController _tabCtrl;
  final StorageService _storage = StorageService();
  final TextEditingController _saaPriceCtrl = TextEditingController();
  final TextEditingController _customKhatmasCtrl = TextEditingController();
  final TextEditingController _greetingNameCtrl = TextEditingController();

  Timer? _tickTimer;
  DateTime _now = DateTime.now();

  // الموقع والمواقيت والهجري
  String _cityId = 'sanaa';
  String _calcMethod = 'umm_al_qura';
  bool _useGps = false;
  double? _gpsLat;
  double? _gpsLng;
  int _hijriOffset = 0;
  Map<String, int> _prayerOffsets = const {};

  // الختمة وإنجاز اليوم
  int _khatmaTarget = 1; // 1, 2, 3, أو 0 للمخصّص (عدد الختمات رقماً)
  double _customKhatmasCount = 4.0;
  int _khatmaPage = 1;
  int _todayReadPages = 0;

  // خيار عدّاد الويدجت الاختياري في رمضان فقط
  bool _widgetShowRamadanCountdown = false;

  // محاسبة اليوم + القضاء + الست من شوال + التهنئة + زكاة الفطر
  Map<String, bool> _dailyDeedsDone = {};
  int _qadaMissed = 0;
  int _qadaDone = 0;
  int _shawwalDone = 0;
  int _greetingTemplateIdx = 0;
  int _zakatFamily = 1;
  double _zakatSaaPrice = 1000.0;

  // منبّهات رمضان المرتبطة بنظام المنبّهات الموحّد
  List<Map<String, dynamic>> _customAlarms = [];
  int _suhoorOffsetMin = 50;
  int _iftarDuaOffsetMin = 15;
  int _qiyamHour = 23;
  int _qiyamMinute = 0;

  bool _loading = true;

  String get _todayDateKey =>
      '${_now.year}-${_now.month.toString().padLeft(2, '0')}-${_now.day.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
    _loadAll();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _tabCtrl.dispose();
    _saaPriceCtrl.dispose();
    _customKhatmasCtrl.dispose();
    _greetingNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    final city = await _storage.getPrayerCityId();
    final method = await _storage.getPrayerMethod();
    final useGps = await _storage.getPrayerUseGps();
    final lat = await _storage.getPrayerGpsLat();
    final lng = await _storage.getPrayerGpsLng();
    final hOff = await _storage.getHijriDayOffset();
    final pOff = await _storage.getPrayerOffsets();

    final kTarget = await _storage.getRamadanKhatmaTarget();
    final kCustomKhatmas = await _storage.getRamadanCustomKhatmas();
    final kPage = await _storage.getRamadanKhatmaPage();
    final todayRead = await _storage.getRamadanTodayReadPages(_todayDateKey);
    final wRamadan = await _storage.getWidgetShowRamadanCountdown();
    final deeds = await _storage.getRamadanLastTenChecklist();
    final qMissed = await _storage.getRamadanQadaMissed();
    final qDone = await _storage.getRamadanQadaDone();
    final shDone = await _storage.getRamadanShawwalDone();
    final greetName = await _storage.getRamadanGreetingName();
    final zFam = await _storage.getRamadanZakatFamily();
    final zPrice = await _storage.getRamadanZakatSaaPrice();
    final alarms = await _storage.getCustomAlarms();

    if (!mounted) return;
    setState(() {
      _cityId = city;
      _calcMethod = method;
      _useGps = useGps && lat != null && lng != null;
      _gpsLat = lat;
      _gpsLng = lng;
      _hijriOffset = hOff;
      _prayerOffsets = pOff;
      _khatmaTarget = kTarget;
      _customKhatmasCount = kCustomKhatmas;
      _customKhatmasCtrl.text = kCustomKhatmas == kCustomKhatmas.roundToDouble()
          ? kCustomKhatmas.toInt().toString()
          : kCustomKhatmas.toStringAsFixed(1);
      _khatmaPage = kPage;
      _todayReadPages = todayRead;
      _widgetShowRamadanCountdown = wRamadan;
      _dailyDeedsDone = deeds;
      _qadaMissed = qMissed;
      _qadaDone = qDone;
      _shawwalDone = shDone;
      _greetingNameCtrl.text = greetName;
      _zakatFamily = zFam;
      _zakatSaaPrice = zPrice;
      _saaPriceCtrl.text =
          zPrice == zPrice.roundToDouble() ? zPrice.toInt().toString() : zPrice.toStringAsFixed(2);
      _customAlarms = alarms;
      final qAlarm = _findAlarm(_kQiyamLabel);
      if (qAlarm != null) {
        _qiyamHour = (qAlarm['hour'] as num?)?.toInt() ?? 23;
        _qiyamMinute = (qAlarm['minute'] as num?)?.toInt() ?? 0;
      }
      _loading = false;
    });
  }

  bool get _isDark => widget.readingTheme == 'night';
  Color get _bg => _isDark ? const Color(0xFF111514) : const Color(0xFFF6F3EB);
  Color get _card => _isDark ? const Color(0xFF1A211F) : Colors.white;
  Color get _txt => _isDark ? const Color(0xFFF1EFE8) : const Color(0xFF1A1A1A);
  Color get _subTxt => _isDark ? Colors.white70 : Colors.black54;

  double get _activeKhatmasCount {
    if (_khatmaTarget == 1) return 1.0;
    if (_khatmaTarget == 2) return 2.0;
    if (_khatmaTarget == 3) return 3.0;
    return _customKhatmasCount.clamp(0.5, 30.0);
  }

  int get _totalMonthPages => (_activeKhatmasCount * 604).round();
  int get _dailyPagesGoal => (_totalMonthPages / 30.0).ceil().clamp(1, 604);

  (double lat, double lng, double? tz, String name) _activeCoords() {
    if (_useGps && _gpsLat != null && _gpsLng != null) {
      return (_gpsLat!, _gpsLng!, null, 'موقعك الحالي (GPS)');
    }
    final c = PrayerTimesService.findCity(_cityId);
    return (c.lat, c.lng, c.tzOffset, '${c.name}، ${c.country}');
  }

  PrayerDayTimes _calcForDate(DateTime date) {
    final (lat, lng, tz, _) = _activeCoords();
    return PrayerTimesService.calculate(
      date: date,
      lat: lat,
      lng: lng,
      tzOffsetHours: tz,
      method: _calcMethod,
      minuteOffsets: _prayerOffsets,
    );
  }

  Map<String, dynamic>? _findAlarm(String label) {
    for (final a in _customAlarms) {
      if ((a['label'] ?? '').toString() == label) return a;
    }
    return null;
  }

  bool _isAlarmEnabled(String label) {
    final a = _findAlarm(label);
    return a != null && a['enabled'] == true;
  }

  Future<void> _setRamadanAlarm(String label, int hour, int minute, bool enabled) async {
    final updated = List<Map<String, dynamic>>.from(_customAlarms);
    final idx = updated.indexWhere((a) => (a['label'] ?? '').toString() == label);
    if (idx >= 0) {
      updated[idx] = {'label': label, 'hour': hour, 'minute': minute, 'enabled': enabled};
    } else if (enabled) {
      updated.add({'label': label, 'hour': hour, 'minute': minute, 'enabled': true});
    }
    setState(() => _customAlarms = updated);
    await _storage.saveCustomAlarms(updated);
    if (!kIsWeb) {
      await NativeBridgeService.instance.scheduleCustomAlarms(updated);
    }
  }

  Future<void> _syncWidgetWithRamadanOption(bool showRamadan) async {
    await _storage.saveWidgetShowRamadanCountdown(showRamadan);
    if (kIsWeb) return;
    try {
      final showAyah = await _storage.getWidgetShowAyah();
      final showDate = await _storage.getWidgetShowDate();
      final showClock = await _storage.getWidgetShowClock();
      final showPrayers = await _storage.getWidgetShowPrayers();
      final intervalHours = await _storage.getWidgetIntervalHours();
      final widgetTheme = await _storage.getWidgetTheme();
      final now = DateTime.now();
      final hijri = HijriCalendarService.fromGregorian(now, dayOffset: _hijriOffset);
      final (_, _, _, name) = _activeCoords();
      final times = _calcForDate(now);
      final next = times.nextPrayer(now);
      final summary =
          'فجر ${PrayerTimesService.formatTime12(times.fajr)} • ظهر ${PrayerTimesService.formatTime12(times.dhuhr)} • عصر ${PrayerTimesService.formatTime12(times.asr)} • مغرب ${PrayerTimesService.formatTime12(times.maghrib)} • عشاء ${PrayerTimesService.formatTime12(times.isha)}';

      await NativeBridgeService.instance.updateWidgetData(
        showAyah: showAyah,
        showDate: showDate,
        showClock: showClock,
        showRamadanCountdown: showRamadan,
        hijriMonth: hijri.month,
        showPrayers: showPrayers,
        intervalHours: intervalHours,
        widgetTheme: widgetTheme,
        hijriDate: hijri.formatted,
        gregorianDate: '${now.day}/${now.month}/${now.year}',
        nextPrayerName: next.$1,
        nextPrayerTime: PrayerTimesService.formatTime12(next.$2),
        prayersSummary: summary,
        cityName: name,
        ayahTexts: kWidgetAyahs.map((e) => e.text).toList(),
        ayahRefs: kWidgetAyahs.map((e) => e.ref).toList(),
        prayerSchedule: [
          {'name': 'الفجر', 'hour': times.fajr.hour, 'minute': times.fajr.minute, 'label': PrayerTimesService.formatTime12(times.fajr)},
          {'name': 'الظهر', 'hour': times.dhuhr.hour, 'minute': times.dhuhr.minute, 'label': PrayerTimesService.formatTime12(times.dhuhr)},
          {'name': 'العصر', 'hour': times.asr.hour, 'minute': times.asr.minute, 'label': PrayerTimesService.formatTime12(times.asr)},
          {'name': 'المغرب', 'hour': times.maghrib.hour, 'minute': times.maghrib.minute, 'label': PrayerTimesService.formatTime12(times.maghrib)},
          {'name': 'العشاء', 'hour': times.isha.hour, 'minute': times.isha.minute, 'label': PrayerTimesService.formatTime12(times.isha)},
        ],
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocaleService.instance.langNotifier,
      builder: (_, langCode, __) {
        final isEn = langCode == 'en';
        String tr(String ar, String en) => isEn ? en : ar;
        return Directionality(
          textDirection: isEn ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            backgroundColor: _bg,
            appBar: AppBar(
              backgroundColor: _kGreen,
              foregroundColor: Colors.white,
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.nights_stay, color: _kGold, size: 22),
                  const SizedBox(width: 8),
                  Text(tr('زاد رمضان', 'Ramadan Provision'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
              bottom: TabBar(
                controller: _tabCtrl,
                indicatorColor: _kGold,
                labelColor: _kGold,
                unselectedLabelColor: Colors.white70,
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                tabs: [
                  Tab(icon: const Icon(Icons.menu_book_rounded, size: 19), text: tr('الختمة', 'Khatma')),
                  Tab(icon: const Icon(Icons.calendar_month_rounded, size: 19), text: tr('الإمساكية', 'Imsakiyah')),
                  Tab(icon: const Icon(Icons.auto_awesome_rounded, size: 19), text: tr('الأدعية', 'Duas & Fiqh')),
                  Tab(icon: const Icon(Icons.alarm_rounded, size: 19), text: tr('المنبّهات', 'Alarms')),
                ],
              ),
            ),
            body: _loading
                ? const Center(child: CircularProgressIndicator(color: _kGold))
                : TabBarView(
                    controller: _tabCtrl,
                    children: [
                      _buildKhatmaTab(tr),
                      _buildImsakiyahTab(tr),
                      _buildDuasAndFiqhTab(tr),
                      _buildAlarmsTab(tr),
                    ],
                  ),
          ),
        );
      },
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 1) تبويب الختمة (تخصيص بعدد الختمات رقماً + إنجاز اليوم والزيادة)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildKhatmaTab(String Function(String, String) tr) {
    final khatmas = _activeKhatmasCount;
    final totalMonth = _totalMonthPages;
    final daily = _dailyPagesGoal;
    final perPrayer = daily / 5.0;
    final progress = (_khatmaPage / 604.0).clamp(0.0, 1.0);
    final pct = (progress * 100).round();
    final remaining = (604 - _khatmaPage).clamp(0, 604);
    final daysLeft = daily > 0 ? (remaining / daily).ceil() : 0;

    final todayDiff = _todayReadPages - daily;
    final todayPct = (daily > 0 ? (_todayReadPages / daily) : 0.0).clamp(0.0, 1.0);
    final khatmasStr = khatmas == khatmas.roundToDouble()
        ? khatmas.toInt().toString()
        : khatmas.toStringAsFixed(1);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // بطاقة التقدّم وإنجاز اليوم
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0B3B2E), Color(0xFF145A46)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _kGold.withOpacity(0.55)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    tr('تقدّم ختمة رمضان', 'Ramadan Khatma Progress'),
                    style: const TextStyle(color: _kGold, fontSize: 15.5, fontWeight: FontWeight.bold),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text('$pct%',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 9,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation<Color>(_kGold),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(tr('الصفحة الحالية: $_khatmaPage / 604', 'Current page: $_khatmaPage / 604'),
                      style: const TextStyle(color: Colors.white, fontSize: 13)),
                  Text(tr('المتبقي: $remaining ص (~$daysLeft يوم)', 'Remaining: $remaining p (~$daysLeft d)'),
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                ],
              ),
              const SizedBox(height: 12),

              // صندوق «إنجاز اليوم والزيادة» قبل إغلاق الهاتف
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.24),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: todayDiff >= 0 ? const Color(0xFF4ADE80) : _kGold.withOpacity(0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          tr('إنجاز اليوم (قبل إغلاق الهاتف)', "Today's Reading Progress"),
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          tr('$_todayReadPages / $daily صفحة', '$_todayReadPages / $daily pages'),
                          style: const TextStyle(color: _kGold, fontSize: 12.5, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: todayPct,
                        minHeight: 6,
                        backgroundColor: Colors.white24,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          todayDiff >= 0 ? const Color(0xFF4ADE80) : _kGold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      todayDiff > 0
                          ? tr('ما شاء الله! زِدت عن ورد اليوم بـ +$todayDiff صفحة',
                              'MashaAllah! You read +$todayDiff extra pages beyond today\'s goal')
                          : todayDiff == 0
                              ? tr('أتممت ورد اليوم بالكامل — تقبّل الله منك',
                                  'You completed today\'s goal — May Allah accept it')
                              : tr('متبقي لإتمام ورد اليوم: ${-todayDiff} صفحة',
                                  'Remaining for today\'s goal: ${-todayDiff} pages'),
                      style: TextStyle(
                        color: todayDiff >= 0 ? const Color(0xFF86EFAC) : Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kGold,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onOpenPage(_khatmaPage);
                  },
                  icon: const Icon(Icons.menu_book, size: 18),
                  label: Text(tr('افتح ورد اليوم (ص $_khatmaPage)', "Open Today's Wird (p. $_khatmaPage)"),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: _kGold.withOpacity(0.55)),
                        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () async {
                        final nextPage = (_khatmaPage + daily).clamp(1, 604);
                        final newToday = _todayReadPages + daily;
                        setState(() {
                          _khatmaPage = nextPage;
                          _todayReadPages = newToday;
                        });
                        await _storage.saveRamadanKhatmaPage(nextPage);
                        await _storage.saveRamadanTodayReadPages(_todayDateKey, newToday);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(nextPage >= 604
                                ? tr('مبارك! أتممت الختمة بحمد الله وتوفيقه', 'Mubarak! You completed the Khatma!')
                                : tr('تقبّل الله! تم تسجيل ورد اليوم والوصول لصفحة $nextPage',
                                    'Recorded today\'s wird! Now at page $nextPage')),
                          ),
                        );
                      },
                      icon: const Icon(Icons.check_circle_outline, size: 16, color: _kGold),
                      label: Text(tr('أتممت الورد', 'Complete Wird'),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white30),
                        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () async {
                        final synced = widget.currentMushafPage.clamp(1, 604);
                        final delta = synced - _khatmaPage;
                        final newToday = delta > 0 ? (_todayReadPages + delta) : _todayReadPages;
                        setState(() {
                          _khatmaPage = synced;
                          _todayReadPages = newToday;
                        });
                        await _storage.saveRamadanKhatmaPage(synced);
                        await _storage.saveRamadanTodayReadPages(_todayDateKey, newToday);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(delta > 0
                                ? tr('تم حفظ وصولك لصفحة $synced (+$delta صفحة اليوم)',
                                    'Saved page $synced (+$delta pages today)')
                                : tr('تمت المزامنة مع صفحتك الحالية (ص $synced)',
                                    'Synced to current page ($synced)')),
                          ),
                        );
                      },
                      icon: const Icon(Icons.sync, size: 16, color: Colors.white70),
                      label: Text(tr('مزامنة ص ${widget.currentMushafPage}', 'Sync p. ${widget.currentMushafPage}'),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // اختيار خطة الختمة + التخصيص بكتابة عدد الختمات رقماً
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kGold.withOpacity(0.28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('اختر خطة ختمتك في رمضان', 'Choose Your Ramadan Khatma Plan'),
                  style: TextStyle(color: _txt, fontSize: 15, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _planChip(1, tr('ختمة واحدة', '1 Khatma')),
                  _planChip(2, tr('ختمتان', '2 Khatmas')),
                  _planChip(3, tr('3 ختمات', '3 Khatmas')),
                  _planChip(0, tr('تخصيص عدد الختمات', 'Custom # Khatmas')),
                ],
              ),
              if (_khatmaTarget == 0) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: _customKhatmasCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 15),
                  decoration: InputDecoration(
                    labelText: tr('اكتب عدد الختمات المطلوبة في رمضان (مثلاً: 4 أو 5 أو 10)',
                        'Enter target number of Khatmas in Ramadan (e.g., 4, 5)'),
                    labelStyle: TextStyle(color: _subTxt, fontSize: 12),
                    prefixIcon: const Icon(Icons.edit_note, color: _kGold),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    isDense: true,
                  ),
                  onChanged: (val) async {
                    final parsed = double.tryParse(val.trim());
                    if (parsed != null && parsed >= 0.5 && parsed <= 30.0) {
                      setState(() => _customKhatmasCount = parsed);
                      await _storage.saveRamadanCustomKhatmas(parsed);
                    }
                  },
                ),
              ],
              const SizedBox(height: 12),

              // بطاقة النتائج المحسوبة تلقائياً
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _kGreen.withOpacity(_isDark ? 0.45 : 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kGold.withOpacity(0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('نتائج خطتك ($khatmasStr ختمة خلال 30 يوماً):',
                          'Plan Results ($khatmasStr Khatma(s) in 30 days):'),
                      style: TextStyle(
                        color: _isDark ? _kGold : _kGreen,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: _statBox(tr('الورد اليومي', 'Daily Goal'), tr('$daily صفحة', '$daily p'))),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _statBox(
                            tr('بعد كل صلاة', 'Per Prayer'),
                            tr('${perPrayer == perPrayer.roundToDouble() ? perPrayer.toInt() : perPrayer.toStringAsFixed(1)} ص', '${perPrayer == perPrayer.roundToDouble() ? perPrayer.toInt() : perPrayer.toStringAsFixed(1)} p'),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(child: _statBox(tr('الأجزاء يومياً', 'Juz / Day'), khatmasStr)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tr('إجمالي الصفحات خلال الشهر: $totalMonth صفحة',
                          'Total pages in Ramadan: $totalMonth pages'),
                      style: TextStyle(color: _subTxt, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              const Divider(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(tr('تصفير الختمة والبدء من صفحة 1', 'Reset Khatma to page 1'),
                      style: TextStyle(color: _subTxt, fontSize: 12.5)),
                  TextButton.icon(
                    onPressed: () async {
                      setState(() {
                        _khatmaPage = 1;
                        _todayReadPages = 0;
                      });
                      await _storage.saveRamadanKhatmaPage(1);
                      await _storage.saveRamadanTodayReadPages(_todayDateKey, 0);
                    },
                    icon: const Icon(Icons.restart_alt, size: 18, color: _kGold),
                    label: Text(tr('إعادة للبدء', 'Reset'), style: const TextStyle(color: _kGold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kGold.withOpacity(0.25)),
      ),
      child: Column(
        children: [
          Text(label, style: TextStyle(color: _subTxt, fontSize: 10.5), textAlign: TextAlign.center),
          const SizedBox(height: 3),
          Text(value,
              style: TextStyle(color: _txt, fontSize: 13.5, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _planChip(int target, String label) {
    final selected = _khatmaTarget == target;
    return ChoiceChip(
      label: Text(label,
          style: TextStyle(
            color: selected ? Colors.black : _txt,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            fontSize: 12.5,
          )),
      selected: selected,
      selectedColor: _kGold,
      backgroundColor: _isDark ? Colors.white10 : const Color(0xFFEDE8DC),
      onSelected: (_) async {
        setState(() => _khatmaTarget = target);
        await _storage.saveRamadanKhatmaTarget(target);
      },
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 2) تبويب الإمساكية والعدّاد التنازلي + خيار الويدجت الاختياري
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildImsakiyahTab(String Function(String, String) tr) {
    final todayHijri = HijriCalendarService.fromGregorian(_now, dayOffset: _hijriOffset);
    final (_, _, _, cityName) = _activeCoords();
    final todayTimes = _calcForDate(_now);
    final imsakToday = todayTimes.fajr.subtract(const Duration(minutes: 10));

    String countdownLabel;
    Duration remaining;
    if (_now.isAfter(todayTimes.fajr) && _now.isBefore(todayTimes.maghrib)) {
      countdownLabel = tr('متبقي على الإفطار (المغرب)', 'Time until Iftar (Maghrib)');
      remaining = todayTimes.maghrib.difference(_now);
    } else if (_now.isAfter(imsakToday) && _now.isBefore(todayTimes.fajr)) {
      countdownLabel = tr('متبقي على أذان الفجر', 'Time until Fajr Adhan');
      remaining = todayTimes.fajr.difference(_now);
    } else {
      countdownLabel = tr('متبقي على الإمساك', 'Time until Imsak');
      final nextImsak = _now.isBefore(imsakToday)
          ? imsakToday
          : _calcForDate(_now.add(const Duration(days: 1)))
              .fajr
              .subtract(const Duration(minutes: 10));
      remaining = nextImsak.difference(_now);
    }

    final ramadanYear = todayHijri.month > 9 ? todayHijri.year + 1 : todayHijri.year;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0B3B2E), Color(0xFF145A46)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _kGold.withOpacity(0.55)),
          ),
          child: Column(
            children: [
              Text('${todayHijri.formatted} • $cityName',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                  textAlign: TextAlign.center),
              const SizedBox(height: 6),
              Text(countdownLabel,
                  style: const TextStyle(color: _kGold, fontSize: 14.5, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(
                PrayerTimesService.formatCountdown(remaining),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _miniTimeBadge(tr('الإمساك', 'Imsak'), PrayerTimesService.formatTime12(imsakToday)),
                  _miniTimeBadge(tr('الفجر', 'Fajr'), PrayerTimesService.formatTime12(todayTimes.fajr)),
                  _miniTimeBadge(tr('الإفطار', 'Iftar'), PrayerTimesService.formatTime12(todayTimes.maghrib)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        if (!kIsWeb)
          Container(
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _kGold.withOpacity(0.32)),
            ),
            child: SwitchListTile(
              activeColor: _kGold,
              title: Text(
                tr('إظهار عدّاد الإفطار والسحور في الويدجت', 'Show Iftar/Suhoor Countdown in Widget'),
                style: TextStyle(color: _txt, fontSize: 13.5, fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                tr('خيار اختياري: يظهر تلقائياً على الويدجت خلال شهر رمضان فقط ويختفي تلقائياً في 1 شوال.',
                    'Optional: auto-displays on widget during Ramadan only and hides automatically on 1 Shawwal.'),
                style: TextStyle(color: _subTxt, fontSize: 11.5),
              ),
              value: _widgetShowRamadanCountdown,
              onChanged: (v) async {
                setState(() => _widgetShowRamadanCountdown = v);
                await _syncWidgetWithRamadanOption(v);
              },
            ),
          ),
        const SizedBox(height: 12),

        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kGold.withOpacity(0.28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(tr('إمساكية رمضان $ramadanYear هـ', 'Ramadan Imsakiyah $ramadanYear AH'),
                      style: TextStyle(color: _txt, fontSize: 15, fontWeight: FontWeight.bold)),
                  Text(tr('★ الليالي الوترية', '★ Odd Nights'),
                      style: const TextStyle(color: _kGold, fontSize: 11.5, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                decoration: BoxDecoration(color: _kGreen, borderRadius: BorderRadius.circular(8)),
                child: Row(
                  children: [
                    Expanded(flex: 2, child: Text(tr('اليوم', 'Day'), style: const TextStyle(color: _kGold, fontSize: 11.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                    Expanded(flex: 2, child: Text(tr('الإمساك', 'Imsak'), style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                    Expanded(flex: 2, child: Text(tr('الفجر', 'Fajr'), style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                    Expanded(flex: 2, child: Text(tr('الظهر', 'Dhuhr'), style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                    Expanded(flex: 2, child: Text(tr('المغرب', 'Maghrib'), style: const TextStyle(color: _kGold, fontSize: 11.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              ...List.generate(30, (i) {
                final day = i + 1;
                final gDate = HijriCalendarService.toGregorian(ramadanYear, 9, day, dayOffset: _hijriOffset);
                final t = _calcForDate(gDate);
                final imsak = t.fajr.subtract(const Duration(minutes: 10));
                final isToday = todayHijri.year == ramadanYear && todayHijri.month == 9 && todayHijri.day == day;
                final isOddLastTen = day == 21 || day == 23 || day == 25 || day == 27 || day == 29;
                final rowBg = isToday
                    ? _kGold.withOpacity(0.22)
                    : isOddLastTen
                        ? _kGold.withOpacity(0.08)
                        : (i.isEven ? Colors.transparent : (_isDark ? Colors.white.withOpacity(0.03) : Colors.black.withOpacity(0.025)));

                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
                  decoration: BoxDecoration(
                    color: rowBg,
                    borderRadius: BorderRadius.circular(6),
                    border: isToday ? Border.all(color: _kGold, width: 1) : null,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          isOddLastTen ? '$day ★' : '$day',
                          style: TextStyle(
                            color: isToday || isOddLastTen ? _kGold : _txt,
                            fontSize: 12,
                            fontWeight: isToday || isOddLastTen ? FontWeight.bold : FontWeight.w500,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Expanded(flex: 2, child: Text(_shortTime(imsak), style: TextStyle(color: _subTxt, fontSize: 11.5), textAlign: TextAlign.center)),
                      Expanded(flex: 2, child: Text(_shortTime(t.fajr), style: TextStyle(color: _txt, fontSize: 11.5), textAlign: TextAlign.center)),
                      Expanded(flex: 2, child: Text(_shortTime(t.dhuhr), style: TextStyle(color: _subTxt, fontSize: 11.5), textAlign: TextAlign.center)),
                      Expanded(flex: 2, child: Text(_shortTime(t.maghrib), style: const TextStyle(color: _kGold, fontSize: 11.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _miniTimeBadge(String label, String time) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
        const SizedBox(height: 2),
        Text(time, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold)),
      ],
    );
  }

  String _shortTime(DateTime dt) {
    final h12 = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h12:$m';
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 3) تبويب الأدعية والفقه + قضاء الصيام والست من شوال + محاسبة اليوم + التهنئة + زكاة الفطر
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildDuasAndFiqhTab(String Function(String, String) tr) {
    final zakatTotal = _zakatFamily * _zakatSaaPrice;
    final zakatStr = zakatTotal == zakatTotal.roundToDouble()
        ? zakatTotal.toInt().toString()
        : zakatTotal.toStringAsFixed(2);
    final qadaRemaining = (_qadaMissed - _qadaDone).clamp(0, 30);
    final deedsCompleted = _kDailyRamadanDeeds.where((d) => _dailyDeedsDone[d.$1] == true).length;
    final deedsPct = ((deedsCompleted / _kDailyRamadanDeeds.length) * 100).round();

    final greetingTemplates = [
      (
        'مبارك الشهر',
        'مبارك عليكم شهر رمضان المبارك 🌙\nأعاننا الله وإياكم على صيامه وقيامه وتلاوة كتابه، وتقبّل منا ومنكم صالح الأعمال.',
      ),
      (
        'العشر الأواخر',
        'بلغنا الله وإياكم ليلة القدر وجعلنا فيها من المقبولين والمعتوقين من النار ✨\nاللهم إنك عفو تحب العفو فاعف عنا.',
      ),
      (
        'عيد الفطر',
        'تقبّل الله منا ومنكم صالح الأعمال، وعيد فطر مبارك 🌙✨\nأعاده الله علينا وعليكم باليُمن والخير والبركات.',
      ),
    ];

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // 1) الأدعية الموثّقة
        Text(tr('أدعية الصيام ورمضان المأثورة الصحيحة', 'Authentic Ramadan & Fasting Duas'),
            style: TextStyle(color: _txt, fontSize: 15.5, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(tr('مقتصرة على ما ثبت في القرآن الكريم والسنة الصحيحة فقط.',
                'Strictly limited to authentic Quran & Sunnah narrations.'),
            style: TextStyle(color: _subTxt, fontSize: 12)),
        const SizedBox(height: 10),
        ..._kAuthenticRamadanDuas.map((d) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _kGold.withOpacity(0.28)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(d.title,
                            style: const TextStyle(color: _kGold, fontWeight: FontWeight.bold, fontSize: 13.5)),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: tr('نسخ الدعاء', 'Copy Dua'),
                        icon: Icon(Icons.copy, size: 17, color: _subTxt),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: '${d.title}:\n${d.text}\n(${d.source})'));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(tr('تم نسخ الدعاء', 'Dua copied'))),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(d.text,
                      style: TextStyle(color: _txt, fontSize: 15, height: 1.8, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 8),
                  Text(tr('المصدر: ${d.source}', 'Source: ${d.source}'),
                      style: TextStyle(color: _subTxt, fontSize: 11.5, fontStyle: FontStyle.italic)),
                ],
              ),
            )),
        const SizedBox(height: 10),

        // 2) فقه الصيام الميسّر (سؤال وجواب)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kGold.withOpacity(0.32)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.menu_book_outlined, color: _kGold, size: 20),
                  const SizedBox(width: 8),
                  Text(tr('فقه الصيام الميسّر وسنن العيد', 'Essential Fasting Fiqh & Eid Sunnahs'),
                      style: TextStyle(color: _txt, fontSize: 15, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 6),
              ..._kFastingFiqhFaq.map((qa) => Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 10),
                      iconColor: _kGold,
                      collapsedIconColor: _subTxt,
                      title: Text(qa.$1,
                          style: TextStyle(color: _txt, fontSize: 13.5, fontWeight: FontWeight.w600)),
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(qa.$2,
                              style: TextStyle(color: _subTxt, fontSize: 13, height: 1.65)),
                        ),
                      ],
                    ),
                  )),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3) مُفكّرة قضاء الصيام + صيام الست من شوال
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kGold.withOpacity(0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.event_repeat_rounded, color: _kGold, size: 20),
                  const SizedBox(width: 8),
                  Text(tr('مُفكّرة قضاء الصيام والست من شوال', 'Qada Fasting & 6 Days of Shawwal'),
                      style: TextStyle(color: _txt, fontSize: 14.5, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(tr('الأيام التي أُفطرت بعذر:', 'Missed days (Qada):'),
                      style: TextStyle(color: _txt, fontSize: 13)),
                  Row(
                    children: [
                      IconButton(
                        onPressed: _qadaMissed > 0
                            ? () async {
                                setState(() {
                                  _qadaMissed--;
                                  if (_qadaDone > _qadaMissed) _qadaDone = _qadaMissed;
                                });
                                await _storage.saveRamadanQadaMissed(_qadaMissed);
                                await _storage.saveRamadanQadaDone(_qadaDone);
                              }
                            : null,
                        icon: const Icon(Icons.remove_circle_outline, color: _kGold),
                      ),
                      Text('$_qadaMissed',
                          style: TextStyle(color: _txt, fontSize: 15, fontWeight: FontWeight.bold)),
                      IconButton(
                        onPressed: _qadaMissed < 30
                            ? () async {
                                setState(() => _qadaMissed++);
                                await _storage.saveRamadanQadaMissed(_qadaMissed);
                              }
                            : null,
                        icon: const Icon(Icons.add_circle_outline, color: _kGold),
                      ),
                    ],
                  ),
                ],
              ),
              if (_qadaMissed > 0) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr('تم قضاؤها: $_qadaDone • المتبقي: $qadaRemaining يوم',
                          'Completed: $_qadaDone • Remaining: $qadaRemaining d'),
                      style: TextStyle(color: _subTxt, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      ),
                      onPressed: qadaRemaining > 0
                          ? () async {
                              setState(() => _qadaDone++);
                              await _storage.saveRamadanQadaDone(_qadaDone);
                            }
                          : null,
                      child: Text(tr('أتممت قضاء يوم', '+1 Qada Done'), style: const TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
              const Divider(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('صيام الست من شوال ($_shawwalDone / 6)', '6 Days of Shawwal ($_shawwalDone / 6)'),
                            style: TextStyle(color: _txt, fontSize: 13.5, fontWeight: FontWeight.bold)),
                        Text(
                          tr('«مَنْ صَامَ رَمَضَانَ ثُمَّ أَتْبَعَهُ سِتًّا مِنْ شَوَّالٍ كَانَ كَصِيَامِ الدَّهْرِ» — صحيح مسلم (1164)',
                              'Sahih Muslim (1164): Fasting Ramadan + 6 days of Shawwal equals fasting a whole year.'),
                          style: TextStyle(color: _subTxt, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        onPressed: _shawwalDone > 0
                            ? () async {
                                setState(() => _shawwalDone--);
                                await _storage.saveRamadanShawwalDone(_shawwalDone);
                              }
                            : null,
                        icon: const Icon(Icons.remove_circle_outline, color: _kGold),
                      ),
                      IconButton(
                        onPressed: _shawwalDone < 6
                            ? () async {
                                setState(() => _shawwalDone++);
                                await _storage.saveRamadanShawwalDone(_shawwalDone);
                              }
                            : null,
                        icon: const Icon(Icons.add_circle_outline, color: _kGold),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4) جدول محاسبة اليوم الرمضاني والعشر الأواخر
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kGold.withOpacity(0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(tr('محاسبة اليوم الرمضاني ($deedsPct%)', 'Daily Ramadan Tracker ($deedsPct%)'),
                      style: TextStyle(color: _txt, fontSize: 14.5, fontWeight: FontWeight.bold)),
                  TextButton(
                    onPressed: () async {
                      setState(() => _dailyDeedsDone = {});
                      await _storage.saveRamadanLastTenChecklist({});
                    },
                    child: Text(tr('يوم جديد', 'New Day'), style: const TextStyle(color: _kGold, fontSize: 12)),
                  ),
                ],
              ),
              Text(tr('الليالي الوترية في العشر الأواخر: 21 • 23 • 25 • 27 • 29 رمضان',
                      'Odd nights in Last 10: 21 • 23 • 25 • 27 • 29 Ramadan'),
                  style: const TextStyle(color: _kGold, fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              ..._kDailyRamadanDeeds.map((item) {
                final checked = _dailyDeedsDone[item.$1] == true;
                return CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeColor: _kGold,
                  checkColor: Colors.black,
                  title: Text(item.$2,
                      style: TextStyle(
                        color: _txt,
                        fontSize: 13.5,
                        decoration: checked ? TextDecoration.lineThrough : null,
                      )),
                  subtitle: Text(item.$3, style: TextStyle(color: _subTxt, fontSize: 11.5)),
                  value: checked,
                  onChanged: (v) async {
                    final next = Map<String, bool>.from(_dailyDeedsDone);
                    next[item.$1] = v == true;
                    setState(() => _dailyDeedsDone = next);
                    await _storage.saveRamadanLastTenChecklist(next);
                  },
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 5) مُولّد بطاقات تهنئة رمضان والعيد
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kGold.withOpacity(0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.card_giftcard_rounded, color: _kGold, size: 20),
                  const SizedBox(width: 8),
                  Text(tr('بطاقة تهنئة برمضان والعيد', 'Ramadan & Eid Greeting Card'),
                      style: TextStyle(color: _txt, fontSize: 14.5, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: List.generate(greetingTemplates.length, (i) {
                  final sel = _greetingTemplateIdx == i;
                  return ChoiceChip(
                    label: Text(greetingTemplates[i].$1,
                        style: TextStyle(color: sel ? Colors.black : _txt, fontSize: 12)),
                    selected: sel,
                    selectedColor: _kGold,
                    onSelected: (_) => setState(() => _greetingTemplateIdx = i),
                  );
                }),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _greetingNameCtrl,
                style: TextStyle(color: _txt),
                decoration: InputDecoration(
                  labelText: tr('اسمك (اختياري ليظهر في التهنئة)', 'Your name (optional)'),
                  labelStyle: TextStyle(color: _subTxt, fontSize: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  isDense: true,
                ),
                onChanged: (v) => _storage.saveRamadanGreetingName(v.trim()),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF0B3B2E), Color(0xFF145A46)]),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kGold.withOpacity(0.55)),
                ),
                child: Column(
                  children: [
                    Text(
                      greetingTemplates[_greetingTemplateIdx].$2,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.7),
                    ),
                    if (_greetingNameCtrl.text.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('— ${_greetingNameCtrl.text.trim()}',
                          style: const TextStyle(color: _kGold, fontWeight: FontWeight.bold, fontSize: 13)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kGold,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    final sender = _greetingNameCtrl.text.trim();
                    final body = greetingTemplates[_greetingTemplateIdx].$2 +
                        (sender.isNotEmpty ? '\n\n— $sender' : '') +
                        '\n\nعبر تطبيق «مصحف العابد» المخطوط\nhttps://itqan-tech.netlify.app';
                    Share.share(body);
                  },
                  icon: const Icon(Icons.share, size: 18),
                  label: Text(tr('مشاركة التهنئة', 'Share Greeting'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 6) حاسبة زكاة الفطر
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kGold.withOpacity(0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.calculate_outlined, color: _kGold, size: 20),
                  const SizedBox(width: 8),
                  Text(tr('حاسبة زكاة الفطر', 'Zakat al-Fitr Calculator'),
                      style: TextStyle(color: _txt, fontSize: 15, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(tr('عدد أفراد الأسرة:', 'Family members:'), style: TextStyle(color: _txt, fontSize: 13.5)),
                  Row(
                    children: [
                      IconButton(
                        onPressed: _zakatFamily > 1
                            ? () async {
                                setState(() => _zakatFamily--);
                                await _storage.saveRamadanZakatFamily(_zakatFamily);
                              }
                            : null,
                        icon: const Icon(Icons.remove_circle_outline, color: _kGold),
                      ),
                      Text('$_zakatFamily',
                          style: TextStyle(color: _txt, fontSize: 16, fontWeight: FontWeight.bold)),
                      IconButton(
                        onPressed: () async {
                          setState(() => _zakatFamily++);
                          await _storage.saveRamadanZakatFamily(_zakatFamily);
                        },
                        icon: const Icon(Icons.add_circle_outline, color: _kGold),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _saaPriceCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: TextStyle(color: _txt),
                decoration: InputDecoration(
                  labelText: tr('قيمة الصاع الواحد في بلدك', 'Value of 1 Sa\' in your currency'),
                  labelStyle: TextStyle(color: _subTxt, fontSize: 12.5),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  isDense: true,
                ),
                onChanged: (val) async {
                  final parsed = double.tryParse(val.trim()) ?? 0.0;
                  setState(() => _zakatSaaPrice = parsed);
                  await _storage.saveRamadanZakatSaaPrice(parsed);
                },
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _kGreen.withOpacity(_isDark ? 0.55 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _kGold.withOpacity(0.45)),
                ),
                child: Column(
                  children: [
                    Text(tr('إجمالي زكاة الفطر المستحقة', 'Total Zakat al-Fitr Due'),
                        style: TextStyle(color: _subTxt, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text(
                      tr('$zakatStr (لـ $_zakatFamily ${_zakatFamily == 1 ? "فرد" : "أفراد"})', '$zakatStr (for $_zakatFamily ${_zakatFamily == 1 ? "person" : "people"})'),
                      style: TextStyle(
                        color: _isDark ? _kGold : _kGreen,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr('مقدارها صاع من غالب قوت البلد (قرابة 2.5 – 3 كجم للفرد)، ووقتها الأفضل قبل صلاة العيد، ويجوز إخراجها قبل العيد بيوم أو يومين.',
                    '1 Sa\' (~2.5–3 kg of staple food) per person, best given before Eid prayer (permissible 1–2 days before Eid).'),
                style: TextStyle(color: _subTxt, fontSize: 11.5, height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 4) تبويب منبّهات رمضان (مرتبطة بنظام المنبّهات المستقل الموحّد)
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildAlarmsTab(String Function(String, String) tr) {
    final todayTimes = _calcForDate(_now);
    final suhoorTime = todayTimes.fajr.subtract(Duration(minutes: _suhoorOffsetMin));
    final iftarDuaTime = todayTimes.maghrib.subtract(Duration(minutes: _iftarDuaOffsetMin));
    final qiyamTime = DateTime(_now.year, _now.month, _now.day, _qiyamHour, _qiyamMinute);

    final suhoorOn = _isAlarmEnabled(_kSuhoorLabel);
    final iftarOn = _isAlarmEnabled(_kIftarDuaLabel);
    final qiyamOn = _isAlarmEnabled(_kQiyamLabel);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Text(tr('منبّهات رمضان السريعة', 'Quick Ramadan Alarms'),
            style: TextStyle(color: _txt, fontSize: 15.5, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(
          tr('تُحفظ تلقائياً ضمن قسم المنبّهات المستقل في التطبيق وتعمل بصوت وتكرار يومي حتى دون إنترنت.',
              'Saved automatically in your independent Alarms Hub and works offline daily.'),
          style: TextStyle(color: _subTxt, fontSize: 12),
        ),
        const SizedBox(height: 12),

        _alarmCard(
          icon: Icons.dark_mode_outlined,
          title: tr('منبّه السحور', 'Suhoor Alarm'),
          subtitle:
              tr('الوقت المقترح: ${PrayerTimesService.formatTime12(suhoorTime)} (قبل الفجر بـ $_suhoorOffsetMin دقيقة)', 'Suggested: ${PrayerTimesService.formatTime12(suhoorTime)} ($_suhoorOffsetMin min before Fajr)'),
          enabled: suhoorOn,
          onToggle: (v) => _setRamadanAlarm(_kSuhoorLabel, suhoorTime.hour, suhoorTime.minute, v),
          extra: Wrap(
            spacing: 6,
            children: [30, 45, 50, 60, 90].map((m) {
              final sel = _suhoorOffsetMin == m;
              return ChoiceChip(
                label: Text(tr('$m د', '${m}m'), style: TextStyle(fontSize: 11.5, color: sel ? Colors.black : _txt)),
                selected: sel,
                selectedColor: _kGold,
                onSelected: (_) async {
                  setState(() => _suhoorOffsetMin = m);
                  if (suhoorOn) {
                    final t = todayTimes.fajr.subtract(Duration(minutes: m));
                    await _setRamadanAlarm(_kSuhoorLabel, t.hour, t.minute, true);
                  }
                },
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 10),

        _alarmCard(
          icon: Icons.wb_twilight,
          title: tr('تنبيه الدعاء قبل الإفطار', 'Pre-Iftar Dua Reminder'),
          subtitle:
              tr('الوقت المقترح: ${PrayerTimesService.formatTime12(iftarDuaTime)} (قبل المغرب بـ $_iftarDuaOffsetMin دقيقة)', 'Suggested: ${PrayerTimesService.formatTime12(iftarDuaTime)} ($_iftarDuaOffsetMin min before Maghrib)'),
          enabled: iftarOn,
          onToggle: (v) => _setRamadanAlarm(_kIftarDuaLabel, iftarDuaTime.hour, iftarDuaTime.minute, v),
          extra: Wrap(
            spacing: 6,
            children: [10, 15, 20, 30].map((m) {
              final sel = _iftarDuaOffsetMin == m;
              return ChoiceChip(
                label: Text(tr('$m د', '${m}m'), style: TextStyle(fontSize: 11.5, color: sel ? Colors.black : _txt)),
                selected: sel,
                selectedColor: _kGold,
                onSelected: (_) async {
                  setState(() => _iftarDuaOffsetMin = m);
                  if (iftarOn) {
                    final t = todayTimes.maghrib.subtract(Duration(minutes: m));
                    await _setRamadanAlarm(_kIftarDuaLabel, t.hour, t.minute, true);
                  }
                },
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 10),

        _alarmCard(
          icon: Icons.nights_stay_outlined,
          title: tr('تذكير قيام الليل والليالي الوترية', 'Qiyam & Odd Nights Reminder'),
          subtitle: tr('الوقت المحدّد: ${PrayerTimesService.formatTime12(qiyamTime)}', 'Selected time: ${PrayerTimesService.formatTime12(qiyamTime)}'),
          enabled: qiyamOn,
          onToggle: (v) => _setRamadanAlarm(_kQiyamLabel, _qiyamHour, _qiyamMinute, v),
          extra: Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _kGold,
                side: BorderSide(color: _kGold.withOpacity(0.5)),
              ),
              onPressed: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(hour: _qiyamHour, minute: _qiyamMinute),
                );
                if (picked != null) {
                  setState(() {
                    _qiyamHour = picked.hour;
                    _qiyamMinute = picked.minute;
                  });
                  await _setRamadanAlarm(_kQiyamLabel, picked.hour, picked.minute, true);
                }
              },
              icon: const Icon(Icons.access_time, size: 17),
              label: Text(tr('تغيير وقت التذكير', 'Change Time'), style: const TextStyle(fontSize: 12.5)),
            ),
          ),
        ),
        const SizedBox(height: 16),

        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _isDark ? _kGold : _kGreen,
            side: BorderSide(color: _kGold.withOpacity(0.6)),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => NotificationsHubScreen(
                  readingTheme: widget.readingTheme,
                  currentPage: widget.currentMushafPage,
                ),
              ),
            );
            _loadAll();
          },
          icon: const Icon(Icons.notifications_active_outlined),
          label: Text(tr('إدارة جميع المنبّهات في مركز التنبيهات المستقل', 'Manage All Alarms in Alarms Hub'),
              style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _alarmCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool enabled,
    required ValueChanged<bool> onToggle,
    Widget? extra,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: enabled ? _kGold : _kGold.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(icon, color: _kGold),
            activeColor: _kGold,
            title: Text(title, style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 14)),
            subtitle: Text(subtitle, style: TextStyle(color: _subTxt, fontSize: 12)),
            value: enabled,
            onChanged: onToggle,
          ),
          if (extra != null) ...[
            const SizedBox(height: 4),
            extra,
          ],
        ],
      ),
    );
  }
}
