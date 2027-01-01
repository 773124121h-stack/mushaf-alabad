import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/adhkar_data.dart';
import '../services/hijri_calendar_service.dart';
import '../services/native_bridge_service.dart';
import '../services/prayer_times_service.dart';
import '../services/storage_service.dart';
import 'notifications_hub_screen.dart';

/// شاشة «زاد رمضان» المستقلة (100% دون إنترنت):
/// 1) الختمة | 2) الإمساكية والعدّاد | 3) الأدعية والعشر وزكاة الفطر | 4) منبّهات رمضان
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

const List<(String id, String title, String subtitle)> _kLastTenDeeds = [
  ('qiyam', 'قيام الليل والتهجّد والوتر', 'من قام ليلة القدر إيماناً واحتساباً غُفر له ما تقدّم من ذنبه'),
  ('quran', 'تلاوة ورد القرآن الكريم', 'تلاوة متدبّرة ومراجعة ما تيسّر من كتاب الله'),
  ('dua', 'الإلحاح بالدعاء والاستغفار', 'الإكثار من: اللهم إنك عفو تحب العفو فاعف عني'),
  ('sadaqah', 'صدقة ولو يسيرة في الليلة', 'الصدقة في ليلة القدر خير من صدقة ألف شهر'),
  ('adhkar', 'أذكار الصباح والمساء والنوم', 'المحافظة على الأذكار اليومية المأثورة'),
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

  // الختمة
  int _khatmaTarget = 1; // 1, 2, 3, أو 0 للمخصّص
  int _customDailyPages = 20;
  int _khatmaPage = 1;

  // خيار عدّاد الويدجت الاختياري في رمضان فقط
  bool _widgetShowRamadanCountdown = false;

  // العشر الأواخر وزكاة الفطر
  Map<String, bool> _lastTenDone = {};
  int _zakatFamily = 1;
  double _zakatSaaPrice = 1000.0;

  // منبّهات رمضان المرتبطة بنظام المنبّهات الموحّد
  List<Map<String, dynamic>> _customAlarms = [];
  int _suhoorOffsetMin = 50; // قبل الفجر بـ 50 دقيقة
  int _iftarDuaOffsetMin = 15; // قبل المغرب بـ 15 دقيقة
  int _qiyamHour = 23;
  int _qiyamMinute = 0;

  bool _loading = true;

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
    final kCustom = await _storage.getRamadanCustomPages();
    final kPage = await _storage.getRamadanKhatmaPage();
    final wRamadan = await _storage.getWidgetShowRamadanCountdown();
    final deeds = await _storage.getRamadanLastTenChecklist();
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
      _customDailyPages = kCustom;
      _khatmaPage = kPage;
      _widgetShowRamadanCountdown = wRamadan;
      _lastTenDone = deeds;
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

  int get _dailyPagesGoal {
    if (_khatmaTarget == 1) return 20;
    if (_khatmaTarget == 2) return 40;
    if (_khatmaTarget == 3) return 60;
    return _customDailyPages;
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
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _kGreen,
          foregroundColor: Colors.white,
          title: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.nights_stay, color: _kGold, size: 22),
              SizedBox(width: 8),
              Text('زاد رمضان', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          bottom: TabBar(
            controller: _tabCtrl,
            indicatorColor: _kGold,
            labelColor: _kGold,
            unselectedLabelColor: Colors.white70,
            labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
            tabs: const [
              Tab(icon: Icon(Icons.menu_book_rounded, size: 19), text: 'الختمة'),
              Tab(icon: Icon(Icons.calendar_month_rounded, size: 19), text: 'الإمساكية'),
              Tab(icon: Icon(Icons.auto_awesome_rounded, size: 19), text: 'الأدعية والعشر'),
              Tab(icon: Icon(Icons.alarm_rounded, size: 19), text: 'المنبّهات'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: _kGold))
            : TabBarView(
                controller: _tabCtrl,
                children: [
                  _buildKhatmaTab(),
                  _buildImsakiyahTab(),
                  _buildDuasAndLastTenTab(),
                  _buildAlarmsTab(),
                ],
              ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 1) تبويب الختمة
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildKhatmaTab() {
    final daily = _dailyPagesGoal;
    final perPrayer = (daily / 5.0);
    final progress = (_khatmaPage / 604.0).clamp(0.0, 1.0);
    final pct = (progress * 100).round();
    final remaining = (604 - _khatmaPage).clamp(0, 604);
    final daysLeft = daily > 0 ? (remaining / daily).ceil() : 0;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // بطاقة التقدّم الحالية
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
                  const Text(
                    'تقدّم ختمة رمضان',
                    style: TextStyle(color: _kGold, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$pct%',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 10,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation<Color>(_kGold),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('الصفحة الحالية: $_khatmaPage / 604',
                      style: const TextStyle(color: Colors.white, fontSize: 13)),
                  Text('المتبقي: $remaining صفحة (~$daysLeft يوم)',
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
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
                      label: Text('افتح ورد اليوم (ص $_khatmaPage)',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: _kGold.withOpacity(0.55)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () async {
                        final nextPage = (_khatmaPage + daily).clamp(1, 604);
                        setState(() => _khatmaPage = nextPage);
                        await _storage.saveRamadanKhatmaPage(nextPage);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(nextPage >= 604
                                ? 'مبارك! أتممت الختمة بحمد الله وتوفيقه'
                                : 'تقبّل الله! تم التحديث إلى صفحة $nextPage'),
                          ),
                        );
                      },
                      icon: const Icon(Icons.check_circle_outline, size: 17, color: _kGold),
                      label: Text('أتممت ورد اليوم (+$daily ص)', style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white70,
                      side: const BorderSide(color: Colors.white24),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () async {
                      final synced = widget.currentMushafPage.clamp(1, 604);
                      setState(() => _khatmaPage = synced);
                      await _storage.saveRamadanKhatmaPage(synced);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('تمت المزامنة مع صفحتك الحالية (ص $synced)')),
                      );
                    },
                    icon: const Icon(Icons.sync, size: 16),
                    label: Text('مزامنة (ص ${widget.currentMushafPage})',
                        style: const TextStyle(fontSize: 11.5)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // اختيار خطة الختمة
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
              Text('اختر خطة ختمتك في رمضان',
                  style: TextStyle(color: _txt, fontSize: 15, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                'الورد اليومي الحالي: $daily صفحة يومياً (${perPrayer == perPrayer.roundToDouble() ? perPrayer.toInt() : perPrayer.toStringAsFixed(1)} صفحة بعد كل صلاة)',
                style: TextStyle(color: _subTxt, fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _planChip(1, 'ختمة واحدة (جزء/يوم)'),
                  _planChip(2, 'ختمتان (جزآن/يوم)'),
                  _planChip(3, '3 ختمات (3 أجزاء/يوم)'),
                  _planChip(0, 'خطة مخصّصة'),
                ],
              ),
              if (_khatmaTarget == 0) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text('عدد الصفحات يومياً: $_customDailyPages صفحة',
                        style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13)),
                  ],
                ),
                Slider(
                  value: _customDailyPages.toDouble(),
                  min: 4,
                  max: 100,
                  divisions: 24,
                  activeColor: _kGold,
                  label: '$_customDailyPages صفحة',
                  onChanged: (v) async {
                    final pages = v.round();
                    setState(() => _customDailyPages = pages);
                    await _storage.saveRamadanCustomPages(pages);
                  },
                ),
              ],
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('تصفير الختمة والبدء من صفحة 1', style: TextStyle(color: _subTxt, fontSize: 12.5)),
                  TextButton.icon(
                    onPressed: () async {
                      setState(() => _khatmaPage = 1);
                      await _storage.saveRamadanKhatmaPage(1);
                    },
                    icon: const Icon(Icons.restart_alt, size: 18, color: _kGold),
                    label: const Text('إعادة للبدء', style: TextStyle(color: _kGold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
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
  Widget _buildImsakiyahTab() {
    final todayHijri = HijriCalendarService.fromGregorian(_now, dayOffset: _hijriOffset);
    final (_, _, _, cityName) = _activeCoords();
    final todayTimes = _calcForDate(_now);
    final imsakToday = todayTimes.fajr.subtract(const Duration(minutes: 10));

    // تحديد العدّاد التنازلي الحي داخل التطبيق
    String countdownLabel;
    Duration remaining;
    if (_now.isAfter(todayTimes.fajr) && _now.isBefore(todayTimes.maghrib)) {
      countdownLabel = 'متبقي على الإفطار (المغرب)';
      remaining = todayTimes.maghrib.difference(_now);
    } else if (_now.isAfter(imsakToday) && _now.isBefore(todayTimes.fajr)) {
      countdownLabel = 'متبقي على أذان الفجر';
      remaining = todayTimes.fajr.difference(_now);
    } else {
      countdownLabel = 'متبقي على الإمساك';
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
        // بطاقة العدّاد التنازلي الحي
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
              Text(
                '${todayHijri.formatted} • $cityName',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                countdownLabel,
                style: const TextStyle(color: _kGold, fontSize: 14.5, fontWeight: FontWeight.bold),
              ),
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
                  _miniTimeBadge('الإمساك', PrayerTimesService.formatTime12(imsakToday)),
                  _miniTimeBadge('الفجر', PrayerTimesService.formatTime12(todayTimes.fajr)),
                  _miniTimeBadge('الإفطار', PrayerTimesService.formatTime12(todayTimes.maghrib)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // خيار العدّاد التنازلي الاختياري في الويدجت (رمضان فقط)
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
                'إظهار عدّاد الإفطار والسحور في الويدجت',
                style: TextStyle(color: _txt, fontSize: 13.5, fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                'خيار اختياري: يظهر تلقائياً على الويدجت خلال شهر رمضان فقط ويختفي تلقائياً في 1 شوال.',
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

        // جدول إمساكية 30 يوماً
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
                  Text('إمساكية رمضان $ramadanYear هـ',
                      style: TextStyle(color: _txt, fontSize: 15, fontWeight: FontWeight.bold)),
                  Text('★ الليالي الوترية', style: TextStyle(color: _kGold, fontSize: 11.5, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 10),
              // ترويسة الجدول
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                decoration: BoxDecoration(
                  color: _kGreen,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Expanded(flex: 2, child: Text('اليوم', style: TextStyle(color: _kGold, fontSize: 11.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                    Expanded(flex: 2, child: Text('الإمساك', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                    Expanded(flex: 2, child: Text('الفجر', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                    Expanded(flex: 2, child: Text('الظهر', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
                    Expanded(flex: 2, child: Text('المغرب', style: TextStyle(color: _kGold, fontSize: 11.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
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
                      Expanded(flex: 2, child: Text(_shortTime(t.maghrib), style: TextStyle(color: _kGold, fontSize: 11.5, fontWeight: FontWeight.bold), textAlign: TextAlign.center)),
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
  // 3) تبويب الأدعية الموثّقة + العشر الأواخر + حاسبة زكاة الفطر
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildDuasAndLastTenTab() {
    final zakatTotal = _zakatFamily * _zakatSaaPrice;
    final zakatStr = zakatTotal == zakatTotal.roundToDouble()
        ? zakatTotal.toInt().toString()
        : zakatTotal.toStringAsFixed(2);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // قسم الأدعية الموثّقة
        Text('أدعية الصيام ورمضان المأثورة الصحيحة',
            style: TextStyle(color: _txt, fontSize: 15.5, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text('مقتصرة على ما ثبت في القرآن الكريم والسنة الصحيحة فقط.',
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
                        tooltip: 'نسخ الدعاء',
                        icon: Icon(Icons.copy, size: 17, color: _subTxt),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: '${d.title}:\n${d.text}\n(${d.source})'));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم نسخ الدعاء')),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    d.text,
                    style: TextStyle(color: _txt, fontSize: 15, height: 1.8, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 8),
                  Text('المصدر: ${d.source}',
                      style: TextStyle(color: _subTxt, fontSize: 11.5, fontStyle: FontStyle.italic)),
                ],
              ),
            )),
        const SizedBox(height: 10),

        // متابعة العشر الأواخر والليالي الوترية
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
                  Text('متابعة العشر الأواخر والليالي الوترية',
                      style: TextStyle(color: _txt, fontSize: 14.5, fontWeight: FontWeight.bold)),
                  TextButton(
                    onPressed: () async {
                      setState(() => _lastTenDone = {});
                      await _storage.saveRamadanLastTenChecklist({});
                    },
                    child: const Text('ليلة جديدة', style: TextStyle(color: _kGold, fontSize: 12)),
                  ),
                ],
              ),
              Text('الليالي الوترية: 21 • 23 • 25 • 27 • 29 رمضان',
                  style: TextStyle(color: _kGold, fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              ..._kLastTenDeeds.map((item) {
                final checked = _lastTenDone[item.$1] == true;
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
                    final next = Map<String, bool>.from(_lastTenDone);
                    next[item.$1] = v == true;
                    setState(() => _lastTenDone = next);
                    await _storage.saveRamadanLastTenChecklist(next);
                  },
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // حاسبة زكاة الفطر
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
                  Text('حاسبة زكاة الفطر',
                      style: TextStyle(color: _txt, fontSize: 15, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('عدد أفراد الأسرة:', style: TextStyle(color: _txt, fontSize: 13.5)),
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
                  labelText: 'قيمة الصاع الواحد في بلدك',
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
                    Text('إجمالي زكاة الفطر المستحقة',
                        style: TextStyle(color: _subTxt, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text(
                      '$zakatStr (لـ $_zakatFamily ${_zakatFamily == 1 ? 'فرد' : 'أفراد'})',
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
                'مقدارها صاع من غالب قوت البلد (قرابة 2.5 – 3 كجم للفرد)، ووقتها الأفضل قبل صلاة العيد، ويجوز إخراجها قبل العيد بيوم أو يومين.',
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
  Widget _buildAlarmsTab() {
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
        Text(
          'منبّهات رمضان السريعة',
          style: TextStyle(color: _txt, fontSize: 15.5, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          'تُحفظ تلقائياً ضمن قسم المنبّهات المستقل في التطبيق وتعمل بصوت وتكرار يومي حتى دون إنترنت.',
          style: TextStyle(color: _subTxt, fontSize: 12),
        ),
        const SizedBox(height: 12),

        // 1) منبّه السحور
        _alarmCard(
          icon: Icons.dark_mode_outlined,
          title: 'منبّه السحور',
          subtitle:
              'الوقت المقترح: ${PrayerTimesService.formatTime12(suhoorTime)} (قبل الفجر بـ $_suhoorOffsetMin دقيقة)',
          enabled: suhoorOn,
          onToggle: (v) => _setRamadanAlarm(_kSuhoorLabel, suhoorTime.hour, suhoorTime.minute, v),
          extra: Wrap(
            spacing: 6,
            children: [30, 45, 50, 60, 90].map((m) {
              final sel = _suhoorOffsetMin == m;
              return ChoiceChip(
                label: Text('$m د', style: TextStyle(fontSize: 11.5, color: sel ? Colors.black : _txt)),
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

        // 2) تنبيه ساعة الدعاء قبل الإفطار
        _alarmCard(
          icon: Icons.wb_twilight,
          title: 'تنبيه الدعاء قبل الإفطار',
          subtitle:
              'الوقت المقترح: ${PrayerTimesService.formatTime12(iftarDuaTime)} (قبل المغرب بـ $_iftarDuaOffsetMin دقيقة)',
          enabled: iftarOn,
          onToggle: (v) => _setRamadanAlarm(_kIftarDuaLabel, iftarDuaTime.hour, iftarDuaTime.minute, v),
          extra: Wrap(
            spacing: 6,
            children: [10, 15, 20, 30].map((m) {
              final sel = _iftarDuaOffsetMin == m;
              return ChoiceChip(
                label: Text('$m د', style: TextStyle(fontSize: 11.5, color: sel ? Colors.black : _txt)),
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

        // 3) تنبيه قيام الليل والليالي الوترية
        _alarmCard(
          icon: Icons.nights_stay_outlined,
          title: 'تذكير قيام الليل والليالي الوترية',
          subtitle: 'الوقت المحدّد: ${PrayerTimesService.formatTime12(qiyamTime)}',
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
              label: const Text('تغيير وقت التذكير', style: TextStyle(fontSize: 12.5)),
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
                builder: (_) => NotificationsHubScreen(readingTheme: widget.readingTheme, currentPage: widget.currentMushafPage),
              ),
            );
            _loadAll();
          },
          icon: const Icon(Icons.notifications_active_outlined),
          label: const Text('إدارة جميع المنبّهات في مركز التنبيهات المستقل',
              style: TextStyle(fontWeight: FontWeight.bold)),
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
