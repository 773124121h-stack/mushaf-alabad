import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../data/adhkar_data.dart';
import '../data/nawawi40_data.dart';
import '../data/quran_stories_data.dart';
import '../services/app_locale_service.dart';
import '../services/hijri_calendar_service.dart';
import '../services/native_bridge_service.dart';
import '../services/prayer_times_service.dart';
import '../services/storage_service.dart';
import 'notifications_hub_screen.dart';

/// شاشة «الزاد اليومي» الشاملة (100% دون إنترنت):
/// الأذكار وحصن المسلم (كاملة/مختصرة) | المسبحة الإلكترونية | مواقيت الصلاة والقبلة | التقويم الهجري الأساسي | ودجت الشاشة الرئيسية وشاشة القفل
class DailyProvisionScreen extends StatefulWidget {
  final String readingTheme;
  final int initialTab; // 0: الأذكار، 1: المسبحة، 2: الصلاة والقبلة، 3: التقويم، 4: الودجت

  const DailyProvisionScreen({
    super.key,
    required this.readingTheme,
    this.initialTab = 0,
  });

  @override
  State<DailyProvisionScreen> createState() => _DailyProvisionScreenState();
}

class _DailyProvisionScreenState extends State<DailyProvisionScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  final StorageService _storage = StorageService();

  // الأربعون النووية
  Set<int> _nawawiDone = {};
  String _nawawiQuery = '';
  int _nawawiFilter = 0; // 0=الكل، 1=غير مكتمل، 2=تمت قراءته/حفظه
  String _storyFilter = 'all'; // 'all' | 'prophets' | 'quran'

  // الأذكار (كاملة / مختصرة)
  int _selectedDhikrCat = 0;
  bool _shortAdhkarMode = false;
  final Map<String, int> _dhikrProgress = {};

  // المسبحة
  int _tasbihIdx = 0;
  int _tasbihCurrent = 0;
  int _tasbihTarget = 33; // 33, 99, 100, 0 (مفتوح)
  int _tasbihDaily = 0;
  int _tasbihTotal = 0;

  // الصلاة والقبلة
  String _cityId = 'sanaa';
  String _calcMethod = 'umm_al_qura';
  bool _useGps = false;
  double? _gpsLat;
  double? _gpsLng;
  bool _fetchingGps = false;
  StreamSubscription<double>? _compassSub;
  StreamSubscription<String>? _compassAccSub;
  double? _compassHeading;
  String _compassAccuracy = 'high';
  bool _compassActive = false;

  // حالة تنبيهات الأذان (تُدار بالكامل من شاشة «التنبيهات والتذكيرات»)
  bool _adhanEnabled = false;
  Map<String, int> _prayerOffsets = {'fajr': 0, 'dhuhr': 0, 'asr': 0, 'maghrib': 0, 'isha': 0};

  // بطاقة مداومتي اليومية (اختيارية — مغلقة افتراضياً)
  bool _khatmahTrackerEnabled = false;
  int _streakDays = 0;
  int _todayPages = 0;
  int _khatmahPage = 0;
  Timer? _clockTimer;

  // التقويم الهجري الأساسي
  int _hijriOffset = 0;
  late int _viewHijriYear;
  late int _viewHijriMonth;

  // ودجت الشاشة الرئيسية وشاشة القفل
  bool _wShowAyah = true;
  bool _wShowDate = true;
  bool _wShowClock = true;
  bool _wShowRamadanCountdown = false;
  bool _wShowPrayers = true;
  int _wIntervalHours = 1;
  String _wTheme = 'auto'; // auto, transparent_dark, transparent_light, emerald

  @override
  void initState() {
    super.initState();
    final initH = HijriCalendarService.fromGregorian(DateTime.now(), dayOffset: 0);
    _viewHijriYear = initH.year;
    _viewHijriMonth = initH.month;
    _tabCtrl = TabController(length: 7, vsync: this, initialIndex: widget.initialTab.clamp(0, 6));
    _tabCtrl.addListener(_onTabChanged);
    _loadPrefs();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  void _onTabChanged() {
    if (_tabCtrl.index == 2) {
      _startCompass();
    } else {
      _stopCompass();
    }
  }

  Future<void> _startCompass() async {
    if (_compassActive) return;
    final coords = _activeCoords();
    await NativeBridgeService.instance.setCompassLocation(coords.$1, coords.$2);
    final ok = await NativeBridgeService.instance.startCompass();
    if (!mounted) return;
    if (ok) {
      _compassActive = true;
      _compassSub?.cancel();
      _compassSub = NativeBridgeService.instance.compassHeadingStream.listen((h) {
        if (mounted) setState(() => _compassHeading = h);
      });
      _compassAccSub?.cancel();
      _compassAccSub = NativeBridgeService.instance.compassAccuracyStream.listen((acc) {
        if (mounted) setState(() => _compassAccuracy = acc);
      });
    }
  }

  Future<void> _stopCompass() async {
    if (!_compassActive) return;
    _compassActive = false;
    _compassSub?.cancel();
    _compassSub = null;
    _compassAccSub?.cancel();
    _compassAccSub = null;
    await NativeBridgeService.instance.stopCompass();
  }

  Future<void> _loadPrefs() async {
    final tIdx = await _storage.getTasbihIndex();
    final tTarget = await _storage.getTasbihTarget();
    final tDaily = await _storage.getTasbihDaily();
    final tTotal = await _storage.getTasbihTotal();
    final city = await _storage.getPrayerCityId();
    final method = await _storage.getPrayerMethod();
    final useGps = await _storage.getPrayerUseGps();
    final lat = await _storage.getPrayerGpsLat();
    final lng = await _storage.getPrayerGpsLng();
    final hOff = await _storage.getHijriDayOffset();
    final wA = await _storage.getWidgetShowAyah();
    final wD = await _storage.getWidgetShowDate();
    final wP = await _storage.getWidgetShowPrayers();
    final wI = await _storage.getWidgetIntervalHours();
    final wT = await _storage.getWidgetTheme();
    final wC = await _storage.getWidgetShowClock();
    final wRam = await _storage.getWidgetShowRamadanCountdown();
    final adhanEn = await _storage.getAdhanEnabled();
    final kTrack = await _storage.getKhatmahTrackerEnabled();
    final pOff = await _storage.getPrayerOffsets();
    final kStats = await _storage.getReadingStreakStats();
    final kPage = await _storage.getKhatmahPage();
    final nDone = await _storage.getNawawiDoneIds();

    final todayH = HijriCalendarService.fromGregorian(DateTime.now(), dayOffset: hOff);

    if (!mounted) return;
    setState(() {
      _tasbihIdx = tIdx.clamp(0, kTasbihPresets.length - 1);
      _tasbihTarget = tTarget;
      _tasbihDaily = tDaily;
      _tasbihTotal = tTotal;
      _cityId = city;
      _calcMethod = method;
      _useGps = useGps && lat != null && lng != null;
      _gpsLat = lat;
      _gpsLng = lng;
      _hijriOffset = hOff;
      _viewHijriYear = todayH.year;
      _viewHijriMonth = todayH.month;
      _wShowAyah = wA;
      _wShowDate = wD;
      _wShowClock = wC;
      _wShowRamadanCountdown = wRam;
      _wShowPrayers = wP;
      _wIntervalHours = wI;
      _wTheme = wT;
      _adhanEnabled = adhanEn;
      _khatmahTrackerEnabled = kTrack;
      _prayerOffsets = pOff;
      _streakDays = kStats['streak'] ?? 0;
      _todayPages = kStats['todayPages'] ?? 0;
      _khatmahPage = kPage;
      _nawawiDone = nDone;
    });
    if (_tabCtrl.index == 2) _startCompass();
    _syncWidgetSilently();
  }

  (double lat, double lng, double? tz, String name) _activeCoords() {
    if (_useGps && _gpsLat != null && _gpsLng != null) {
      return (_gpsLat!, _gpsLng!, null, 'موقعك الحالي (GPS)');
    }
    final c = PrayerTimesService.findCity(_cityId);
    return (c.lat, c.lng, c.tzOffset, '${c.name}، ${c.country}');
  }

  Future<void> _syncWidgetSilently({bool forceNextAyah = false}) async {
    final now = DateTime.now();
    final (lat, lng, tz, name) = _activeCoords();
    final times = PrayerTimesService.calculate(
      date: now,
      lat: lat,
      lng: lng,
      tzOffsetHours: tz,
      method: _calcMethod,
      minuteOffsets: _prayerOffsets,
    );
    final next = times.nextPrayer(now);
    final hijri = HijriCalendarService.fromGregorian(now, dayOffset: _hijriOffset);
    final summary =
        'فجر ${PrayerTimesService.formatTime12(times.fajr)} • ظهر ${PrayerTimesService.formatTime12(times.dhuhr)} • عصر ${PrayerTimesService.formatTime12(times.asr)} • مغرب ${PrayerTimesService.formatTime12(times.maghrib)} • عشاء ${PrayerTimesService.formatTime12(times.isha)}';

    await NativeBridgeService.instance.updateWidgetData(
      showAyah: _wShowAyah,
      showDate: _wShowDate,
      showClock: _wShowClock,
      showRamadanCountdown: _wShowRamadanCountdown,
      hijriMonth: hijri.month,
      showPrayers: _wShowPrayers,
      intervalHours: _wIntervalHours,
      widgetTheme: _wTheme,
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
      forceNextAyah: forceNextAyah,
    );
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _stopCompass();
    _tabCtrl.removeListener(_onTabChanged);
    _tabCtrl.dispose();
    super.dispose();
  }

  bool get _isDark => widget.readingTheme == 'night';
  Color get _bg => _isDark ? const Color(0xFF111514) : const Color(0xFFF6F3EB);
  Color get _card => _isDark ? const Color(0xFF1A211F) : Colors.white;
  Color get _txt => _isDark ? const Color(0xFFF1EFE8) : const Color(0xFF1A1A1A);
  Color get _subTxt => _isDark ? Colors.white70 : Colors.black54;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocaleService.instance;
    return Directionality(
      textDirection: loc.textDirection,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
          title: Text(loc.t('الزاد اليومي', 'Daily Provision'), style: const TextStyle(fontWeight: FontWeight.bold)),
          bottom: TabBar(
            controller: _tabCtrl,
            isScrollable: true,
            indicatorColor: const Color(0xFFE5C158),
            labelColor: const Color(0xFFE5C158),
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(icon: const Icon(Icons.menu_book_outlined, size: 18), text: loc.t('حصن المسلم', 'Adhkar')),
              Tab(icon: const Icon(Icons.touch_app_outlined, size: 18), text: loc.t('المسبحة', 'Tasbih')),
              Tab(icon: const Icon(Icons.explore_outlined, size: 18), text: loc.t('الصلاة والقبلة', 'Prayer & Qibla')),
              Tab(icon: const Icon(Icons.calendar_month_outlined, size: 18), text: loc.t('التقويم الهجري', 'Hijri Calendar')),
              Tab(icon: const Icon(Icons.widgets_outlined, size: 18), text: loc.t('ودجت الشاشة', 'Widget')),
              Tab(icon: const Icon(Icons.auto_stories_outlined, size: 18), text: loc.t('الأربعون النووية', '40 Hadith')),
              Tab(icon: const Icon(Icons.menu_book_outlined, size: 18), text: loc.t('قصص القرآن', 'Quran Stories')),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          bottom: true,
          child: Column(
            children: [
              _buildOptionalStreakBanner(),
              Expanded(
                child: TabBarView(
            controller: _tabCtrl,
            children: [
              _buildAdhkarTab(),
              _buildTasbihTab(),
              _buildPrayerQiblaTab(),
              _buildHijriCalendarTab(),
              _buildWidgetSettingsTab(),
              _buildNawawi40Tab(),
              _buildQuranStoriesTab(),
            ],
          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // 1. موسوعة حصن المسلم الكاملة (مع تبديل كاملة / مختصرة للصباح والمساء)
  // ═══════════════════════════════════════════════════════
    Widget _buildOptionalStreakBanner() {
    if (!_khatmahTrackerEnabled) return const SizedBox.shrink();
    final pct = ((_khatmahPage.clamp(0, 604) / 604.0) * 100).round();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0B3B2E),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD4AF37)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Column(children: [
            Text('$_todayPages', style: const TextStyle(color: Color(0xFFE5C158), fontSize: 18, fontWeight: FontWeight.bold)),
            const Text('صفحات اليوم', style: TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
          Column(children: [
            Text('$_streakDays يوم', style: const TextStyle(color: Color(0xFFE5C158), fontSize: 18, fontWeight: FontWeight.bold)),
            const Text('المداومة المتتالية', style: TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
          Column(children: [
            Text('$pct%', style: const TextStyle(color: Color(0xFFE5C158), fontSize: 18, fontWeight: FontWeight.bold)),
            const Text('نسبة الختمة', style: TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
        ],
      ),
    );
  }

  Widget _buildAdhkarTab() {
    final cat = kDhikrCategories[_selectedDhikrCat];
    final List<int> visibleIndices = [];
    for (int i = 0; i < cat.items.length; i++) {
      if (!cat.supportsShortToggle || !_shortAdhkarMode || cat.items[i].isShort) {
        visibleIndices.add(i);
      }
    }
    int completedItems = 0;
    for (final i in visibleIndices) {
      final key = '${cat.id}_$i';
      if ((_dhikrProgress[key] ?? 0) >= cat.items[i].count) completedItems++;
    }

    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            itemCount: kDhikrCategories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (_, i) {
              final c = kDhikrCategories[i];
              final sel = i == _selectedDhikrCat;
              return ChoiceChip(
                label: Text(
                  c.title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: sel ? const Color(0xFF0B3B2E) : (_isDark ? Colors.white : Colors.black87),
                  ),
                ),
                selected: sel,
                selectedColor: const Color(0xFFE5C158),
                backgroundColor: _card,
                onSelected: (_) => setState(() => _selectedDhikrCat = i),
              );
            },
          ),
        ),
        if (cat.supportsShortToggle)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
            child: Row(
              children: [
                Text('النسخة:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: _txt)),
                const SizedBox(width: 8),
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text('كاملة (${cat.items.length})', style: const TextStyle(fontSize: 12)),
                  selected: !_shortAdhkarMode,
                  selectedColor: const Color(0xFFE5C158),
                  onSelected: (_) => setState(() => _shortAdhkarMode = false),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    'مختصرة (${cat.items.where((e) => e.isShort).length})',
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: _shortAdhkarMode,
                  selectedColor: const Color(0xFFE5C158),
                  onSelected: (_) => setState(() => _shortAdhkarMode = true),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${cat.subtitle}  •  أُنجز $completedItems / ${visibleIndices.length}',
                  style: TextStyle(fontSize: 12, color: _subTxt, fontWeight: FontWeight.w600),
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('تصفير', style: TextStyle(fontSize: 12)),
                onPressed: () {
                  setState(() {
                    for (int i = 0; i < cat.items.length; i++) {
                      _dhikrProgress.remove('${cat.id}_$i');
                    }
                  });
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 36),
            itemCount: visibleIndices.length,
            itemBuilder: (_, idx) {
              final origIdx = visibleIndices[idx];
              final item = cat.items[origIdx];
              final key = '${cat.id}_$origIdx';
              final cur = _dhikrProgress[key] ?? 0;
              final done = cur >= item.count;

              return Card(
                color: done ? (_isDark ? const Color(0xFF143127) : const Color(0xFFE8F5EE)) : _card,
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: done ? const Color(0xFF2E7D32) : const Color(0x55D4AF37),
                    width: done ? 1.5 : 1.0,
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    if (done) return;
                    HapticFeedback.selectionClick();
                    setState(() => _dhikrProgress[key] = cur + 1);
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.text,
                          style: TextStyle(fontSize: 16, height: 1.8, color: _txt, fontWeight: FontWeight.w500),
                        ),
                        if (item.virtue.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            item.virtue,
                            style: TextStyle(fontSize: 12, color: _isDark ? const Color(0xFFE5C158) : const Color(0xFF0B3B2E)),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                              decoration: BoxDecoration(
                                color: done ? const Color(0xFF2E7D32) : const Color(0xFF0B3B2E),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                done ? 'أُتمّ بحمد الله ✓' : 'التكرار: $cur / ${item.count}',
                                style: const TextStyle(color: Color(0xFFE5C158), fontSize: 12.5, fontWeight: FontWeight.bold),
                              ),
                            ),
                            if (!done)
                              Text('اضغط للعدّ', style: TextStyle(fontSize: 11.5, color: _subTxt)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════
  // 2. المسبحة الإلكترونية
  // ═══════════════════════════════════════════════════════
  Widget _buildTasbihTab() {
    final phrase = kTasbihPresets[_tasbihIdx];
    final double progress = _tasbihTarget > 0 ? (_tasbihCurrent / _tasbihTarget).clamp(0.0, 1.0) : 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x66D4AF37)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                isExpanded: true,
                dropdownColor: _card,
                value: _tasbihIdx,
                style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 14.5),
                items: [
                  for (int i = 0; i < kTasbihPresets.length; i++)
                    DropdownMenuItem(value: i, child: Text(kTasbihPresets[i], overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _tasbihIdx = v;
                    _tasbihCurrent = 0;
                  });
                  _storage.saveTasbihIndex(v);
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final t in [(33, '33'), (99, '99'), (100, '100'), (0, 'مفتوح')])
                ChoiceChip(
                  label: Text(t.$2),
                  selected: _tasbihTarget == t.$1,
                  selectedColor: const Color(0xFFE5C158),
                  onSelected: (_) {
                    setState(() => _tasbihTarget = t.$1);
                    _storage.saveTasbihTarget(t.$1);
                  },
                ),
            ],
          ),
          const SizedBox(height: 22),
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              setState(() {
                _tasbihCurrent++;
                _tasbihDaily++;
                _tasbihTotal++;
                if (_tasbihTarget > 0 && _tasbihCurrent >= _tasbihTarget) {
                  HapticFeedback.mediumImpact();
                }
              });
              _storage.saveTasbihDaily(_tasbihDaily);
              _storage.saveTasbihTotal(_tasbihTotal);
            },
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 220,
                  height: 220,
                  child: CircularProgressIndicator(
                    value: _tasbihTarget > 0 ? progress : 1.0,
                    strokeWidth: 10,
                    backgroundColor: const Color(0x22D4AF37),
                    valueColor: const AlwaysStoppedAnimation(Color(0xFFD4AF37)),
                  ),
                ),
                Container(
                  width: 194,
                  height: 194,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [Color(0xFF145A46), Color(0xFF0B3B2E)],
                    ),
                    boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 12, offset: Offset(0, 6))],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$_tasbihCurrent',
                        style: const TextStyle(color: Color(0xFFE5C158), fontSize: 52, fontWeight: FontWeight.bold),
                      ),
                      if (_tasbihTarget > 0)
                        Text(
                          'من $_tasbihTarget',
                          style: const TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Text(
                          phrase,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('تصفير الدورة'),
            onPressed: () => setState(() => _tasbihCurrent = 0),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: _statBox('تسبيحات اليوم', '$_tasbihDaily')),
              const SizedBox(width: 10),
              Expanded(child: _statBox('الإجمالي المحفوظ', '$_tasbihTotal')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x55D4AF37)),
      ),
      child: Column(
        children: [
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFFD4AF37))),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontSize: 12.5, color: _subTxt)),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // 3. مواقيت الصلاة واتجاه القبلة
  // ═══════════════════════════════════════════════════════
  Widget _buildPrayerQiblaTab() {
    final now = DateTime.now();
    final (lat, lng, tz, cityName) = _activeCoords();
    final city = PrayerTimesService.findCity(_cityId);
    final times = PrayerTimesService.calculate(
      date: now,
      lat: lat,
      lng: lng,
      tzOffsetHours: tz,
      method: _calcMethod,
      minuteOffsets: _prayerOffsets,
    );
    final next = times.nextPrayer(now);
    final qiblaBearing = PrayerTimesService.calculateQiblaBearing(lat, lng);
    final double? relAngle = _compassHeading != null ? ((qiblaBearing - _compassHeading! + 360) % 360) : null;
    final bool aligned = relAngle != null && (relAngle < 8 || relAngle > 352);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF0B3B2E), Color(0xFF145240)]),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD4AF37), width: 1.4),
            ),
            child: Column(
              children: [
                Text(cityName, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 4),
                Text(
                  'الصلاة القادمة: ${next.$1}',
                  style: const TextStyle(color: Color(0xFFE5C158), fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  '${PrayerTimesService.formatTime12(next.$2)}  •  المتبقي ${PrayerTimesService.formatCountdown(next.$3)}',
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: _card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _openCountryPickerSheet(city.country),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0x55D4AF37)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.public, color: Color(0xFFD4AF37), size: 17),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('الدولة', style: TextStyle(fontSize: 10, color: _subTxt)),
                                      Text(city.country, maxLines: 1, overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _txt)),
                                    ],
                                  ),
                                ),
                                Icon(Icons.arrow_drop_down, color: _subTxt, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _openCityPickerSheet(city.country),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0x55D4AF37)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.location_city, color: Color(0xFFD4AF37), size: 17),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('المحافظة / المدينة', style: TextStyle(fontSize: 10, color: _subTxt)),
                                      Text(city.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _txt)),
                                    ],
                                  ),
                                ),
                                Icon(Icons.arrow_drop_down, color: _subTxt, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        icon: _fetchingGps
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.my_location, size: 16),
                        label: const Text('GPS', style: TextStyle(fontSize: 12)),
                        onPressed: _fetchingGps
                            ? null
                            : () async {
                                setState(() => _fetchingGps = true);
                                final pos = await NativeBridgeService.instance.getCurrentLocation();
                                if (!mounted) return;
                                setState(() => _fetchingGps = false);
                                if (pos != null) {
                                  setState(() {
                                    _useGps = true;
                                    _gpsLat = pos.$1;
                                    _gpsLng = pos.$2;
                                  });
                                  await _storage.savePrayerGps(true, lat: pos.$1, lng: pos.$2);
                                  _syncWidgetSilently();
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('تم تحديد موقعك عبر GPS بدقة ✓')),
                                    );
                                  }
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('لم يتم منح إذن الموقع أو GPS مغلق — تم الإبقاء على المدينة المختارة.')),
                                  );
                                }
                              },
                      ),
                    ],
                  ),
                  const Divider(height: 16),
                  Row(
                    children: [
                      Text('طريقة الحساب:', style: TextStyle(fontSize: 12.5, color: _subTxt)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            dropdownColor: _card,
                            value: _calcMethod,
                            style: TextStyle(color: _txt, fontSize: 12.5),
                            items: PrayerTimesService.methodLabels.entries
                                .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                                .toList(),
                            onChanged: (v) {
                              if (v == null) return;
                              setState(() => _calcMethod = v);
                              _storage.savePrayerMethod(v);
                              _syncWidgetSilently();
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 4),
                    title: Text('ضبط دقيق للمواقيت بالدقائق (±15 دقيقة)', style: TextStyle(fontSize: 12, color: _subTxt, fontWeight: FontWeight.w600)),
                    children: [
                      for (final item in const [
                        ('fajr', 'الفجر'),
                        ('dhuhr', 'الظهر'),
                        ('asr', 'العصر'),
                        ('maghrib', 'المغرب'),
                        ('isha', 'العشاء'),
                      ])
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(item.$2, style: TextStyle(color: _txt, fontSize: 12.5)),
                            Row(
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.remove_circle_outline, size: 19, color: Color(0xFFD4AF37)),
                                  onPressed: () {
                                    final cur = _prayerOffsets[item.$1] ?? 0;
                                    if (cur <= -15) return;
                                    setState(() => _prayerOffsets[item.$1] = cur - 1);
                                    _storage.savePrayerOffsets(_prayerOffsets);
                                    _syncWidgetSilently();
                                  },
                                ),
                                SizedBox(
                                  width: 44,
                                  child: Text(
                                    '${(_prayerOffsets[item.$1] ?? 0) > 0 ? "+" : ""}${_prayerOffsets[item.$1] ?? 0} د',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.add_circle_outline, size: 19, color: Color(0xFFD4AF37)),
                                  onPressed: () {
                                    final cur = _prayerOffsets[item.$1] ?? 0;
                                    if (cur >= 15) return;
                                    setState(() => _prayerOffsets[item.$1] = cur + 1);
                                    _storage.savePrayerOffsets(_prayerOffsets);
                                    _syncWidgetSilently();
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            color: _card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                for (final row in times.orderedList)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      row.$1 == next.$1 ? Icons.notifications_active : Icons.access_time,
                      color: row.$1 == next.$1 ? const Color(0xFFD4AF37) : _subTxt,
                      size: 20,
                    ),
                    title: Text(
                      row.$1,
                      style: TextStyle(
                        color: _txt,
                        fontWeight: row.$1 == next.$1 ? FontWeight.bold : FontWeight.w500,
                      ),
                    ),
                    trailing: Text(
                      PrayerTimesService.formatTime12(row.$2),
                      style: TextStyle(
                        color: row.$1 == next.$1 ? const Color(0xFFD4AF37) : _txt,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: _card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: aligned ? Colors.green : const Color(0x55D4AF37), width: aligned ? 2 : 1),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('اتجاه القبلة الشريفة', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 15)),
                      Text(
                        '${qiblaBearing.toStringAsFixed(1)}° من الشمال',
                        style: const TextStyle(color: Color(0xFFD4AF37), fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: 170,
                    height: 170,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 164,
                          height: 164,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: aligned ? Colors.green : const Color(0xFFD4AF37), width: 3),
                            color: _isDark ? const Color(0xFF10241D) : const Color(0xFFF3EFE4),
                          ),
                        ),
                        Transform.rotate(
                          angle: ((relAngle ?? qiblaBearing) * math.pi) / 180.0,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.navigation,
                                size: 64,
                                color: aligned ? Colors.green : const Color(0xFF0B3B2E),
                              ),
                              const SizedBox(height: 4),
                              const Text('الكعبة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFD4AF37))),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _compassHeading == null
                        ? 'حرّك الهاتف بشكل رقم 8 لمعايرة البوصلة (أو وجّه السهم بزاوية ${qiblaBearing.round()}° من الشمال)'
                        : aligned
                            ? 'أنت متجه نحو القبلة تماماً ✓'
                            : 'أدِر الهاتف حتى يشير السهم للأعلى (الفرق ${(relAngle! > 180 ? 360 - relAngle : relAngle).round()}°)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: aligned ? FontWeight.bold : FontWeight.normal,
                      color: aligned ? Colors.green : _subTxt,
                    ),
                  ),
                  if (_compassHeading != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _compassAccuracy == 'low'
                            ? Colors.amber.withOpacity(0.18)
                            : Colors.green.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _compassAccuracy == 'low'
                            ? '⚠ دقة المغناطيس منخفضة — أبعد الهاتف عن المعادن وحرّكه بشكل 8'
                            : '✓ معايرة البوصلة دقيقة (مصحّحة للشمال الجغرافي الحقيقي)',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _compassAccuracy == 'low' ? Colors.amber.shade800 : Colors.green.shade700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _buildOptionalAdhanCard(times),
        ],
      ),
    );
  }

  Widget _buildOptionalAdhanCard(PrayerDayTimes times) {
    return Card(
      color: _card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0x55D4AF37)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _adhanEnabled ? const Color(0x282E7D32) : const Color(0x22D4AF37),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            _adhanEnabled ? Icons.notifications_active : Icons.notifications_none,
            color: _adhanEnabled ? Colors.green.shade700 : const Color(0xFFD4AF37),
            size: 24,
          ),
        ),
        title: Text(
          'إعدادات الأذان والتنبيهات',
          style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 14.5),
        ),
        subtitle: Text(
          _adhanEnabled
              ? 'الأذان مفعّل • اضغط لتغيير المؤذن أو ضبط التنبيهات'
              : 'الأذان متوقف حالياً • اضغط للتفعيل واختيار المؤذن',
          style: TextStyle(color: _subTxt, fontSize: 11.5),
        ),
        trailing: const Icon(Icons.chevron_left, color: Color(0xFFD4AF37)),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NotificationsHubScreen(
                readingTheme: widget.readingTheme,
                currentPage: _khatmahPage > 0 ? _khatmahPage : 1,
              ),
            ),
          );
          if (mounted) _loadPrefs();
        },
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // 4. التقويم الهجري الأساسي (الشهر الهجري أولاً من 1 إلى 29/30 والميلادي تحته)
  // ═══════════════════════════════════════════════════════

  void _openCountryPickerSheet(String currentCountry) {
    final countries = PrayerTimesService.allCountries();
    final ctrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final q = ctrl.text.trim();
          final list = q.isEmpty ? countries : countries.where((c) => c.contains(q)).toList();
          return Directionality(
            textDirection: TextDirection.rtl,
            child: SafeArea(
              top: false,
              bottom: true,
              child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.72,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Text('اختر الدولة', style: TextStyle(color: _txt, fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: ctrl,
                      style: TextStyle(color: _txt),
                      decoration: InputDecoration(
                        hintText: 'ابحث باسم الدولة...',
                        hintStyle: TextStyle(color: _subTxt),
                        prefixIcon: const Icon(Icons.search, color: Color(0xFFD4AF37)),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        isDense: true,
                      ),
                      onChanged: (_) => setS(() {}),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final country = list[i];
                          final sel = country == currentCountry;
                          final count = PrayerTimesService.citiesForCountry(country).length;
                          return ListTile(
                            dense: true,
                            leading: Icon(sel ? Icons.check_circle : Icons.public,
                                color: sel ? const Color(0xFFD4AF37) : _subTxt, size: 20),
                            title: Text(country, style: TextStyle(color: _txt, fontWeight: sel ? FontWeight.bold : FontWeight.normal)),
                            trailing: Text('$count مدينة', style: TextStyle(color: _subTxt, fontSize: 11.5)),
                            onTap: () {
                              Navigator.pop(ctx);
                              final cities = PrayerTimesService.citiesForCountry(country);
                              if (cities.isNotEmpty) {
                                final autoMethod = PrayerTimesService.defaultMethodForCountry(country);
                                setState(() {
                                  _cityId = cities.first.id;
                                  _calcMethod = autoMethod;
                                  _useGps = false;
                                });
                                _storage.savePrayerCityId(cities.first.id);
                                _storage.savePrayerMethod(autoMethod);
                                _storage.savePrayerGps(false);
                                _syncWidgetSilently();
                                if (cities.length > 1) {
                                  Future.microtask(() {
                                    if (mounted) _openCityPickerSheet(country);
                                  });
                                }
                              }
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _openCityPickerSheet(String country) {
    final cities = PrayerTimesService.citiesForCountry(country);
    final ctrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final q = ctrl.text.trim();
          final list = q.isEmpty ? cities : cities.where((c) => c.name.contains(q)).toList();
          return Directionality(
            textDirection: TextDirection.rtl,
            child: SafeArea(
              top: false,
              bottom: true,
              child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.68,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Text('اختر المحافظة / المدينة — $country', style: TextStyle(color: _txt, fontSize: 15.5, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: ctrl,
                      style: TextStyle(color: _txt),
                      decoration: InputDecoration(
                        hintText: 'ابحث باسم المحافظة أو المدينة...',
                        hintStyle: TextStyle(color: _subTxt),
                        prefixIcon: const Icon(Icons.search, color: Color(0xFFD4AF37)),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        isDense: true,
                      ),
                      onChanged: (_) => setS(() {}),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final c = list[i];
                          final sel = c.id == _cityId;
                          return ListTile(
                            dense: true,
                            leading: Icon(sel ? Icons.check_circle : Icons.location_on_outlined,
                                color: sel ? const Color(0xFFD4AF37) : _subTxt, size: 20),
                            title: Text(c.name, style: TextStyle(color: _txt, fontWeight: sel ? FontWeight.bold : FontWeight.normal)),
                            onTap: () {
                              Navigator.pop(ctx);
                              setState(() {
                                _cityId = c.id;
                                _useGps = false;
                              });
                              _storage.savePrayerCityId(c.id);
                              _storage.savePrayerGps(false);
                              _syncWidgetSilently();
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _shiftHijriMonth(int delta) {
    int m = _viewHijriMonth + delta;
    int y = _viewHijriYear;
    while (m > 12) {
      m -= 12;
      y++;
    }
    while (m < 1) {
      m += 12;
      y--;
    }
    setState(() {
      _viewHijriMonth = m;
      _viewHijriYear = y;
    });
  }

  Widget _buildHijriCalendarTab() {
    final now = DateTime.now();
    final todayHijri = HijriCalendarService.fromGregorian(now, dayOffset: _hijriOffset);
    final monthDays = HijriCalendarService.getHijriMonthDays(
      _viewHijriYear,
      _viewHijriMonth,
      dayOffset: _hijriOffset,
    );
    final leadingBlanks = monthDays.isNotEmpty ? (monthDays.first.gregorian.weekday % 7) : 0;
    String gregSpan = '';
    if (monthDays.isNotEmpty) {
      final firstG = monthDays.first.gregorian;
      final lastG = monthDays.last.gregorian;
      final m1 = HijriCalendarService.gregorianMonths[firstG.month - 1];
      final m2 = HijriCalendarService.gregorianMonths[lastG.month - 1];
      gregSpan = firstG.month == lastG.month
          ? '$m1 ${firstG.year} م'
          : '$m1 – $m2 ${lastG.year} م';
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF0B3B2E), Color(0xFF145240)]),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD4AF37), width: 1.4),
            ),
            child: Column(
              children: [
                Text(
                  '${(now.hour % 12 == 0 ? 12 : now.hour % 12).toString().padLeft(2, "0")}:${now.minute.toString().padLeft(2, "0")}:${now.second.toString().padLeft(2, "0")} ${now.hour >= 12 ? "م" : "ص"}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  todayHijri.formatted,
                  style: const TextStyle(color: Color(0xFFE5C158), fontSize: 21, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  HijriCalendarService.formatGregorian(now),
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                ),
                if (todayHijri.isWhiteDay) ...[
                  const SizedBox(height: 6),
                  const Chip(
                    label: Text('اليوم من الأيام البيض المباركة (يُستحب صيامها)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                    backgroundColor: Color(0xFFE5C158),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Card(
            color: _card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'ضبط رؤية الهلال (${_hijriOffset >= 0 ? "+$_hijriOffset" : "$_hijriOffset"} يوم):',
                      style: TextStyle(color: _txt, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: _hijriOffset > -2
                        ? () {
                            setState(() => _hijriOffset--);
                            _storage.saveHijriDayOffset(_hijriOffset);
                            _syncWidgetSilently();
                          }
                        : null,
                  ),
                  Text('$_hijriOffset', style: TextStyle(color: _txt, fontWeight: FontWeight.bold)),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: _hijriOffset < 2
                        ? () {
                            setState(() => _hijriOffset++);
                            _storage.saveHijriDayOffset(_hijriOffset);
                            _syncWidgetSilently();
                          }
                        : null,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            color: _card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_right),
                        onPressed: () => _shiftHijriMonth(-1),
                      ),
                      Column(
                        children: [
                          Text(
                            '${HijriCalendarService.hijriMonths[_viewHijriMonth - 1]} $_viewHijriYear هـ',
                            style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          if (gregSpan.isNotEmpty)
                            Text(gregSpan, style: TextStyle(color: _subTxt, fontSize: 11.5)),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_left),
                        onPressed: () => _shiftHijriMonth(1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final d in ['أحد', 'إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت'])
                        Expanded(
                          child: Center(
                            child: Text(d, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _subTxt)),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: leadingBlanks + monthDays.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      childAspectRatio: 0.90,
                    ),
                    itemBuilder: (_, idx) {
                      if (idx < leadingBlanks) return const SizedBox.shrink();
                      final entry = monthDays[idx - leadingBlanks];
                      final h = entry.hijri;
                      final g = entry.gregorian;
                      final isToday = g.year == now.year && g.month == now.month && g.day == now.day;

                      return Container(
                        margin: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: isToday
                              ? const Color(0xFF0B3B2E)
                              : h.isWhiteDay
                                  ? const Color(0x28D4AF37)
                                  : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: isToday ? Border.all(color: const Color(0xFFE5C158), width: 1.5) : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '${h.day}',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: isToday ? const Color(0xFFE5C158) : _txt,
                              ),
                            ),
                            Text(
                              '${g.day}/${g.month}',
                              style: TextStyle(
                                fontSize: 9,
                                color: isToday ? Colors.white70 : _subTxt,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(width: 12, height: 12, decoration: BoxDecoration(color: const Color(0x28D4AF37), borderRadius: BorderRadius.circular(3))),
                      const SizedBox(width: 6),
                      Text('الأيام البيض (13 - 14 - 15 هجري)', style: TextStyle(fontSize: 11.5, color: _subTxt)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            color: _card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                  child: Text('أبرز المناسبات الإسلامية', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 14)),
                ),
                for (final occ in HijriCalendarService.occasions)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.star_outline, color: Color(0xFFD4AF37), size: 18),
                    title: Text(occ.title, style: TextStyle(color: _txt, fontSize: 13)),
                    trailing: Text(
                      '${occ.day} ${HijriCalendarService.hijriMonths[occ.month - 1]}',
                      style: const TextStyle(color: Color(0xFFD4AF37), fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // 5. إعدادات ودجت الشاشة الرئيسية وشاشة القفل (شفاف ومضغوط ومتكيف)
  // ═══════════════════════════════════════════════════════
  Widget _buildWidgetSettingsTab() {
    final now = DateTime.now();
    final hijri = HijriCalendarService.fromGregorian(now, dayOffset: _hijriOffset);
    final (lat, lng, tz, _) = _activeCoords();
    final times = PrayerTimesService.calculate(date: now, lat: lat, lng: lng, tzOffsetHours: tz, method: _calcMethod, minuteOffsets: _prayerOffsets);
    final next = times.nextPrayer(now);
    final sampleAyah = kWidgetAyahs[now.hour % kWidgetAyahs.length];

    final bool previewDarkText = _wTheme == 'transparent_dark' || (_wTheme == 'auto' && !_isDark);
    final bool previewEmerald = _wTheme == 'emerald';
    final Color prevPrimary = previewEmerald ? Colors.white : (previewDarkText ? const Color(0xFF141A17) : Colors.white);
    final Color prevAccent = previewEmerald
        ? const Color(0xFFE5C158)
        : (previewDarkText ? const Color(0xFF0B3B2E) : const Color(0xFFE5C158));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // معاينة حيّة للودجت (تُظهر الشفافية على خلفية فاتحة أو داكنة)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              gradient: previewEmerald
                  ? const LinearGradient(colors: [Color(0xFF0B3B2E), Color(0xFF07281F)])
                  : previewDarkText
                      ? const LinearGradient(colors: [Color(0xFFEBE7DD), Color(0xFFDFD8C8)])
                      : const LinearGradient(colors: [Color(0xFF1E2B26), Color(0xFF121B18)]),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: previewEmerald ? const Color(0xFFD4AF37) : prevAccent.withOpacity(0.35),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_wShowClock) ...[
                  Text(
                    PrayerTimesService.formatTime12(now),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: prevPrimary, fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                ],
                if (_wShowDate) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(hijri.formatted, style: TextStyle(color: prevAccent, fontWeight: FontWeight.bold, fontSize: 13.5)),
                      Text(HijriCalendarService.formatGregorian(now), style: TextStyle(color: prevPrimary.withOpacity(0.75), fontSize: 11)),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                if (_wShowAyah) ...[
                  Text(
                    sampleAyah.text,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: prevPrimary, fontSize: 14.5, height: 1.55, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '— ${sampleAyah.ref}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: prevAccent, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                ],
                if (_wShowPrayers)
                  Text(
                    'الصلاة القادمة: ${next.$1} (${PrayerTimesService.formatTime12(next.$2)})',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: prevAccent, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: _card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('مظهر الودجت ولون الخط (مواءمة الخلفية):', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13.5)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final opt in [
                        ('auto', 'شفاف تلقائي حسب النظام'),
                        ('transparent_dark', 'شفاف (خط أسود للخلفية البيضاء)'),
                        ('transparent_light', 'شفاف (خط أبيض للخلفية الداكنة)'),
                        ('emerald', 'زمردي بإطار ذهبي'),
                      ])
                        ChoiceChip(
                          label: Text(opt.$2, style: const TextStyle(fontSize: 11.5)),
                          selected: _wTheme == opt.$1,
                          selectedColor: const Color(0xFFE5C158),
                          onSelected: (_) {
                            setState(() => _wTheme = opt.$1);
                            _storage.saveWidgetTheme(opt.$1);
                            _syncWidgetSilently();
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            color: _card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                SwitchListTile(
                  activeColor: const Color(0xFF0B3B2E),
                  title: Text('إظهار الآية القرآنية المتجددة', style: TextStyle(color: _txt, fontWeight: FontWeight.w600)),
                  value: _wShowAyah,
                  onChanged: (v) {
                    setState(() => _wShowAyah = v);
                    _storage.saveWidgetShowAyah(v);
                    _syncWidgetSilently();
                  },
                ),
                SwitchListTile(
                  activeColor: const Color(0xFF0B3B2E),
                  title: Text('إظهار الساعة الرقمية (مرتبطة بتوقيت الهاتف)', style: TextStyle(color: _txt, fontWeight: FontWeight.w600)),
                  subtitle: Text('تتحدث تلقائياً بدون استهلاك بطارية — يمكنك إخفاؤها لشاشة القفل', style: TextStyle(color: _subTxt, fontSize: 11.5)),
                  value: _wShowClock,
                  onChanged: (v) {
                    setState(() => _wShowClock = v);
                    _storage.saveWidgetShowClock(v);
                    _syncWidgetSilently();
                  },
                ),
                SwitchListTile(
                  activeColor: const Color(0xFF0B3B2E),
                  title: Text('إظهار التاريخ الهجري والميلادي', style: TextStyle(color: _txt, fontWeight: FontWeight.w600)),
                  value: _wShowDate,
                  onChanged: (v) {
                    setState(() => _wShowDate = v);
                    _storage.saveWidgetShowDate(v);
                    _syncWidgetSilently();
                  },
                ),
                SwitchListTile(
                  activeColor: const Color(0xFF0B3B2E),
                  title: Text('إظهار الصلاة القادمة', style: TextStyle(color: _txt, fontWeight: FontWeight.w600)),
                  value: _wShowPrayers,
                  onChanged: (v) {
                    setState(() => _wShowPrayers = v);
                    _storage.saveWidgetShowPrayers(v);
                    _syncWidgetSilently();
                  },
                ),
                SwitchListTile(
                  activeColor: const Color(0xFF0B3B2E),
                  title: Text('إظهار عدّاد الإفطار والسحور (رمضان فقط)', style: TextStyle(color: _txt, fontWeight: FontWeight.w600)),
                  subtitle: Text('خيار اختياري يظهر تلقائياً خلال شهر رمضان ويختفي تلقائياً بعد العيد', style: TextStyle(color: _subTxt, fontSize: 11.5)),
                  value: _wShowRamadanCountdown,
                  onChanged: (v) {
                    setState(() => _wShowRamadanCountdown = v);
                    _storage.saveWidgetShowRamadanCountdown(v);
                    _syncWidgetSilently();
                  },
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('مدة تجديد الآية في الودجت:', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13.5)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final opt in [(1, 'كل ساعة'), (3, 'كل 3 ساعات'), (24, 'يومياً')])
                            ChoiceChip(
                              label: Text(opt.$2),
                              selected: _wIntervalHours == opt.$1,
                              selectedColor: const Color(0xFFE5C158),
                              onSelected: (_) {
                                setState(() => _wIntervalHours = opt.$1);
                                _storage.saveWidgetIntervalHours(opt.$1);
                                _syncWidgetSilently();
                              },
                            ),
                        ],
                      ),
                    ],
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
                backgroundColor: const Color(0xFF0B3B2E),
                foregroundColor: const Color(0xFFE5C158),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              icon: const Icon(Icons.refresh),
              label: const Text('تحديث الودجت الآن وتبديل الآية', style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: () async {
                await _syncWidgetSilently(forceNextAyah: true);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم تحديث ودجت الشاشة بنجاح ✓')),
                  );
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0x18D4AF37),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x66D4AF37)),
            ),
            child: Text(
              'لإضافة الودجت إلى الشاشة الرئيسية (أو شاشة القفل في الأجهزة الداعمة): اضغط مطوّلاً على مساحة فارغة ← اختر «الأدوات المصغّرة (Widgets)» ← ابحث عن «مصحف العابد» واسحبه للشاشة.',
              style: TextStyle(color: _txt, fontSize: 12.5, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // 6. الأربعون النووية (42 حديثاً كاملاً بالتشكيل دون إنترنت)
  // ═══════════════════════════════════════════════════════
  Widget _buildQuranStoriesTab() {
    final filtered = kQuranStories.where((s) {
      if (_storyFilter == 'all') return true;
      return s.category == _storyFilter;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF0B3B2E), Color(0xFF145240)]),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFD4AF37), width: 1.1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'قصص الأنبياء وقصص من القرآن الكريم',
                  style: TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 14.5),
                ),
                const SizedBox(height: 4),
                const Text(
                  'مقتصرة على ما ورد صريحاً في القرآن الكريم والصحيح الثابت مع توثيق المصدر أسفل كل قصة.',
                  style: TextStyle(color: Colors.white70, fontSize: 11.5),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final opt in [('all', 'الكل (${kQuranStories.length})'), ('prophets', 'الأنبياء'), ('quran', 'قصص القرآن')])
                      ChoiceChip(
                        label: Text(opt.$2, style: const TextStyle(fontSize: 12)),
                        selected: _storyFilter == opt.$1,
                        selectedColor: const Color(0xFFD4AF37),
                        labelStyle: TextStyle(
                          color: _storyFilter == opt.$1 ? const Color(0xFF07261E) : Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                        backgroundColor: const Color(0xFF174538),
                        onSelected: (_) => setState(() => _storyFilter = opt.$1),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 18),
            itemCount: filtered.length,
            itemBuilder: (_, idx) {
              final s = filtered[idx];
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0x44D4AF37)),
                ),
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    initiallyExpanded: idx == 0,
                    tilePadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
                    childrenPadding: const EdgeInsets.fromLTRB(13, 0, 13, 13),
                    iconColor: const Color(0xFFD4AF37),
                    collapsedIconColor: const Color(0xFFD4AF37),
                    leading: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: s.category == 'prophets' ? const Color(0xFF1B5E48) : const Color(0xFF4A3D17),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        s.category == 'prophets' ? 'نبي' : 'قرآن',
                        style: const TextStyle(color: Color(0xFFE5C158), fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                    title: Text(
                      s.title,
                      style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 14.5),
                    ),
                    subtitle: Text(
                      s.source,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: _subTxt, fontSize: 11),
                    ),
                    children: [
                      const Divider(height: 12),
                      SelectableText(
                        s.summary,
                        textAlign: TextAlign.justify,
                        style: TextStyle(color: _txt, fontSize: 14, height: 1.85),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _isDark ? const Color(0xFF103025) : const Color(0xFFF4EFE0),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'العِبرة: ${s.lesson}',
                          style: TextStyle(
                            color: _isDark ? const Color(0xFFE5C158) : const Color(0xFF0B3B2E),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.55,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'المصدر والمرجع: ${s.source}',
                          style: TextStyle(color: _subTxt, fontSize: 11.5, height: 1.45),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFD4AF37),
                            side: const BorderSide(color: Color(0x88D4AF37)),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          ),
                          onPressed: () => Navigator.pop(context, s.startPage),
                          icon: const Icon(Icons.menu_book_outlined, size: 17),
                          label: Text('اقرأ الآيات في المصحف (ص ${s.startPage})', style: const TextStyle(fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  String _stripDiacritics(String s) {
    return s
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED]'), '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي');
  }

  Widget _buildNawawi40Tab() {
    final qNorm = _stripDiacritics(_nawawiQuery.trim());
    final filtered = kNawawi40Hadiths.where((h) {
      final done = _nawawiDone.contains(h.number);
      if (_nawawiFilter == 1 && done) return false;
      if (_nawawiFilter == 2 && !done) return false;
      if (qNorm.isEmpty) return true;
      return _stripDiacritics(h.title).contains(qNorm) ||
          _stripDiacritics(h.arabic).contains(qNorm) ||
          '${h.number}'.contains(qNorm);
    }).toList();

    final doneCount = _nawawiDone.length;
    final total = kNawawi40Hadiths.length;

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF0B3B2E), Color(0xFF145240)]),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFD4AF37), width: 1.2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'متن الأربعين النووية الكامل',
                    style: TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 14.5),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$doneCount / $total',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      if (doneCount > 0) ...[
                        const SizedBox(width: 8),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (dCtx) => Directionality(
                                textDirection: TextDirection.rtl,
                                child: AlertDialog(
                                  backgroundColor: const Color(0xFF0E2F25),
                                  title: const Text('تصفير القراءة والحفظ', style: TextStyle(color: Color(0xFFE5C158), fontSize: 16)),
                                  content: const Text(
                                    'هل تريد تصفير جميع علامات القراءة والحفظ في الأربعين النووية؟',
                                    style: TextStyle(color: Colors.white, fontSize: 14),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(dCtx, false),
                                      child: const Text('إلغاء', style: TextStyle(color: Colors.white70)),
                                    ),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD4AF37), foregroundColor: const Color(0xFF07261E)),
                                      onPressed: () => Navigator.pop(dCtx, true),
                                      child: const Text('تصفير', style: TextStyle(fontWeight: FontWeight.bold)),
                                    ),
                                  ],
                                ),
                              ),
                            );
                            if (ok == true) {
                              setState(() => _nawawiDone.clear());
                              await _storage.saveNawawiDoneIds(_nawawiDone);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white12,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0x66E5C158)),
                            ),
                            child: const Text('تصفير', style: TextStyle(color: Color(0xFFE5C158), fontSize: 11.5, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: total > 0 ? (doneCount / total).clamp(0.0, 1.0) : 0.0,
                  minHeight: 6,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation(Color(0xFFE5C158)),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: TextField(
            style: TextStyle(color: _txt, fontSize: 13.5),
            decoration: InputDecoration(
              hintText: 'ابحث في الأربعين النووية (مثال: النيات، الغضب، الإحسان...)',
              hintStyle: TextStyle(color: _subTxt, fontSize: 12.5),
              prefixIcon: const Icon(Icons.search, color: Color(0xFFD4AF37), size: 20),
              isDense: true,
              filled: true,
              fillColor: _card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onChanged: (v) => setState(() => _nawawiQuery = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: Row(
            children: [
              for (final opt in const [(0, 'الكل (42)'), (1, 'غير مكتمل'), (2, 'تمت قراءته')]) ...[
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(opt.$2, style: const TextStyle(fontSize: 11.5)),
                  selected: _nawawiFilter == opt.$1,
                  selectedColor: const Color(0xFFE5C158),
                  onSelected: (_) => setState(() => _nawawiFilter = opt.$1),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text('لا توجد أحاديث مطابقة للبحث', style: TextStyle(color: _subTxt, fontSize: 13.5)),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 36),
                  itemCount: filtered.length,
                  itemBuilder: (_, idx) {
                    final h = filtered[idx];
                    final done = _nawawiDone.contains(h.number);
                    return Card(
                      color: done ? (_isDark ? const Color(0xFF143127) : const Color(0xFFE8F5EE)) : _card,
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: done ? const Color(0xFF2E7D32) : const Color(0x55D4AF37),
                          width: done ? 1.5 : 1.0,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 15,
                                  backgroundColor: const Color(0xFF0B3B2E),
                                  child: Text(
                                    '${h.number}',
                                    style: const TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'الحديث ${h.number}: ${h.title}',
                                    style: TextStyle(
                                      color: _isDark ? const Color(0xFFE5C158) : const Color(0xFF0B3B2E),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'نسخ الحديث',
                                  icon: Icon(Icons.copy, size: 18, color: _subTxt),
                                  onPressed: () {
                                    Clipboard.setData(ClipboardData(
                                      text: 'الحديث ${h.number} من الأربعين النووية (${h.title}):\n${h.arabic}',
                                    ));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('تم نسخ الحديث بنجاح ✓'), duration: Duration(seconds: 2)),
                                    );
                                  },
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'مشاركة الحديث',
                                  icon: Icon(Icons.share_outlined, size: 18, color: _subTxt),
                                  onPressed: () {
                                    Share.share('الحديث ${h.number} من الأربعين النووية (${h.title}):\n${h.arabic}\n\n— من تطبيق مصحف العابد (إتقان للتقنية)');
                                  },
                                ),
                              ],
                            ),
                            const Divider(height: 14),
                            SelectableText(
                              h.arabic,
                              style: TextStyle(
                                fontSize: 16,
                                height: 1.85,
                                color: _txt,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: done ? Colors.white : const Color(0xFF0B3B2E),
                                  backgroundColor: done ? const Color(0xFF2E7D32) : const Color(0x18D4AF37),
                                  side: BorderSide(color: done ? const Color(0xFF2E7D32) : const Color(0x88D4AF37)),
                                  visualDensity: VisualDensity.compact,
                                ),
                                icon: Icon(done ? Icons.check_circle : Icons.check_circle_outline, size: 16),
                                label: Text(done ? 'تمت القراءة / الحفظ ✓' : 'تحديد كمقروء / محفوظ', style: const TextStyle(fontSize: 12)),
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    if (done) {
                                      _nawawiDone.remove(h.number);
                                    } else {
                                      _nawawiDone.add(h.number);
                                    }
                                  });
                                  _storage.saveNawawiDoneIds(_nawawiDone);
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
