import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/adhkar_data.dart';
import '../services/hijri_calendar_service.dart';
import '../services/native_bridge_service.dart';
import '../services/prayer_times_service.dart';
import '../services/storage_service.dart';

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

  // تنبيهات الأذان الاختيارية (مغلقة افتراضياً)
  bool _adhanEnabled = false;
  int _adhanDurationSec = 15; // 5, 15, 30, 0 (full)
  String _adhanMuezzinId = 'makkah';
  String _adhanPrayersMask = '11111';
  bool _downloadingAdhan = false;
  double _adhanVolume = 0.85;
  bool _adhanVibrate = true;
  bool _adhanFadeIn = false;
  Map<String, int> _prayerOffsets = {'fajr': 0, 'dhuhr': 0, 'asr': 0, 'maghrib': 0, 'isha': 0};
  final AudioPlayer _adhanPreviewPlayer = AudioPlayer();
  String _previewingMuezzinId = '';
  final Map<String, bool> _downloadedMuezzins = {};
  final Set<String> _downloadingMuezzins = {};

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
  bool _wShowPrayers = true;
  int _wIntervalHours = 1;
  String _wTheme = 'auto'; // auto, transparent_dark, transparent_light, emerald

  @override
  void initState() {
    super.initState();
    final initH = HijriCalendarService.fromGregorian(DateTime.now(), dayOffset: 0);
    _viewHijriYear = initH.year;
    _viewHijriMonth = initH.month;
    _tabCtrl = TabController(length: 5, vsync: this, initialIndex: widget.initialTab.clamp(0, 4));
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
    final adhanEn = await _storage.getAdhanEnabled();
    final adhanDur = await _storage.getAdhanDurationSec();
    final adhanM = await _storage.getAdhanMuezzinId();
    final adhanMask = await _storage.getAdhanPrayersMask();
    final kTrack = await _storage.getKhatmahTrackerEnabled();
    final aVol = await _storage.getAdhanVolume();
    final aVib = await _storage.getAdhanVibrate();
    final aFade = await _storage.getAdhanFadeIn();
    final pOff = await _storage.getPrayerOffsets();
    final kStats = await _storage.getReadingStreakStats();
    final kPage = await _storage.getKhatmahPage();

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
      _wShowPrayers = wP;
      _wIntervalHours = wI;
      _wTheme = wT;
      _adhanEnabled = adhanEn;
      _adhanDurationSec = adhanDur;
      _adhanMuezzinId = adhanM;
      _adhanPrayersMask = adhanMask.length == 5 ? adhanMask : '11111';
      _khatmahTrackerEnabled = kTrack;
      _adhanVolume = aVol;
      _adhanVibrate = aVib;
      _adhanFadeIn = aFade;
      _prayerOffsets = pOff;
      _streakDays = kStats['streak'] ?? 0;
      _todayPages = kStats['todayPages'] ?? 0;
      _khatmahPage = kPage;
    });
    if (_tabCtrl.index == 2) _startCompass();
    _syncWidgetSilently();
    _refreshDownloadedMuezzins();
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
      showPrayers: _wShowPrayers,
      intervalHours: _wIntervalHours,
      widgetTheme: _wTheme,
      hijriDate: hijri.formatted,
      gregorianDate: HijriCalendarService.formatGregorian(now),
      nextPrayerName: next.$1,
      nextPrayerTime: PrayerTimesService.formatTime12(next.$2),
      prayersSummary: summary,
      cityName: name,
      ayahTexts: kWidgetAyahs.map((e) => e.text).toList(),
      ayahRefs: kWidgetAyahs.map((e) => e.ref).toList(),
      forceNextAyah: forceNextAyah,
    );
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _stopCompass();
    _tabCtrl.removeListener(_onTabChanged);
    _adhanPreviewPlayer.dispose();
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
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
          title: const Text('الزاد اليومي', style: TextStyle(fontWeight: FontWeight.bold)),
          bottom: TabBar(
            controller: _tabCtrl,
            isScrollable: true,
            indicatorColor: const Color(0xFFE5C158),
            labelColor: const Color(0xFFE5C158),
            unselectedLabelColor: Colors.white70,
            tabs: const [
              Tab(icon: Icon(Icons.menu_book_outlined, size: 18), text: 'حصن المسلم'),
              Tab(icon: Icon(Icons.touch_app_outlined, size: 18), text: 'المسبحة'),
              Tab(icon: Icon(Icons.explore_outlined, size: 18), text: 'الصلاة والقبلة'),
              Tab(icon: Icon(Icons.calendar_month_outlined, size: 18), text: 'التقويم الهجري'),
              Tab(icon: Icon(Icons.widgets_outlined, size: 18), text: 'ودجت الشاشة'),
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

  Future<String> _ensureMuezzinAudioFile(String muezzinId) async {
    if (kIsWeb) return '';
    if (muezzinId == 'default') return '';
    final m = kAdhanMuezzins.firstWhere((e) => e['id'] == muezzinId, orElse: () => kAdhanMuezzins.first);
    final url = m['url'] ?? '';
    if (url.isEmpty) return '';
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/adhan_$muezzinId.mp3');
      if (await f.exists() && await f.length() > 2048) return f.path;
      setState(() => _downloadingAdhan = true);
      final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 25));
      if (resp.statusCode == 200 && resp.bodyBytes.length > 2048) {
        await f.writeAsBytes(resp.bodyBytes, flush: true);
        return f.path;
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _downloadingAdhan = false);
    }
    return '';
  }

  Future<void> _applyAdhanSchedule(PrayerDayTimes times) async {
    await _storage.saveAdhanEnabled(_adhanEnabled);
    await _storage.saveAdhanDurationSec(_adhanDurationSec);
    await _storage.saveAdhanMuezzinId(_adhanMuezzinId);
    await _storage.saveAdhanPrayersMask(_adhanPrayersMask);
    final audioPath = _adhanEnabled ? await _ensureMuezzinAudioFile(_adhanMuezzinId) : '';
    final mask = _adhanPrayersMask.padRight(5, '1');
    final list = [
      {'name': 'الفجر', 'hour': times.fajr.hour, 'minute': times.fajr.minute, 'enabled': mask[0] == '1'},
      {'name': 'الظهر', 'hour': times.dhuhr.hour, 'minute': times.dhuhr.minute, 'enabled': mask[1] == '1'},
      {'name': 'العصر', 'hour': times.asr.hour, 'minute': times.asr.minute, 'enabled': mask[2] == '1'},
      {'name': 'المغرب', 'hour': times.maghrib.hour, 'minute': times.maghrib.minute, 'enabled': mask[3] == '1'},
      {'name': 'العشاء', 'hour': times.isha.hour, 'minute': times.isha.minute, 'enabled': mask[4] == '1'},
    ];
    await _storage.saveAdhanVolume(_adhanVolume);
    await _storage.saveAdhanVibrate(_adhanVibrate);
    await _storage.saveAdhanFadeIn(_adhanFadeIn);
    await NativeBridgeService.instance.scheduleAdhanAlarms(
      enabled: _adhanEnabled,
      prayers: list,
      durationSec: _adhanDurationSec,
      audioPath: audioPath,
      volume: _adhanVolume,
      vibrate: _adhanVibrate,
      fadeIn: _adhanFadeIn,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_adhanEnabled ? 'تم تفعيل تنبيهات الأذان بنجاح ✓' : 'تم إيقاف تنبيهات الأذان'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Widget _buildOptionalAdhanCard(PrayerDayTimes times) {
    const pNames = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
    final mask = _adhanPrayersMask.padRight(5, '1');
    return Card(
      color: _card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0x55D4AF37)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: const Color(0xFFD4AF37),
              title: Text('تنبيهات الأذان (اختياري)', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 14.5)),
              subtitle: Text('مغلق افتراضياً — مع اختيار المؤذن ومدة الأذان وزر الإيقاف المباشر', style: TextStyle(color: _subTxt, fontSize: 11.5)),
              value: _adhanEnabled,
              onChanged: (v) async {
                setState(() => _adhanEnabled = v);
                await _applyAdhanSchedule(times);
              },
            ),
            if (_adhanEnabled) ...[
              const Divider(height: 16),
              Text('الصلوات المفعّلة:', style: TextStyle(color: _subTxt, fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: List.generate(5, (i) {
                  final on = mask[i] == '1';
                  return FilterChip(
                    label: Text(pNames[i], style: const TextStyle(fontSize: 12)),
                    selected: on,
                    selectedColor: const Color(0xFF0B3B2E),
                    labelStyle: TextStyle(color: on ? const Color(0xFFE5C158) : _txt),
                    onSelected: (v) {
                      final chars = mask.split('');
                      chars[i] = v ? '1' : '0';
                      setState(() => _adhanPrayersMask = chars.join());
                    },
                  );
                }),
              ),
              const SizedBox(height: 10),
              Text('صوت المؤذن (${kAdhanMuezzins.length - 1} مؤذناً متاحاً للمعاينة والتنزيل):', style: TextStyle(color: _subTxt, fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Builder(builder: (_) {
                final activeM = kAdhanMuezzins.firstWhere(
                  (m) => m['id'] == _adhanMuezzinId,
                  orElse: () => kAdhanMuezzins.first,
                );
                final activeId = activeM['id'] ?? 'default';
                final isSaved = activeId == 'default' || _downloadedMuezzins[activeId] == true;
                final isPreviewing = _previewingMuezzinId == activeId && activeId != 'default';
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0x66D4AF37)),
                    color: _isNight ? const Color(0xFF15251F) : const Color(0xFFFAF6EB),
                  ),
                  child: Row(
                    children: [
                      if (activeId != 'default')
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                          tooltip: isPreviewing ? 'إيقاف المعاينة' : 'استماع لصوت المؤذن',
                          icon: Icon(
                            isPreviewing ? Icons.stop_circle : Icons.play_circle_fill,
                            color: isPreviewing ? Colors.redAccent : const Color(0xFF0B3B2E),
                            size: 28,
                          ),
                          onPressed: () {
                            if (isPreviewing) {
                              _stopMuezzinPreview();
                            } else {
                              _previewMuezzinVoice(activeId);
                            }
                          },
                        )
                      else
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(Icons.notifications_none, color: Color(0xFFD4AF37), size: 22),
                        ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(activeM['name'] ?? '', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13)),
                            const SizedBox(height: 2),
                            Text(
                              activeId == 'default'
                                  ? 'مدمج في التطبيق ✓'
                                  : (kIsWeb
                                      ? 'معاينة فورية عبر المتصفح'
                                      : (isSaved ? 'محفوظ على الجهاز (يعمل دون نت) ✓' : 'غير منزّل — اضغط إدارة المؤذنين للتنزيل')),
                              style: TextStyle(fontSize: 11, color: isSaved ? Colors.green.shade700 : _subTxt),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF0B3B2E),
                          backgroundColor: const Color(0x33D4AF37),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: _openMuezzinPickerSheet,
                        icon: const Icon(Icons.library_music_outlined, size: 16),
                        label: const Text('تغيير / تنزيل', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                );
              }),
              if (_previewingMuezzinId.isNotEmpty) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.volume_up, size: 16, color: Color(0xFFD4AF37)),
                    const SizedBox(width: 6),
                    Expanded(child: Text('جاري معاينة صوت المؤذن…', style: TextStyle(color: _subTxt, fontSize: 11.5))),
                    TextButton.icon(
                      onPressed: _stopMuezzinPreview,
                      icon: const Icon(Icons.stop_circle_outlined, size: 16, color: Colors.redAccent),
                      label: const Text('إيقاف المعاينة', style: TextStyle(fontSize: 11.5, color: Colors.redAccent)),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.volume_up_outlined, size: 17, color: Color(0xFFD4AF37)),
                  const SizedBox(width: 6),
                  Text('صوت الأذان (${(_adhanVolume * 100).round()}%)', style: TextStyle(color: _subTxt, fontSize: 12, fontWeight: FontWeight.bold)),
                ],
              ),
              Slider(
                value: _adhanVolume,
                min: 0.0,
                max: 1.0,
                divisions: 10,
                activeColor: const Color(0xFFD4AF37),
                onChanged: (v) {
                  setState(() => _adhanVolume = v);
                  _adhanPreviewPlayer.setVolume(v);
                },
              ),
              const SizedBox(height: 2),
              Text('طريقة بداية صوت الأذان:', style: TextStyle(color: _subTxt, fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('مباشر (فوري)', style: TextStyle(fontSize: 11.5)),
                    selected: !_adhanFadeIn,
                    selectedColor: const Color(0xFF0B3B2E),
                    labelStyle: TextStyle(color: !_adhanFadeIn ? const Color(0xFFE5C158) : _txt),
                    onSelected: (_) => setState(() => _adhanFadeIn = false),
                  ),
                  ChoiceChip(
                    label: const Text('تدريجي هادئ (لعدم الإزعاج)', style: TextStyle(fontSize: 11.5)),
                    selected: _adhanFadeIn,
                    selectedColor: const Color(0xFF0B3B2E),
                    labelStyle: TextStyle(color: _adhanFadeIn ? const Color(0xFFE5C158) : _txt),
                    onSelected: (_) => setState(() => _adhanFadeIn = true),
                  ),
                ],
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                activeColor: const Color(0xFFD4AF37),
                title: Text('الاهتزاز مع الأذان', style: TextStyle(color: _txt, fontSize: 12.5)),
                value: _adhanVibrate,
                onChanged: (v) => setState(() => _adhanVibrate = v),
              ),
              const SizedBox(height: 6),
              Text('مدة تشغيل الأذان:', style: TextStyle(color: _subTxt, fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: const [
                  (5, '5 ثوانٍ (تكبير)'),
                  (15, '15 ثانية'),
                  (30, '30 ثانية'),
                  (0, 'الأذان كاملاً'),
                ].map((opt) {
                  final sel = _adhanDurationSec == opt.$1;
                  return ChoiceChip(
                    label: Text(opt.$2, style: const TextStyle(fontSize: 11.5)),
                    selected: sel,
                    selectedColor: const Color(0xFF0B3B2E),
                    labelStyle: TextStyle(color: sel ? const Color(0xFFE5C158) : _txt),
                    onSelected: (_) => setState(() => _adhanDurationSec = opt.$1),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0B3B2E),
                        foregroundColor: const Color(0xFFE5C158),
                      ),
                      onPressed: _downloadingAdhan ? null : () => _applyAdhanSchedule(times),
                      icon: _downloadingAdhan
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFE5C158)))
                          : const Icon(Icons.notifications_active, size: 18),
                      label: Text(_downloadingAdhan ? 'جاري تحميل الصوت…' : 'حفظ وتفعيل الأذان'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () {
                      _stopMuezzinPreview();
                      NativeBridgeService.instance.stopAdhanNow();
                    },
                    child: const Text('إيقاف'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'ملاحظة: لأعلى دقة على هواتف سامسونج، يُنصح بضبط بطارية التطبيق على «غير مقيّد»؛ ويمكنك اختيار ومعاينة وتنزيل أي مؤذن مباشرة من زر «تغيير / تنزيل» أعلاه.',
                style: TextStyle(color: _subTxt, fontSize: 10.5, height: 1.4),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // 4. التقويم الهجري الأساسي (الشهر الهجري أولاً من 1 إلى 29/30 والميلادي تحته)
  // ═══════════════════════════════════════════════════════

  Future<void> _stopMuezzinPreview() async {
    try {
      await _adhanPreviewPlayer.stop();
    } catch (_) {}
    if (mounted) setState(() => _previewingMuezzinId = '');
  }

  Future<void> _previewMuezzinVoice(String muezzinId) async {
    await _stopMuezzinPreview();
    if (muezzinId == 'default') return;
    final m = kAdhanMuezzins.firstWhere((e) => e['id'] == muezzinId, orElse: () => kAdhanMuezzins.first);
    final url = m['url'] ?? '';
    if (url.isEmpty) return;
    try {
      setState(() => _previewingMuezzinId = muezzinId);
      await _adhanPreviewPlayer.setVolume(_adhanVolume);
      if (!kIsWeb) {
        final dir = await getApplicationDocumentsDirectory();
        final f = File('${dir.path}/adhan_$muezzinId.mp3');
        if (await f.exists() && await f.length() > 2048) {
          await _adhanPreviewPlayer.play(DeviceFileSource(f.path));
          return;
        }
      }
      await _adhanPreviewPlayer.play(UrlSource(url));
    } catch (_) {
      if (mounted) setState(() => _previewingMuezzinId = '');
    }
  }

  Future<void> _refreshDownloadedMuezzins() async {
    if (kIsWeb) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final map = <String, bool>{};
      for (final m in kAdhanMuezzins) {
        final id = m['id'] ?? '';
        if (id.isEmpty || id == 'default') continue;
        final f = File('${dir.path}/adhan_$id.mp3');
        map[id] = await f.exists() && (await f.length()) > 2048;
      }
      if (mounted) {
        setState(() {
          _downloadedMuezzins
            ..clear()
            ..addAll(map);
        });
      }
    } catch (_) {}
  }

  Future<void> _downloadMuezzinVoice(Map<String, String> m, void Function(VoidCallback) sheetSetState) async {
    if (kIsWeb) return;
    final id = m['id'] ?? '';
    final url = m['url'] ?? '';
    if (id.isEmpty || url.isEmpty) return;
    setState(() => _downloadingMuezzins.add(id));
    sheetSetState(() {});
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/adhan_$id.mp3');
      final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 25));
      if (res.statusCode == 200 && res.bodyBytes.length > 2048) {
        await f.writeAsBytes(res.bodyBytes, flush: true);
        if (mounted) {
          setState(() => _downloadedMuezzins[id] = true);
          sheetSetState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تم تنزيل صوت «${m['name']}» بنجاح ✓')),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تنزيل صوت المؤذن حالياً، تأكد من اتصال الإنترنت')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تنزيل صوت المؤذن حالياً، تأكد من اتصال الإنترنت')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _downloadingMuezzins.remove(id));
        sheetSetState(() {});
      }
    }
  }

  Future<void> _deleteMuezzinVoice(Map<String, String> m, void Function(VoidCallback) sheetSetState) async {
    if (kIsWeb) return;
    final id = m['id'] ?? '';
    if (id.isEmpty) return;
    if (_previewingMuezzinId == id) await _stopMuezzinPreview();
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/adhan_$id.mp3');
      if (await f.exists()) await f.delete();
      if (mounted) {
        setState(() => _downloadedMuezzins[id] = false);
        sheetSetState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم حذف صوت «${m['name']}» من الجهاز')),
        );
      }
    } catch (_) {}
  }

  void _openMuezzinPickerSheet() {
    _refreshDownloadedMuezzins();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.78,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.mosque_outlined, color: Color(0xFFD4AF37), size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'اختيار وتنزيل صوت المؤذن (${kAdhanMuezzins.length - 1} صوتاً)',
                          style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                      if (_previewingMuezzinId.isNotEmpty)
                        TextButton.icon(
                          onPressed: () async {
                            await _stopMuezzinPreview();
                            setS(() {});
                          },
                          icon: const Icon(Icons.stop_circle_outlined, size: 16, color: Colors.redAccent),
                          label: const Text('إيقاف', style: TextStyle(fontSize: 12, color: Colors.redAccent)),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'اضغط على زر التشغيل للاستماع الفوري، أو زر التنزيل لحفظه على جهازك للعمل دون إنترنت، ثم اختر المؤذن المفضل.',
                    style: TextStyle(color: _subTxt, fontSize: 11.5),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    itemCount: kAdhanMuezzins.length,
                    itemBuilder: (_, i) {
                      final m = kAdhanMuezzins[i];
                      final id = m['id'] ?? '';
                      final name = m['name'] ?? '';
                      final isDefault = id == 'default';
                      final isSelected = _adhanMuezzinId == id;
                      final isSaved = isDefault || _downloadedMuezzins[id] == true;
                      final isDownloading = _downloadingMuezzins.contains(id);
                      final isPreviewing = _previewingMuezzinId == id;
                      return Card(
                        color: isSelected
                            ? (_isNight ? const Color(0xFF14382B) : const Color(0xFFEAF4EE))
                            : (_isNight ? const Color(0xFF1A2220) : Colors.white),
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: isSelected ? const Color(0xFFD4AF37) : const Color(0x22888888),
                            width: isSelected ? 1.4 : 0.8,
                          ),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                          leading: isDefault
                              ? const Icon(Icons.notifications_active_outlined, color: Color(0xFFD4AF37), size: 26)
                              : IconButton(
                                  tooltip: isPreviewing ? 'إيقاف المعاينة' : 'استماع للمؤذن',
                                  icon: Icon(
                                    isPreviewing ? Icons.stop_circle : Icons.play_circle_fill,
                                    color: isPreviewing ? Colors.redAccent : const Color(0xFF0B3B2E),
                                    size: 28,
                                  ),
                                  onPressed: () async {
                                    if (isPreviewing) {
                                      await _stopMuezzinPreview();
                                    } else {
                                      await _previewMuezzinVoice(id);
                                    }
                                    setS(() {});
                                  },
                                ),
                          title: Text(name, style: TextStyle(color: _txt, fontWeight: FontWeight.w600, fontSize: 13.5)),
                          subtitle: Text(
                            isDefault
                                ? 'تكبير مدمج • يعمل دون نت'
                                : (kIsWeb
                                    ? 'متاح للمعاينة عبر المتصفح'
                                    : (isSaved ? 'محفوظ على الجهاز ✓' : 'غير منزّل بعد')),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isSaved ? Colors.green.shade700 : _subTxt,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!isDefault && !kIsWeb) ...[
                                if (isDownloading)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 8),
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0B3B2E)),
                                    ),
                                  )
                                else if (isSaved)
                                  IconButton(
                                    tooltip: 'حذف من الجهاز',
                                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                    onPressed: () => _deleteMuezzinVoice(m, setS),
                                  )
                                else
                                  IconButton(
                                    tooltip: 'تنزيل للعمل دون إنترنت',
                                    icon: const Icon(Icons.download_for_offline_outlined, color: Color(0xFF0B3B2E), size: 22),
                                    onPressed: () => _downloadMuezzinVoice(m, setS),
                                  ),
                              ],
                              if (isSelected)
                                const Icon(Icons.check_circle, color: Color(0xFFD4AF37), size: 22)
                              else
                                const Icon(Icons.radio_button_unchecked, color: Colors.grey, size: 20),
                            ],
                          ),
                          onTap: () {
                            setState(() => _adhanMuezzinId = id);
                            setS(() {});
                          },
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0B3B2E),
                        foregroundColor: const Color(0xFFE5C158),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('تأكيد اختيار المؤذن', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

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
                  todayHijri.formatted,
                  style: const TextStyle(color: Color(0xFFE5C158), fontSize: 22, fontWeight: FontWeight.bold),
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
}
