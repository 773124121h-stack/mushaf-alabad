import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart' show GestureBinding, PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../data/madinah_index.dart';
import '../data/quran_topics_index.dart';
import '../data/asbab_nuzul_data.dart';
import 'hifz_quiz_screen.dart';
import '../services/audio_service.dart';
import '../services/quran_data_service.dart';
import '../services/storage_service.dart';
import '../services/page_image_service.dart';
import 'khatm_dua_screen.dart';
import 'handwritten_extra_screen.dart';
import 'virtues_screen.dart';
import 'audio_download_screen.dart';
import 'khatmah_screen.dart';
import 'tajweed_screen.dart';
import 'tafsir_library_screen.dart';
import '../services/tajweed_service.dart';
import '../services/native_bridge_service.dart';
import '../services/backup_service.dart';
import '../services/prayer_times_service.dart';
import '../services/app_locale_service.dart';
import '../services/hijri_calendar_service.dart';
import '../data/adhkar_data.dart';
import 'daily_provision_screen.dart';
import 'ramadan_screen.dart';
import 'ayah_card_sheet.dart';
import 'notifications_hub_screen.dart';
import 'settings_screen.dart';

class MushafScreen extends StatefulWidget {
  const MushafScreen({super.key});

  @override
  State<MushafScreen> createState() => _MushafScreenState();
}

class _MushafScreenState extends State<MushafScreen> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final StorageService _storage = StorageService();
  final MushafAudioService _audio = MushafAudioService();
  late PageController _pageController;

  bool _ready = false;
  int _currentPage = 1;
  bool _showBars = true;
  String _readingTheme = 'day'; // day, sepia, mint, night
  bool _hideBorder = false; // إخفاء النقش/الإطار لتكبير الخط
  double _brightness = 1.0; // 0.3 .. 1.0
  bool _splitTafsirMode = false; // الشاشة المقسومة (المصحف فوق والتفسير تحت)
  String _scrollMode = 'horizontal'; // horizontal, vertical_page, vertical_continuous
  bool _showSideRibbon = true;
  bool _landscapeReading = false;
  bool _desktopTwoPageSpread = false;
  bool _desktopSpreadFitWidth = false;
  bool _desktopFitWidth = false;
  double _desktopZoom = 1.0;
  Offset _desktopPan = Offset.zero;
  final TransformationController _elderlyZoomCtrl = TransformationController();
  double _elderlyZoomScale = 1.0;
  bool get _isElderlyZoomed => _pinchZoomEnabled && _elderlyZoomScale > 1.05;
  final FocusNode _readerFocusNode = FocusNode();
  bool _hideStatusBar = false; // الشريطة الحمراء للوجه الأيمن/الأيسر
  bool _usePlainEdition = false; // التبديل بين مصحف العابد بدون رسم (افتراضي) وبالرسم
  Timer? _barsAutoHideTimer;
  final ScrollController _continuousScroll = ScrollController();
  double _lastContinuousPageExtent = 0.0;
  bool _adjustingContinuousResize = false;
  int? _previousPage;
  Timer? _previousPageTimer;
  Map<int, int> _surahReadCounts = {};
  int _lastTrackedSurah = 0;
  Timer? _autoScrollTimer;
  bool _autoScrolling = false;
  double _autoScrollSpeed = 1.5; // pixels per tick
  List<BookmarkItem> _bookmarks = [];

  List<AyahItem> _pageAyahs = [];
  List<AyahBox> _pageBoxes = [];
  AyahItem? _selectedAyah;

  bool _isPlaying = false;
  int _playingIndex = -1;
  AyahItem? _playingAyahItem;
  bool _programmaticTurn = false;
  Timer? _scrollAudioDebounce;
  bool _playingBasmalahFirst = false;
  int _currentRepeatDone = 0;
  StreamSubscription? _completeSub;
  StreamSubscription? _playerStateSub;

  static const List<({String file, String title})> _kMushafAppendices = [
    (file: 'pdf_610.webp', title: 'دعاء ختم القرآن الكريم (١/٢)'),
    (file: 'pdf_611.webp', title: 'دعاء ختم القرآن الكريم (٢/٢)'),
    (file: 'pdf_612.webp', title: 'أسماء الله الحسنى'),
    (file: 'pdf_613.webp', title: 'التعريف برواية المصحف'),
    (file: 'pdf_614.webp', title: 'اصطلاحات الضبط وعلامات الوقف'),
    (file: 'pdf_615.webp', title: 'فهرس أسماء السور'),
    (file: 'pdf_616.webp', title: 'التعريف بمصحف العابد وكاتبه'),
  ];
  int _appendixIndex = -1; // -1 = صفحة قرآن (1..604)، 0..6 = ملحق بعد سورة الناس دون احتسابه ضمن صفحات المصحف

  bool _hifzMaskMode = false;
  final Set<String> _revealedAyahKeys = {};
  String _tasmeeHintText = '';
  int _tasmeeHintWordCount = 0;
  int _hifzPauseSeconds = 0;
  int _interAyahPauseSeconds = 0;
  bool _volumeKeysPageTurn = false;
  bool _quickTitleJump = false;
  bool _pinchZoomEnabled = false;
  bool _touchLockEnabled = false;
  bool _touchLockedNow = false;
  bool _keepScreenTimeout15 = false;
  bool _backgroundAudioEnabled = false;
  bool _khatmahTrackerEnabled = false;
  bool _autoNightBySunset = false;
  bool _contextualSuggestionsEnabled = false;
  bool _autoBrightnessEnabled = false;
  Map<int, String> _hifzReviewDates = {};
  bool _skipAllHints = false;
  Set<String> _seenHints = {};
  int _khatmahPage = 0;
  Timer? _inactivityTimer;
  StreamSubscription<String>? _shortcutSub;
  StreamSubscription<String>? _volumeKeySub;
  StreamSubscription<int>? _openPageSub;
  StreamSubscription<String>? _bgAudioActionSub;
  String _wirdReminderBannerText = '';
  bool _wirdReminderIsKahf = false;
  String _contextualBannerText = '';
  int? _contextualBannerPage;
  bool _contextualBannerOpenAdhkar = false;

  static const List<(int, int)> _kDailyAyahRefs = [
    (2, 152), (2, 186), (2, 255), (2, 286), (3, 8), (3, 139), (3, 173),
    (7, 156), (9, 40), (9, 51), (11, 88), (13, 28), (14, 7), (16, 97),
    (17, 23), (18, 10), (20, 25), (21, 87), (25, 74), (29, 69), (30, 21),
    (33, 56), (39, 10), (39, 53), (40, 60), (42, 30), (50, 16), (65, 2),
    (65, 3), (94, 5), (94, 6),
  ];

  String _selectedTafsirId = 'ar.muyassar';
  String _selectedIrabId = 'builtin.irab';
  String _selectedGharibId = 'builtin.gharib';
  bool _mutashabihatMode = false;
  final Map<int, Map<String, int>> _mutashabihatPageCache = {};
  final Set<int> _mutashabihatComputing = {};
  DateTime? _lastBackPressed;
  bool _exitingApp = false;
  List<AyahNote> _ayahNotes = [];
  int _lastAyahSurah = 0;
  int _lastAyahNum = 0;
  double _savedContinuousOffset = -1.0;
  Timer? _sleepTimer;
  int _sleepMinutesLeft = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pageController = PageController(initialPage: 0);
    if (!kIsWeb) WakelockPlus.enable();
    _initAll();
    _completeSub = _audio.player.onPlayerComplete.listen((_) => _handleAyahFinished());
    _playerStateSub = _audio.player.onPlayerStateChanged.listen((st) {
      final playingNow = st.name == 'playing';
      NativeBridgeService.instance.setAudioPlaying(playingNow);
      if (_backgroundAudioEnabled) {
        final s = surahForPage(_currentPage);
        NativeBridgeService.instance.setBackgroundAudioNotification(
          show: playingNow || _isPlaying,
          title: 'مصحف العابد — سورة ${s.name}',
          subtitle: playingNow
              ? 'التلاوة الصوتية قيد التشغيل • صفحة $_currentPage'
              : 'التلاوة متوقفة مؤقتاً • صفحة $_currentPage',
          isPlaying: playingNow,
        );
      } else if (!playingNow) {
        NativeBridgeService.instance.setBackgroundAudioNotification(show: false, title: '', subtitle: '', isPlaying: false);
      }
    });
    _bgAudioActionSub = NativeBridgeService.instance.bgAudioActionStream.listen((action) async {
      if (!mounted) return;
      if (action == 'stop') {
        await _audio.stop();
        if (mounted) {
          setState(() {
            _isPlaying = false;
            _playingIndex = -1;
            _playingAyahItem = null;
          });
        }
        NativeBridgeService.instance.setBackgroundAudioNotification(show: false, title: '', subtitle: '', isPlaying: false);
      } else if (action == 'toggle') {
        if (_isPlaying) {
          final s = surahForPage(_currentPage);
          if (_audio.player.state.name == 'playing') {
            await _audio.player.pause();
            if (_backgroundAudioEnabled) {
              NativeBridgeService.instance.setBackgroundAudioNotification(
                show: true,
                title: 'مصحف العابد — سورة ${s.name}',
                subtitle: 'التلاوة متوقفة مؤقتاً • صفحة $_currentPage',
                isPlaying: false,
              );
            }
          } else {
            await _audio.player.resume();
            if (_backgroundAudioEnabled) {
              NativeBridgeService.instance.setBackgroundAudioNotification(
                show: true,
                title: 'مصحف العابد — سورة ${s.name}',
                subtitle: 'التلاوة الصوتية قيد التشغيل • صفحة $_currentPage',
                isPlaying: true,
              );
            }
          }
        } else {
          await _togglePlayPage();
        }
      }
    });
    _volumeKeySub = NativeBridgeService.instance.volumeKeyStream.listen((dir) {
      if (!mounted || !_volumeKeysPageTurn) return;
      if (dir == 'down' && _currentPage < 604) {
        _goToPage(_currentPage + 1);
      } else if (dir == 'up' && _currentPage > 1) {
        _goToPage(_currentPage - 1);
      }
    });
    _openPageSub = NativeBridgeService.instance.openPageStream.listen((p) {
      if (mounted && p >= 1 && p <= 604) _goToPage(p);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _persistAllState();
    }
  }

  void _persistAllState() {
    if (!_ready) return;
    final activeAyah = _selectedAyah ?? _playingAyahItem;
    final sNum = activeAyah?.surah ?? _lastAyahSurah;
    final aNum = activeAyah?.ayah ?? _lastAyahNum;
    final double cOffset = (_scrollMode == 'vertical_continuous' && _continuousScroll.hasClients)
        ? _continuousScroll.offset
        : _savedContinuousOffset;
    _storage.saveFullStateSnapshot(
      page: _currentPage,
      ayahSurah: sNum,
      ayahNum: aNum,
      continuousOffset: cOffset,
      theme: _readingTheme,
      brightness: _brightness,
      scrollMode: _scrollMode,
      showRibbon: _showSideRibbon,
      reciterId: _audio.currentReciter.id,
      streamOnline: _audio.streamOnlineMode,
      tafsirId: _selectedTafsirId,
      usePlainEdition: _usePlainEdition,
      repeatCount: _audio.repeatCount,
      playbackRate: _audio.playbackRate,
      autoScrollSpeed: _autoScrollSpeed,
      splitTafsirMode: _splitTafsirMode,
      hifzMaskMode: _hifzMaskMode,
      mutashabihatMode: _mutashabihatMode,
      irabId: _selectedIrabId,
      gharibId: _selectedGharibId,
      landscapeReading: _landscapeReading,
      hideStatusBar: _hideStatusBar,
      volumeKeysPageTurn: _volumeKeysPageTurn,
      interAyahPause: _interAyahPauseSeconds,
    );
  }

  void _recordStoppedAyah(AyahItem item) {
    _lastAyahSurah = item.surah;
    _lastAyahNum = item.ayah;
    _storage.saveLastAyah(item.surah, item.ayah);
    _storage.saveLastPage(item.page);
  }

  Future<void> _initAll() async {
    await PageImageService.instance.init();
    await QuranDataService.instance.init();
    final last = await _storage.getLastPage();
    final lastAyah = await _storage.getLastAyah();
    final lastOffset = await _storage.getLastContinuousOffset();
    final theme = await _storage.getReadingTheme();
    final bright = await _storage.getBrightness();
    final smode = await _storage.getScrollMode();
    final srib = await _storage.getShowRibbon();
    final land = await _storage.getLandscapeReading();
    final hideSys = await _storage.getHideStatusBar();
    final bms = await _storage.getBookmarks();
    final notes = await _storage.getAyahNotes();
    final savedRecId = await _storage.getReciterId();
    final savedOnline = await _storage.getStreamOnline();
    final savedTafsir = await _storage.getTafsirId();
    final savedPlain = await _storage.getUsePlainEdition();
    final savedRepeat = await _storage.getRepeatCount();
    final savedRate = await _storage.getPlaybackRate();
    final savedAutoSpeed = await _storage.getAutoScrollSpeed();
    final savedSplit = await _storage.getSplitTafsirMode();
    final savedHifz = await _storage.getHifzMaskMode();
    final savedMut = await _storage.getMutashabihatMode();
    final savedIrab = await _storage.getIrabId();
    final savedGharib = await _storage.getGharibId();
    final savedVolKeys = await _storage.getVolumeKeysPageTurn();
    final savedQuickTitle = await _storage.getQuickTitleJump();
    final savedPinchZoom = await _storage.getPinchZoomEnabled();
    final savedTouchLock = await _storage.getTouchLockEnabled();
    final savedKeepT15 = await _storage.getKeepScreenTimeout15();
    final savedBgAudio = await _storage.getBackgroundAudioEnabled();
    final savedKhatmahTrack = await _storage.getKhatmahTrackerEnabled();
    final savedAutoNight = await _storage.getAutoNightBySunset();
    final savedContextual = await _storage.getContextualSuggestionsEnabled();
    final savedAutoBright = await _storage.getAutoBrightnessEnabled();
    final savedHifzDates = await _storage.getHifzReviewDates();
    final savedSkipHints = await _storage.getSkipAllHints();
    final savedSeenHints = await _storage.getSeenHints();
    final savedKhatmahPage = await _storage.getKhatmahPage();
    final welcomeShown = await _storage.getWelcomeShown();
    final savedInterPause = await _storage.getInterAyahPause();
    final launchWirdPage = await NativeBridgeService.instance.consumeLaunchWirdPage();

    PageImageService.instance.usePlainEdition = savedPlain;
    if (savedRecId != null) {
      for (final r in kReciters) {
        if (r.id == savedRecId) {
          _audio.currentReciter = r;
          break;
        }
      }
    }
    _audio.streamOnlineMode = savedOnline;
    _audio.repeatCount = savedRepeat;
    _audio.playbackRate = savedRate.clamp(0.5, 2.0);
    if (!mounted) return;
    final targetPage = (launchWirdPage ?? last).clamp(1, 604);
    AyahItem? restoredAyah;
    if (lastAyah.$1 > 0 && lastAyah.$2 > 0) {
      restoredAyah = QuranDataService.instance.findAyah(targetPage, lastAyah.$1, lastAyah.$2);
    }
    setState(() {
      _currentPage = targetPage;
      _lastAyahSurah = lastAyah.$1;
      _lastAyahNum = lastAyah.$2;
      _savedContinuousOffset = lastOffset;
      _readingTheme = theme;
      _hideBorder = false;
      _brightness = bright.clamp(0.3, 1.0);
      _scrollMode = smode;
      _showSideRibbon = srib;
      _landscapeReading = land;
      _hideStatusBar = hideSys;
      _volumeKeysPageTurn = savedVolKeys;
      _quickTitleJump = savedQuickTitle;
      _pinchZoomEnabled = savedPinchZoom;
      _touchLockEnabled = savedTouchLock;
      _keepScreenTimeout15 = savedKeepT15;
      _backgroundAudioEnabled = savedBgAudio;
      _khatmahTrackerEnabled = savedKhatmahTrack;
      _autoNightBySunset = savedAutoNight;
      _contextualSuggestionsEnabled = savedContextual;
      _autoBrightnessEnabled = savedAutoBright;
      _hifzReviewDates = savedHifzDates;
      _skipAllHints = savedSkipHints;
      _seenHints = savedSeenHints;
      _khatmahPage = savedKhatmahPage;
      _interAyahPauseSeconds = savedInterPause.clamp(0, 120);
      _selectedTafsirId = savedTafsir;
      _usePlainEdition = savedPlain;
      _autoScrollSpeed = savedAutoSpeed.clamp(0.5, 4.5);
      _splitTafsirMode = savedSplit;
      _hifzMaskMode = savedHifz;
      _mutashabihatMode = savedMut;
      _selectedIrabId = savedIrab.isEmpty ? 'builtin.irab' : savedIrab;
      _selectedGharibId = savedGharib.isEmpty ? 'builtin.gharib' : savedGharib;
      _bookmarks = bms;
      _ayahNotes = notes;
      _lastTrackedSurah = surahForPage(_currentPage).number;
      _loadPageMeta(_currentPage);
      _selectedAyah = restoredAyah;
      _ready = true;
    });
    _applyOrientation(_landscapeReading);
    _applySystemStatusBar(_hideStatusBar);
    NativeBridgeService.instance.setVolumeKeysEnabled(_volumeKeysPageTurn);
    NativeBridgeService.instance.setAutoBrightnessEnabled(_autoBrightnessEnabled);
    _applySmartContextOnStartup();
    _shortcutSub?.cancel();
    _shortcutSub = NativeBridgeService.instance.shortcutStream.listen(_handleAppShortcut);
    NativeBridgeService.instance.consumeLaunchShortcut().then((sc) {
      if (sc != null && mounted) _handleAppShortcut(sc);
    });
    _resetInactivityTimer();
    if (!welcomeShown && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showFirstLaunchWelcome();
      });
    }
    _storage.recordTodayReading();
    _storage.getSurahReadCounts().then((m) {
      if (mounted) setState(() => _surahReadCounts = m);
    });
    _checkStartupTools();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_scrollMode == 'vertical_continuous') {
        if (_continuousScroll.hasClients) {
          final pageH = _continuousPageExtent(context);
          final maxOff = _continuousScroll.position.maxScrollExtent;
          final expectedOff = (_currentPage - 1) * pageH;
          final useSaved = _savedContinuousOffset >= 0 &&
              (_savedContinuousOffset - expectedOff).abs() <= pageH * 1.2;
          _continuousScroll.jumpTo((useSaved ? _savedContinuousOffset : expectedOff).clamp(0.0, maxOff));
        }
      } else if (_pageController.hasClients) {
        _pageController.jumpToPage(_currentPage - 1);
      }
      if (restoredAyah != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text('تمت العودة إلى سورة ${surahNameByNumber(restoredAyah.surah)} — آية ${restoredAyah.ayah} (صفحة $_currentPage)'),
          ),
        );
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) PageImageService.instance.precacheAdjacentPages(context, _currentPage);
    });
    _scheduleBarsAutoHide();
    _checkAppUpdateSilently();
    AppLocaleService.instance.langNotifier.addListener(_onAppLocaleChanged);
    _syncWidgetOnLaunch();
    _maybeShowOnboarding();
  }

  void _setElderlyZoom(double nextScale) {
    final s = nextScale.clamp(1.0, 3.5);
    if (s <= 1.02) {
      _elderlyZoomCtrl.value = Matrix4.identity();
      setState(() => _elderlyZoomScale = 1.0);
    } else {
      final size = MediaQuery.of(context).size;
      final dx = (size.width * (1 - s)) / 2;
      final dy = (size.height * (1 - s)) / 2;
      _elderlyZoomCtrl.value = Matrix4.identity()
        ..translate(dx, dy)
        ..scale(s);
      setState(() => _elderlyZoomScale = s);
    }
  }

  void _onAppLocaleChanged() {
    if (mounted) setState(() {});
  }

  String _t(String ar, String en) => AppLocaleService.instance.t(ar, en);

  void _openRamadanScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RamadanScreen(
          readingTheme: _readingTheme,
          currentMushafPage: _currentPage,
          onOpenPage: (p) => _goToPage(p),
        ),
      ),
    );
  }

  Future<void> _syncWidgetOnLaunch() async {
    if (kIsWeb) return;
    try {
      final showAyah = await _storage.getWidgetShowAyah();
      final showDate = await _storage.getWidgetShowDate();
      final showClock = await _storage.getWidgetShowClock();
      final showRamadanCountdown = await _storage.getWidgetShowRamadanCountdown();
      final showPrayers = await _storage.getWidgetShowPrayers();
      final intervalHours = await _storage.getWidgetIntervalHours();
      final widgetTheme = await _storage.getWidgetTheme();
      final hOff = await _storage.getHijriDayOffset();
      final cityId = await _storage.getPrayerCityId();
      final method = await _storage.getPrayerMethod();
      final useGps = await _storage.getPrayerUseGps();
      final gpsLat = await _storage.getPrayerGpsLat();
      final gpsLng = await _storage.getPrayerGpsLng();
      final pOff = await _storage.getPrayerOffsets();

      final now = DateTime.now();
      final hijri = HijriCalendarService.fromGregorian(now, dayOffset: hOff);
      final city = PrayerTimesService.findCity(cityId);
      final lat = (useGps && gpsLat != null) ? gpsLat : city.lat;
      final lng = (useGps && gpsLng != null) ? gpsLng : city.lng;
      final tz = (useGps && gpsLat != null && gpsLng != null) ? null : city.tzOffset;
      final name = (useGps && gpsLat != null && gpsLng != null) ? 'موقعك الحالي (GPS)' : '${city.name}، ${city.country}';

      final times = PrayerTimesService.calculate(
        date: now,
        lat: lat,
        lng: lng,
        tzOffsetHours: tz,
        method: method,
        minuteOffsets: pOff,
      );
      final next = times.nextPrayer(now);
      final summary =
          'فجر ${PrayerTimesService.formatTime12(times.fajr)} • ظهر ${PrayerTimesService.formatTime12(times.dhuhr)} • عصر ${PrayerTimesService.formatTime12(times.asr)} • مغرب ${PrayerTimesService.formatTime12(times.maghrib)} • عشاء ${PrayerTimesService.formatTime12(times.isha)}';

      await NativeBridgeService.instance.updateWidgetData(
        showAyah: showAyah,
        showDate: showDate,
        showClock: showClock,
        showRamadanCountdown: showRamadanCountdown,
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

  Future<void> _maybeShowOnboarding() async {
    final seen = await _storage.getOnboardingSeen();
    if (seen || !mounted) return;
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    await _storage.saveOnboardingSeen(true);
    int step = 0;
    final slides = [
      (
        Icons.menu_book_outlined,
        'مرحباً بك في مصحف العابد',
        'مصحف مخطوط بيد الخطّاط عابد الأشول. انقر على أي آية لقراءة التفسير والإعراب وأسباب النزول الصحيحة أو الاستماع للتلاوة بصوت 20 قارئاً.',
      ),
      (
        Icons.notifications_active_outlined,
        'الزاد اليومي والأذان والمنبّهات',
        'أذكار حصن المسلم، مواقيت الصلاة والقبلة، قصص القرآن الموثّقة، ويدجت الشاشة بالساعة الحية، ومنبّهاتك المخصّصة مع إيقاف وغفوة.',
      ),
      (
        Icons.quiz_outlined,
        'اختبار الحفظ والتكبير السلس لكبار السن',
        'اختبر حفظك عشوائياً دون إنترنت من القائمة الجانبية، وفعّل «التكبير السلس لكبار السن» مع أزرار التكبير السريع (+ / -) لراحة العين.',
      ),
    ];
    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setD) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: const Color(0xFF0E2F25),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: Color(0xFFD4AF37), width: 1.3),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: const Color(0x28D4AF37),
                  child: Icon(slides[step].$1, color: const Color(0xFFE5C158), size: 30),
                ),
                const SizedBox(height: 12),
                Text(
                  slides[step].$2,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 16.5),
                ),
                const SizedBox(height: 8),
                Text(
                  slides[step].$3,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.65),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    slides.length,
                    (i) => Container(
                      width: i == step ? 18 : 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: i == step ? const Color(0xFFD4AF37) : Colors.white24,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dCtx),
                child: const Text('تخطي', style: TextStyle(color: Colors.white70)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD4AF37),
                  foregroundColor: const Color(0xFF07261E),
                ),
                onPressed: () {
                  if (step < slides.length - 1) {
                    setD(() => step++);
                  } else {
                    Navigator.pop(dCtx);
                  }
                },
                child: Text(step < slides.length - 1 ? 'التالي' : 'ابدأ القراءة',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _checkAppUpdateSilently() async {
    try {
      final now = DateTime.now();
      final dayKey = '${now.year}-${now.month}-${now.day}';
      final lastDay = await _storage.getLastUpdateCheckDay();
      if (lastDay == dayKey) return;
      await _storage.saveLastUpdateCheckDay(dayKey);
      final resp = await http.get(Uri.parse(kVersionCheckUrl)).timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200 || !mounted) return;
      final map = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final remoteBuild = int.tryParse('${map['build_number'] ?? 0}') ?? 0;
      final remoteVer = '${map['version'] ?? ''}'.trim();
      if (remoteBuild > kCurrentAppBuildNumber && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            content: Text('يتوفر إصدار أحدث من مصحف العابد ($remoteVer — بناء $remoteBuild)'),
            action: SnackBarAction(
              label: 'تحديث',
              textColor: const Color(0xFFE5C158),
              onPressed: () {
                if (mounted) _openSettingsScreen();
              },
            ),
          ),
        );
      }
    } catch (_) {}
  }

  void _openNotificationsHub() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationsHubScreen(
          readingTheme: _readingTheme,
          currentPage: _currentPage,
        ),
      ),
    );
  }

  void _openSettingsScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          readingTheme: _readingTheme,
          onOpenBackupRestore: _openBackupRestoreDialog,
          onOpenUsageGuide: _openUsageGuideSheet,
          onResetDisplayDefaults: _resetDisplayDefaults,
          onResetHints: _resetAllHints,
        ),
      ),
    );
  }

  Future<void> _resetDisplayDefaults() async {
    setState(() {
      _readingTheme = 'day';
      _brightness = 1.0;
      _scrollMode = 'horizontal';
      _showSideRibbon = true;
      _landscapeReading = false;
      _hideStatusBar = false;
      _splitTafsirMode = false;
      _volumeKeysPageTurn = false;
      _quickTitleJump = false;
      _pinchZoomEnabled = false;
      _touchLockEnabled = false;
      _touchLockedNow = false;
      _keepScreenTimeout15 = false;
      _autoNightBySunset = false;
      _contextualSuggestionsEnabled = false;
      _autoBrightnessEnabled = false;
    });
    await _storage.saveReadingTheme('day');
    await _storage.saveBrightness(1.0);
    await _storage.saveScrollMode('horizontal');
    await _storage.saveShowRibbon(true);
    await _storage.saveLandscapeReading(false);
    await _storage.saveHideStatusBar(false);
    await _storage.saveSplitTafsirMode(false);
    await _storage.saveVolumeKeysPageTurn(false);
    await _storage.saveQuickTitleJump(false);
    await _storage.savePinchZoomEnabled(false);
    await _storage.saveTouchLockEnabled(false);
    await _storage.saveKeepScreenTimeout15(false);
    await _storage.saveAutoNightBySunset(false);
    await _storage.saveContextualSuggestionsEnabled(false);
    await _storage.saveAutoBrightnessEnabled(false);
    _applyOrientation(false);
    _applySystemStatusBar(false);
    NativeBridgeService.instance.setVolumeKeysEnabled(false);
    NativeBridgeService.instance.setAutoBrightnessEnabled(false);
  }

  Future<void> _resetAllHints() async {
    await _storage.saveSkipAllHints(false);
    await _storage.resetAllHints();
    if (mounted) {
      setState(() {
        _skipAllHints = false;
        _seenHints = {};
      });
    }
  }

  void _loadPageMeta(int page) {
    _pageAyahs = QuranDataService.instance.getPageAyahs(page);
    _pageBoxes = QuranDataService.instance.getPageBoxes(page, useRasm: _usePlainEdition);
  }

  Map<String, int> _getPageMutashabihatCounts(int pageNum) {
    if (!_mutashabihatMode) return const {};
    final cached = _mutashabihatPageCache[pageNum];
    if (cached != null) return cached;
    if (!_mutashabihatComputing.contains(pageNum)) {
      _mutashabihatComputing.add(pageNum);
      Future.delayed(const Duration(milliseconds: 90), () {
        if (!mounted || !_mutashabihatMode) {
          _mutashabihatComputing.remove(pageNum);
          return;
        }
        final ayahs = QuranDataService.instance.getPageAyahs(pageNum);
        final counts = <String, int>{};
        for (final a in ayahs) {
          final matches = QuranDataService.instance.findSimilarAyahs(a, limit: 15);
          if (matches.isNotEmpty) {
            counts[_ayahKey(a.surah, a.ayah)] = matches.length;
          }
        }
        _mutashabihatPageCache[pageNum] = counts;
        _mutashabihatComputing.remove(pageNum);
        if (mounted && (pageNum - _currentPage).abs() <= 1) {
          setState(() {});
        }
      });
    }
    return const {};
  }

  void _toggleMutashabihatMode() {
    final next = !_mutashabihatMode;
    setState(() {
      _mutashabihatMode = next;
      if (next) _hifzMaskMode = false;
    });
    _storage.saveMutashabihatMode(next);
    if (next) {
      _storage.saveHifzMaskMode(false);
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        content: Text(
          next
              ? 'تم تفعيل تظليل المتشابهات على المصحف المخطوط — اضغط على أي آية مظللة لعرض متشابهاتها'
              : 'تم إيقاف تظليل المتشابهات',
        ),
      ),
    );
  }

  Future<String?> _resolveCategoryBookId(String category, String currentId) async {
    if (currentId.isNotEmpty) return currentId;
    if (category == 'gharib') return 'builtin.gharib';
    if (category == 'irab') return 'builtin.irab';
    try {
      final catalog = await QuranDataService.instance.loadLibraryCatalog();
      final arBooks = catalog.where((b) => b.category == category && b.language == 'ar').toList();
      final anyBooks = arBooks.isNotEmpty ? arBooks : catalog.where((b) => b.category == category).toList();
      if (anyBooks.isEmpty) return null;
      final picked = anyBooks.first.id;
      if (category == 'irab') {
        _selectedIrabId = picked;
        _storage.saveIrabId(picked);
      } else if (category == 'gharib') {
        _selectedGharibId = picked;
        _storage.saveGharibId(picked);
      }
      return picked;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _persistAllState();
    WidgetsBinding.instance.removeObserver(this);
    _sleepTimer?.cancel();
    _completeSub?.cancel();
    _playerStateSub?.cancel();
    _volumeKeySub?.cancel();
    _openPageSub?.cancel();
    _bgAudioActionSub?.cancel();
    _audio.dispose();
    _scrollAudioDebounce?.cancel();
    _barsAutoHideTimer?.cancel();
    _readerFocusNode.dispose();
    AppLocaleService.instance.langNotifier.removeListener(_onAppLocaleChanged);
    _elderlyZoomCtrl.dispose();
    _previousPageTimer?.cancel();
    _autoScrollTimer?.cancel();
    _continuousScroll.dispose();
    _pageController.dispose();
    if (!kIsWeb) WakelockPlus.disable();
    super.dispose();
  }

  void _scheduleBarsAutoHide() {
    _barsAutoHideTimer?.cancel();
    if (!_showBars) return;
    _barsAutoHideTimer = Timer(const Duration(milliseconds: 2500), () {
      if (!mounted) return;
      if (_showBars && _selectedAyah == null && !_splitTafsirMode) {
        setState(() => _showBars = false);
      }
    });
  }

  double _continuousPageExtent(BuildContext context) {
    final mq = MediaQuery.of(context);
    final w = mq.size.width;
    final h = mq.size.height;
    if (h >= w) {
      final safeH = h - mq.padding.top - mq.padding.bottom;
      return safeH > 200 ? safeH : h;
    }
    return w * (_hideBorder ? 1.585 : 1.525);
  }

  void _recordSurahVisit(int page) {
    final sNum = surahForPage(page).number;
    if (sNum == _lastTrackedSurah) return;
    _lastTrackedSurah = sNum;
    _surahReadCounts[sNum] = (_surahReadCounts[sNum] ?? 0) + 1;
    _storage.saveSurahReadCounts(_surahReadCounts);
  }

  bool _isWideDesktop(BuildContext ctx) {
    final sz = MediaQuery.of(ctx).size;
    return sz.width >= 850 && sz.height >= 520;
  }

  Offset _clampDesktopPan(Offset pan, double zoom) {
    if (zoom <= 1.01) return Offset.zero;
    final sz = MediaQuery.of(context).size;
    final double minX = sz.width * (1.0 - zoom);
    final double minY = sz.height * (1.0 - zoom);
    return Offset(
      pan.dx.clamp(minX, 0.0),
      pan.dy.clamp(minY, 0.0),
    );
  }

  void _setDesktopZoom(double zoom) {
    final double oldZ = _desktopZoom;
    final double z = zoom.clamp(1.0, 3.0);
    if ((z - oldZ).abs() < 0.005) return;
    final sz = MediaQuery.of(context).size;
    if (z <= 1.01) {
      _desktopZoom = 1.0;
      _desktopPan = Offset.zero;
    } else {
      // الحفاظ على نقطة المنتصف الحالية عند التكبير/التصغير
      final double cx = (sz.width / 2.0 - _desktopPan.dx) / oldZ;
      final double cy = (sz.height / 2.0 - _desktopPan.dy) / oldZ;
      final Offset nextPan = Offset(sz.width / 2.0 - cx * z, sz.height / 2.0 - cy * z);
      _desktopZoom = z;
      _desktopPan = _clampDesktopPan(nextPan, z);
    }
    if (mounted) setState(() {});
  }

  void _panDesktopBy(Offset delta) {
    if (_desktopZoom <= 1.01) return;
    final Offset next = _clampDesktopPan(_desktopPan + delta, _desktopZoom);
    if (next == _desktopPan) return;
    setState(() => _desktopPan = next);
  }

  void _setDesktopViewMode(String mode) {
    final bool nextTwoPage = mode == 'spread' || mode == 'spread_fit';
    final bool nextSpreadFit = mode == 'spread_fit';
    final bool nextFitWidth = mode == 'fit_width';
    _setDesktopZoom(1.0);
    setState(() {
      _desktopTwoPageSpread = nextTwoPage;
      _desktopSpreadFitWidth = nextSpreadFit;
      _desktopFitWidth = nextFitWidth;
      if (nextTwoPage) {
        _appendixIndex = -1;
        if (_scrollMode == 'vertical_continuous') {
          _scrollMode = 'horizontal';
        }
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pageController.hasClients) return;
      final int targetIdx = nextTwoPage
          ? ((_currentPage - 1) ~/ 2).clamp(0, 301)
          : (_currentPage - 1).clamp(0, 603);
      _pageController.jumpToPage(targetIdx);
    });
  }

  void _turnPageByDelta(int delta) {
    if (!_ready) return;
    final bool wide = _isWideDesktop(context);
    final bool twoPage = wide && _desktopTwoPageSpread && _scrollMode != 'vertical_continuous';
    final int step = twoPage ? delta * 2 : delta;
    if (_scrollMode == 'vertical_continuous') {
      final target = (_currentPage + delta).clamp(1, 604);
      _goToPage(target, recordPrevious: false);
      return;
    }
    if (_appendixIndex >= 0) {
      final newApp = _appendixIndex + delta;
      if (newApp < 0) {
        _goToPage(604, recordPrevious: false);
      } else if (newApp < _kMushafAppendices.length) {
        setState(() => _appendixIndex = newApp);
        if (_pageController.hasClients) {
          _pageController.animateToPage(
            604 + newApp,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      }
      return;
    }
    final int target = _currentPage + step;
    if (target > 604) {
      if (!twoPage) {
        setState(() => _appendixIndex = 0);
        if (_pageController.hasClients) {
          _pageController.animateToPage(
            604,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      } else {
        _goToPage(604, recordPrevious: false);
      }
      return;
    }
    final int clamped = target.clamp(1, 604);
    if (clamped == _currentPage) return;
    if (_pageController.hasClients) {
      final int pageIdx = twoPage ? ((clamped - 1) ~/ 2) : (clamped - 1);
      _pageController.animateToPage(
        pageIdx,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
    if (twoPage) {
      setState(() {
        _currentPage = clamped;
        _loadPageMeta(clamped);
      });
      _storage.saveLastPage(clamped);
    }
  }

  Widget _wrapDesktopZoom(Widget child) {
    if (!_isWideDesktop(context)) return child;
    final bool zoomed = _desktopZoom > 1.01;
    final Matrix4 matrix = zoomed
        ? (Matrix4.identity()
          ..translate(_desktopPan.dx, _desktopPan.dy)
          ..scale(_desktopZoom))
        : Matrix4.identity();
    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent) {
          final bool ctrl = HardwareKeyboard.instance.isControlPressed ||
              HardwareKeyboard.instance.isMetaPressed;
          if (ctrl) {
            GestureBinding.instance.pointerSignalResolver.register(event, (e) {
              final se = e as PointerScrollEvent;
              final delta = se.scrollDelta.dy < 0 ? 0.2 : -0.2;
              _setDesktopZoom(_desktopZoom + delta);
            });
          } else if (zoomed) {
            GestureBinding.instance.pointerSignalResolver.register(event, (e) {
              final se = e as PointerScrollEvent;
              final bool shift = HardwareKeyboard.instance.isShiftPressed;
              final double dx = shift ? -se.scrollDelta.dy : -se.scrollDelta.dx;
              final double dy = shift ? 0.0 : -se.scrollDelta.dy;
              _panDesktopBy(Offset(dx, dy));
            });
          }
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanUpdate: zoomed ? (d) => _panDesktopBy(d.delta) : null,
        child: ClipRect(
          child: Transform(
            transform: matrix,
            alignment: Alignment.topLeft,
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _buildNavArrowButton({required bool isNext, required VoidCallback onTap}) {
    final bool isDark = _readingTheme == 'night';
    return Material(
      color: isDark ? const Color(0x991A211F) : const Color(0x990B3B2E),
      shape: const CircleBorder(
        side: BorderSide(color: Color(0xBBE5C158), width: 1.2),
      ),
      elevation: 4,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: isNext ? 'الصفحة التالية (←)' : 'الصفحة السابقة (→)',
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              isNext ? Icons.chevron_left : Icons.chevron_right,
              color: const Color(0xFFE5C158),
              size: 30,
            ),
          ),
        ),
      ),
    );
  }

  void _goToPage(int page, {bool recordPrevious = true}) {
    final target = page.clamp(1, 604);
    if (recordPrevious && (target - _currentPage).abs() >= 2 && _appendixIndex == -1) {
      _previousPageTimer?.cancel();
      _previousPage = _currentPage;
      _previousPageTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => _previousPage = null);
      });
    } else if (!recordPrevious) {
      _previousPageTimer?.cancel();
      _previousPage = null;
    }
    if (_appendixIndex != -1) setState(() => _appendixIndex = -1);
    if (_scrollMode == 'vertical_continuous') {
      final pageHeight = _continuousPageExtent(context);
      if (_continuousScroll.hasClients) {
        _continuousScroll.jumpTo((target - 1) * pageHeight);
      }
      _onPageChanged(target - 1);
    } else if (_pageController.hasClients) {
      final bool twoPage = _isWideDesktop(context) && _desktopTwoPageSpread;
      final int targetIdx = twoPage ? ((target - 1) ~/ 2).clamp(0, 301) : (target - 1);
      _pageController.jumpToPage(targetIdx);
      if (twoPage) {
        final rightPage = (targetIdx * 2 + 1).clamp(1, 604);
        setState(() {
          _currentPage = rightPage;
          _loadPageMeta(rightPage);
        });
        _storage.saveLastPage(rightPage);
      }
    }
  }

  void _setScrollMode(String mode) {
    _stopAutoScroll();
    setState(() => _scrollMode = mode);
    _storage.saveScrollMode(mode);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _goToPage(_currentPage);
    });
  }

  void _toggleAutoScroll() {
    if (_autoScrolling) {
      _stopAutoScroll();
    } else {
      setState(() => _autoScrolling = true);
      _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 30), (_) {
        if (!_continuousScroll.hasClients) return;
        final next = _continuousScroll.offset + _autoScrollSpeed;
        if (next >= _continuousScroll.position.maxScrollExtent) {
          _stopAutoScroll();
        } else {
          _continuousScroll.jumpTo(next);
        }
      });
    }
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    if (_autoScrolling && mounted) {
      setState(() => _autoScrolling = false);
    }
  }

  void _onPageChanged(int index) {
    final totalWithAppendices = 604 + _kMushafAppendices.length;
    if (index >= totalWithAppendices) {
      // الالتفاف التلقائي للأمام بعد آخر ملحق لبدء ختمة جديدة من الفاتحة (صفحة 1)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _goToPage(1, recordPrevious: false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('بداية ختمة جديدة — تقبّل الله منكم', textAlign: TextAlign.center),
            duration: Duration(seconds: 3),
            backgroundColor: Color(0xFF0B3B2E),
          ),
        );
      });
      return;
    }
    if (index >= 604) {
      final appIdx = (index - 604).clamp(0, _kMushafAppendices.length - 1);
      setState(() {
        _appendixIndex = appIdx;
        _selectedAyah = null;
      });
      return;
    }
    final page = index + 1;
    final bool wasProgrammatic = _programmaticTurn;
    _programmaticTurn = false;
    setState(() {
      _appendixIndex = -1;
      _currentPage = page;
      _selectedAyah = null;
      _revealedAyahKeys.clear();
      _tasmeeHintText = '';
      _tasmeeHintWordCount = 0;
      _loadPageMeta(page);
      if (!_isPlaying) {
        _playingIndex = -1;
        _playingAyahItem = null;
      }
    });
    _storage.saveLastPage(page);
    _storage.recordDailyPageRead();
    _recordSurahVisit(page);
    if (!wasProgrammatic) {
      _lastAyahSurah = 0;
      _lastAyahNum = 0;
      _storage.saveLastAyah(0, 0);
    }
    // إذا قلب المستخدم الصفحة يدوياً أثناء التلاوة -> ينتقل القارئ والتظليل تلقائياً لأول آية في الصفحة الجديدة
    if (_isPlaying && !wasProgrammatic && _pageAyahs.isNotEmpty) {
      _playFromAyahIndex(0);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) PageImageService.instance.precacheAdjacentPages(context, page);
    });
  }

  String _ayahKey(int s, int a) => '$s:$a';

  Future<File> _stampMushafWatermark(File srcFile, int pageNum, String surahName) async {
    try {
      final bytes = await srcFile.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final ui.Image img = frame.image;
      final int w = img.width;
      final int h = img.height;
      const int footerH = 68;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w.toDouble(), (h + footerH).toDouble()));
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w.toDouble(), (h + footerH).toDouble()),
        Paint()..color = const Color(0xFFFFFFFF),
      );
      canvas.drawImage(img, Offset.zero, Paint());

      // شريط توقيع «مصحف العابد» الأنيق أسفل الصفحة دون المساس بأي حرف من الآيات
      canvas.drawRect(
        Rect.fromLTWH(0, h.toDouble(), w.toDouble(), footerH.toDouble()),
        Paint()..color = const Color(0xFF0B3B2E),
      );
      canvas.drawRect(
        Rect.fromLTWH(0, h.toDouble(), w.toDouble(), 3.0),
        Paint()..color = const Color(0xFFD4AF37),
      );

      final tp = TextPainter(
        text: TextSpan(
          text: 'مصحف العابد  •  سورة $surahName  •  صفحة $pageNum',
          style: const TextStyle(
            color: Color(0xFFE5C158),
            fontSize: 26,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: w.toDouble() - 32);
      tp.paint(
        canvas,
        Offset((w - tp.width) / 2, h + (footerH - tp.height) / 2),
      );

      final picture = recorder.endRecording();
      final outImg = await picture.toImage(w, h + footerH);
      final pngData = await outImg.toByteData(format: ui.ImageByteFormat.png);
      if (pngData != null) {
        final tmpDir = await getTemporaryDirectory();
        final branded = File('${tmpDir.path}/mushaf_alabad_p${pageNum}_shared.png');
        await branded.writeAsBytes(pngData.buffer.asUint8List());
        return branded;
      }
    } catch (_) {}
    return srcFile;
  }

  Future<void> _shareCurrentPage() async {
    if (kIsWeb) {
      final surah = surahForPage(_currentPage);
      await Share.share('صفحة $_currentPage — سورة ${surah.name} | تطبيق مصحف العابد');
      return;
    }
    try {
      final rawFile = await PageImageService.instance.getShareablePageFile(_currentPage);
      if (rawFile == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تجهيز صورة الصفحة للمشاركة')));
        }
        return;
      }
      final surah = surahForPage(_currentPage);
      final brandedFile = await _stampMushafWatermark(rawFile, _currentPage, surah.name);
      await Share.shareXFiles(
        [XFile(brandedFile.path)],
        text: 'صفحة $_currentPage — سورة ${surah.name} | من تطبيق مصحف العابد',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذرت مشاركة الصفحة: $e')));
      }
    }
  }

  Future<void> _playFromAyahIndex(int idx, {bool skipBasmalah = false}) async {
    if (_pageAyahs.isEmpty || idx < 0 || idx >= _pageAyahs.length) return;
    final item = _pageAyahs[idx];
    _recordStoppedAyah(item);
    final bool needBasmalah = !skipBasmalah && item.ayah == 1 && item.surah != 1 && item.surah != 9;
    setState(() {
      _isPlaying = true;
      _playingIndex = idx;
      _playingAyahItem = item;
      _playingBasmalahFirst = needBasmalah;
      _currentRepeatDone = 0;
      if (_hifzMaskMode) {
        _revealedAyahKeys.add(_ayahKey(item.surah, item.ayah));
      }
    });
    final AyahItem toPlay = needBasmalah
        ? AyahItem(surah: 1, ayah: 1, page: 1, text: 'بسم الله الرحمن الرحيم', clean: 'بسم الله الرحمن الرحيم', muyassar: '')
        : item;
    final err = await _audio.playAyah(toPlay);
    if (err != null && mounted) {
      setState(() {
        _isPlaying = false;
        _playingIndex = -1;
        _playingAyahItem = null;
        _playingBasmalahFirst = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Future<void> _handleAyahFinished() async {
    if (!_isPlaying || !mounted) return;
    if (_playingBasmalahFirst) {
      _playingBasmalahFirst = false;
      if (_playingIndex >= 0 && _playingIndex < _pageAyahs.length) {
        await _playFromAyahIndex(_playingIndex, skipBasmalah: true);
      }
      return;
    }
    _currentRepeatDone++;
    if (_currentRepeatDone < _audio.repeatCount) {
      await _audio.playAyah(_pageAyahs[_playingIndex]);
      return;
    }
    _currentRepeatDone = 0;
    final currentPlayed = (_playingIndex >= 0 && _playingIndex < _pageAyahs.length)
        ? _pageAyahs[_playingIndex]
        : _playingAyahItem;
    if (currentPlayed != null && _audio.isAtRangeEnd(currentPlayed.surah, currentPlayed.ayah)) {
      _audio.rangeRepeatDone++;
      if (_audio.rangeRepeatDone < _audio.rangeRepeatCount) {
        await _jumpAndPlaySpecificAyah(_audio.rangeSurah, _audio.rangeStartAyah);
        return;
      } else {
        _audio.clearRangeRepeat();
        setState(() {
          _isPlaying = false;
          _playingIndex = -1;
          _playingAyahItem = null;
        });
        return;
      }
    }
    if (_selectedAyah != null) setState(() => _selectedAyah = null);
    final int pauseSec = (_audio.rangeRepeatEnabled && _hifzPauseSeconds > 0)
        ? _hifzPauseSeconds
        : _interAyahPauseSeconds;
    if (pauseSec > 0) {
      await Future.delayed(Duration(seconds: pauseSec));
      if (!mounted || !_isPlaying) return;
    }
    if (_playingIndex + 1 < _pageAyahs.length) {
      await _playFromAyahIndex(_playingIndex + 1);
    } else if (_currentPage < 604) {
      _programmaticTurn = true;
      _goToPage(_currentPage + 1);
      await Future.delayed(const Duration(milliseconds: 280));
      if (mounted && _pageAyahs.isNotEmpty) {
        await _playFromAyahIndex(0);
      }
    } else {
      setState(() {
        _isPlaying = false;
        _playingIndex = -1;
        _playingAyahItem = null;
      });
    }
  }

  Future<void> _togglePlayPage() async {
    if (_isPlaying) {
      await _audio.stop();
      setState(() {
        _isPlaying = false;
        _playingIndex = -1;
        _playingAyahItem = null;
      });
    } else {
      int startIdx = 0;
      if (_selectedAyah != null) {
        final found = _pageAyahs.indexWhere(
          (a) => a.surah == _selectedAyah!.surah && a.ayah == _selectedAyah!.ayah,
        );
        if (found >= 0) startIdx = found;
      }
      await _playFromAyahIndex(startIdx);
    }
  }

  void _revealNextHifzAyah() {
    for (final a in _pageAyahs) {
      final k = _ayahKey(a.surah, a.ayah);
      if (!_revealedAyahKeys.contains(k)) {
        setState(() => _revealedAyahKeys.add(k));
        return;
      }
    }
  }

  AyahBox? _hitTestAyah(Offset localPos, Size boxSize, List<AyahBox> boxes) {
    if (boxSize.width <= 0 || boxSize.height <= 0) return null;
    final nx = localPos.dx / boxSize.width;
    final ny = localPos.dy / boxSize.height;
    for (final b in boxes) {
      for (final r in b.rects) {
        if (r.inflate(0.008).contains(Offset(nx, ny))) return b;
      }
    }
    return null;
  }

  void _setTheme(String mode) {
    setState(() => _readingTheme = mode);
    _storage.saveReadingTheme(mode);
    _persistAllState();
  }

  void _openDisplayLightSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0B3B2E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4.5,
                      decoration: BoxDecoration(color: Colors.white30, borderRadius: BorderRadius.circular(4)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.brightness_6_outlined, color: Color(0xFFE5C158), size: 22),
                      SizedBox(width: 8),
                      Text(
                        'الإضاءة وألوان القراءة',
                        style: TextStyle(color: Color(0xFFE5C158), fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('لون خلفية المصحف:', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      _ThemeChip(
                        label: 'أبيض',
                        selected: _readingTheme == 'day',
                        onTap: () { _setTheme('day'); setS(() {}); },
                      ),
                      _ThemeChip(
                        label: 'كريمي',
                        selected: _readingTheme == 'sepia',
                        onTap: () { _setTheme('sepia'); setS(() {}); },
                      ),
                      _ThemeChip(
                        label: 'أخضر هادئ',
                        selected: _readingTheme == 'mint',
                        onTap: () { _setTheme('mint'); setS(() {}); },
                      ),
                      _ThemeChip(
                        label: 'ليلي',
                        selected: _readingTheme == 'night',
                        onTap: () { _setTheme('night'); setS(() {}); },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(Icons.wb_sunny_outlined, color: Color(0xFFE5C158), size: 20),
                      const SizedBox(width: 8),
                      const Text('درجة السطوع:', style: TextStyle(color: Colors.white, fontSize: 13.5)),
                      const Spacer(),
                      Text(
                        '${(_brightness * 100).round()}%',
                        style: const TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 13.5),
                      ),
                    ],
                  ),
                  Slider(
                    value: _brightness,
                    min: 0.3,
                    max: 1.0,
                    activeColor: const Color(0xFFE5C158),
                    inactiveColor: Colors.white24,
                    onChanged: (v) {
                      setState(() => _brightness = v);
                      setS(() {});
                      _storage.saveBrightness(v);
                    },
                    onChangeEnd: (_) => _persistAllState(),
                  ),
                  const Divider(color: Colors.white24, height: 16),
                  if (!kIsWeb)
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      activeColor: const Color(0xFFE5C158),
                      secondary: const Icon(Icons.brightness_auto_outlined, color: Color(0xFFE5C158), size: 20),
                      title: const Text('السطوع التلقائي بحساس الإضاءة (اختياري)', style: TextStyle(color: Colors.white, fontSize: 13)),
                      subtitle: const Text('يضبط سطوع نافذة المصحف تلقائياً حسب إضاءة الغرفة دون تغيير إعدادات هاتفك', style: TextStyle(color: Colors.white60, fontSize: 11)),
                      value: _autoBrightnessEnabled,
                      onChanged: (v) {
                        setState(() => _autoBrightnessEnabled = v);
                        setS(() {});
                        _storage.saveAutoBrightnessEnabled(v);
                        NativeBridgeService.instance.setAutoBrightnessEnabled(v);
                      },
                    ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.nights_stay_outlined, color: Color(0xFFE5C158), size: 20),
                    title: const Text('الوضع الليلي التلقائي مع الغروب والشروق', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('يبدّل تلقائياً إلى الليلي بعد المغرب والنهاري بعد الشروق (دون إنترنت)', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    value: _autoNightBySunset,
                    onChanged: (v) {
                      setState(() => _autoNightBySunset = v);
                      setS(() {});
                      _storage.saveAutoNightBySunset(v);
                      if (v) _applySmartContextOnStartup();
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _toggleBorder() {
    setState(() => _hideBorder = !_hideBorder);
    _storage.saveHideBorder(_hideBorder);
  }

  void _openMutashabihatOptionsSheet() {
    final targetAyah = _selectedAyah ?? _playingAyahItem ?? (_pageAyahs.isNotEmpty ? _pageAyahs.first : null);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4.5,
                    decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4)),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'خيارات المتشابهات',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0B3B2E)),
                ),
                const SizedBox(height: 12),
                Card(
                  elevation: 0,
                  color: const Color(0xFFF6F2E7),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: _mutashabihatMode ? const Color(0xFF0B3B2E) : const Color(0x66D4AF37)),
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFF0B3B2E),
                      child: Icon(
                        _mutashabihatMode ? Icons.visibility_off : Icons.auto_awesome_motion,
                        color: const Color(0xFFE5C158),
                        size: 20,
                      ),
                    ),
                    title: Text(
                      _mutashabihatMode
                          ? 'إيقاف تظليل جميع الآيات المتشابهة في الصفحة'
                          : 'إظهار جميع الآيات المتشابهة في الصفحة',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    subtitle: const Text('تظليل مواضع التشابه مباشرة على صفحة المصحف', style: TextStyle(fontSize: 12)),
                    onTap: () {
                      Navigator.pop(ctx);
                      _toggleMutashabihatMode();
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  elevation: 0,
                  color: const Color(0xFFF6F2E7),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: Color(0x66D4AF37)),
                  ),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFF0B3B2E),
                      child: Icon(Icons.compare_arrows, color: Color(0xFFE5C158), size: 20),
                    ),
                    title: const Text(
                      'متشابهات الآية المحددة',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    subtitle: Text(
                      targetAyah != null
                          ? 'سورة ${surahNameByNumber(targetAyah.surah)} • آية ${targetAyah.ayah}'
                          : 'اضغط على أي آية أولاً لعرض متشابهاتها',
                      style: const TextStyle(fontSize: 12),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      if (targetAyah != null) {
                        _openTafsirSheet(focusAyah: targetAyah, initialTab: 3);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('اضغط على أي آية في الصفحة لعرض متشابهاتها')),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const MethodChannel _orientationChannel =
      MethodChannel('com.alabad.mushaf/orientation');

  Future<void> _applyOrientation(bool enableSensorAutoRotate) async {
    if (kIsWeb) return;
    try {
      await _orientationChannel.invokeMethod('setSensorAutoRotate', {
        'enabled': enableSensorAutoRotate,
      });
    } catch (_) {
      // Fallback على المنصات الأخرى: يترك التحكم لإعدادات النظام
      SystemChrome.setPreferredOrientations([]);
    }
  }

  void _applySystemStatusBar(bool hide) {
    if (kIsWeb) return;
    if (hide) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  ColorFilter? _pageColorFilter() {
    if (_readingTheme == 'night') {
      return const ColorFilter.matrix([
        -0.90, 0, 0, 0, 238,
        0, -0.90, 0, 0, 234,
        0, 0, -0.88, 0, 224,
        0, 0, 0, 1, 0,
      ]);
    }
    if (_readingTheme == 'sepia') {
      return const ColorFilter.matrix([
        0.96, 0, 0, 0, 0,
        0, 0.92, 0, 0, 0,
        0, 0, 0.80, 0, 0,
        0, 0, 0, 1, 0,
      ]);
    }
    if (_readingTheme == 'mint') {
      return const ColorFilter.matrix([
        0.88, 0, 0, 0, 0,
        0, 0.96, 0, 0, 0,
        0, 0, 0.90, 0, 0,
        0, 0, 0, 1, 0,
      ]);
    }
    return null;
  }

  Color _pageBgColor() {
    switch (_readingTheme) {
      case 'night':
        return const Color(0xFF121413);
      case 'sepia':
        return const Color(0xFFF3EAD8);
      case 'mint':
        return const Color(0xFFE7F3EA);
      default:
        return Colors.white;
    }
  }

  void _openCopyAyahDialog(AyahItem a) {
    final sName = surahNameByNumber(a.surah);
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFD4AF37), width: 1.4),
          ),
          title: Row(
            children: [
              const Icon(Icons.copy_rounded, color: Color(0xFF0B3B2E), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'سورة $sName • آية ${a.ayah}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0B3B2E)),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFAF4E4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x88D4AF37)),
              ),
              child: Text(
                '﴿${a.text}﴾',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, height: 1.85, fontWeight: FontWeight.w600, color: Color(0xFF1A1610)),
              ),
            ),
          ),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('نسخ بالتشكيل'),
              onPressed: () {
                Navigator.pop(ctx);
                _copyAyah(a, withTashkeel: true);
              },
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF0B3B2E),
                side: const BorderSide(color: Color(0xFFD4AF37)),
              ),
              icon: const Icon(Icons.content_copy, size: 16),
              label: const Text('بدون تشكيل'),
              onPressed: () {
                Navigator.pop(ctx);
                _copyAyah(a, withTashkeel: false);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _copyAyah(AyahItem a, {required bool withTashkeel, String? tafsir}) {
    final text = withTashkeel ? a.text : QuranDataService.stripDiacritics(a.text);
    final ref = '﴿$text﴾ [${surahNameByNumber(a.surah)}: ${a.ayah}]';
    final full = tafsir != null ? '$ref\n\nالتفسير:\n$tafsir' : ref;
    Clipboard.setData(ClipboardData(text: full));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(withTashkeel ? 'تم النسخ بالتشكيل' : 'تم النسخ بدون تشكيل')),
    );
  }

  void _openTafsirSheet({AyahItem? focusAyah, int initialTab = 0}) {
    final pageAyahs = QuranDataService.instance.getPageAyahs(_currentPage);
    if (pageAyahs.isEmpty) return;
    AyahItem activeAyah = focusAyah ?? _selectedAyah ?? _playingAyahItem ?? pageAyahs.first;
    if (!pageAyahs.any((a) => a.surah == activeAyah.surah && a.ayah == activeAyah.ayah)) {
      activeAyah = focusAyah ?? pageAyahs.first;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _readingTheme == 'night' ? const Color(0xFF151917) : const Color(0xFFFDFBF7),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        bool downloadingBook = false;
        Map<String, String> latestTafsirMap = {};
        final Map<String, GlobalKey> tafsirItemKeys = {
          for (final a in pageAyahs) '${a.surah}:${a.ayah}': GlobalKey(),
        };
        String? lastScrolledKey;
        return StatefulBuilder(builder: (ctx, setSheetState) {
          final isDark = _readingTheme == 'night';
          final textColor = isDark ? Colors.white : const Color(0xFF1E2421);
          final subTextColor = isDark ? Colors.white70 : Colors.black54;
          final cardBg = isDark ? const Color(0xFF1E2421) : Colors.white;
          final pageIdx = pageAyahs.indexWhere((x) => x.surah == activeAyah.surah && x.ayah == activeAyah.ayah);

          Widget buildBookTab({
            required String category, // 'tafsir', 'gharib', 'irab'
            required String currentBookId,
            required int libraryTabIdx,
            required String libraryBtnLabel,
            required void Function(String picked) onPicked,
          }) {
            return FutureBuilder<String?>(
              future: category == 'tafsir'
                  ? Future.value(currentBookId)
                  : _resolveCategoryBookId(category, currentBookId),
              builder: (_, idSnap) {
                final resolvedId = idSnap.data ?? currentBookId;
                final bookName = resolvedId.isEmpty
                    ? (category == 'irab' ? 'اختر كتاب إعراب من المكتبة' : 'اختر كتاب معاني الكلمات')
                    : QuranDataService.instance.getBookDisplayName(resolvedId);

                return Column(
                  children: [
                    // شريط اختيار الكتاب وتنزيله (تصميم مريح)
                    Container(
                      margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0x44D4AF37)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.menu_book_rounded, color: Color(0xFFD4AF37), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              bookName,
                              style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 13.5),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0B3B2E),
                              foregroundColor: const Color(0xFFE5C158),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            icon: const Icon(Icons.library_books, size: 15),
                            label: Text(libraryBtnLabel, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                            onPressed: () async {
                              final picked = await Navigator.push<String>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => TafsirLibraryScreen(
                                    currentEditionId: resolvedId.isEmpty ? _selectedTafsirId : resolvedId,
                                    readingTheme: _readingTheme,
                                    initialTab: libraryTabIdx,
                                  ),
                                ),
                              );
                              if (picked != null && mounted) {
                                onPicked(picked);
                                setSheetState(() {});
                              }
                            },
                          ),
                          if (resolvedId.isNotEmpty && resolvedId != 'ar.muyassar')
                            FutureBuilder<bool>(
                              future: QuranDataService.instance.isFullTafsirDownloaded(resolvedId),
                              builder: (_, dlSnap) {
                                final downloaded = dlSnap.data == true;
                                if (downloadingBook) {
                                  return const Padding(
                                    padding: EdgeInsets.only(right: 6),
                                    child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                                  );
                                }
                                return IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: downloaded ? 'منزّل للعمل دون إنترنت' : 'تنزيل الكتاب كاملاً دون إنترنت',
                                  icon: Icon(
                                    downloaded ? Icons.download_done : Icons.download_for_offline_outlined,
                                    color: downloaded ? Colors.green : const Color(0xFFD4AF37),
                                    size: 21,
                                  ),
                                  onPressed: downloaded
                                      ? null
                                      : () async {
                                          setSheetState(() => downloadingBook = true);
                                          try {
                                            await QuranDataService.instance.downloadFullTafsir(resolvedId);
                                            if (mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text('تم تنزيل «$bookName» كاملاً للعمل دون إنترنت')),
                                              );
                                            }
                                          } catch (e) {
                                            if (mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                                            }
                                          } finally {
                                            setSheetState(() => downloadingBook = false);
                                          }
                                        },
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: idSnap.connectionState == ConnectionState.waiting
                          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E)))
                          : resolvedId.isEmpty
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.library_books_outlined, size: 42, color: Color(0xFFD4AF37)),
                                        const SizedBox(height: 10),
                                        Text(
                                          'اضغط على «$libraryBtnLabel» لاختيار وتنزيل الكتاب المناسب',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(color: subTextColor, fontSize: 14),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : FutureBuilder<Map<String, String>>(
                                  future: QuranDataService.instance.loadExtraTafsirForPage(activeAyah.page, resolvedId),
                                  builder: (_, snap) {
                                    if (snap.connectionState == ConnectionState.waiting) {
                                      return const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E)));
                                    }
                                    if (snap.hasError) {
                                      return Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(20),
                                          child: Text(
                                            'تعذر تحميل الكتاب الآن (تأكد من الاتصال بالإنترنت لتنزيله مرة واحدة).\n${snap.error}',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(color: subTextColor, fontSize: 13.5),
                                          ),
                                        ),
                                      );
                                    }
                                    final dataMap = snap.data ?? const <String, String>{};
                                    if (category == 'tafsir') {
                                      latestTafsirMap = dataMap;
                                      final activeKey = '${activeAyah.surah}:${activeAyah.ayah}';
                                      if (lastScrolledKey != activeKey) {
                                        lastScrolledKey = activeKey;
                                        WidgetsBinding.instance.addPostFrameCallback((_) {
                                          final targetCtx = tafsirItemKeys[activeKey]?.currentContext;
                                          if (targetCtx != null) {
                                            Scrollable.ensureVisible(
                                              targetCtx,
                                              duration: const Duration(milliseconds: 220),
                                              alignment: 0.04,
                                            );
                                          }
                                        });
                                      }
                                      return SingleChildScrollView(
                                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.stretch,
                                          children: [
                                            for (final a in pageAyahs)
                                              Builder(
                                                key: tafsirItemKeys['${a.surah}:${a.ayah}'],
                                                builder: (_) {
                                                  final aKey = '${a.surah}:${a.ayah}';
                                                  final isCurrent = a.surah == activeAyah.surah && a.ayah == activeAyah.ayah;
                                                  final ayahTafsir = dataMap[aKey] ?? a.muyassar;
                                                  return GestureDetector(
                                                    onTap: () {
                                                      if (!isCurrent) {
                                                        setSheetState(() => activeAyah = a);
                                                        setState(() => _selectedAyah = a);
                                                      }
                                                    },
                                                    child: Container(
                                                      margin: const EdgeInsets.only(bottom: 10),
                                                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                                                      decoration: BoxDecoration(
                                                        color: cardBg,
                                                        borderRadius: BorderRadius.circular(14),
                                                        border: Border.all(
                                                          color: isCurrent
                                                              ? const Color(0xFFD4AF37)
                                                              : (isDark ? Colors.white12 : Colors.black12),
                                                          width: isCurrent ? 1.5 : 1.0,
                                                        ),
                                                      ),
                                                      child: Column(
                                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                                        children: [
                                                          Row(
                                                            children: [
                                                              Container(
                                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                                                decoration: BoxDecoration(
                                                                  color: isCurrent
                                                                      ? const Color(0xFF0B3B2E)
                                                                      : (isDark ? const Color(0xFF10241D) : const Color(0xFFF3EFE2)),
                                                                  borderRadius: BorderRadius.circular(12),
                                                                  border: Border.all(color: const Color(0x88D4AF37)),
                                                                ),
                                                                child: Text(
                                                                  'سورة ${surahNameByNumber(a.surah)} • آية ${a.ayah}',
                                                                  style: TextStyle(
                                                                    color: isCurrent ? const Color(0xFFE5C158) : textColor,
                                                                    fontSize: 12,
                                                                    fontWeight: FontWeight.bold,
                                                                  ),
                                                                ),
                                                              ),
                                                              const Spacer(),
                                                              IconButton(
                                                                visualDensity: VisualDensity.compact,
                                                                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                                padding: EdgeInsets.zero,
                                                                tooltip: 'نسخ التفسير مع نص الآية',
                                                                icon: Icon(Icons.copy, size: 17, color: subTextColor),
                                                                onPressed: () => _copyAyah(a, withTashkeel: true, tafsir: ayahTafsir),
                                                              ),
                                                            ],
                                                          ),
                                                          const SizedBox(height: 8),
                                                          SelectableText(
                                                            ayahTafsir,
                                                            textAlign: TextAlign.justify,
                                                            style: TextStyle(
                                                              fontSize: 15.5,
                                                              height: 1.8,
                                                              color: isDark ? Colors.amber.shade100 : const Color(0xFF2B2620),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                          ],
                                        ),
                                      );
                                    }
                                    final bodyText = dataMap['${activeAyah.surah}:${activeAyah.ayah}'] ??
                                        'لا يوجد تعليق لهذه الآية تحديداً في هذا الكتاب (بعض كتب المعاني والإعراب تقتصر على الآيات التي فيها غريب أو إعراب بارز) — يمكنك اختيار آية أخرى من الشريط أعلاه أو اختيار كتاب آخر من المكتبة.';
                                    return SingleChildScrollView(
                                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(14),
                                            decoration: BoxDecoration(
                                              color: isDark ? const Color(0xFF10241D) : const Color(0xFFF3EFE2),
                                              borderRadius: BorderRadius.circular(14),
                                              border: Border.all(color: const Color(0x55D4AF37)),
                                            ),
                                            child: SelectableText(
                                              '${activeAyah.text} ﴿${activeAyah.ayah}﴾',
                                              textAlign: TextAlign.justify,
                                              style: TextStyle(fontSize: 18.5, height: 1.85, color: textColor, fontWeight: FontWeight.w500),
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Container(
                                            padding: const EdgeInsets.all(14),
                                            decoration: BoxDecoration(
                                              color: cardBg,
                                              borderRadius: BorderRadius.circular(14),
                                              border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                                            ),
                                            child: SelectableText(
                                              bodyText,
                                              textAlign: TextAlign.justify,
                                              style: TextStyle(
                                                fontSize: 15.5,
                                                height: 1.8,
                                                color: isDark ? Colors.amber.shade100 : const Color(0xFF2B2620),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                    ),
                  ],
                );
              },
            );
          }

          Widget buildMutashabihatTab() {
            final matches = QuranDataService.instance.findSimilarAyahs(activeAyah);
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0x1A00897B),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0x6600897B)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.auto_awesome, color: Color(0xFF00897B), size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'تظليل المتشابهات مباشرة على صفحات المصحف المخطوط',
                            style: TextStyle(color: textColor, fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                        Switch(
                          value: _mutashabihatMode,
                          activeColor: const Color(0xFF00897B),
                          onChanged: (_) {
                            _toggleMutashabihatMode();
                            setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: matches.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'هذه الآية فريدة ولا توجد لها آيات متطابقة أو متشابهة لفظياً في سور أخرى.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: subTextColor, fontSize: 14.5),
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                          itemCount: matches.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final m = matches[i];
                            final a = m.ayah;
                            return InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                Navigator.pop(ctx);
                                _goToPage(a.page);
                                setState(() => _selectedAyah = a);
                              },
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: m.isExact ? const Color(0xAA00897B) : const Color(0x44D4AF37),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: m.isExact ? const Color(0xFF00695C) : const Color(0xFF0B3B2E),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            'سورة ${surahNameByNumber(a.surah)} : ${a.ayah}',
                                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text('صفحة ${a.page}', style: TextStyle(color: subTextColor, fontSize: 12)),
                                        const Spacer(),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: m.isExact ? const Color(0x2800897B) : const Color(0x28D4AF37),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            m.isExact ? 'تطابق 100%' : 'تشابه ${m.similarityPercent}%',
                                            style: TextStyle(
                                              color: m.isExact ? const Color(0xFF00897B) : const Color(0xFFB58900),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(Icons.arrow_back_ios_new, size: 13, color: subTextColor),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      a.text,
                                      style: TextStyle(fontSize: 16.5, height: 1.75, color: textColor),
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

          Widget buildTajweedTab() {
            final baseStyle = TextStyle(fontSize: 20, height: 1.9, color: textColor, fontWeight: FontWeight.w500);
            final analyzed = TajweedService.instance.analyzeOfflineText(activeAyah.text, baseStyle: baseStyle);
            final spans = analyzed.$1;
            final rules = analyzed.$2;
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x55D4AF37)),
                    ),
                    child: RichText(
                      textDirection: TextDirection.rtl,
                      text: TextSpan(
                        children: [
                          ...spans,
                          TextSpan(
                            text: ' ﴿${activeAyah.ayah}﴾',
                            style: const TextStyle(fontSize: 17, color: Color(0xFFD4AF37)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        'الأحكام المستخرجة في هذه الآية (${rules.length})',
                        style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        icon: const Icon(Icons.menu_book_outlined, size: 16, color: Color(0xFF0B3B2E)),
                        label: const Text('دليل الأحكام الكامل', style: TextStyle(fontSize: 12.5, color: Color(0xFF0B3B2E), fontWeight: FontWeight.bold)),
                        onPressed: () {
                          Navigator.pop(ctx);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => TajweedScreen(
                                initialPage: activeAyah.page,
                                readingTheme: _readingTheme,
                                focusAyah: activeAyah,
                                initialTab: 1,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (rules.isEmpty)
                    Text('لا توجد أحكام تجويد بارزة مسجّلة في هذه الآية.', style: TextStyle(color: subTextColor))
                  else
                    ...rules.map((r) => Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: r.color.withOpacity(0.45)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 14,
                                height: 14,
                                margin: const EdgeInsets.only(top: 4),
                                decoration: BoxDecoration(color: r.color, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(r.nameAr, style: TextStyle(color: r.color, fontWeight: FontWeight.bold, fontSize: 14)),
                                    const SizedBox(height: 3),
                                    Text(r.descriptionAr, style: TextStyle(color: textColor, fontSize: 13, height: 1.55)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )),
                ],
              ),
            );
          }

          Widget buildAsbabTab() {
            final exact = findAsbabForAyah(activeAyah.surah, activeAyah.ayah);
            final surahItems = findAsbabForSurah(activeAyah.surah);
            final sName = surahNameByNumber(activeAyah.surah);

            Widget asbabCard(AsbabNuzulItem item, {bool highlight = false}) => Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: highlight ? const Color(0xFFD4AF37) : (isDark ? Colors.white12 : const Color(0x330B3B2E)),
                      width: highlight ? 1.5 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: highlight ? const Color(0xFF0B3B2E) : const Color(0x220B3B2E),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'سورة $sName — آية ${item.ayah}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: highlight ? const Color(0xFFE5C158) : const Color(0xFF0B3B2E),
                              ),
                            ),
                          ),
                          if (highlight) ...[
                            const SizedBox(width: 8),
                            const Text(
                              'الآية الحالية',
                              style: TextStyle(fontSize: 11, color: Color(0xFFD4AF37), fontWeight: FontWeight.bold),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        item.reason,
                        textAlign: TextAlign.justify,
                        style: TextStyle(color: textColor, fontSize: 13.5, height: 1.65),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.menu_book_outlined, size: 15, color: Color(0xFFD4AF37)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'المصدر والمرجع: ${item.source}',
                              style: TextStyle(color: subTextColor, fontSize: 11.5, height: 1.45),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (exact != null)
                    asbabCard(exact, highlight: true)
                  else
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'لا يوجد سبب نزول صحيح خاص مسجّل للآية ${activeAyah.ayah} من سورة $sName.',
                            style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 13.5, height: 1.5),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'نقتصر هنا على أسباب النزول الثابتة في الصحيحين والسنن المعتمدة مع ذكر المصدر والمرجع دون روايات ضعيفة.',
                            style: TextStyle(color: subTextColor, fontSize: 12, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                  if (surahItems.any((e) => exact == null || e.ayah != exact.ayah)) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8, top: 4),
                      child: Text(
                        'أسباب نزول أخرى صحيحة في سورة $sName (${surahItems.length})',
                        style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                    ...surahItems
                        .where((e) => exact == null || e.ayah != exact.ayah)
                        .map((e) => asbabCard(e)),
                  ],
                ],
              ),
            );
          }

          return Directionality(
            textDirection: TextDirection.rtl,
            child: DefaultTabController(
              length: 6,
              initialIndex: initialTab.clamp(0, 5),
              child: DraggableScrollableSheet(
                expand: false,
                initialChildSize: 0.66,
                maxChildSize: 0.93,
                minChildSize: 0.42,
                builder: (_, __) => Column(
                  children: [
                    // مقبض السحب العلوي — ضغطة واحدة عليه تُغلق النافذة فوراً
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.pop(ctx),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.only(top: 10, bottom: 10),
                        alignment: Alignment.center,
                        child: Container(
                          width: 48,
                          height: 5,
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white38 : Colors.black38,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                    // شريط العنوان والإجراءات السريعة على الآية
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0B3B2E),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFFD4AF37)),
                            ),
                            child: Text(
                              'سورة ${surahNameByNumber(activeAyah.surah)} : ${activeAyah.ayah}',
                              style: const TextStyle(color: Color(0xFFE5C158), fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'تلاوة الآية',
                            icon: const Icon(Icons.play_circle_fill, color: Color(0xFF0B3B2E), size: 24),
                            onPressed: () {
                              Navigator.pop(ctx);
                              if (pageIdx >= 0) _playFromAyahIndex(pageIdx);
                            },
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'ملاحظة تدبر',
                            icon: const Icon(Icons.edit_note, color: Color(0xFFD4AF37), size: 23),
                            onPressed: () => _openAyahNoteDialog(activeAyah),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'إضافة فاصل',
                            icon: const Icon(Icons.bookmark_add_outlined, color: Color(0xFF0B3B2E), size: 21),
                            onPressed: () => _openBookmarksSheet(
                              prefillNote: 'سورة ${surahNameByNumber(activeAyah.surah)} آية ${activeAyah.ayah}',
                              focusAyah: activeAyah,
                            ),
                          ),
                          PopupMenuButton<String>(
                            icon: Icon(Icons.copy, size: 19, color: subTextColor),
                            onSelected: (v) {
                              final curTafsir = latestTafsirMap['${activeAyah.surah}:${activeAyah.ayah}'] ?? activeAyah.muyassar;
                              if (v == 'tashkeel') _copyAyah(activeAyah, withTashkeel: true);
                              if (v == 'plain') _copyAyah(activeAyah, withTashkeel: false);
                              if (v == 'with_tafsir') _copyAyah(activeAyah, withTashkeel: true, tafsir: curTafsir);
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'tashkeel', child: Text('نسخ بالتشكيل')),
                              PopupMenuItem(value: 'plain', child: Text('نسخ بدون تشكيل')),
                              PopupMenuItem(value: 'with_tafsir', child: Text('نسخ مع التفسير')),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // شريط اختيار سريع لأي آية في الصفحة الحالية
                    if (pageAyahs.length > 1)
                      SizedBox(
                        height: 36,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                          itemCount: pageAyahs.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 6),
                          itemBuilder: (_, idx) {
                            final a = pageAyahs[idx];
                            final sel = a.surah == activeAyah.surah && a.ayah == activeAyah.ayah;
                            return ChoiceChip(
                              label: Text('آية ${a.ayah}', style: TextStyle(fontSize: 11.5, color: sel ? Colors.white : textColor)),
                              selected: sel,
                              selectedColor: const Color(0xFF0B3B2E),
                              backgroundColor: cardBg,
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              onSelected: (_) {
                                setSheetState(() => activeAyah = a);
                                setState(() => _selectedAyah = a);
                              },
                            );
                          },
                        ),
                      ),
                    // شريط التبويبات الخمسة (تصميم مريح)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
                      ),
                      child: TabBar(
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        labelColor: const Color(0xFF0B3B2E),
                        unselectedLabelColor: subTextColor,
                        indicatorColor: const Color(0xFFD4AF37),
                        indicatorWeight: 3,
                        labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                        labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                        unselectedLabelStyle: const TextStyle(fontSize: 12),
                        tabs: const [
                          Tab(text: 'التفسير'),
                          Tab(text: 'المعاني'),
                          Tab(text: 'الإعراب'),
                          Tab(text: 'المتشابهات'),
                          Tab(text: 'التجويد'),
                          Tab(text: 'أسباب النزول'),
                        ],
                      ),
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          buildBookTab(
                            category: 'tafsir',
                            currentBookId: _selectedTafsirId,
                            libraryTabIdx: 0,
                            libraryBtnLabel: 'المكتبة (+270)',
                            onPicked: (picked) {
                              setState(() => _selectedTafsirId = picked);
                              _storage.saveTafsirId(picked);
                            },
                          ),
                          buildBookTab(
                            category: 'gharib',
                            currentBookId: _selectedGharibId,
                            libraryTabIdx: 2,
                            libraryBtnLabel: 'كتب المعاني',
                            onPicked: (picked) {
                              setState(() => _selectedGharibId = picked);
                              _storage.saveGharibId(picked);
                            },
                          ),
                          buildBookTab(
                            category: 'irab',
                            currentBookId: _selectedIrabId,
                            libraryTabIdx: 1,
                            libraryBtnLabel: 'كتب الإعراب',
                            onPicked: (picked) {
                              setState(() => _selectedIrabId = picked);
                              _storage.saveIrabId(picked);
                            },
                          ),
                          buildMutashabihatTab(),
                          buildTajweedTab(),
                          buildAsbabTab(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        });
      },
    );
  }

  void _openReciterSheet() {
    final currentSurah = surahForPage(_currentPage);
    String? downloadingReciterId;
    int dlDone = 0;
    int dlTotal = 1;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.84,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('القراء (20 قارئاً) وإدارة التنزيل',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      Switch(
                        value: _audio.streamOnlineMode,
                        activeColor: const Color(0xFF0B3B2E),
                        onChanged: (v) {
                          setState(() => _audio.streamOnlineMode = v);
                          _storage.saveStreamOnline(v);
                          setS(() {});
                        },
                      ),
                      Text(_audio.streamOnlineMode ? 'بالنت' : 'أوفلاين', style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final r in [1, 3, 5, 999])
                        ChoiceChip(
                          label: Text(r == 999 ? 'تكرار الآية ∞' : 'تكرار $r×'),
                          selected: _audio.repeatCount == r,
                          onSelected: (_) {
                            setS(() => _audio.repeatCount = r);
                            _storage.saveRepeatCount(r);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Text('السرعة:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final rate in [0.75, 1.0, 1.25, 1.5])
                                Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: ChoiceChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text('${rate}×', style: const TextStyle(fontSize: 11)),
                                    selected: (_audio.playbackRate - rate).abs() < 0.05,
                                    onSelected: (_) {
                                      setS(() => _audio.playbackRate = rate);
                                      _audio.player.setPlaybackRate(rate);
                                      _storage.savePlaybackRate(rate);
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Text('وقف بين الآيات:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final sec in [0, 2, 4, 6, 10])
                                Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: ChoiceChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(sec == 0 ? 'بدون' : '${sec}ث', style: const TextStyle(fontSize: 11)),
                                    selected: _interAyahPauseSeconds == sec,
                                    onSelected: (_) {
                                      setS(() => _interAyahPauseSeconds = sec);
                                      setState(() => _interAyahPauseSeconds = sec);
                                      _storage.saveInterAyahPause(sec);
                                    },
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: ChoiceChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    ![0, 2, 4, 6, 10].contains(_interAyahPauseSeconds)
                                        ? 'مخصص (${_interAyahPauseSeconds}ث)'
                                        : 'مدة مخصصة',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  selected: ![0, 2, 4, 6, 10].contains(_interAyahPauseSeconds),
                                  onSelected: (_) async {
                                    final picked = await _pickCustomDurationDialog(
                                      title: 'مدة التوقف بين الآيات (بالثواني)',
                                      unit: 'ثانية',
                                      initialValue: _interAyahPauseSeconds > 0 ? _interAyahPauseSeconds : 8,
                                      min: 0,
                                      max: 120,
                                    );
                                    if (picked != null) {
                                      setS(() => _interAyahPauseSeconds = picked);
                                      setState(() => _interAyahPauseSeconds = picked);
                                      _storage.saveInterAyahPause(picked);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Text('مؤقت النوم:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final mins in [0, 10, 20, 30, 60])
                                Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: ChoiceChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(mins == 0 ? 'إيقاف' : '$mins د', style: const TextStyle(fontSize: 11)),
                                    selected: (mins == 0 && _sleepMinutesLeft == 0) || (_sleepMinutesLeft == mins && mins > 0),
                                    onSelected: (_) {
                                      _setSleepTimer(mins);
                                      setS(() {});
                                    },
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: ChoiceChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    _sleepMinutesLeft > 0 && ![10, 20, 30, 60].contains(_sleepMinutesLeft)
                                        ? 'مخصص ($_sleepMinutesLeft د)'
                                        : 'مدة مخصصة',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  selected: _sleepMinutesLeft > 0 && ![10, 20, 30, 60].contains(_sleepMinutesLeft),
                                  onSelected: (_) async {
                                    final picked = await _pickCustomDurationDialog(
                                      title: 'مؤقت النوم المخصص (بالدقائق)',
                                      unit: 'دقيقة',
                                      initialValue: _sleepMinutesLeft > 0 ? _sleepMinutesLeft : 15,
                                      min: 1,
                                      max: 300,
                                    );
                                    if (picked != null) {
                                      _setSleepTimer(picked);
                                      setS(() {});
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0B3B2E),
                        side: const BorderSide(color: Color(0xFFD4AF37)),
                      ),
                      icon: Icon(_audio.rangeRepeatEnabled ? Icons.repeat_on : Icons.repeat, size: 18),
                      label: Text(
                        _audio.rangeRepeatEnabled
                            ? 'تكرار المقطع مفعل (${surahNameByNumber(_audio.rangeSurah)} ${_audio.rangeStartAyah}-${_audio.rangeEndAyah}) • اضغط للتعديل'
                            : 'تكرار مقطع للحفظ (من آية إلى آية)',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openRangeRepeatDialog();
                      },
                    ),
                  ),
                  if (downloadingReciterId != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('جاري تنزيل سورة ${currentSurah.name}: $dlDone / $dlTotal آية...',
                              style: const TextStyle(fontSize: 12, color: Color(0xFF0B3B2E))),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(value: dlDone / dlTotal),
                        ],
                      ),
                    ),
                  const Divider(),
                  Expanded(
                    child: ListView.separated(
                      itemCount: kReciters.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final rec = kReciters[i];
                        final selected = _audio.currentReciter.id == rec.id;
                        return FutureBuilder<int>(
                          future: _audio.countDownloadedInSurah(rec, currentSurah.number),
                          builder: (_, cntSnap) {
                            final downloadedCount = cntSnap.data ?? 0;
                            final isFullSurah = downloadedCount >= currentSurah.ayahs;
                            return ListTile(
                              dense: true,
                              leading: Icon(
                                selected ? Icons.check_circle : Icons.headphones,
                                color: selected ? const Color(0xFF0B3B2E) : Colors.grey,
                              ),
                              title: Text(rec.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                '${rec.style} • سورة ${currentSurah.name}: ${isFullSurah ? "منزّلة بالكامل ✓" : "$downloadedCount / ${currentSurah.ayahs} آية"}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      isFullSurah ? Icons.download_done : Icons.download,
                                      color: isFullSurah ? Colors.green : const Color(0xFF0B3B2E),
                                    ),
                                    onPressed: downloadingReciterId != null
                                        ? null
                                        : () async {
                                            setS(() {
                                              downloadingReciterId = rec.id;
                                              dlDone = 0;
                                              dlTotal = currentSurah.ayahs;
                                            });
                                            try {
                                              await _audio.downloadSurah(rec, currentSurah, onProgress: (d, t) {
                                                setS(() {
                                                  dlDone = d;
                                                  dlTotal = t;
                                                });
                                              });
                                            } finally {
                                              setS(() => downloadingReciterId = null);
                                            }
                                          },
                                  ),
                                  if (downloadedCount > 0)
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                      onPressed: () async {
                                        await _audio.deleteReciterDownloads(rec);
                                        setS(() {});
                                      },
                                    ),
                                ],
                              ),
                              onTap: () {
                                setState(() => _audio.currentReciter = rec);
                                _storage.saveReciterId(rec.id);
                                Navigator.pop(ctx);
                                if (_isPlaying && _playingIndex >= 0) _playFromAyahIndex(_playingIndex);
                              },
                            );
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
      }),
    );
  }

  List<SurahInfo> _matchSurahsByVoiceOrText(String raw) {
    var cleaned = QuranDataService.normalizeArabic(raw)
        .replaceAll('اريد ', '')
        .replaceAll('افتح ', '')
        .replaceAll('سوره ', '')
        .replaceAll('سورة ', '')
        .trim();
    if (cleaned.length < 2) return const [];
    final noAl = cleaned.startsWith('ال') ? cleaned.substring(2) : cleaned;
    final out = <SurahInfo>[];
    for (final s in kSurahs) {
      final sn = QuranDataService.normalizeArabic(s.name);
      final snNoAl = sn.startsWith('ال') ? sn.substring(2) : sn;
      if (sn == cleaned || snNoAl == noAl || sn.contains(cleaned) || (noAl.length >= 2 && snNoAl.contains(noAl))) {
        out.add(s);
      }
    }
    return out.take(5).toList();
  }

  AyahItem? _currentHifzTarget() {
    for (final a in _pageAyahs) {
      if (!_revealedAyahKeys.contains(_ayahKey(a.surah, a.ayah))) {
        return a;
      }
    }
    return null;
  }

  void _promptNextTasmeeWords() {
    final target = _currentHifzTarget();
    if (target == null) return;
    final words = target.text.trim().split(RegExp(r'\s+'));
    if (words.isEmpty) return;
    final nextCount = (_tasmeeHintWordCount + 2).clamp(2, words.length);
    setState(() {
      _tasmeeHintWordCount = nextCount;
      _tasmeeHintText = 'تلقين (آية ${target.ayah}): ${words.take(nextCount).join(' ')}${nextCount < words.length ? ' ...' : ''}';
    });
  }

  void _openSearchSheet({bool startVoiceImmediately = false, int initialMode = 0}) {
    final ctrl = TextEditingController();
    final speech = stt.SpeechToText();
    bool listening = false;
    bool voiceInitStarted = false;
    String voiceStatus = 'اضغط الميكروفون وانطق اسم السورة أو اتلُ بداية الآية (يعمل دون نت عند توفر حزمة العربية)';
    String q = '';
    int searchMode = initialMode.clamp(0, 2); // 0=نص الآيات, 1=بالمعنى والتفسير, 2=الفهرس الموضوعي
    QuranTopic? selectedTopic;
    List<String> searchHistory = [];
    bool historyLoaded = false;
    const List<String> popularSuggestions = [
      'آية الكرسي',
      'سورة الكهف',
      'الرزق',
      'الصبر',
      'بر الوالدين',
      'التوبة',
      'السكينة',
      'الدعاء',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setS) {
          Future<void> toggleVoice() async {
            if (listening) {
              await speech.stop();
              if (ctx.mounted) {
                setS(() {
                  listening = false;
                  voiceStatus = 'تم إيقاف الاستماع';
                });
              }
              return;
            }
            final ok = await speech.initialize(
              onStatus: (st) {
                if ((st == 'done' || st == 'notListening') && ctx.mounted) {
                  setS(() => listening = false);
                }
              },
              onError: (err) {
                if (ctx.mounted) {
                  setS(() {
                    listening = false;
                    voiceStatus = 'تعذر التعرف الصوتي — تأكد من إذن الميكروفون أو حزمة العربية دون إنترنت';
                  });
                }
              },
            );
            if (!ok) {
              if (ctx.mounted) {
                setS(() => voiceStatus = 'التعرف الصوتي غير متاح على هذا الجهاز أو يحتاج إذن الميكروفون');
              }
              return;
            }
            if (ctx.mounted) {
              setS(() {
                listening = true;
                voiceStatus = 'جاري الاستماع الآن... انطق اسم السورة أو اتلُ الآية';
              });
            }
            // محاولة التعرف الصوتي دون إنترنت أولاً (onDevice: true) باستخدام حزمة العربية المثبتة على الهاتف
            String chosenLocale = 'ar_SA';
            try {
              final locales = await speech.locales();
              final arLocale = locales.where((l) => l.localeId.toLowerCase().startsWith('ar')).toList();
              if (arLocale.isNotEmpty) {
                final sa = arLocale.where((l) => l.localeId.toLowerCase().contains('sa')).toList();
                chosenLocale = sa.isNotEmpty ? sa.first.localeId : arLocale.first.localeId;
              }
            } catch (_) {}

            void handleResult(dynamic res) {
              if (!ctx.mounted) return;
              final spoken = (res.recognizedWords as String).trim();
              if (spoken.isNotEmpty) {
                ctrl.text = spoken;
                ctrl.selection = TextSelection.fromPosition(TextPosition(offset: spoken.length));
                setS(() {
                  q = spoken;
                  if (res.finalResult == true) {
                    listening = false;
                    voiceStatus = 'تم التعرف: «$spoken»';
                  }
                });
              }
            }

            bool startedOffline = false;
            try {
              await speech.listen(
                localeId: chosenLocale,
                listenMode: stt.ListenMode.search,
                partialResults: true,
                onDevice: true,
                onResult: handleResult,
              );
              startedOffline = true;
            } catch (_) {
              startedOffline = false;
            }
            if (!startedOffline) {
              if (ctx.mounted) {
                setS(() => voiceStatus = 'جاري الاستماع (للعمل دون نت: نزّل حزمة العربية من إعدادات الصوت في Google)...');
              }
              await speech.listen(
                localeId: chosenLocale,
                listenMode: stt.ListenMode.search,
                partialResults: true,
                onDevice: false,
                onResult: handleResult,
              );
            }
          }

          if (!historyLoaded) {
            historyLoaded = true;
            _storage.getSearchHistory().then((h) {
              if (ctx.mounted) setS(() => searchHistory = h);
            });
          }
          if (startVoiceImmediately && !voiceInitStarted) {
            voiceInitStarted = true;
            Future.microtask(toggleVoice);
          }

          void recordQueryToHistory(String raw) {
            final clean = raw.trim();
            if (clean.length < 2) return;
            _storage.addSearchHistory(clean).then((_) {
              _storage.getSearchHistory().then((h) {
                if (ctx.mounted) setS(() => searchHistory = h);
              });
            });
          }

          // اقتراحات الإكمال التلقائي الفورية (تظهر من أول حرفين: سجل البحث السابق أولاً ثم السور والمواضيع)
          final List<({String text, bool isHistory, bool isSurah})> autoSuggestions = [];
          final String qTrim = q.trim();
          final String qNormSug = QuranDataService.normalizeVoiceQuery(qTrim);
          if (searchMode != 2 && qNormSug.isNotEmpty) {
            final seen = <String>{};
            for (final h in searchHistory) {
              final hn = QuranDataService.normalizeVoiceQuery(h);
              if (hn.contains(qNormSug) && hn != qNormSug && seen.add(h)) {
                autoSuggestions.add((text: h, isHistory: true, isSurah: false));
                if (autoSuggestions.length >= 4) break;
              }
            }
            if (autoSuggestions.length < 6) {
              for (final s in kSurahs) {
                final sn = QuranDataService.normalizeVoiceQuery(s.name);
                if (sn.startsWith(qNormSug) || sn.contains(qNormSug)) {
                  final label = 'سورة ${s.name}';
                  if (seen.add(label)) {
                    autoSuggestions.add((text: s.name, isHistory: false, isSurah: true));
                    if (autoSuggestions.length >= 6) break;
                  }
                }
              }
            }
            if (autoSuggestions.length < 6) {
              for (final t in kQuranTopics) {
                final tn = QuranDataService.normalizeVoiceQuery(t.title);
                if (tn.contains(qNormSug) && seen.add(t.title)) {
                  autoSuggestions.add((text: t.title, isHistory: false, isSurah: false));
                  if (autoSuggestions.length >= 6) break;
                }
              }
            }
          }

          final matchedSurahs = searchMode == 0 ? _matchSurahsByVoiceOrText(q) : const <SurahInfo>[];
          final qNormUnified = QuranDataService.normalizeVoiceQuery(q);
          final matchedTopics = (searchMode == 0 && qNormUnified.length >= 2)
              ? kQuranTopics.where((t) {
                  final titleN = QuranDataService.normalizeVoiceQuery(t.title);
                  final subN = QuranDataService.normalizeVoiceQuery(t.subtitle);
                  if (titleN.contains(qNormUnified) || subN.contains(qNormUnified)) return true;
                  return t.keywords.any((kw) => QuranDataService.normalizeVoiceQuery(kw).contains(qNormUnified));
                }).take(4).toList()
              : const <QuranTopic>[];
          final results = searchMode == 0 ? QuranDataService.instance.search(q) : const <AyahItem>[];
          final searchStats = searchMode == 0
              ? QuranDataService.instance.countOccurrences(q)
              : (totalOccurrences: 0, matchedAyahs: 0);
          final semanticResults = searchMode == 1 ? QuranDataService.instance.searchByMeaning(q) : const <(AyahItem, String)>[];

          return Directionality(
            textDirection: TextDirection.rtl,
            child: SafeArea(
              top: false,
              bottom: true,
              child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.86,
                child: Column(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        speech.stop();
                        Navigator.pop(ctx);
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.only(top: 10, bottom: 6),
                        alignment: Alignment.center,
                        child: Container(
                          width: 48,
                          height: 5,
                          decoration: BoxDecoration(
                            color: Colors.black26,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: ChoiceChip(
                              label: const Center(child: Text('نص الآيات', style: TextStyle(fontSize: 12.5))),
                              selected: searchMode == 0,
                              selectedColor: const Color(0xFF0B3B2E),
                              labelStyle: TextStyle(
                                color: searchMode == 0 ? const Color(0xFFE5C158) : Colors.black87,
                                fontWeight: FontWeight.bold,
                              ),
                              onSelected: (_) => setS(() { searchMode = 0; selectedTopic = null; }),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ChoiceChip(
                              label: const Center(child: Text('بالمعنى', style: TextStyle(fontSize: 12.5))),
                              selected: searchMode == 1,
                              selectedColor: const Color(0xFF0B3B2E),
                              labelStyle: TextStyle(
                                color: searchMode == 1 ? const Color(0xFFE5C158) : Colors.black87,
                                fontWeight: FontWeight.bold,
                              ),
                              onSelected: (_) => setS(() { searchMode = 1; selectedTopic = null; }),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ChoiceChip(
                              label: const Center(child: Text('المواضيع', style: TextStyle(fontSize: 12.5))),
                              selected: searchMode == 2,
                              selectedColor: const Color(0xFF0B3B2E),
                              labelStyle: TextStyle(
                                color: searchMode == 2 ? const Color(0xFFE5C158) : Colors.black87,
                                fontWeight: FontWeight.bold,
                              ),
                              onSelected: (_) => setS(() { searchMode = 2; }),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (searchMode != 2)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: ctrl,
                              autofocus: !startVoiceImmediately && initialMode == 0 && searchMode == 0 && q.isEmpty,
                              textInputAction: TextInputAction.search,
                              onSubmitted: (val) {
                                recordQueryToHistory(val);
                                FocusScope.of(ctx).unfocus();
                              },
                              decoration: InputDecoration(
                                hintText: searchMode == 1
                                    ? 'ابحث بالمعنى أو الموضوع (الرزق، الصبر، بر الوالدين...)'
                                    : 'ابحث بكتابة أو بنطق اسم السورة أو الآية...',
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: q.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.clear, size: 18),
                                        onPressed: () {
                                          ctrl.clear();
                                          setS(() => q = '');
                                        },
                                      )
                                    : null,
                                border: const OutlineInputBorder(),
                              ),
                              onChanged: (val) => setS(() => q = val),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Material(
                            color: listening ? Colors.red.shade700 : const Color(0xFF0B3B2E),
                            shape: const CircleBorder(),
                            child: IconButton(
                              tooltip: listening ? 'إيقاف الاستماع' : 'بحث صوتي',
                              icon: Icon(
                                listening ? Icons.stop : Icons.mic,
                                color: const Color(0xFFE5C158),
                              ),
                              onPressed: toggleVoice,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (searchMode != 2)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      child: Row(
                        children: [
                          Icon(
                            listening ? Icons.graphic_eq : Icons.mic_none,
                            size: 16,
                            color: listening ? Colors.red.shade700 : const Color(0xFF0B3B2E),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              voiceStatus,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: listening ? Colors.red.shade700 : Colors.black54,
                                fontWeight: listening ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (autoSuggestions.isNotEmpty)
                      SizedBox(
                        height: 40,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          itemCount: autoSuggestions.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 6),
                          itemBuilder: (_, i) {
                            final sug = autoSuggestions[i];
                            return ActionChip(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: sug.isHistory ? const Color(0x22D4AF37) : const Color(0x140B3B2E),
                              avatar: Icon(
                                sug.isHistory
                                    ? Icons.history
                                    : (sug.isSurah ? Icons.menu_book : Icons.auto_awesome),
                                size: 15,
                                color: const Color(0xFF0B3B2E),
                              ),
                              label: Text(
                                sug.isSurah ? 'سورة ${sug.text}' : sug.text,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF0B3B2E), fontWeight: FontWeight.w600),
                              ),
                              onPressed: () {
                                ctrl.text = sug.text;
                                ctrl.selection = TextSelection.fromPosition(TextPosition(offset: sug.text.length));
                                recordQueryToHistory(sug.text);
                                setS(() => q = sug.text);
                              },
                            );
                          },
                        ),
                      ),
                    if (searchMode != 2 && qTrim.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (searchHistory.isNotEmpty) ...[
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(Icons.history, size: 15, color: Color(0xFF0B3B2E)),
                                      SizedBox(width: 4),
                                      Text('عمليات البحث السابقة', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0B3B2E))),
                                    ],
                                  ),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                                      minimumSize: const Size(0, 26),
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () async {
                                      await _storage.clearSearchHistory();
                                      if (ctx.mounted) setS(() => searchHistory = []);
                                    },
                                    child: const Text('مسح السجل', style: TextStyle(fontSize: 11.5, color: Colors.redAccent)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: searchHistory.map((item) {
                                  return InputChip(
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: const Color(0x18D4AF37),
                                    label: Text(item, style: const TextStyle(fontSize: 12, color: Color(0xFF0B3B2E))),
                                    onPressed: () {
                                      ctrl.text = item;
                                      ctrl.selection = TextSelection.fromPosition(TextPosition(offset: item.length));
                                      recordQueryToHistory(item);
                                      setS(() => q = item);
                                    },
                                    onDeleted: () async {
                                      await _storage.removeSearchHistory(item);
                                      final updated = await _storage.getSearchHistory();
                                      if (ctx.mounted) setS(() => searchHistory = updated);
                                    },
                                    deleteIconColor: Colors.black45,
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 8),
                            ],
                            const Text('مقترحات سريعة:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.black54)),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: popularSuggestions.map((sug) {
                                return ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor: const Color(0x100B3B2E),
                                  label: Text(sug, style: const TextStyle(fontSize: 11.5, color: Color(0xFF0B3B2E))),
                                  onPressed: () {
                                    ctrl.text = sug;
                                    ctrl.selection = TextSelection.fromPosition(TextPosition(offset: sug.length));
                                    recordQueryToHistory(sug);
                                    setS(() => q = sug);
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    if (matchedTopics.isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        color: const Color(0x18D4AF37),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text('مواضيع ذات صلة:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0B3B2E))),
                            ...matchedTopics.map((topic) => ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  avatar: Icon(topic.icon, size: 15, color: const Color(0xFF0B3B2E)),
                                  label: Text(topic.title, style: const TextStyle(fontSize: 11.5)),
                                  onPressed: () => setS(() {
                                    searchMode = 2;
                                    selectedTopic = topic;
                                  }),
                                )),
                          ],
                        ),
                      ),
                    if (matchedSurahs.isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        color: const Color(0x180B3B2E),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: matchedSurahs.map((s) {
                            return ActionChip(
                              avatar: const Icon(Icons.menu_book, size: 16, color: Color(0xFFE5C158)),
                              backgroundColor: const Color(0xFF0B3B2E),
                              label: Text('سورة ${s.name} (ص ${s.startPage})',
                                  style: const TextStyle(color: Colors.white, fontSize: 12)),
                              onPressed: () {
                                recordQueryToHistory(q.trim().isNotEmpty ? q.trim() : s.name);
                                speech.stop();
                                Navigator.pop(ctx);
                                _goToPage(s.startPage);
                              },
                            );
                          }).toList(),
                        ),
                      ),
                    if (searchMode == 0 && q.trim().length >= 2 && (searchStats.totalOccurrences > 0 || searchStats.matchedAyahs > 0))
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        color: const Color(0x1AD4AF37),
                        child: Row(
                          children: [
                            const Icon(Icons.analytics_outlined, size: 17, color: Color(0xFF0B3B2E)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                searchStats.totalOccurrences > 0
                                    ? 'تكررت «${q.trim()}» (${searchStats.totalOccurrences}) مرة في (${searchStats.matchedAyahs}) آية'
                                    : 'عدد الآيات المطابقة: (${searchStats.matchedAyahs}) آية',
                                style: const TextStyle(
                                  color: Color(0xFF0B3B2E),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const Divider(height: 1),
                    Expanded(
                      child: searchMode == 2
                          ? (selectedTopic == null
                              ? ListView.separated(
                                  padding: const EdgeInsets.all(12),
                                  itemCount: kQuranTopics.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                                  itemBuilder: (_, i) {
                                    final topic = kQuranTopics[i];
                                    return Card(
                                      elevation: 1,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                        side: const BorderSide(color: Color(0x44D4AF37)),
                                      ),
                                      child: ListTile(
                                        leading: CircleAvatar(
                                          backgroundColor: const Color(0xFF0B3B2E),
                                          child: Icon(topic.icon, color: const Color(0xFFE5C158), size: 20),
                                        ),
                                        title: Text(topic.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
                                        subtitle: Text(topic.subtitle, style: const TextStyle(fontSize: 12)),
                                        trailing: const Icon(Icons.arrow_back_ios_new, size: 15, color: Color(0xFF0B3B2E)),
                                        onTap: () => setS(() => selectedTopic = topic),
                                      ),
                                    );
                                  },
                                )
                              : Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      color: const Color(0x180B3B2E),
                                      child: Row(
                                        children: [
                                          IconButton(
                                            visualDensity: VisualDensity.compact,
                                            icon: const Icon(Icons.arrow_forward, color: Color(0xFF0B3B2E)),
                                            onPressed: () => setS(() => selectedTopic = null),
                                          ),
                                          Expanded(
                                            child: Text(
                                              selectedTopic!.title,
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0B3B2E)),
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: () {
                                              ctrl.text = selectedTopic!.keywords.first;
                                              setS(() {
                                                q = selectedTopic!.keywords.first;
                                                searchMode = 1;
                                                selectedTopic = null;
                                              });
                                            },
                                            child: const Text('توسيع في التفسير', style: TextStyle(fontSize: 12)),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Expanded(
                                      child: ListView.separated(
                                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                                        itemCount: selectedTopic!.featuredAyahs.length,
                                        separatorBuilder: (_, __) => const Divider(height: 1),
                                        itemBuilder: (_, i) {
                                          final ref = selectedTopic!.featuredAyahs[i];
                                          final a = QuranDataService.instance.getAyahBySurahAndNum(ref.$1, ref.$2);
                                          if (a == null) return const SizedBox.shrink();
                                          return ListTile(
                                            title: Text(a.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                                            subtitle: Text(
                                              'سورة ${surahNameByNumber(a.surah)} • آية ${a.ayah} • صفحة ${a.page}\n${a.muyassar}',
                                              maxLines: 3,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12),
                                            ),
                                            isThreeLine: true,
                                            trailing: IconButton(
                                              tooltip: 'نسخ الآية',
                                              icon: const Icon(Icons.copy, size: 19, color: Color(0xFF0B3B2E)),
                                              onPressed: () => _openCopyAyahDialog(a),
                                            ),
                                            onTap: () {
                                              speech.stop();
                                              Navigator.pop(ctx);
                                              _goToPage(a.page);
                                              Future.delayed(const Duration(milliseconds: 220), () {
                                                if (mounted) setState(() => _selectedAyah = a);
                                              });
                                            },
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ))
                          : searchMode == 1
                              ? (semanticResults.isEmpty
                                  ? Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(20),
                                        child: Text(
                                          q.length < 2
                                              ? 'ابحث بأي معنى أو موضوع دون إنترنت (مثل: بر الوالدين، الرزق، الصبر، السكينة، التوبة، الدعاء...)'
                                              : 'لا توجد نتائج مطابقة — جرّب كلمة أقرب أو تصفّح تبويب «المواضيع»',
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    )
                                  : ListView.separated(
                                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                                      itemCount: semanticResults.length,
                                      separatorBuilder: (_, __) => const Divider(height: 1),
                                      itemBuilder: (_, i) {
                                        final item = semanticResults[i];
                                        final a = item.$1;
                                        return ListTile(
                                          title: Text(a.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                                          subtitle: Text(
                                            'سورة ${surahNameByNumber(a.surah)} • آية ${a.ayah} • صفحة ${a.page}\n${item.$2}',
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 12),
                                          ),
                                          isThreeLine: true,
                                          trailing: IconButton(
                                            tooltip: 'نسخ الآية',
                                            icon: const Icon(Icons.copy, size: 19, color: Color(0xFF0B3B2E)),
                                            onPressed: () => _openCopyAyahDialog(a),
                                          ),
                                          onTap: () {
                                            recordQueryToHistory(q);
                                            speech.stop();
                                            Navigator.pop(ctx);
                                            _goToPage(a.page);
                                            Future.delayed(const Duration(milliseconds: 220), () {
                                              if (mounted) setState(() => _selectedAyah = a);
                                            });
                                          },
                                        );
                                      },
                                    ))
                              : (results.isEmpty
                                  ? Center(
                                      child: Text(
                                        q.length < 2
                                            ? 'اكتب أو اضغط الميكروفون وانطق اسم السورة أو بداية الآية'
                                            : (matchedSurahs.isNotEmpty ? 'اختر السورة من الأعلى' : 'لا توجد نتائج مطابقة'),
                                        textAlign: TextAlign.center,
                                      ),
                                    )
                                  : ListView.separated(
                                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                                      itemCount: results.length,
                                      separatorBuilder: (_, __) => const Divider(height: 1),
                                      itemBuilder: (_, i) {
                                        final a = results[i];
                                        return ListTile(
                                          title: Text(a.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                                          subtitle: Text('سورة ${surahNameByNumber(a.surah)} • آية ${a.ayah} • صفحة ${a.page}'),
                                          trailing: IconButton(
                                            tooltip: 'نسخ الآية',
                                            icon: const Icon(Icons.copy, size: 19, color: Color(0xFF0B3B2E)),
                                            onPressed: () => _openCopyAyahDialog(a),
                                          ),
                                          onTap: () {
                                            recordQueryToHistory(q);
                                            speech.stop();
                                            Navigator.pop(ctx);
                                            _goToPage(a.page);
                                            Future.delayed(const Duration(milliseconds: 220), () {
                                              if (mounted) setState(() => _selectedAyah = a);
                                            });
                                          },
                                        );
                                      },
                                    )),
                    ),
                  ],
                ),
              ),
              ),
            ),
          );
        });
      },
    ).whenComplete(() {
      speech.stop();
      ctrl.dispose();
    });
  }

  Color _bookmarkCatColor(String cat) {
    switch (cat) {
      case 'ختمة':
        return const Color(0xFF0B3B2E);
      case 'حفظ':
        return const Color(0xFFB8860B);
      case 'مراجعة':
        return const Color(0xFF1565C0);
      case 'تدبر':
        return const Color(0xFF6A1B9A);
      case 'مفضلة':
        return const Color(0xFF8E1C1C);
      default:
        return const Color(0xFF0B3B2E);
    }
  }

  void _openBookmarksSheet({String? prefillNote, AyahItem? focusAyah}) {
    final noteCtrl = TextEditingController(text: prefillNote ?? '');
    String selectedCat = 'حفظ';
    String filterCat = 'الكل';
    const cats = ['ختمة', 'حفظ', 'مراجعة', 'تدبر', 'مفضلة'];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final filtered = filterCat == 'الكل'
            ? _bookmarks
            : _bookmarks.where((b) => b.category == filterCat).toList();
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  focusAyah != null
                      ? 'الفواصل الملونة (${surahNameByNumber(focusAyah.surah)} : آية ${focusAyah.ayah})'
                      : 'الفواصل المرجعية الملونة (صفحة $_currentPage)',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: cats.map((c) {
                    final col = _bookmarkCatColor(c);
                    return ChoiceChip(
                      avatar: CircleAvatar(backgroundColor: col, radius: 6),
                      label: Text(c),
                      selected: selectedCat == c,
                      selectedColor: col.withOpacity(0.22),
                      onSelected: (_) => setS(() => selectedCat = c),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    hintText: 'ملاحظة اختيارية...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _bookmarkCatColor(selectedCat),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.bookmark_add),
                    label: Text('حفظ فاصل «$selectedCat» على صفحة $_currentPage'),
                    onPressed: () {
                      final bm = BookmarkItem(
                        id: DateTime.now().millisecondsSinceEpoch.toString(),
                        page: _currentPage,
                        category: selectedCat,
                        note: noteCtrl.text.trim(),
                        createdAt: DateTime.now().millisecondsSinceEpoch,
                        surah: focusAyah?.surah,
                        ayah: focusAyah?.ayah,
                      );
                      setState(() => _bookmarks.insert(0, bm));
                      setS(() {});
                      _storage.saveBookmarks(_bookmarks);
                      noteCtrl.clear();
                    },
                  ),
                ),
                const Divider(),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final fc in ['الكل', ...cats])
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: FilterChip(
                            label: Text(fc, style: const TextStyle(fontSize: 12)),
                            selected: filterCat == fc,
                            onSelected: (_) => setS(() => filterCat = fc),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 210,
                  child: filtered.isEmpty
                      ? const Center(child: Text('لا توجد فواصل محفوظة في هذا التصنيف'))
                      : ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final b = filtered[i];
                            final col = _bookmarkCatColor(b.category);
                            final refAyah = (b.surah != null && b.ayah != null)
                                ? ' • آية ${b.ayah}'
                                : '';
                            return ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                backgroundColor: col,
                                child: Text('${b.page}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                              ),
                              title: Text('${b.category} — سورة ${surahForPage(b.page).name}$refAyah'),
                              subtitle: b.note.isNotEmpty ? Text(b.note) : null,
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red),
                                onPressed: () {
                                  setState(() => _bookmarks.removeWhere((x) => x.id == b.id));
                                  setS(() {});
                                  _storage.saveBookmarks(_bookmarks);
                                },
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                _goToPage(b.page);
                                if (b.surah != null && b.ayah != null) {
                                  final found = QuranDataService.instance.findAyah(b.page, b.surah!, b.ayah!);
                                  if (found != null) {
                                    setState(() => _selectedAyah = found);
                                    _recordStoppedAyah(found);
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
        );
      }),
    );
  }

  void _openPagesDownloadDialog() {
    bool downloading = false;
    bool downloadingPlain = false;
    int done = PageImageService.instance.countOfflinePages();
    final int plainTotal = PageImageService.kPlainVariantPages.length;
    int plainDone = PageImageService.instance.countOfflinePlainPages();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final busy = downloading || downloadingPlain;
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('تنزيل صفحات المصحف (دون نت)'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('المصحف الأساسي (بدون رسم): $done / 604'),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: done / 604.0, color: const Color(0xFF0B3B2E)),
                  const SizedBox(height: 14),
                  Text('صفحات الرسم فقط (لا يعيد تحميل البقية): $plainDone / $plainTotal'),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: plainTotal > 0 ? plainDone / plainTotal : 1.0,
                    color: const Color(0xFFD4AF37),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'عند تنزيل نسخة الرسم يتم تحميل الصفحات الـ 17 التي تحتوي على رسم فقط، بينما تُقرأ بقية الصفحات من النسخة المحفوظة دون إعادة تنزيل.',
                    style: TextStyle(fontSize: 11.5, color: Colors.black54),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    if (busy) PageImageService.instance.cancelDownloadAll();
                    Navigator.pop(ctx);
                  },
                  child: Text(busy ? 'إيقاف وإغلاق' : 'إغلاق'),
                ),
                if (!busy && plainDone < plainTotal)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0B3B2E),
                      side: const BorderSide(color: Color(0xFFD4AF37)),
                    ),
                    onPressed: () async {
                      setD(() => downloadingPlain = true);
                      await PageImageService.instance.downloadPlainVariantPages(
                        onProgress: (d, t) {
                          if (ctx.mounted) setD(() => plainDone = d);
                        },
                      );
                      if (ctx.mounted) setD(() => downloadingPlain = false);
                    },
                    child: const Text('تنزيل صفحات الرسم (17)'),
                  ),
                if (!busy && done < 604)
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
                    onPressed: () async {
                      setD(() => downloading = true);
                      await PageImageService.instance.downloadAllPages(
                        onProgress: (d, t) {
                          if (ctx.mounted) setD(() => done = d);
                        },
                      );
                      if (ctx.mounted) setD(() => downloading = false);
                    },
                    child: const Text('تنزيل الأساسي (604)'),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _toWesternDigits(String s) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    const fa = '۰۱۲۳۴۵۶۷۸۹';
    var out = s;
    for (int i = 0; i < 10; i++) {
      out = out.replaceAll(ar[i], '$i').replaceAll(fa[i], '$i');
    }
    return out;
  }

  int? _resolveQuickJumpPage(String raw) {
    final cleaned = _toWesternDigits(raw).trim();
    if (cleaned.isEmpty) return null;
    final norm = QuranDataService.normalizeArabic(cleaned);
    final numMatch = RegExp(r'\d+').firstMatch(cleaned);
    final numVal = numMatch != null ? int.tryParse(numMatch.group(0)!) : null;

    if (numVal != null) {
      if (norm.contains('جزء') || norm.startsWith('ج ')) {
        if (numVal >= 1 && numVal <= 30) return kJuzStartPages[numVal - 1];
      }
      if (norm.contains('حزب') || norm.startsWith('ح ')) {
        if (numVal >= 1 && numVal <= 60) return kHizbStartPages[numVal - 1];
      }
      if (norm.contains('صفح') || norm.contains('ص ') || RegExp(r'^\d+$').hasMatch(cleaned)) {
        if (numVal >= 1 && numVal <= 604) return numVal;
      }
      if (norm.contains('سور') && numVal >= 1 && numVal <= 114) {
        return kSurahs[numVal - 1].startPage;
      }
    }

    final surahQuery = norm.replaceFirst(RegExp(r'^سوره\s*'), '').trim();
    if (surahQuery.isNotEmpty) {
      for (final s in kSurahs) {
        if (QuranDataService.normalizeArabic(s.name) == surahQuery) return s.startPage;
      }
      for (final s in kSurahs) {
        if (QuranDataService.normalizeArabic(s.name).contains(surahQuery)) return s.startPage;
      }
    }
    return null;
  }

  List<MapEntry<String, int>> _quickJumpSuggestions(String raw) {
    final cleaned = _toWesternDigits(raw).trim();
    if (cleaned.isEmpty) return const [];
    final norm = QuranDataService.normalizeArabic(cleaned);
    final res = <MapEntry<String, int>>[];
    final numMatch = RegExp(r'\d+').firstMatch(cleaned);
    final numVal = numMatch != null ? int.tryParse(numMatch.group(0)!) : null;

    if (numVal != null) {
      if (numVal >= 1 && numVal <= 604) {
        final s = surahForPage(numVal);
        res.add(MapEntry('صفحة $numVal — سورة ${s.name}', numVal));
      }
      if (numVal >= 1 && numVal <= 30) {
        res.add(MapEntry('الجزء $numVal (صفحة ${kJuzStartPages[numVal - 1]})', kJuzStartPages[numVal - 1]));
      }
      if (numVal >= 1 && numVal <= 60) {
        res.add(MapEntry('الحزب $numVal (صفحة ${kHizbStartPages[numVal - 1]})', kHizbStartPages[numVal - 1]));
      }
      if (numVal >= 1 && numVal <= 114) {
        final s = kSurahs[numVal - 1];
        res.add(MapEntry('سورة ${s.name} ($numVal) — صفحة ${s.startPage}', s.startPage));
      }
    }

    final surahQuery = norm.replaceFirst(RegExp(r'^سوره\s*'), '').trim();
    if (surahQuery.isNotEmpty && !RegExp(r'^\d+$').hasMatch(cleaned)) {
      for (final s in kSurahs) {
        if (QuranDataService.normalizeArabic(s.name).contains(surahQuery)) {
          res.add(MapEntry('سورة ${s.name} (${s.type}) — صفحة ${s.startPage}', s.startPage));
          if (res.length >= 6) break;
        }
      }
    }
    return res;
  }

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  AyahItem? _getDailyAyah() {
    final now = DateTime.now();
    final dayOfYear = now.difference(DateTime(now.year, 1, 1)).inDays;
    final ref = _kDailyAyahRefs[dayOfYear % _kDailyAyahRefs.length];
    return QuranDataService.instance.getAyahBySurahAndNum(ref.$1, ref.$2);
  }

  Future<void> _checkStartupTools() async {
    final today = _todayKey();
    final wirdOn = await _storage.getWirdReminderEnabled();
    final kahfOn = await _storage.getFridayKahfReminder();
    final lastDismiss = await _storage.getLastWirdDismissDate();
    if (wirdOn && lastDismiss != today && mounted) {
      final now = DateTime.now();
      final remH = await _storage.getWirdReminderHour();
      final remM = await _storage.getWirdReminderMinute();
      final reachedTime = now.hour > remH || (now.hour == remH && now.minute >= remM);
      if (kahfOn && now.weekday == DateTime.friday) {
        setState(() {
          _wirdReminderIsKahf = true;
          _wirdReminderBannerText = 'جمعة مباركة • لا تنسَ قراءة سورة الكهف اليوم';
        });
      } else if (reachedTime) {
        setState(() {
          _wirdReminderIsKahf = false;
          _wirdReminderBannerText = 'حان موعد وردك اليومي من القرآن الكريم • صفحة $_currentPage';
        });
      }
    }
    final showDaily = await _storage.getShowDailyAyahOnOpen();
    final lastDaily = await _storage.getLastDailyAyahShownDate();
    if (showDaily && lastDaily != today && mounted) {
      await _storage.saveLastDailyAyahShownDate(today);
      Future.delayed(const Duration(milliseconds: 650), () {
        if (mounted) _openDailyAyahDialog();
      });
    }
  }

  Future<void> _openWirdReminderDialog() async {
    bool enabled = await _storage.getWirdReminderEnabled();
    int hour = await _storage.getWirdReminderHour();
    int minute = await _storage.getWirdReminderMinute();
    List<int> weekdays = List<int>.from(await _storage.getWirdWeekdays());
    bool fridayKahf = await _storage.getFridayKahfReminder();
    final plans = await _storage.getKhatmahPlans();
    final int targetPage = plans.isNotEmpty ? plans.first.currentPage.clamp(1, 604) : _currentPage;
    if (!mounted) return;

    const dayLabels = [
      (6, 'سبت'),
      (7, 'أحد'),
      (1, 'إثنين'),
      (2, 'ثلاثاء'),
      (3, 'أربعاء'),
      (4, 'خميس'),
      (5, 'جمعة'),
    ];

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final timeLabel = '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('تذكير الورد اليومي (إشعار محلي)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: const Color(0xFF0B3B2E),
                      title: const Text('تفعيل إشعار الورد اليومي'),
                      subtitle: const Text('يصل إشعار يومي في الوقت المحدد ويفتح صفحة وردك مباشرة'),
                      value: enabled,
                      onChanged: (v) => setD(() => enabled = v),
                    ),
                    if (enabled) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.access_time, color: Color(0xFF0B3B2E)),
                        title: const Text('وقت التذكير'),
                        trailing: Chip(
                          label: Text(timeLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
                          backgroundColor: const Color(0x22D4AF37),
                        ),
                        onTap: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay(hour: hour, minute: minute),
                          );
                          if (picked != null) {
                            setD(() {
                              hour = picked.hour;
                              minute = picked.minute;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 6),
                      const Text('أيام التذكير:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final d in dayLabels)
                            FilterChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(d.$2, style: const TextStyle(fontSize: 11.5)),
                              selected: weekdays.contains(d.$1),
                              selectedColor: const Color(0xFFE5C158),
                              onSelected: (sel) {
                                setD(() {
                                  if (sel) {
                                    if (!weekdays.contains(d.$1)) weekdays.add(d.$1);
                                  } else if (weekdays.length > 1) {
                                    weekdays.remove(d.$1);
                                  }
                                });
                              },
                            ),
                        ],
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeColor: const Color(0xFF0B3B2E),
                        title: const Text('تذكير سورة الكهف يوم الجمعة'),
                        value: fridayKahf,
                        onChanged: (v) => setD(() => fridayKahf = v),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
                  onPressed: () async {
                    await _storage.saveWirdReminderEnabled(enabled);
                    await _storage.saveWirdReminderTime(hour, minute);
                    await _storage.saveWirdWeekdays(weekdays);
                    await _storage.saveFridayKahfReminder(fridayKahf);
                    await NativeBridgeService.instance.scheduleWirdReminder(
                      enabled: enabled,
                      hour: hour,
                      minute: minute,
                      weekdays: weekdays,
                      targetPage: targetPage,
                      title: 'حان موعد وردك القرآني اليومي',
                      body: 'اضغط لفتح مصحف العابد عند صفحة $targetPage — أحبّ الأعمال إلى الله أدومها وإن قلّ.',
                    );
                    if (!enabled && mounted) {
                      setState(() => _wirdReminderBannerText = '');
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(enabled ? 'تم جدولة إشعار الورد اليومي ($timeLabel) ✓' : 'تم إيقاف تذكير الورد اليومي')),
                      );
                    }
                  },
                  child: const Text('حفظ'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openBackupRestoreDialog() async {
    final importCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('النسخ الاحتياطي والاستعادة', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'احفظ نسخة احتياطية من علاماتك المرجعية وملاحظات التدبر وخطط الختمة وعداد التسبيح وكافة إعداداتك في ملف JSON مدمج.',
                  style: TextStyle(fontSize: 13, height: 1.5),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0B3B2E),
                    foregroundColor: const Color(0xFFE5C158),
                  ),
                  icon: const Icon(Icons.upload_file),
                  label: const Text('تصدير ومشاركة ملف النسخة الاحتياطية'),
                  onPressed: () async {
                    await BackupService.shareBackupFile();
                  },
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('نسخ نص النسخة الاحتياطية للحافظة'),
                  onPressed: () async {
                    final jsonStr = await BackupService.exportJsonString();
                    await Clipboard.setData(ClipboardData(text: jsonStr));
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ النسخة الاحتياطية إلى الحافظة ✓')),
                      );
                    }
                  },
                ),
                const Divider(height: 24),
                const Text(
                  'لاستعادة نسخة سابقة، الصق نص النسخة الاحتياطية هنا:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: importCtrl,
                  maxLines: 4,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    hintText: '{"format": "mushaf_alabad_backup_v1", ...}',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD4AF37),
                    foregroundColor: const Color(0xFF0B3B2E),
                  ),
                  icon: const Icon(Icons.restore),
                  label: const Text('استعادة البيانات الآن', style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () async {
                    final (ok, msg) = await BackupService.importFromJsonString(importCtrl.text);
                    if (ctx.mounted && ok) Navigator.pop(ctx);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                      if (ok) _initAll();
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          ],
        ),
      ),
    );
  }

  Future<void> _openDailyAyahDialog() async {
    final ayah = _getDailyAyah();
    if (ayah == null) return;
    bool autoShow = await _storage.getShowDailyAyahOnOpen();
    if (!mounted) return;
    final sName = surahNameByNumber(ayah.surah);

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: Color(0xFFD4AF37), width: 1.5),
            ),
            title: Row(
              children: [
                const Icon(Icons.wb_sunny_outlined, color: Color(0xFFD4AF37)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('آية اليوم • سورة $sName (${ayah.ayah})',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0B3B2E))),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAF4E4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0x88D4AF37)),
                    ),
                    child: Text(
                      '﴿${ayah.text}﴾',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, height: 1.8, fontWeight: FontWeight.w600, color: Color(0xFF1A1610)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    ayah.muyassar,
                    style: const TextStyle(fontSize: 13.5, height: 1.6, color: Colors.black87),
                  ),
                  const Divider(height: 18),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeColor: const Color(0xFF0B3B2E),
                    title: const Text('إظهار آية اليوم تلقائياً عند فتح التطبيق', style: TextStyle(fontSize: 12.5)),
                    value: autoShow,
                    onChanged: (v) async {
                      setD(() => autoShow = v);
                      await _storage.saveShowDailyAyahOnOpen(v);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton.icon(
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('نسخ الآية والتفسير'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _copyAyah(ayah, withTashkeel: true, tafsir: ayah.muyassar);
                },
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
                icon: const Icon(Icons.menu_book, size: 18),
                label: const Text('الانتقال للآية'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _goToPage(ayah.page);
                  Future.delayed(const Duration(milliseconds: 220), () {
                    if (mounted) setState(() => _selectedAyah = ayah);
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openHifzRangeRepeatSheet() {
    if (_pageAyahs.isEmpty) return;
    int startIdx = 0;
    int endIdx = (_pageAyahs.length - 1).clamp(0, 4);
    int repeatTimes = 5;
    int pauseSec = _hifzPauseSeconds;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final startAyah = _pageAyahs[startIdx];
          final endAyah = _pageAyahs[endIdx];
          return Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: Container(
                        width: 48, height: 5,
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                  ),
                  Text('التكرار للحفظ بالمقطع • صفحة $_currentPage',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0B3B2E))),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: startIdx,
                          decoration: const InputDecoration(labelText: 'من آية', border: OutlineInputBorder(), isDense: true),
                          items: List.generate(_pageAyahs.length, (i) {
                            final a = _pageAyahs[i];
                            return DropdownMenuItem(value: i, child: Text('${surahNameByNumber(a.surah)} (${a.ayah})', overflow: TextOverflow.ellipsis));
                          }),
                          onChanged: (v) {
                            if (v == null) return;
                            setS(() {
                              startIdx = v;
                              if (endIdx < startIdx) endIdx = startIdx;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: endIdx,
                          decoration: const InputDecoration(labelText: 'إلى آية', border: OutlineInputBorder(), isDense: true),
                          items: List.generate(_pageAyahs.length, (i) {
                            final a = _pageAyahs[i];
                            return DropdownMenuItem(value: i, child: Text('${surahNameByNumber(a.surah)} (${a.ayah})', overflow: TextOverflow.ellipsis));
                          }),
                          onChanged: (v) {
                            if (v == null) return;
                            setS(() {
                              endIdx = v;
                              if (startIdx > endIdx) startIdx = endIdx;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text('عدد مرات تكرار المقطع:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final r in [3, 5, 10, 20])
                        ChoiceChip(
                          label: Text('$r مرات'),
                          selected: repeatTimes == r,
                          selectedColor: const Color(0xFFE5C158),
                          onSelected: (_) => setS(() => repeatTimes = r),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('سكتة للترديد خلف القارئ بعد كل آية:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final s in [0, 2, 4, 6])
                        ChoiceChip(
                          label: Text(s == 0 ? 'بدون سكتة' : '$s ثوانٍ'),
                          selected: pauseSec == s,
                          selectedColor: const Color(0xFFE5C158),
                          onSelected: (_) => setS(() => pauseSec = s),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      if (_audio.rangeRepeatEnabled)
                        OutlinedButton(
                          onPressed: () {
                            _audio.clearRangeRepeat();
                            setState(() => _hifzPauseSeconds = 0);
                            Navigator.pop(ctx);
                          },
                          child: const Text('إيقاف التكرار'),
                        ),
                      const Spacer(),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('بدء تكرار المقطع'),
                        onPressed: () {
                          _audio.setRangeRepeat(
                            surah: startAyah.surah,
                            startAyah: startAyah.ayah,
                            endAyah: endAyah.surah == startAyah.surah ? endAyah.ayah : startAyah.ayah,
                            repeatTimes: repeatTimes,
                          );
                          setState(() => _hifzPauseSeconds = pauseSec);
                          Navigator.pop(ctx);
                          _playFromAyahIndex(startIdx);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openShareRangeCardSheet() {
    if (_pageAyahs.isEmpty) return;
    int startIdx = 0;
    int endIdx = (_pageAyahs.length - 1).clamp(0, 2);
    bool withFrame = true;
    bool withTafsir = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: GestureDetector(
                    onTap: () => Navigator.pop(ctx),
                    child: Container(
                      width: 48, height: 5,
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4)),
                    ),
                  ),
                ),
                Text('مشاركة مقطع آيات بخط العابد • صفحة $_currentPage',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5, color: Color(0xFF0B3B2E))),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: startIdx,
                        decoration: const InputDecoration(labelText: 'من آية', border: OutlineInputBorder(), isDense: true),
                        items: List.generate(_pageAyahs.length, (i) {
                          final a = _pageAyahs[i];
                          return DropdownMenuItem(value: i, child: Text('${surahNameByNumber(a.surah)} (${a.ayah})', overflow: TextOverflow.ellipsis));
                        }),
                        onChanged: (v) {
                          if (v == null) return;
                          setS(() {
                            startIdx = v;
                            if (endIdx < startIdx) endIdx = startIdx;
                            if (endIdx - startIdx > 5) endIdx = startIdx + 5;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: endIdx,
                        decoration: const InputDecoration(labelText: 'إلى آية (حتى 6 آيات)', border: OutlineInputBorder(), isDense: true),
                        items: List.generate(_pageAyahs.length, (i) {
                          final a = _pageAyahs[i];
                          return DropdownMenuItem(value: i, child: Text('${surahNameByNumber(a.surah)} (${a.ayah})', overflow: TextOverflow.ellipsis));
                        }),
                        onChanged: (v) {
                          if (v == null) return;
                          setS(() {
                            endIdx = v;
                            if (startIdx > endIdx) startIdx = endIdx;
                            if (endIdx - startIdx > 5) startIdx = endIdx - 5;
                          });
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeColor: const Color(0xFF0B3B2E),
                  title: const Text('إطار ذهبي فاخر للبطاقة'),
                  value: withFrame,
                  onChanged: (v) => setS(() => withFrame = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeColor: const Color(0xFF0B3B2E),
                  title: const Text('إرفاق التفسير الميسر أسفل المقطع'),
                  value: withTafsir,
                  onChanged: (v) => setS(() => withTafsir = v),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
                    icon: const Icon(Icons.share),
                    label: const Text('توليد ومشاركة البطاقة بخط العابد'),
                    onPressed: () {
                      final items = _pageAyahs.sublist(startIdx, endIdx + 1);
                      Navigator.pop(ctx);
                      _shareAyahRangeCard(items, withFrame: withFrame, withTafsir: withTafsir);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _shareAyahRangeCard(List<AyahItem> items, {bool withFrame = true, bool withTafsir = false}) async {
    if (items.isEmpty) return;
    if (items.length == 1) {
      await _shareAyahCard(items.first, tafsir: withTafsir ? items.first.muyassar : null);
      return;
    }
    final first = items.first;
    final last = items.last;
    final surahName = surahNameByNumber(first.surah);
    final rangeLabel = first.surah == last.surah
        ? 'سورة $surahName  •  الآيات ${first.ayah} - ${last.ayah}'
        : 'سورة $surahName (${first.ayah}) - سورة ${surahNameByNumber(last.surah)} (${last.ayah})';
    if (kIsWeb) {
      final body = items.map((a) => '﴿${a.text}﴾ (${a.ayah})').join(' ');
      await Share.share('$body\n[$rangeLabel] | مصحف العابد');
      return;
    }
    try {
      const double w = 1080;
      const double pad = 60;
      final pageFile = await PageImageService.instance.getShareablePageFile(first.page);
      ui.Image? pageImg;
      final List<Rect> lineSrcRects = [];
      double fullInnerPxW = 650.0;

      if (pageFile != null && await pageFile.exists()) {
        final bytes = await pageFile.readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes);
        pageImg = (await codec.getNextFrame()).image;
        final pageBoxes = QuranDataService.instance.getPageBoxes(first.page, useRasm: _usePlainEdition);
        final innerBox = QuranDataService.instance.getPageInnerBox(first.page, useRasm: _usePlainEdition);
        final imgW = pageImg.width.toDouble();
        final imgH = pageImg.height.toDouble();
        fullInnerPxW = (innerBox.width * imgW).clamp(200.0, imgW);

        for (final a in items) {
          for (final b in pageBoxes) {
            if (b.surah == a.surah && b.ayah == a.ayah && b.rects.isNotEmpty) {
              for (final nr in b.rects) {
                final l = (nr.left - 0.008).clamp(innerBox.left, innerBox.right);
                final r = (nr.right + 0.008).clamp(innerBox.left, innerBox.right);
                final t = (nr.top - 0.004).clamp(0.0, 1.0);
                final bm = (nr.bottom + 0.004).clamp(0.0, 1.0);
                if (r > l + 0.02 && bm > t + 0.01) {
                  lineSrcRects.add(Rect.fromLTRB(l * imgW, t * imgH, r * imgW, bm * imgH));
                }
              }
              break;
            }
          }
        }
      }

      final headerTp = TextPainter(
        text: TextSpan(
          text: rangeLabel,
          style: const TextStyle(color: Color(0xFFE5C158), fontSize: 32, fontWeight: FontWeight.bold),
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      )..layout(maxWidth: w - pad * 2);

      final double boxW = w - pad * 2;
      final double maxStripW = boxW - 44;
      final List<Size> dstSizes = [];
      double boxH = 0;

      if (pageImg != null && lineSrcRects.isNotEmpty) {
        double maxSrcW = 0;
        for (final sr in lineSrcRects) {
          if (sr.width > maxSrcW) maxSrcW = sr.width;
        }
        final double refW = maxSrcW > fullInnerPxW * 0.65 ? maxSrcW : fullInnerPxW * 0.72;
        double scale = (maxStripW / refW).clamp(0.45, 2.0);
        const double gap = 8.0;
        double totalH = 0;
        for (final sr in lineSrcRects) {
          totalH += sr.height * scale;
        }
        totalH += gap * (lineSrcRects.length - 1);
        if (totalH > 1050.0) {
          scale *= 1050.0 / totalH;
        }
        totalH = 0;
        for (final sr in lineSrcRects) {
          final dw = (sr.width * scale).clamp(40.0, maxStripW);
          final dh = sr.height * scale;
          dstSizes.add(Size(dw, dh));
          totalH += dh;
        }
        totalH += gap * (lineSrcRects.length - 1);
        boxH = totalH + 56;
      } else {
        await _shareAyahCard(first, tafsir: withTafsir ? first.muyassar : null);
        return;
      }

      TextPainter? tafsirTp;
      if (withTafsir) {
        final combinedTafsir = items.map((a) => '(${a.ayah}) ${a.muyassar}').join('\n');
        tafsirTp = TextPainter(
          text: TextSpan(
            text: combinedTafsir,
            style: const TextStyle(color: Color(0xFFEFECE2), fontSize: 25, height: 1.55),
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.justify,
        )..layout(maxWidth: w - pad * 2);
      }

      final footerTp = TextPainter(
        text: const TextSpan(
          text: 'مصحف العابد المخطوط  •  خط الأستاذ عابد الأشول',
          style: TextStyle(color: Color(0xFFD4AF37), fontSize: 24, fontWeight: FontWeight.w600),
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      )..layout(maxWidth: w - pad * 2);

      final double h = (pad + headerTp.height + 28 + boxH + (tafsirTp != null ? tafsirTp.height + 34 : 0) + 52 + footerTp.height + pad).clamp(760, 2600);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));

      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0A362A), Color(0xFF06231B)],
          ).createShader(Rect.fromLTWH(0, 0, w, h)),
      );
      if (withFrame) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(24, 24, w - 48, h - 48), const Radius.circular(28)),
          Paint()..color = const Color(0xFFD4AF37)..style = PaintingStyle.stroke..strokeWidth = 3.5,
        );
      }

      double y = pad;
      headerTp.paint(canvas, Offset((w - headerTp.width) / 2, y));
      y += headerTp.height + 24;

      final cardRect = Rect.fromLTWH(pad, y, boxW, boxH);
      canvas.drawRRect(RRect.fromRectAndRadius(cardRect, const Radius.circular(22)), Paint()..color = const Color(0xFFFDF8EC));
      if (withFrame) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(cardRect, const Radius.circular(22)),
          Paint()..color = const Color(0xFFD4AF37)..style = PaintingStyle.stroke..strokeWidth = 2.6,
        );
      }

      double ly = y + 28;
      for (int i = 0; i < lineSrcRects.length; i++) {
        final sr = lineSrcRects[i];
        final ds = dstSizes[i];
        final dx = pad + (boxW - ds.width) / 2;
        canvas.drawImageRect(pageImg!, sr, Rect.fromLTWH(dx, ly, ds.width, ds.height), Paint()..filterQuality = FilterQuality.high);
        ly += ds.height + 8.0;
      }
      y += boxH + 26;

      if (tafsirTp != null) {
        tafsirTp.paint(canvas, Offset(pad, y));
        y += tafsirTp.height + 28;
      }
      footerTp.paint(canvas, Offset((w - footerTp.width) / 2, h - pad - footerTp.height));

      final img = await recorder.endRecording().toImage(w.toInt(), h.toInt());
      final bd = await img.toByteData(format: ui.ImageByteFormat.png);
      if (bd == null) return;
      final dir = await getTemporaryDirectory();
      final out = File('${dir.path}/mushaf_alabad_range_${first.surah}_${first.ayah}_${last.ayah}.png');
      await out.writeAsBytes(bd.buffer.asUint8List());
      await Share.shareXFiles([XFile(out.path)], text: '$rangeLabel | مصحف العابد');
    } catch (_) {
      await _shareAyahCard(first, tafsir: withTafsir ? first.muyassar : null);
    }
  }

  String _toArabicDigits(int n) {
    const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return n.toString().split('').map((c) {
      final d = int.tryParse(c);
      return d != null ? digits[d] : c;
    }).join();
  }

  String _normalizeQuickQuery(String s) {
    return s
        .trim()
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي');
  }

  bool _isSelectedAyahInLowerHalf() {
    if (_selectedAyah == null) return false;
    final boxes = QuranDataService.instance.getPageBoxes(_selectedAyah!.page, useRasm: _usePlainEdition);
    for (final b in boxes) {
      if (b.surah == _selectedAyah!.surah && b.ayah == _selectedAyah!.ayah && b.rects.isNotEmpty) {
        double sumY = 0;
        for (final r in b.rects) {
          sumY += r.center.dy;
        }
        final avgY = sumY / b.rects.length;
        return avgY >= 0.46;
      }
    }
    return false;
  }

  void _openQuickIndexSheet() {
    int tab = 0; // 0=السور, 1=الأجزاء, 2=الصفحات
    final pageCtrl = TextEditingController(text: '$_currentPage');
    final searchCtrl = TextEditingController();
    String searchQuery = '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.78,
            child: Column(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.pop(ctx),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.only(top: 10, bottom: 6),
                    alignment: Alignment.center,
                    child: Container(width: 48, height: 5, decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4))),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Row(
                    children: [
                      for (final item in [(0, 'السور (114)'), (1, 'الأجزاء (30)'), (2, 'الصفحة')])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: ChoiceChip(
                              label: Center(child: Text(item.$2, style: const TextStyle(fontSize: 12.5))),
                              selected: tab == item.$1,
                              selectedColor: const Color(0xFF0B3B2E),
                              labelStyle: TextStyle(color: tab == item.$1 ? const Color(0xFFE5C158) : Colors.black87, fontWeight: FontWeight.bold),
                              onSelected: (_) => setS(() => tab = item.$1),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                if (tab == 0 && _surahReadCounts.isNotEmpty)
                  Builder(
                    builder: (_) {
                      final topEntries = _surahReadCounts.entries.toList()
                        ..sort((a, b) => b.value.compareTo(a.value));
                      final top5 = topEntries.take(5).toList();
                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'الأكثر قراءة لديك:',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0B3B2E)),
                            ),
                            const SizedBox(height: 4),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final e in top5)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: ActionChip(
                                        visualDensity: VisualDensity.compact,
                                        backgroundColor: const Color(0xFF0B3B2E).withOpacity(0.08),
                                        side: const BorderSide(color: Color(0xFFD4AF37), width: 0.8),
                                        label: Text(
                                          '${kSurahs[e.key - 1].name} (ص ${kSurahs[e.key - 1].startPage})',
                                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF0B3B2E), fontWeight: FontWeight.w600),
                                        ),
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          _goToPage(kSurahs[e.key - 1].startPage);
                                        },
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                if (tab == 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                    child: TextField(
                      controller: searchCtrl,
                      onChanged: (v) => setS(() => searchQuery = v),
                      decoration: InputDecoration(
                        hintText: 'ابحث باسم السورة أو رقمها أو الصفحة...',
                        prefixIcon: const Icon(Icons.search, size: 20, color: Color(0xFF0B3B2E)),
                        suffixIcon: searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () {
                                  searchCtrl.clear();
                                  setS(() => searchQuery = '');
                                },
                              )
                            : null,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                Expanded(
                  child: tab == 0
                      ? Builder(
                          builder: (_) {
                            final nq = _normalizeQuickQuery(searchQuery);
                            final filtered = nq.isEmpty
                                ? kSurahs
                                : kSurahs.where((s) {
                                    final nameNorm = _normalizeQuickQuery(s.name);
                                    return nameNorm.contains(nq) ||
                                        s.number.toString() == nq ||
                                        s.startPage.toString() == nq;
                                  }).toList();
                            if (filtered.isEmpty) {
                              return const Center(child: Text('لا توجد سورة مطابقة للبحث', style: TextStyle(color: Colors.grey)));
                            }
                            return ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (_, i) {
                                final s = filtered[i];
                                return ListTile(
                                  dense: true,
                                  leading: CircleAvatar(
                                    radius: 15,
                                    backgroundColor: const Color(0xFF0B3B2E),
                                    child: Text('${s.number}', style: const TextStyle(color: Color(0xFFE5C158), fontSize: 11.5, fontWeight: FontWeight.bold)),
                                  ),
                                  title: Text('سورة ${s.name}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                  subtitle: Text('${s.type} • ${s.ayahs} آية', style: const TextStyle(fontSize: 11.5)),
                                  trailing: Text('ص ${s.startPage}', style: const TextStyle(color: Color(0xFF0B3B2E), fontWeight: FontWeight.bold)),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    _goToPage(s.startPage);
                                  },
                                );
                              },
                            );
                          },
                        )
                      : tab == 1
                          ? ListView.separated(
                              itemCount: 30,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (_, i) {
                                final j = i + 1;
                                final p = kJuzStartPages[i];
                                final s = surahForPage(p);
                                return ListTile(
                                  dense: true,
                                  leading: CircleAvatar(
                                    radius: 15,
                                    backgroundColor: const Color(0xFF0B3B2E),
                                    child: Text('$j', style: const TextStyle(color: Color(0xFFE5C158), fontSize: 11.5, fontWeight: FontWeight.bold)),
                                  ),
                                  title: Text('الجزء $j', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                  subtitle: Text('بداية من سورة ${s.name}', style: const TextStyle(fontSize: 11.5)),
                                  trailing: Text('ص $p', style: const TextStyle(color: Color(0xFF0B3B2E), fontWeight: FontWeight.bold)),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    _goToPage(p);
                                  },
                                );
                              },
                            )
                          : Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  TextField(
                                    controller: pageCtrl,
                                    keyboardType: TextInputType.number,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                                    decoration: const InputDecoration(
                                      labelText: 'أدخل رقم الصفحة (1 - 604)',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12)),
                                      icon: const Icon(Icons.arrow_forward),
                                      label: const Text('انتقال إلى الصفحة'),
                                      onPressed: () {
                                        final n = int.tryParse(pageCtrl.text.trim());
                                        if (n != null && n >= 1 && n <= 604) {
                                          Navigator.pop(ctx);
                                          _goToPage(n);
                                        }
                                      },
                                    ),
                                  ),
                                ],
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

  Widget _buildDrawer() {
    final surah = surahForPage(_currentPage);
    final juz = juzForPage(_currentPage);
    final hizb = hizbForPage(_currentPage);
    final quickCtrl = TextEditingController();
    return Drawer(
      backgroundColor: const Color(0xFF0E2921),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          children: [
            const ListTile(
              leading: Icon(Icons.auto_stories, color: Color(0xFFE5C158), size: 30),
              title: Text('مصحف العابد', style: TextStyle(color: Color(0xFFE5C158), fontSize: 20, fontWeight: FontWeight.bold)),
              subtitle: Text('مصحف مخطوط بالرسم العثماني', style: TextStyle(color: Colors.white70, fontSize: 12)),
            ),
            const Divider(color: Color(0x55D4AF37)),
            // فهرس ذكي بالكتابة: اسم السورة، رقم الصفحة، الجزء، أو الحزب
            StatefulBuilder(
              builder: (ctx, setJumpState) {
                final suggestions = _quickJumpSuggestions(quickCtrl.text);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: quickCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      textInputAction: TextInputAction.go,
                      decoration: InputDecoration(
                        hintText: 'ابحث عن أداة (مسبحة، قبلة، أذان...) أو سورة/صفحة...',
                        hintStyle: const TextStyle(color: Colors.white54, fontSize: 12),
                        prefixIcon: const Icon(Icons.manage_search, color: Color(0xFFE5C158), size: 20),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.arrow_circle_left, color: Color(0xFFE5C158)),
                          onPressed: () {
                            final p = _resolveQuickJumpPage(quickCtrl.text);
                            if (p != null) {
                              Navigator.pop(context);
                              _goToPage(p);
                            }
                          },
                        ),
                        filled: true,
                        fillColor: const Color(0xFF143C30),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0x55D4AF37)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0x55D4AF37)),
                        ),
                      ),
                      onChanged: (_) => setJumpState(() {}),
                      onSubmitted: (val) {
                        final p = _resolveQuickJumpPage(val);
                        if (p != null) {
                          Navigator.pop(context);
                          _goToPage(p);
                        }
                      },
                    ),
                    if (_drawerFeatureMatches(quickCtrl.text).isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF174538),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xAAD4AF37)),
                        ),
                        child: Column(
                          children: _drawerFeatureMatches(quickCtrl.text)
                              .map(
                                (act) => ListTile(
                                  dense: true,
                                  visualDensity: const VisualDensity(vertical: -3),
                                  leading: Icon(act.$1, color: const Color(0xFFE5C158), size: 17),
                                  title: Text(act.$2, style: const TextStyle(color: Color(0xFFFFF8E1), fontSize: 12.5, fontWeight: FontWeight.bold)),
                                  onTap: () {
                                    Navigator.pop(context);
                                    act.$3();
                                  },
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    if (suggestions.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF143C30),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0x55D4AF37)),
                        ),
                        child: Column(
                          children: suggestions
                              .map(
                                (item) => ListTile(
                                  dense: true,
                                  visualDensity: const VisualDensity(vertical: -3),
                                  leading: const Icon(Icons.menu_book, color: Color(0xFFE5C158), size: 16),
                                  title: Text(item.key, style: const TextStyle(color: Colors.white, fontSize: 12)),
                                  onTap: () {
                                    Navigator.pop(context);
                                    _goToPage(item.value);
                                  },
                                ),
                              )
                              .toList(),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            // قوائم منسدلة للفهرس: السورة / الجزء / الحزب / الصفحة
            Row(
              children: [
                Expanded(
                  child: _DrawerDropdown<int>(
                    label: 'السورة',
                    value: surah.number,
                    items: kSurahs.map((s) => DropdownMenuItem(value: s.number, child: Text(s.name, overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: (v) {
                      if (v != null) {
                        Navigator.pop(context);
                        _goToPage(kSurahs[v - 1].startPage);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _DrawerDropdown<int>(
                    label: 'الجزء',
                    value: juz,
                    items: List.generate(30, (i) => DropdownMenuItem(value: i + 1, child: Text('الجزء ${i + 1}'))),
                    onChanged: (v) {
                      if (v != null) {
                        Navigator.pop(context);
                        _goToPage(kJuzStartPages[v - 1]);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _DrawerDropdown<int>(
                    label: 'الحزب',
                    value: hizb,
                    items: List.generate(60, (i) => DropdownMenuItem(value: i + 1, child: Text('الحزب ${i + 1}'))),
                    onChanged: (v) {
                      if (v != null) {
                        Navigator.pop(context);
                        _goToPage(kHizbStartPages[v - 1]);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _DrawerDropdown<int>(
                    label: 'الصفحة',
                    value: _currentPage,
                    items: List.generate(604, (i) => DropdownMenuItem(value: i + 1, child: Text('صفحة ${i + 1}'))),
                    onChanged: (v) {
                      if (v != null) {
                        Navigator.pop(context);
                        _goToPage(v);
                      }
                    },
                  ),
                ),
              ],
            ),
            const Divider(color: Color(0x33FFFFFF)),
            // ── الأكثر استخداماً يومياً ──
            _DrawerTile(
              icon: Icons.bookmark_added,
              title: _khatmahPage > 0 ? 'موضع الختمة (ص $_khatmahPage)' : 'حفظ موضع الختمة (ص $_currentPage)',
              onTap: () {
                Navigator.pop(context);
                _handleKhatmahPositionTap();
              },
            ),
            _DrawerTile(
              icon: Icons.bookmark,
              title: 'العلامات المرجعية والملاحظات (${_bookmarks.length + _ayahNotes.length})',
              onTap: () {
                Navigator.pop(context);
                _openBookmarksSheet();
              },
            ),
            _DrawerTile(
              icon: Icons.mosque_outlined,
              title: _t('الزاد اليومي (الأذكار، الصلاة، القبلة، المسبحة)', 'Daily Provision (Adhkar, Prayer, Qibla, Tasbih)'),
              onTap: () {
                Navigator.pop(context);
                _openDailyProvision(initialTab: 0);
              },
            ),
            _DrawerTile(
              icon: Icons.nights_stay_outlined,
              title: _t('زاد رمضان (الختمة، الإمساكية، الأدعية، المنبّهات)', 'Ramadan Provision (Khatma, Imsakiyah, Duas, Alarms)'),
              onTap: () {
                Navigator.pop(context);
                _openRamadanScreen();
              },
            ),
            _DrawerTile(
              icon: Icons.share,
              title: _t('مشاركة الصفحة القرآنية كصورة', 'Share Quran Page as Image'),
              onTap: () {
                Navigator.pop(context);
                _shareCurrentPage();
              },
            ),
            const Divider(color: Color(0x33FFFFFF)),

            // ── شريط التنزيلات السريع (دون إنترنت): خياران متجاوران ──
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 2, 14, 6),
              child: Text(
                'التنزيلات (دون إنترنت)',
                style: TextStyle(color: Color(0xFFE5C158), fontSize: 12.5, fontWeight: FontWeight.bold),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: const Color(0x1AE5C158),
                        side: const BorderSide(color: Color(0x66E5C158)),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        if (PageImageService.instance.isBundledOffline || kIsWeb) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                kIsWeb
                                    ? 'نسخة الويب تعرض الصفحات مباشرة عبر المتصفح'
                                    : 'جميع صفحات المصحف (604 صفحة) مدمجة وجاهزة للعمل دون إنترنت ✓',
                              ),
                            ),
                          );
                        } else {
                          _openPagesDownloadDialog();
                        }
                      },
                      icon: const Icon(Icons.cloud_download_outlined, color: Color(0xFFE5C158), size: 18),
                      label: const Text('الصفحات', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: const Color(0x1AE5C158),
                        side: const BorderSide(color: Color(0x66E5C158)),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AudioDownloadScreen(
                              audioService: _audio,
                              currentSurah: surahForPage(_currentPage).number,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.download_for_offline_outlined, color: Color(0xFFE5C158), size: 18),
                      label: const Text('التلاوات', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Divider(color: Color(0x33FFFFFF)),

            // ── 1. خيارات العرض والتحسينات ──
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                childrenPadding: const EdgeInsets.only(right: 8, left: 8, bottom: 6),
                leading: const Icon(Icons.tune, color: Color(0xFFE5C158), size: 20),
                iconColor: const Color(0xFFE5C158),
                collapsedIconColor: const Color(0xFFE5C158),
                title: Text(_t('خيارات العرض والتحسينات', 'Display & Reading Options'), style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                children: [
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Text('طريقة تمرير الصفحات:', style: TextStyle(color: Color(0xFFE5C158), fontSize: 12.5, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _ThemeChip(label: 'يمين - يسار', selected: _scrollMode == 'horizontal', onTap: () { _setScrollMode('horizontal'); _persistAllState(); }),
                      _ThemeChip(label: 'عمودي صفحات', selected: _scrollMode == 'vertical_page', onTap: () { _setScrollMode('vertical_page'); _persistAllState(); }),
                      _ThemeChip(label: 'عمودي متصل', selected: _scrollMode == 'vertical_continuous', onTap: () { _setScrollMode('vertical_continuous'); _persistAllState(); }),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Text('نسخة المصحف:', style: TextStyle(color: Color(0xFFE5C158), fontSize: 12.5, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      _ThemeChip(
                        label: 'بدون رسم (تلقائي)',
                        selected: !_usePlainEdition,
                        onTap: () {
                          setState(() {
                            _usePlainEdition = false;
                            PageImageService.instance.usePlainEdition = false;
                            _loadPageMeta(_currentPage);
                          });
                          _storage.saveUsePlainEdition(false);
                          _persistAllState();
                        },
                      ),
                      _ThemeChip(
                        label: 'مصحف العابد بالرسم',
                        selected: _usePlainEdition,
                        onTap: () {
                          setState(() {
                            _usePlainEdition = true;
                            PageImageService.instance.usePlainEdition = true;
                            _loadPageMeta(_currentPage);
                          });
                          _storage.saveUsePlainEdition(true);
                          _persistAllState();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SwitchListTile(
                    dense: true,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.screen_rotation, color: Color(0xFFE5C158), size: 19),
                    title: const Text('التدوير التلقائي للشاشة', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('عمودي / أفقي بحساس الهاتف حتى لو كان التدوير مقفلاً في النظام', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    value: _landscapeReading,
                    onChanged: (v) {
                      setState(() => _landscapeReading = v);
                      _storage.saveLandscapeReading(v);
                      _applyOrientation(v);
                      _persistAllState();
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.fullscreen, color: Color(0xFFE5C158), size: 19),
                    title: const Text('إخفاء شريط الهاتف العلوي', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('إخفاء البطارية والتغطية والساعة أثناء القراءة', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    value: _hideStatusBar,
                    onChanged: (v) {
                      setState(() => _hideStatusBar = v);
                      _storage.saveHideStatusBar(v);
                      _applySystemStatusBar(v);
                      _persistAllState();
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.bookmark_border, color: Color(0xFFE5C158), size: 19),
                    title: const Text('شريطة الوجه الأيمن / الأيسر', style: TextStyle(color: Colors.white, fontSize: 13)),
                    value: _showSideRibbon,
                    onChanged: (v) {
                      setState(() => _showSideRibbon = v);
                      _storage.saveShowRibbon(v);
                      _persistAllState();
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.volume_up_outlined, color: Color(0xFFE5C158), size: 19),
                    title: const Text('تقليب الصفحات بأزرار الصوت', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('خفض الصوت للصفحة التالية، ورفع الصوت للسابقة', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    value: _volumeKeysPageTurn,
                    onChanged: (v) {
                      setState(() => _volumeKeysPageTurn = v);
                      _storage.saveVolumeKeysPageTurn(v);
                      NativeBridgeService.instance.setVolumeKeysEnabled(v);
                      _persistAllState();
                    },
                  ),
                  const Divider(color: Color(0x33FFFFFF)),
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Text('التحسينات الفنية والذكية (اختيارية ومغلقة افتراضياً):', style: TextStyle(color: Color(0xFFE5C158), fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.touch_app_outlined, color: Color(0xFFE5C158), size: 19),
                    title: const Text('الانتقال السريع من العنوان', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('الضغط على اسم السورة يفتح الفهرس ورقم الصفحة يفتح لوحة الأرقام', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    value: _quickTitleJump,
                    onChanged: (v) {
                      setState(() => _quickTitleJump = v);
                      _storage.saveQuickTitleJump(v);
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.zoom_in, color: Color(0xFFE5C158), size: 19),
                    title: const Text('التكبير السلس للصفحة (لكبار السن)', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('تكبير الصفحة المخطوطة بإصبعين أو بضغطتين', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    value: _pinchZoomEnabled,
                    onChanged: (v) {
                      setState(() => _pinchZoomEnabled = v);
                      _storage.savePinchZoomEnabled(v);
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.lock_outline, color: Color(0xFFE5C158), size: 19),
                    title: const Text('قفل الشاشة ضد اللمس العارض', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('إظهار زر قفل صغير لمنع اللمس بالخطأ أثناء القراءة', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    value: _touchLockEnabled,
                    onChanged: (v) {
                      setState(() {
                        _touchLockEnabled = v;
                        if (!v) _touchLockedNow = false;
                      });
                      _storage.saveTouchLockEnabled(v);
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.battery_saver_outlined, color: Color(0xFFE5C158), size: 19),
                    title: const Text('حماية البطارية مع إبقاء الشاشة مضاءة', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('إطفاء تلقائي بعد 15 دقيقة من عدم اللمس', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    value: _keepScreenTimeout15,
                    onChanged: (v) {
                      setState(() => _keepScreenTimeout15 = v);
                      _storage.saveKeepScreenTimeout15(v);
                      _resetInactivityTimer();
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.headphones_outlined, color: Color(0xFFE5C158), size: 19),
                    title: const Text('التلاوة في الخلفية وإشعار القفل', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('استمرار التلاوة عند إغلاق الشاشة مع أزرار إيقاف واستئناف', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    value: _backgroundAudioEnabled,
                    onChanged: (v) {
                      setState(() => _backgroundAudioEnabled = v);
                      _storage.saveBackgroundAudioEnabled(v);
                      if (!v) {
                        NativeBridgeService.instance.setBackgroundAudioNotification(show: false, title: '', subtitle: '', isPlaying: false);
                      } else if (_isPlaying) {
                        final s = surahForPage(_currentPage);
                        NativeBridgeService.instance.setBackgroundAudioNotification(
                          show: true,
                          title: 'مصحف العابد — سورة ${s.name}',
                          subtitle: 'التلاوة الصوتية قيد التشغيل • صفحة $_currentPage',
                          isPlaying: true,
                        );
                      }
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.trending_up, color: Color(0xFFE5C158), size: 19),
                    title: const Text('متابعة الختمة وبطاقة مداومتي اليومية', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('عرض صفحات اليوم والمداومة ونسبة الختمة داخل الزاد اليومي', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    value: _khatmahTrackerEnabled,
                    onChanged: (v) {
                      setState(() => _khatmahTrackerEnabled = v);
                      _storage.saveKhatmahTrackerEnabled(v);
                    },
                  ),
                  if (!kIsWeb)
                    SwitchListTile(
                      dense: true,
                      activeColor: const Color(0xFFE5C158),
                      secondary: const Icon(Icons.brightness_auto_outlined, color: Color(0xFFE5C158), size: 19),
                      title: const Text('التحكم التلقائي بالسطوع داخل التطبيق', style: TextStyle(color: Colors.white, fontSize: 13)),
                      subtitle: const Text('يعدّل سطوع نافذة المصحف بحساس الضوء دون تغيير إعدادات النظام', style: TextStyle(color: Colors.white60, fontSize: 11)),
                      value: _autoBrightnessEnabled,
                      onChanged: (v) {
                        setState(() => _autoBrightnessEnabled = v);
                        _storage.saveAutoBrightnessEnabled(v);
                        NativeBridgeService.instance.setAutoBrightnessEnabled(v);
                      },
                    ),
                  SwitchListTile(
                    dense: true,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.nights_stay_outlined, color: Color(0xFFE5C158), size: 19),
                    title: const Text('الوضع الليلي التلقائي مع الغروب والشروق', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('يتحول لليلي بعد المغرب وللنهاري بعد الشروق تلقائياً (دون نت)', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    value: _autoNightBySunset,
                    onChanged: (v) {
                      setState(() => _autoNightBySunset = v);
                      _storage.saveAutoNightBySunset(v);
                      if (v) _applySmartContextOnStartup();
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.tips_and_updates_outlined, color: Color(0xFFE5C158), size: 19),
                    title: const Text('الاقتراحات الذكية حسب الوقت واليوم', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('شريط لطيف لسورة الكهف يوم الجمعة وسورة الملك وأذكار النوم ليلاً', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    value: _contextualSuggestionsEnabled,
                    onChanged: (v) {
                      setState(() {
                        _contextualSuggestionsEnabled = v;
                        if (!v) _contextualBannerText = '';
                      });
                      _storage.saveContextualSuggestionsEnabled(v);
                      if (v) _applySmartContextOnStartup();
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.restart_alt, color: Color(0xFFE5C158), size: 19),
                    title: const Text('إعادة الإعدادات للوضع الافتراضي', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: const Text('دون مسح العلامات المرجعية أو الملاحظات', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    onTap: () async {
                      await _storage.resetDisplaySettingsToDefaults();
                      if (!mounted) return;
                      setState(() {
                        _scrollMode = 'horizontal';
                        _readingTheme = 'day';
                        _brightness = 1.0;
                        _landscapeReading = false;
                        _hideStatusBar = false;
                        _volumeKeysPageTurn = false;
                        _quickTitleJump = false;
                        _pinchZoomEnabled = false;
                        _touchLockEnabled = false;
                        _touchLockedNow = false;
                        _keepScreenTimeout15 = false;
                        _backgroundAudioEnabled = false;
                        _khatmahTrackerEnabled = false;
                        _autoNightBySunset = false;
                        _contextualSuggestionsEnabled = false;
                        _contextualBannerText = '';
                        _autoBrightnessEnabled = false;
                      });
                      _applyOrientation(false);
                      _applySystemStatusBar(false);
                      NativeBridgeService.instance.setVolumeKeysEnabled(false);
                      NativeBridgeService.instance.setAutoBrightnessEnabled(false);
                      NativeBridgeService.instance.setBackgroundAudioNotification(show: false, title: '', subtitle: '', isPlaying: false);
                      _persistAllState();
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تمت إعادة الإعدادات للوضع الافتراضي بنجاح ✓')),
                      );
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.help_outline, color: Color(0xFFE5C158), size: 19),
                    title: const Text('إعادة تفعيل شروحات الأزرار الذكية', style: TextStyle(color: Colors.white, fontSize: 13)),
                    onTap: () async {
                      await _storage.resetAllHints();
                      if (!mounted) return;
                      setState(() {
                        _skipAllHints = false;
                        _seenHints.clear();
                      });
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تمت إعادة تفعيل شروحات الأزرار عند أول لمسة ✓')),
                      );
                    },
                  ),
                ],
              ),
            ),

            // ── 1. التفسير والبحث والتدبر ──
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                childrenPadding: const EdgeInsets.only(right: 12, bottom: 4),
                leading: const Icon(Icons.menu_book_outlined, color: Color(0xFFE5C158), size: 20),
                iconColor: const Color(0xFFE5C158),
                collapsedIconColor: const Color(0xFFE5C158),
                title: Text(_t('التفسير والبحث والتدبر', 'Tafsir, Search & Reflection'), style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                children: [
                  _DrawerTile(
                    icon: Icons.splitscreen,
                    title: _splitTafsirMode ? 'إغلاق الشاشة المقسومة للتفسير' : 'عرض التفسير أسفل الصفحة',
                    onTap: () {
                      Navigator.pop(context);
                      setState(() => _splitTafsirMode = !_splitTafsirMode);
                      _storage.saveSplitTafsirMode(_splitTafsirMode);
                      _persistAllState();
                    },
                  ),
                  _DrawerTile(icon: Icons.library_books, title: 'مكتبة التفاسير والمعاني والإعراب وتنزيلها', onTap: () {
                    Navigator.pop(context);
                    _openTafsirLibrary();
                  }),
                  _DrawerTile(icon: Icons.color_lens_outlined, title: 'دليل أحكام التجويد', onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => TajweedScreen(initialPage: _currentPage, readingTheme: _readingTheme, initialTab: 1)));
                  }),
                  _DrawerTile(
                    icon: Icons.compare_arrows,
                    title: _mutashabihatMode ? 'إيقاف تظليل المتشابهات على المصحف ✓' : 'تظليل المتشابهات على المصحف',
                    onTap: () {
                      Navigator.pop(context);
                      _toggleMutashabihatMode();
                    },
                  ),
                  _DrawerTile(icon: Icons.auto_awesome_outlined, title: 'البحث الموضوعي وبالمعنى (دون نت)', onTap: () {
                    Navigator.pop(context);
                    _openSearchSheet(initialMode: 2);
                  }),
                  _DrawerTile(icon: Icons.edit_note, title: 'مفكرة التدبر والملاحظات (${_ayahNotes.length})', onTap: () {
                    Navigator.pop(context);
                    _openAllNotesSheet();
                  }),
                  _DrawerTile(icon: Icons.mosque_outlined, title: 'مواضع سجدات التلاوة (15)', onTap: () {
                    Navigator.pop(context);
                    _openSajdahsSheet();
                  }),
                  _DrawerTile(icon: Icons.wb_sunny_outlined, title: 'بطاقة آية اليوم', onTap: () {
                    Navigator.pop(context);
                    _openDailyAyahDialog();
                  }),
                ],
              ),
            ),

            // ── 2. التلاوة والحفظ والختمة ──
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                childrenPadding: const EdgeInsets.only(right: 12, bottom: 4),
                leading: const Icon(Icons.auto_awesome_outlined, color: Color(0xFFE5C158), size: 20),
                iconColor: const Color(0xFFE5C158),
                collapsedIconColor: const Color(0xFFE5C158),
                title: Text(_t('التلاوة والحفظ والختمة', 'Recitation, Hifz & Khatma'), style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                children: [
                  _DrawerTile(icon: Icons.record_voice_over, title: 'اختيار القارئ والتكرار ومؤقت النوم', onTap: () {
                    Navigator.pop(context);
                    _openReciterSheet();
                  }),
                  _DrawerTile(
                    icon: Icons.quiz_outlined,
                    title: _t('اختبار الحفظ والمراجعة (عشوائي)', 'Hifz & Memorization Quiz'),
                    onTap: () async {
                      Navigator.pop(context);
                      final jumpPage = await Navigator.push<int>(
                        context,
                        MaterialPageRoute(builder: (_) => const HifzQuizScreen()),
                      );
                      if (jumpPage != null && jumpPage >= 1 && jumpPage <= 604 && mounted) {
                        _goToPage(jumpPage);
                      }
                    },
                  ),
                  _DrawerTile(icon: Icons.event_repeat, title: 'خطط الختمة والورد اليومي', onTap: () {
                    Navigator.pop(context);
                    _openKhatmahScreen();
                  }),
                  _DrawerTile(
                    icon: Icons.calendar_month,
                    title: 'متابعة الختمة المرئية وسجل القراءة',
                    onTap: () async {
                      Navigator.pop(context);
                      final jumpPage = await Navigator.push<int>(
                        context,
                        MaterialPageRoute(builder: (_) => KhatmahScreen(currentPage: _currentPage, readingTheme: _readingTheme)),
                      );
                      if (jumpPage != null && mounted) _goToPage(jumpPage);
                    },
                  ),
                  _DrawerTile(
                    icon: Icons.psychology_outlined,
                    title: 'المراجعة الذكية المتباعدة للحفظ',
                    onTap: () {
                      Navigator.pop(context);
                      _openSmartHifzReviewSheet();
                    },
                  ),
                  _DrawerTile(
                    icon: _hifzMaskMode ? Icons.visibility_off : Icons.school,
                    title: _hifzMaskMode ? 'إنهاء وضع الحفظ ✓' : 'وضع الحفظ (إخفاء الآيات + لقّني)',
                    onTap: () {
                      Navigator.pop(context);
                      setState(() {
                        _hifzMaskMode = !_hifzMaskMode;
                        if (_hifzMaskMode) _mutashabihatMode = false;
                        _tasmeeHintText = '';
                        _tasmeeHintWordCount = 0;
                        _revealedAyahKeys.clear();
                        _selectedAyah = null;
                      });
                      _storage.saveHifzMaskMode(_hifzMaskMode);
                      if (_hifzMaskMode) _storage.saveMutashabihatMode(false);
                    },
                  ),
                  _DrawerTile(
                    icon: Icons.repeat_one_outlined,
                    title: 'التكرار للحفظ بالمقطع (من آية إلى آية)',
                    onTap: () {
                      Navigator.pop(context);
                      _openHifzRangeRepeatSheet();
                    },
                  ),

                ],
              ),
            ),

            // ── 4. المصحف المخطوط وملحقاته ──
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                childrenPadding: const EdgeInsets.only(right: 12, bottom: 4),
                leading: const Icon(Icons.collections_bookmark_outlined, color: Color(0xFFE5C158), size: 20),
                iconColor: const Color(0xFFE5C158),
                collapsedIconColor: const Color(0xFFE5C158),
                title: const Text('المصحف المخطوط وملحقاته', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                children: [
                  _DrawerTile(icon: Icons.volunteer_activism, title: 'دعاء ختم القرآن (بخط الكاتب)', onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => HandwrittenExtraScreen(
                          title: 'دعاء ختم القرآن الكريم',
                          fileNames: const ['pdf_610.webp', 'pdf_611.webp'],
                          readingTheme: _readingTheme,
                          textFallbackAction: IconButton(
                            tooltip: 'عرض النص المقروء',
                            icon: const Icon(Icons.article_outlined),
                            onPressed: () {
                              Navigator.push(context, MaterialPageRoute(builder: (_) => KhatmDuaScreen(readingTheme: _readingTheme)));
                            },
                          ),
                        ),
                      ),
                    );
                  }),
                  _DrawerTile(icon: Icons.auto_stories_outlined, title: 'غلاف ومقدمات المصحف (بخط الكاتب)', onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => HandwrittenExtraScreen(title: 'غلاف ومقدمات مصحف العابد', fileNames: const ['pdf_003.webp', 'pdf_004.webp', 'pdf_005.webp'], readingTheme: _readingTheme)));
                  }),
                  _DrawerTile(icon: Icons.auto_awesome, title: 'أسماء الله الحسنى (بخط الكاتب)', onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => HandwrittenExtraScreen(title: 'أسماء الله الحسنى', fileNames: const ['pdf_612.webp'], readingTheme: _readingTheme)));
                  }),
                  _DrawerTile(icon: Icons.menu_book_outlined, title: 'التعريف برواية المصحف', onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => HandwrittenExtraScreen(title: 'التعريف برواية المصحف', fileNames: const ['pdf_613.webp'], readingTheme: _readingTheme)));
                  }),
                  _DrawerTile(icon: Icons.rule, title: 'اصطلاحات الضبط وعلامات الوقف', onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => HandwrittenExtraScreen(title: 'اصطلاحات الضبط وعلامات الوقف', fileNames: const ['pdf_614.webp'], readingTheme: _readingTheme)));
                  }),
                  _DrawerTile(icon: Icons.list_alt, title: 'فهرس السور المصوّر (بخط الكاتب)', onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => HandwrittenExtraScreen(title: 'فهرس أسماء السور والمكي والمدني', fileNames: const ['pdf_615.webp'], readingTheme: _readingTheme)));
                  }),
                  _DrawerTile(icon: Icons.info_outline, title: 'التعريف بمصحف العابد وكاتبه', onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => HandwrittenExtraScreen(title: 'التعريف بمصحف العابد وكاتبه', fileNames: const ['pdf_616.webp'], readingTheme: _readingTheme)));
                  }),
                  _DrawerTile(icon: Icons.favorite_outline, title: 'فضل قراءة القرآن', onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => VirtuesScreen(readingTheme: _readingTheme)));
                  }),
                ],
              ),
            ),

            const Divider(color: Color(0x33D4AF37), height: 18, indent: 12, endIndent: 12),
            // ── 5. التنبيهات والتذكيرات (شاشة موحّدة هادئة — جميعها مغلقة افتراضياً) ──
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              leading: const Icon(Icons.notifications_active_outlined, color: Color(0xFFE5C158), size: 22),
              title: const Text('التنبيهات والتذكيرات', style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.bold)),
              subtitle: const Text('الأذان، الورد اليومي، الكهف، الأذكار، الصيام', style: TextStyle(color: Colors.white70, fontSize: 11)),
              trailing: const Icon(Icons.chevron_left, color: Color(0xFFE5C158), size: 20),
              onTap: () {
                Navigator.pop(context);
                _openNotificationsHub();
              },
            ),
            // ── 6. الإعدادات (إعدادات لمرة واحدة: التخزين، التحديثات، النسخ الاحتياطي، حول التطبيق) ──
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              leading: const Icon(Icons.settings_outlined, color: Color(0xFFE5C158), size: 22),
              title: const Text('الإعدادات', style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.bold)),
              subtitle: const Text('إدارة التخزين، التحديثات، النسخ الاحتياطي، حول التطبيق', style: TextStyle(color: Colors.white70, fontSize: 11)),
              trailing: const Icon(Icons.chevron_left, color: Color(0xFFE5C158), size: 20),
              onTap: () {
                Navigator.pop(context);
                _openSettingsScreen();
              },
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  void _openSajdahsSheet() {
    const sajdahs = [
      (1, 'الأعراف', 206, 176),
      (2, 'الرعد', 15, 251),
      (3, 'النحل', 50, 272),
      (4, 'الإسراء', 109, 293),
      (5, 'مريم', 58, 309),
      (6, 'الحج', 18, 334),
      (7, 'الحج', 77, 341),
      (8, 'الفرقان', 60, 365),
      (9, 'النمل', 26, 379),
      (10, 'السجدة', 15, 416),
      (11, 'ص', 24, 454),
      (12, 'فصلت', 38, 480),
      (13, 'النجم', 62, 528),
      (14, 'الانشقاق', 21, 589),
      (15, 'العلق', 19, 597),
    ];
    final isDark = _readingTheme == 'night';
    final bgColor = isDark ? const Color(0xFF141917) : const Color(0xFFFDFBF6);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: bgColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: DraggableScrollableSheet(
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          expand: false,
          builder: (_, sc) => Column(
            children: [
              Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFD4AF37).withOpacity(0.6),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF0B3B2E),
                  border: Border(bottom: BorderSide(color: Color(0xFFD4AF37), width: 1.5)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.mosque_outlined, color: Color(0xFFE5C158), size: 22),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'مواضع سجدات التلاوة (15)',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  controller: sc,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  itemCount: sajdahs.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: isDark ? Colors.white12 : Colors.black12),
                  itemBuilder: (_, i) {
                    final s = sajdahs[i];
                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 15,
                        backgroundColor: const Color(0xFF0B3B2E),
                        child: Text('${s.$1}', style: const TextStyle(color: Color(0xFFE5C158), fontSize: 11.5, fontWeight: FontWeight.bold)),
                      ),
                      title: Text(
                        'سورة ${s.$2} — الآية ${s.$3}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: isDark ? Colors.white : const Color(0xFF1A2420),
                        ),
                      ),
                      trailing: Text(
                        'ص ${s.$4}',
                        style: TextStyle(
                          color: isDark ? const Color(0xFFE5C158) : const Color(0xFF0B3B2E),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _goToPage(s.$4);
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
  }

  void _openUsageGuideSheet() {
    final isDark = _readingTheme == 'night';
    final bgColor = isDark ? const Color(0xFF141917) : const Color(0xFFFDFBF6);
    final cardColor = isDark ? const Color(0xFF1D2622) : Colors.white;
    final titleColor = isDark ? const Color(0xFFE5C158) : const Color(0xFF0B3B2E);
    final bodyColor = isDark ? Colors.white70 : const Color(0xFF2E3A35);

    const iconGuide = [
      (Icons.menu, 'القائمة والبحث الفوري', 'تفتح الفهرس وبحث الأدوات السريع (اكتب مسبحة، قبلة، أذان...) وكل الإعدادات.'),
      (Icons.brightness_6_outlined, 'الإضاءة وألوان القراءة', 'لتغيير خلفية الصفحة (أبيض، كريمي، أخضر هادئ، ليلي)، ضبط السطوع، والسطوع التلقائي أو الليلي مع الغروب.'),
      (Icons.search, 'البحث النصي والصوتي المدمج', 'أيقونة موحدة (عدسة + ميكروفون) للبحث بالكتابة دون إنترنت أو بالصوت.'),
      (Icons.tune_rounded, 'قائمة العرض والتصفح السريعة', 'أفقي/عمودي، تقليب الصفحات بأزرار الصوت، والتدوير التلقائي للشاشة.'),
      (Icons.bookmark, 'الفواصل وموضع الختمة', 'لحفظ موضع ختمتك الحالية والفواصل المرجعية الملونة.'),
      (Icons.play_circle, 'التلاوة ومؤقت النوم', 'تشغيل التلاوة مع تظليل الآية الذهبي و20 قارئاً ومؤقت النوم.'),
      (Icons.menu_book, 'التفسير والمعاني والإعراب', 'عرض التفسير الميسّر والمعاني والإعراب والتجويد دون إنترنت.'),
      (Icons.school_outlined, 'وضع الحفظ («لقّني»)', 'إخفاء الآيات للمراجعة مع زر «إلغاء / المصحف» المباشر للعودة فوراً.'),
      (Icons.mosque_outlined, 'الزاد اليومي وحصن المسلم', '15 باباً من الأذكار (كاملة/مختصرة)، المسبحة، الصلاة والقبلة والأذان، التقويم الهجري، والودجت.'),
    ];

    const sections = [
      (
        Icons.auto_stories,
        'نبذة عن إعداد مصحف العابد',
        'كُتب «مصحف العابد» كاملاً بخط اليد بالرسم العثماني على رواية حفص عن عاصم، بقلم الخطاط عابد بن عبد الله بن علي بن عبد الله الأشول، خلال الفترة من 15 صفر 1443هـ (23 سبتمبر 2021م) حتى 5 رمضان 1444هـ (27 مارس 2023م)، في 604 صفحات مطابقة لترقيم مصحف المدينة النبوية.\nوجرى إعداده رقمياً بعناية للحفاظ على جمال الخط اليدوي وتناسق الإطار، مع ربط آياته بالتلاوة الصوتية والتفسير والمعاني والإعراب والتجويد والمتشابهات، وإلحاق دعاء الختم وملحقات المصحف بخط الكاتب نفسه.\n\nإعداد وتطوير: إتقان للتقنية',
      ),
      (
        Icons.touch_app_outlined,
        'تصفح المصحف والشريطين',
        '• لمسة واحدة في وسط الصفحة لإظهار أو إخفاء الشريطين العلوي والسفلي (يختفيان تلقائياً بعد ثوانٍ لراحة القراءة).\n• يمكنك التبديل بين التمرير الأفقي والعمودي من قسم «إعدادات العرض والقراءة» في القائمة الجانبية.\n• للخروج من التطبيق اضغط على زر الرجوع مرتين متتاليتين.',
      ),
      (
        Icons.ads_click,
        'التفاعل مع الآيات ومعلومات السورة',
        '• اضغط مطولاً على أي آية في الصفحة لتحديدها وإظهار شريطها المختصر (التجويد، النسخ، كتابة ملاحظة تدبر، أو حفظ فاصل مرجعي ملون).\n• اضغط على اسم السورة (ⓘ) في الشريط العلوي لعرض بطاقة معلومات السورة كاملة (مكية/مدنية، عدد الآيات، والصفحات).',
      ),
      (
        Icons.record_voice_over_outlined,
        'التلاوة الصوتية (20 قارئاً)',
        '• اضغط على «القراء» في الشريط السفلي أو «اختيار القارئ والتكرار» في القائمة الجانبية لاختيار القارئ وضبط التكرار.\n• تُظلَّل الآية المقروءة تلقائياً باللون الذهبي أثناء التلاوة.',
      ),
      (
        Icons.menu_book_outlined,
        'التفسير والمعاني والإعراب والتجويد',
        '• اضغط على «التفسير والمعاني والإعراب» في الشريط السفلي لعرض التفسير المدمج دون إنترنت والتمرير السلس بين الآيات.\n• عند نسخ التفسير يُدرج نص الآية تلقائياً مع النص المنسوخ.\n• يمكنك تفعيل «عرض التفسير أسفل الصفحة» من القائمة الجانبية أو تنزيل كتب إضافية من «مكتبة التفاسير».',
      ),
      (
        Icons.school_outlined,
        'وضع الحفظ والتسميع («لقّني») والتكرار',
        '• من قسم «الختمة والحفظ والمشاركة» يمكنك تفعيل «وضع الحفظ» لإخفاء نصوص الآيات ومراجعتها مع ميزة «لقّني» للكشف التدريجي.\n• يمكنك تحديد مقطع من آية إلى آية وتكراره صوتياً لتثبيت الحفظ.',
      ),
      (
        Icons.event_repeat,
        'الختمة، الورد اليومي، والفواصل والملاحظات',
        '• خطّط ختمتك وتابع سجل قراءتك اليومي وفعّل تذكير الورد اليومي وسورة الكهف يوم الجمعة من قسم «الختمة والحفظ والمشاركة».\n• احفظ فواصلك المرجعية الملونة ودوّن خواطرك في «مفكرة التدبر والملاحظات»، وشارك أي صفحة قرآنية كصورة.',
      ),
      (
        Icons.compare_arrows,
        'المتشابهات اللفظية',
        '• اضغط على «المتشابهات» في الشريط السفلي لاختيار عرض متشابهات الآية المحددة فقط أو جميع الآيات المتشابهة في الصفحة الحالية.',
      ),
      (
        Icons.search,
        'البحث النصي والصوتي والموضوعي',
        '• اضغط على أيقونة البحث أو الميكروفون في الشريط العلوي للبحث النصي (دون إنترنت) والصوتي (يتطلب اتصال إنترنت) مع عرض عدد مرات تكرار الكلمة وزر نسخ مباشر لكل نتيجة.\n• للبحث الموضوعي وبالمعنى دون إنترنت افتحه من قسم «التفسير والتجويد والبحث الموضوعي».',
      ),
      (
        Icons.brightness_6_outlined,
        'الإضاءة والألوان وحفظ الإعدادات',
        '• اضغط على أيقونة الشمس والهلال في الشريط العلوي لتغيير خلفية الصفحة (أبيض، كريمي، أخضر هادئ، ليلي) وضبط درجة السطوع.\n• تُحفظ جميع إعداداتك تلقائياً وتستمر معك حتى بعد إغلاق التطبيق وإعادة فتحه.',
      ),
      (
        Icons.download_for_offline_outlined,
        'العمل دون إنترنت (التنزيلات)',
        '• التفسير والمعاني والإعراب والتجويد والبحث النصي والموضوعي تعمل دون إنترنت تلقائياً.\n• من قسم «التنزيلات (دون إنترنت)» يمكنك تنزيل التلاوات الصوتية (من سورة إلى سورة) أو صفحات المصحف للاستغناء عن الإنترنت بالكامل.',
      ),
      (
        Icons.screen_rotation_outlined,
        'التدوير التلقائي والملحقات المخطوطة',
        '• من قسم «إعدادات العرض والقراءة» يمكنك تفعيل التدوير التلقائي بحساس الهاتف (عمودي وأفقي حتى لو كان التدوير مقفلاً في النظام)، وإخفاء شريط الحالة العلوي، والتبديل بين نسخ المصحف.\n• يتضمن التطبيق دعاء ختم القرآن وأسماء الله الحسنى والرواية واصطلاحات الضبط وفهرس السور والتعريف بالمصحف بخط الكاتب بعد صفحة 604 ومن قائمة «دعاء الختم والملحقات».',
      ),
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: bgColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: DraggableScrollableSheet(
          initialChildSize: 0.78,
          minChildSize: 0.45,
          maxChildSize: 0.94,
          expand: false,
          builder: (_, scrollController) => Column(
            children: [
              Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFD4AF37).withOpacity(0.6),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF0B3B2E),
                  border: Border(bottom: BorderSide(color: Color(0xFFD4AF37), width: 1.5)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.help_outline, color: Color(0xFFE5C158), size: 22),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تعليمات الاستخدام والمساعدة',
                            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'دليل سريع للاستفادة من مزايا مصحف العابد',
                            style: TextStyle(color: Color(0xFFE5C158), fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                  itemCount: sections.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    if (idx == 0) {
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0x88D4AF37)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.apps_rounded, color: Color(0xFFD4AF37), size: 20),
                                const SizedBox(width: 8),
                                Text('دليل رموز الشاشة الرئيسية والقائمة', style: TextStyle(color: titleColor, fontWeight: FontWeight.bold, fontSize: 15)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ...iconGuide.map((ig) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0B3B2E),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFD4AF37)),
                                    ),
                                    child: Icon(ig.$1, color: const Color(0xFFE5C158), size: 18),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(ig.$2, style: TextStyle(color: titleColor, fontWeight: FontWeight.bold, fontSize: 13)),
                                        Text(ig.$3, style: TextStyle(color: bodyColor, fontSize: 12, height: 1.45)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            )),
                          ],
                        ),
                      );
                    }
                    final item = sections[idx - 1];
                    return Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFFD4AF37).withOpacity(isDark ? 0.28 : 0.4),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0B3B2E).withOpacity(isDark ? 0.85 : 0.1),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(item.$1, color: titleColor, size: 19),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  item.$2,
                                  style: TextStyle(
                                    color: titleColor,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item.$3,
                            style: TextStyle(
                              color: bodyColor,
                              fontSize: 13,
                              height: 1.65,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSplitTafsirPanel(AyahItem? activeAyah) {
    final isDark = _readingTheme == 'night';
    final bg = isDark ? const Color(0xFF181C1A) : const Color(0xFFEBF5FB);
    final fg = isDark ? Colors.white : Colors.black87;
    final ayahs = activeAyah != null ? [activeAyah] : _pageAyahs;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: const Border(top: BorderSide(color: Color(0xFFD4AF37), width: 1.5)),
      ),
      child: Column(
        children: [
          Container(
            color: const Color(0xFF0B3B2E),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: Row(
              children: [
                const Icon(Icons.menu_book, color: Color(0xFFE5C158), size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    QuranDataService.instance.getBookDisplayName(_selectedTafsirId),
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.settings, color: Color(0xFFE5C158), size: 18),
                  onPressed: () => _openTafsirSheet(),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, color: Colors.white, size: 18),
                  onPressed: () {
                    setState(() => _splitTafsirMode = false);
                    _storage.saveSplitTafsirMode(false);
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<Map<String, String>>(
              future: QuranDataService.instance.loadExtraTafsirForPage(_currentPage, _selectedTafsirId),
              builder: (_, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                return ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  itemCount: ayahs.length,
                  separatorBuilder: (_, __) => const Divider(height: 14),
                  itemBuilder: (_, i) {
                    final a = ayahs[i];
                    final t = snap.data?['${a.surah}:${a.ayah}'] ?? a.muyassar;
                    return Text(
                      '( ${a.ayah} )  $t',
                      style: TextStyle(fontSize: 16, height: 1.7, color: fg),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _jumpAudioToHit(int pageNum, AyahBox hit) {
    if (pageNum != _currentPage) {
      setState(() {
        _currentPage = pageNum;
        _loadPageMeta(pageNum);
      });
      _storage.saveLastPage(pageNum);
    }
    final idx = _pageAyahs.indexWhere((a) => a.surah == hit.surah && a.ayah == hit.ayah);
    if (idx >= 0) {
      _playFromAyahIndex(idx);
    }
  }

  Widget _buildReaderItem(int idx, ColorFilter? filter, AyahItem? playingAyah, {required bool continuous}) {
    if (idx >= 604) {
      final app = _kMushafAppendices[(idx - 604).clamp(0, _kMushafAppendices.length - 1)];
      return RepaintBoundary(
        child: HandwrittenExtraPageCard(
          fileName: app.file,
          title: app.title,
          filter: filter,
          isNight: _readingTheme == 'night',
          continuous: continuous,
          continuousHeight: continuous ? _continuousPageExtent(context) : null,
          onTap: () {
            setState(() => _showBars = !_showBars);
            if (_showBars) {
              _scheduleBarsAutoHide();
            } else {
              _barsAutoHideTimer?.cancel();
            }
          },
        ),
      );
    }
    return _buildPageCard(idx + 1, filter, playingAyah, continuous: continuous);
  }

  Widget _buildPageCard(
    int pageNum,
    ColorFilter? filter,
    AyahItem? playingAyah, {
    required bool continuous,
    Alignment? desktopAlignment,
    bool isSpreadHalf = false,
  }) {
    return RepaintBoundary(
      child: _buildPageCardInner(
        pageNum,
        filter,
        playingAyah,
        continuous: continuous,
        desktopAlignment: desktopAlignment,
        isSpreadHalf: isSpreadHalf,
      ),
    );
  }

  Widget _buildPageCardInner(
    int pageNum,
    ColorFilter? filter,
    AyahItem? playingAyah, {
    required bool continuous,
    Alignment? desktopAlignment,
    bool isSpreadHalf = false,
  }) {
    final boxes = pageNum == _currentPage ? _pageBoxes : QuranDataService.instance.getPageBoxes(pageNum, useRasm: _usePlainEdition);
    final mutCounts = _getPageMutashabihatCounts(pageNum);

    Widget img = PageImageService.instance.buildPageImage(pageNum);
    if (filter != null) img = ColorFiltered(colorFilter: filter, child: img);

    Widget pageStack = AspectRatio(
      aspectRatio: 1000 / 1400,
      child: LayoutBuilder(
        builder: (_, constraints) {
          final sz = Size(constraints.maxWidth, constraints.maxHeight);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              if (_hifzMaskMode) {
                final hit = _hitTestAyah(details.localPosition, sz, boxes);
                if (hit != null) {
                  final key = _ayahKey(hit.surah, hit.ayah);
                  setState(() {
                    if (_revealedAyahKeys.contains(key)) {
                      _revealedAyahKeys.remove(key);
                    } else {
                      _revealedAyahKeys.add(key);
                    }
                  });
                  return;
                }
              }
              if (_mutashabihatMode && mutCounts.isNotEmpty) {
                final hit = _hitTestAyah(details.localPosition, sz, boxes);
                if (hit != null) {
                  final key = _ayahKey(hit.surah, hit.ayah);
                  if (mutCounts.containsKey(key)) {
                    final found = QuranDataService.instance.findAyah(pageNum, hit.surah, hit.ayah);
                    if (found != null) {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedAyah = found);
                      _recordStoppedAyah(found);
                      _openTafsirSheet(focusAyah: found, initialTab: 3);
                      return;
                    }
                  }
                }
              }
              setState(() {
                if (_selectedAyah != null) {
                  _selectedAyah = null;
                } else {
                  _showBars = !_showBars;
                }
              });
              if (_showBars) {
                _scheduleBarsAutoHide();
              } else {
                _barsAutoHideTimer?.cancel();
              }
            },
            onDoubleTapDown: (details) {
              final hit = _hitTestAyah(details.localPosition, sz, boxes);
              if (hit != null) {
                final found = QuranDataService.instance.findAyah(pageNum, hit.surah, hit.ayah);
                if (found != null) {
                  HapticFeedback.mediumImpact();
                  setState(() {
                    _selectedAyah = found;
                    _showBars = true;
                  });
                  _recordStoppedAyah(found);
                  if (_isPlaying) {
                    _jumpAudioToHit(pageNum, hit);
                  }
                }
              }
            },
            onDoubleTap: () {},
            onSecondaryTapDown: (details) {
              final hit = _hitTestAyah(details.localPosition, sz, boxes);
              if (hit != null) {
                final found = QuranDataService.instance.findAyah(pageNum, hit.surah, hit.ayah);
                if (found != null) {
                  HapticFeedback.mediumImpact();
                  setState(() {
                    _selectedAyah = found;
                    _showBars = true;
                  });
                  _recordStoppedAyah(found);
                  if (_isPlaying) {
                    _jumpAudioToHit(pageNum, hit);
                  }
                }
              }
            },
            onLongPressStart: (details) {
              final hit = _hitTestAyah(details.localPosition, sz, boxes);
              if (hit != null) {
                final found = QuranDataService.instance.findAyah(pageNum, hit.surah, hit.ayah);
                if (found != null) {
                  HapticFeedback.mediumImpact();
                  setState(() {
                    _selectedAyah = found;
                    _showBars = true;
                  });
                  _recordStoppedAyah(found);
                  if (_isPlaying) {
                    _jumpAudioToHit(pageNum, hit);
                  }
                }
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                img,
                CustomPaint(
                  painter: _AyahOverlayPainter(
                    boxes: boxes,
                    playingKey: playingAyah != null ? _ayahKey(playingAyah.surah, playingAyah.ayah) : null,
                    selectedKey: _selectedAyah != null ? _ayahKey(_selectedAyah!.surah, _selectedAyah!.ayah) : null,
                    hifzMaskMode: _hifzMaskMode,
                    revealedKeys: _revealedAyahKeys,
                    mutashabihatCounts: mutCounts,
                    isNight: _readingTheme == 'night',
                    innerBox: QuranDataService.instance.getPageInnerBox(pageNum, useRasm: _usePlainEdition),
                    outerBox: QuranDataService.instance.getPageOuterBox(pageNum, useRasm: _usePlainEdition),
                    hideBorder: _hideBorder,
                  ),
                ),
                if (!_hideBorder && pageNum >= 3)
                  Builder(
                    builder: (_) {
                      final ib = QuranDataService.instance.getPageInnerBox(pageNum, useRasm: _usePlainEdition);
                      final ob = QuranDataService.instance.getPageOuterBox(pageNum, useRasm: _usePlainEdition);
                      final double cx = ((ob.left + ob.right) / 2.0) * sz.width;
                      final double cy = (pageNum <= 2
                              ? (ob.bottom - 0.023)
                              : ((ib.bottom + ob.bottom) / 2.0)) *
                          sz.height;
                      final double badgeW = sz.width * 0.112;
                      final double badgeH = sz.height * 0.031;
                      final bool night = _readingTheme == 'night';
                      return Positioned(
                        left: cx - badgeW / 2,
                        top: cy - badgeH / 2,
                        width: badgeW,
                        height: badgeH,
                        child: IgnorePointer(
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: night ? const Color(0xFF1A1E1C) : const Color(0xFFFAF6EB),
                              borderRadius: BorderRadius.circular(badgeH),
                              border: Border.all(
                                color: night ? const Color(0xFFD4AF37) : const Color(0xFF2B2418),
                                width: 1.6,
                              ),
                              boxShadow: const [
                                BoxShadow(color: Color(0x33000000), blurRadius: 2, offset: Offset(0, 1)),
                              ],
                            ),
                            child: Container(
                              margin: const EdgeInsets.all(2.0),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(badgeH),
                                border: Border.all(
                                  color: night ? const Color(0x77D4AF37) : const Color(0x998B6F3E),
                                  width: 0.9,
                                ),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  child: Text(
                                    _toArabicDigits(pageNum),
                                    style: TextStyle(
                                      color: night ? const Color(0xFFE5C158) : const Color(0xFF1A140B),
                                      fontSize: badgeH * 0.62,
                                      fontWeight: FontWeight.bold,
                                      height: 1.0,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );

    Widget cropBox(double left, double top, double right, double bottom) {
      final double l = left.clamp(0.0, 0.45);
      final double r = right.clamp(0.55, 1.0);
      final double t = top.clamp(0.0, 0.45);
      final double b = bottom.clamp(0.55, 1.0);
      final double wf = (r - l).clamp(0.35, 1.0);
      final double hf = (b - t).clamp(0.35, 1.0);
      final double ax = wf >= 0.999 ? 0.0 : ((2.0 * l) / (1.0 - wf)) - 1.0;
      final double ay = hf >= 0.999 ? 0.0 : ((2.0 * t) / (1.0 - hf)) - 1.0;
      return ClipRect(
        child: Align(
          alignment: Alignment(ax.clamp(-1.0, 1.0), ay.clamp(-1.0, 1.0)),
          widthFactor: wf,
          heightFactor: hf,
          child: SizedBox(width: 1000, height: 1400, child: pageStack),
        ),
      );
    }

    final bool isOpening = pageNum == 1 || pageNum == 2;
    final Rect innerBox = QuranDataService.instance.getPageInnerBox(pageNum, useRasm: _usePlainEdition);
    final Rect outerBox = QuranDataService.instance.getPageOuterBox(pageNum, useRasm: _usePlainEdition);

    // 1. وضع التمرير العمودي المتواصل (ارتفاع موحد 100% يمنع أي انحراف في اسم السورة ورقم الصفحة)
    if (continuous) {
      final double screenW = MediaQuery.of(context).size.width;
      final double pageH = _continuousPageExtent(context);
      if (isOpening) {
        final openingCropped = cropBox(outerBox.left, outerBox.top, outerBox.right, outerBox.bottom);
        return SizedBox(
          width: screenW,
          height: pageH,
          child: FittedBox(fit: BoxFit.fill, child: openingCropped),
        );
      }
      if (_hideBorder) {
        // نص صافٍ 100% بدون أي طرف إطار جانبي أو فاصل متعرج
        final cleanInner = cropBox(
          innerBox.left + 0.001,
          innerBox.top + 0.001,
          innerBox.right - 0.001,
          innerBox.bottom - 0.001,
        );
        return SizedBox(
          width: screenW,
          height: pageH,
          child: Column(
            children: [
              Expanded(
                child: SizedBox(
                  width: screenW,
                  child: FittedBox(fit: BoxFit.fill, child: cleanInner),
                ),
              ),
              Container(height: 1.0, color: const Color(0x44D4AF37)),
            ],
          ),
        );
      } else {
        // الإطار الزخرفي كامل ومتزن وملتصق تماماً بين الصفحات (فراغ 0px)
        final balancedOuter = cropBox(outerBox.left, outerBox.top, outerBox.right, outerBox.bottom);
        return SizedBox(
          width: screenW,
          height: pageH,
          child: FittedBox(fit: BoxFit.fill, child: balancedOuter),
        );
      }
    }

    final bool isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final bool isWideDesktop = _isWideDesktop(context);
    final bool useScrollFitWidth = _splitTafsirMode || (isLandscape && !isWideDesktop) || (isWideDesktop && _desktopFitWidth && !isSpreadHalf);

    // 2. وضع التكبير (عند النقر مرتين): إخفاء الإطار تماماً 100% دون ظهور أي طرف منه
    if (_hideBorder) {
      final Widget cleanInner = isOpening
          ? cropBox(innerBox.left, innerBox.top, innerBox.right, innerBox.bottom)
          : cropBox(
              innerBox.left + 0.001,
              innerBox.top + 0.001,
              innerBox.right - 0.001,
              innerBox.bottom - 0.001,
            );
      if (useScrollFitWidth) {
        return SingleChildScrollView(
          padding: _splitTafsirMode
              ? EdgeInsets.only(bottom: MediaQuery.of(context).size.height * 0.40)
              : const EdgeInsets.symmetric(vertical: 8),
          child: SizedBox(
            width: MediaQuery.of(context).size.width,
            child: FittedBox(fit: BoxFit.fitWidth, child: cleanInner),
          ),
        );
      }
      if (isWideDesktop) {
        final bool spreadFit = isSpreadHalf && _desktopSpreadFitWidth;
        final Widget centeredClean = Container(
          color: _pageBgColor(),
          alignment: desktopAlignment ?? Alignment.center,
          padding: isSpreadHalf ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: DecoratedBox(
            decoration: isSpreadHalf
                ? const BoxDecoration()
                : const BoxDecoration(
                    boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 4))],
                  ),
            child: FittedBox(fit: spreadFit ? BoxFit.fitWidth : BoxFit.contain, child: cleanInner),
          ),
        );
        return _pinchZoomEnabled && !isSpreadHalf
            ? InteractiveViewer(minScale: 1.0, maxScale: 3.5, panEnabled: true, scaleEnabled: true, child: centeredClean)
            : centeredClean;
      }
      final cleanWidget = SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.fill,
          child: cleanInner,
        ),
      );
      if (_pinchZoomEnabled) {
        return GestureDetector(
          onDoubleTap: () => _setElderlyZoom(_elderlyZoomScale > 1.2 ? 1.0 : 1.8),
          child: InteractiveViewer(
            transformationController: _elderlyZoomCtrl,
            minScale: 1.0,
            maxScale: 3.5,
            panEnabled: _elderlyZoomScale > 1.05,
            scaleEnabled: true,
            onInteractionEnd: (_) {
              final sc = _elderlyZoomCtrl.value.getMaxScaleOnAxis();
              if ((sc - _elderlyZoomScale).abs() > 0.02) {
                setState(() => _elderlyZoomScale = sc <= 1.03 ? 1.0 : sc);
              }
            },
            child: cleanWidget,
          ),
        );
      }
      return cleanWidget;
    }

    // 3. الوضع العادي الافتراضي: الصفحة بإطارها الكامل بكافة تفاصيله تملأ واجهة الهاتف تماماً
    final Widget fullFrame = cropBox(outerBox.left, outerBox.top, outerBox.right, outerBox.bottom);
    if (useScrollFitWidth) {
      final scrollView = SingleChildScrollView(
        padding: _splitTafsirMode
            ? EdgeInsets.only(bottom: MediaQuery.of(context).size.height * 0.40)
            : const EdgeInsets.symmetric(vertical: 6),
        child: SizedBox(
          width: MediaQuery.of(context).size.width,
          child: FittedBox(fit: BoxFit.fitWidth, child: fullFrame),
        ),
      );
      if (_pinchZoomEnabled) {
        return GestureDetector(
          onDoubleTap: () => _setElderlyZoom(_elderlyZoomScale > 1.2 ? 1.0 : 1.8),
          child: InteractiveViewer(
            transformationController: _elderlyZoomCtrl,
            minScale: 1.0,
            maxScale: 3.5,
            panEnabled: _elderlyZoomScale > 1.05,
            scaleEnabled: true,
            onInteractionEnd: (_) {
              final sc = _elderlyZoomCtrl.value.getMaxScaleOnAxis();
              if ((sc - _elderlyZoomScale).abs() > 0.02) {
                setState(() => _elderlyZoomScale = sc <= 1.03 ? 1.0 : sc);
              }
            },
            child: scrollView,
          ),
        );
      }
      return scrollView;
    }
    if (isWideDesktop) {
      final bool spreadFit = isSpreadHalf && _desktopSpreadFitWidth;
      final Widget centeredFrame = Container(
        color: _pageBgColor(),
        alignment: desktopAlignment ?? Alignment.center,
        padding: isSpreadHalf ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: DecoratedBox(
          decoration: isSpreadHalf
              ? const BoxDecoration()
              : const BoxDecoration(
                  boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 4))],
                ),
          child: FittedBox(fit: spreadFit ? BoxFit.fitWidth : BoxFit.contain, child: fullFrame),
        ),
      );
      return _pinchZoomEnabled && !isSpreadHalf
          ? InteractiveViewer(minScale: 1.0, maxScale: 3.5, panEnabled: true, scaleEnabled: true, child: centeredFrame)
          : centeredFrame;
    }

    final frameWidget = SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.fill,
        child: fullFrame,
      ),
    );
    if (_pinchZoomEnabled) {
      return GestureDetector(
        onDoubleTap: () => _setElderlyZoom(_elderlyZoomScale > 1.2 ? 1.0 : 1.8),
        child: InteractiveViewer(
          transformationController: _elderlyZoomCtrl,
          minScale: 1.0,
          maxScale: 3.5,
          panEnabled: _elderlyZoomScale > 1.05,
          scaleEnabled: true,
          onInteractionEnd: (_) {
            final sc = _elderlyZoomCtrl.value.getMaxScaleOnAxis();
            if ((sc - _elderlyZoomScale).abs() > 0.02) {
              setState(() => _elderlyZoomScale = sc <= 1.03 ? 1.0 : sc);
            }
          },
          child: frameWidget,
        ),
      );
    }
    return frameWidget;
  }


  void _setSleepTimer(int minutes) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    if (minutes <= 0) {
      setState(() => _sleepMinutesLeft = 0);
      return;
    }
    setState(() => _sleepMinutesLeft = minutes);
    _sleepTimer = Timer.periodic(const Duration(minutes: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_sleepMinutesLeft <= 1) {
        t.cancel();
        _audio.stop();
        setState(() {
          _sleepMinutesLeft = 0;
          _isPlaying = false;
          _playingIndex = -1;
          _playingAyahItem = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إيقاف التلاوة تلقائياً بانتهاء مؤقت النوم')),
        );
      } else {
        setState(() => _sleepMinutesLeft--);
      }
    });
  }

  Future<void> _jumpAndPlaySpecificAyah(int surahNum, int ayahNum) async {
    int? targetPage;
    for (int p = 1; p <= 604; p++) {
      final found = QuranDataService.instance.findAyah(p, surahNum, ayahNum);
      if (found != null) {
        targetPage = p;
        break;
      }
    }
    if (targetPage == null) return;
    if (targetPage != _currentPage) {
      _programmaticTurn = true;
      _goToPage(targetPage);
      await Future.delayed(const Duration(milliseconds: 220));
    }
    if (!mounted) return;
    final idx = _pageAyahs.indexWhere((a) => a.surah == surahNum && a.ayah == ayahNum);
    if (idx >= 0) {
      await _playFromAyahIndex(idx);
    }
  }

  void _openRangeRepeatDialog() {
    final surah = surahForPage(_currentPage);
    int startA = _selectedAyah?.surah == surah.number ? _selectedAyah!.ayah : (_pageAyahs.isNotEmpty ? _pageAyahs.first.ayah : 1);
    int endA = (startA + 4).clamp(startA, surah.ayahs);
    int times = _audio.rangeRepeatCount;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text('تكرار مقطع للحفظ — سورة ${surah.name}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('من آية: '),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButton<int>(
                        value: startA,
                        isExpanded: true,
                        items: List.generate(surah.ayahs, (i) => DropdownMenuItem(value: i + 1, child: Text('آية ${i + 1}'))),
                        onChanged: (v) {
                          if (v != null) {
                            setD(() {
                              startA = v;
                              if (endA < startA) endA = startA;
                            });
                          }
                        },
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const Text('إلى آية: '),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButton<int>(
                        value: endA,
                        isExpanded: true,
                        items: List.generate(
                          surah.ayahs - startA + 1,
                          (i) => DropdownMenuItem(value: startA + i, child: Text('آية ${startA + i}')),
                        ),
                        onChanged: (v) {
                          if (v != null) setD(() => endA = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('عدد مرات تكرار المقطع:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final t in [2, 3, 5, 10, 999])
                      ChoiceChip(
                        label: Text(t == 999 ? '∞' : '$t×'),
                        selected: times == t,
                        onSelected: (_) => setD(() => times = t),
                      ),
                  ],
                ),
              ],
            ),
            actions: [
              if (_audio.rangeRepeatEnabled)
                TextButton(
                  onPressed: () {
                    _audio.clearRangeRepeat();
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إيقاف تكرار المقطع')));
                  },
                  child: const Text('إلغاء التكرار', style: TextStyle(color: Colors.red)),
                ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
                onPressed: () {
                  _audio.setRangeRepeat(
                    surah: surah.number,
                    startAyah: startA,
                    endAyah: endA,
                    repeatTimes: times,
                  );
                  Navigator.pop(ctx);
                  _jumpAndPlaySpecificAyah(surah.number, startA);
                },
                child: const Text('بدء التكرار'),
              ),
            ],
          ),
        ),
      ),
    );
  }


  Future<void> _openTafsirLibrary({int initialTab = 0, AyahItem? openSheetAfterFor}) async {
    final picked = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => TafsirLibraryScreen(
          currentEditionId: _selectedTafsirId,
          readingTheme: _readingTheme,
          initialTab: initialTab,
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedTafsirId = picked);
      _storage.saveTafsirId(picked);
      if (openSheetAfterFor != null) {
        _openTafsirSheet(focusAyah: openSheetAfterFor);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم اختيار: ${QuranDataService.instance.getBookDisplayName(picked)}')),
        );
      }
    }
  }

  void _openAyahMutashabihatSheet(AyahItem target) {
    final matches = QuranDataService.instance.findSimilarAyahs(target);
    final isDark = _readingTheme == 'night';
    final textColor = isDark ? Colors.white : Colors.black87;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF1A1D1B) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          maxChildSize: 0.92,
          minChildSize: 0.4,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'المتشابهات والآيات المتكررة (${matches.length})',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B3B2E),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFD4AF37)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الآية الأصلية: سورة ${surahNameByNumber(target.surah)} — آية ${target.ayah} (صفحة ${target.page})',
                        style: const TextStyle(color: Color(0xFFE5C158), fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(target.text, style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.65)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: matches.isEmpty
                      ? Center(
                          child: Text(
                            'هذه الآية فريدة ولا توجد لها آيات متطابقة أو شديدة التشابه في سور أخرى.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: textColor.withOpacity(0.75)),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollCtrl,
                          itemCount: matches.length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (_, i) {
                            final m = matches[i];
                            final a = m.ayah;
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'سورة ${surahNameByNumber(a.surah)} — آية ${a.ayah} (صفحة ${a.page})',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: textColor),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: m.isExact ? const Color(0xFF0B3B2E) : const Color(0xFFB8860B),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      m.isExact ? 'متطابقة 100%' : 'تشابه ${m.similarityPercent}%',
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  a.text,
                                  style: TextStyle(fontSize: 16, height: 1.7, color: textColor.withOpacity(0.9)),
                                ),
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                _goToPage(a.page);
                                setState(() => _selectedAyah = a);
                                _recordStoppedAyah(a);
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
  }

  void _openPageMutashabihatSheet() {
    final isDark = _readingTheme == 'night';
    final textColor = isDark ? Colors.white : Colors.black87;
    final pageItems = <(AyahItem, List<SimilarAyahMatch>)>[];
    for (final a in _pageAyahs) {
      final m = QuranDataService.instance.findSimilarAyahs(a, limit: 8);
      if (m.isNotEmpty) pageItems.add((a, m));
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF1A1D1B) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          maxChildSize: 0.92,
          minChildSize: 0.4,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Text(
                  'متشابهات صفحة $_currentPage (${pageItems.length} آيات لها متشابهات)',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: textColor),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: pageItems.isEmpty
                      ? Center(
                          child: Text(
                            'لا توجد آيات متكررة أو شديدة التشابه في هذه الصفحة.',
                            style: TextStyle(color: textColor.withOpacity(0.75)),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollCtrl,
                          itemCount: pageItems.length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (_, i) {
                            final (a, list) = pageItems[i];
                            final exactCount = list.where((x) => x.isExact).length;
                            return ListTile(
                              title: Text(
                                '${surahNameByNumber(a.surah)} : آية ${a.ayah}',
                                style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0B3B2E)),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(a.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: textColor)),
                                  const SizedBox(height: 4),
                                  Text(
                                    exactCount > 0
                                        ? 'متطابقة في $exactCount موضع • إجمالي المتشابهات: ${list.length}'
                                        : 'عدد الآيات المتشابهة في سور أخرى: ${list.length}',
                                    style: const TextStyle(fontSize: 12, color: Color(0xFFB8860B), fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                              trailing: const Icon(Icons.chevron_left, color: Color(0xFFD4AF37)),
                              onTap: () {
                                Navigator.pop(ctx);
                                _openAyahMutashabihatSheet(a);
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
  }

  Future<void> _openKhatmahScreen() async {
    final targetPage = await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => KhatmahScreen(
          currentPage: _currentPage,
          readingTheme: _readingTheme,
        ),
      ),
    );
    if (targetPage != null && mounted) {
      _goToPage(targetPage);
    }
  }

  AyahNote? _findNoteForAyah(int surah, int ayah) {
    for (final n in _ayahNotes) {
      if (n.surah == surah && n.ayah == ayah) return n;
    }
    return null;
  }

  void _openAyahNoteDialog(AyahItem a) {
    final existing = _findNoteForAyah(a.surah, a.ayah);
    final ctrl = TextEditingController(text: existing?.note ?? '');
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(
            'ملاحظة وتدبر — ${surahNameByNumber(a.surah)} : آية ${a.ayah}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0x140B3B2E),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  a.text,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, height: 1.6),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'اكتب خاطرتك أو فائدتك التدبرية هنا...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () {
                  setState(() => _ayahNotes.removeWhere((n) => n.id == existing.id));
                  _storage.saveAyahNotes(_ayahNotes);
                  Navigator.pop(ctx);
                },
                child: const Text('حذف', style: TextStyle(color: Colors.red)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
              onPressed: () {
                final text = ctrl.text.trim();
                if (text.isEmpty) {
                  Navigator.pop(ctx);
                  return;
                }
                final note = AyahNote(
                  id: existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
                  surah: a.surah,
                  ayah: a.ayah,
                  page: a.page,
                  note: text,
                  updatedAt: DateTime.now().millisecondsSinceEpoch,
                );
                setState(() {
                  _ayahNotes.removeWhere((n) => n.surah == a.surah && n.ayah == a.ayah);
                  _ayahNotes.insert(0, note);
                });
                _storage.saveAyahNotes(_ayahNotes);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ الملاحظة في مفكرة التدبر')));
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  void _openAllNotesSheet() {
    final searchCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final q = searchCtrl.text.trim();
          final filtered = q.isEmpty
              ? _ayahNotes
              : _ayahNotes.where((n) => n.note.contains(q) || surahNameByNumber(n.surah).contains(q) || '${n.page}'.contains(q) || '${n.ayah}'.contains(q)).toList();
          return Directionality(
            textDirection: TextDirection.rtl,
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.78,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const Text('مفكرة التدبر والملاحظات الشخصية', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: searchCtrl,
                      decoration: const InputDecoration(
                        hintText: 'ابحث في ملاحظاتك...',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setS(() {}),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(child: Text('لا توجد ملاحظات بعد — اضغط مطولاً على أي آية لإضافة ملاحظة تدبرية'))
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (_, i) {
                                final n = filtered[i];
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: const Color(0xFF0B3B2E),
                                    child: Text('${n.page}', style: const TextStyle(color: Color(0xFFE5C158), fontSize: 12)),
                                  ),
                                  title: Text('سورة ${surahNameByNumber(n.surah)} — آية ${n.ayah}',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                  subtitle: Text(n.note, maxLines: 3, overflow: TextOverflow.ellipsis),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                                    onPressed: () {
                                      setState(() => _ayahNotes.removeWhere((x) => x.id == n.id));
                                      _storage.saveAyahNotes(_ayahNotes);
                                      setS(() {});
                                    },
                                  ),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    _goToPage(n.page);
                                    final found = QuranDataService.instance.findAyah(n.page, n.surah, n.ayah);
                                    if (found != null) {
                                      setState(() => _selectedAyah = found);
                                      _recordStoppedAyah(found);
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

  void _openSurahInfoSheet(SurahInfo surah) {
    final int nextStart = surah.number < 114 ? kSurahs[surah.number].startPage : 605;
    final int endPage = (nextStart - 1).clamp(surah.startPage, 604);
    final int pagesCount = (endPage - surah.startPage + 1).clamp(1, 604);
    final int juz = juzForPage(surah.startPage);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B3B2E),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFD4AF37), width: 1.5),
                ),
                child: Column(
                  children: [
                    Text('سورة ${surah.name}',
                        style: const TextStyle(color: Color(0xFFE5C158), fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Text(
                      'ترتيبها في المصحف: ${surah.number}  •  ${surah.type}  •  ${surah.ayahs} آية',
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'الجزء $juz  •  من صفحة ${surah.startPage} إلى صفحة $endPage ($pagesCount صفحة)',
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
                      icon: const Icon(Icons.first_page, size: 18),
                      label: const Text('بداية السورة'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _goToPage(surah.startPage);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0B3B2E),
                        side: const BorderSide(color: Color(0xFFD4AF37)),
                      ),
                      icon: const Icon(Icons.menu_book, size: 18),
                      label: const Text('تفسير الصفحة'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openTafsirSheet();
                      },
                    ),
                  ),
                ],
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _shareAyahCard(AyahItem a, {String? tafsir}) async {
    if (!mounted) return;
    await AyahCardSheet.show(
      context,
      ayahText: a.text,
      surahName: surahNameByNumber(a.surah),
      ayahNumber: a.ayah,
      tafsirText: tafsir,
    );
  }


  Future<void> _openDailyProvision({int initialTab = 0}) async {
    final jumpPage = await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => DailyProvisionScreen(readingTheme: _readingTheme, initialTab: initialTab),
      ),
    );
    if (jumpPage != null && jumpPage >= 1 && jumpPage <= 604 && mounted) {
      _goToPage(jumpPage);
    }
  }

  void _handleAppShortcut(String shortcut) {
    if (shortcut == 'adhkar') {
      _openDailyProvision(initialTab: 0);
    } else if (shortcut == 'prayer') {
      _openDailyProvision(initialTab: 2);
    }
  }

  void _resetInactivityTimer() {
    _inactivityTimer?.cancel();
    if (!_keepScreenTimeout15) return;
    WakelockPlus.enable();
    _inactivityTimer = Timer(const Duration(minutes: 15), () {
      WakelockPlus.disable();
    });
  }

  Future<void> _maybeShowFirstTapHint(
    String key,
    String title,
    String description,
    IconData icon,
    VoidCallback proceed,
  ) async {
    if (_skipAllHints || _seenHints.contains(key)) {
      proceed();
      return;
    }
    _seenHints.add(key);
    _storage.markHintSeen(key);
    final cont = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF0E2F25),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFD4AF37), width: 1.4),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF154739),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: const Color(0xFFE5C158), size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: const TextStyle(color: Color(0xFFE5C158), fontSize: 16, fontWeight: FontWeight.bold))),
            ],
          ),
          content: Text(description, style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.6)),
          actions: [
            TextButton(
              onPressed: () {
                setState(() => _skipAllHints = true);
                _storage.saveSkipAllHints(true);
                Navigator.pop(ctx, true);
              },
              child: const Text('تخطي كل الشروحات', style: TextStyle(color: Colors.white70)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD4AF37),
                foregroundColor: const Color(0xFF07261E),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('فهمت', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
    if (cont == true && mounted) proceed();
  }

  Future<void> _showFirstLaunchWelcome() async {
    await _storage.saveWelcomeShown(true);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF0E2F25),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFD4AF37), width: 1.5),
          ),
          title: const Row(
            children: [
              Icon(Icons.auto_stories, color: Color(0xFFE5C158), size: 26),
              SizedBox(width: 10),
              Expanded(child: Text('مرحباً بك في مصحف العابد', style: TextStyle(color: Color(0xFFE5C158), fontSize: 17, fontWeight: FontWeight.bold))),
            ],
          ),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('3 خطوات سريعة لقراءة مريحة:', style: TextStyle(color: Color(0xFFFFE082), fontSize: 13.5, fontWeight: FontWeight.bold)),
              SizedBox(height: 10),
              Text('1. المس وسط الصفحة لإظهار أو إخفاء الأشرطة.', style: TextStyle(color: Colors.white, fontSize: 13.5, height: 1.6)),
              Text('2. اضغط مطولاً على أي آية للتفسير والتلاوة والملاحظات.', style: TextStyle(color: Colors.white, fontSize: 13.5, height: 1.6)),
              Text('3. افتح القائمة الجانبية للفهرس والزاد اليومي والبحث الفوري عن أي أداة.', style: TextStyle(color: Colors.white, fontSize: 13.5, height: 1.6)),
            ],
          ),
          actions: [
            if (!PageImageService.instance.isBundledOffline && !kIsWeb)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFE5C158),
                  side: const BorderSide(color: Color(0xFFD4AF37)),
                ),
                icon: const Icon(Icons.cloud_download, size: 17),
                label: const Text('تنزيل كامل صفحات المصحف (604 صفحة)', style: TextStyle(fontSize: 12)),
                onPressed: () {
                  Navigator.pop(ctx);
                  _openPagesDownloadDialog();
                },
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('تخطي', style: TextStyle(color: Colors.white70)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD4AF37),
                foregroundColor: const Color(0xFF07261E),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ابدأ القراءة', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }


  void _handleKhatmahPositionTap() {
    if (_khatmahPage <= 0 || _khatmahPage == _currentPage) {
      setState(() => _khatmahPage = _currentPage);
      _storage.saveKhatmahPage(_currentPage);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ موضع الختمة على صفحة $_currentPage ✓')),
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0E2F25),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: Color(0x88D4AF37)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.bookmark_added, color: Color(0xFFE5C158), size: 22),
                    const SizedBox(width: 8),
                    Text(
                      'موضع الختمة (محفوظ على ص $_khatmahPage)',
                      style: const TextStyle(color: Color(0xFFE5C158), fontSize: 15.5, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD4AF37),
                    foregroundColor: const Color(0xFF07261E),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.menu_book_outlined),
                  label: Text('الانتقال إلى موضع الختمة (صفحة $_khatmahPage)', style: const TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _goToPage(_khatmahPage);
                  },
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0x88D4AF37)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.edit_location_alt_outlined, color: Color(0xFFE5C158)),
                  label: Text('تحديث موضع الختمة إلى الصفحة الحالية (ص $_currentPage)'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    setState(() => _khatmahPage = _currentPage);
                    _storage.saveKhatmahPage(_currentPage);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('تم تحديث موضع الختمة إلى صفحة $_currentPage ✓')),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<int?> _pickCustomDurationDialog({
    required String title,
    required String unit,
    required int initialValue,
    required int min,
    required int max,
  }) async {
    int val = initialValue.clamp(min, max);
    final ctrl = TextEditingController(text: '$val');
    return showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: const Color(0xFF0E2F25),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: Color(0xFFD4AF37)),
            ),
            title: Text(title, style: const TextStyle(color: Color(0xFFE5C158), fontSize: 15, fontWeight: FontWeight.bold)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline, color: Color(0xFFE5C158)),
                      onPressed: val > min
                          ? () {
                              setD(() {
                                val = (val - 1).clamp(min, max);
                                ctrl.text = '$val';
                              });
                            }
                          : null,
                    ),
                    SizedBox(
                      width: 90,
                      child: TextField(
                        controller: ctrl,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          suffixText: unit,
                          suffixStyle: const TextStyle(color: Color(0xFFE5C158), fontSize: 12),
                          enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0x88D4AF37))),
                          focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFE5C158))),
                        ),
                        onChanged: (s) {
                          final parsed = int.tryParse(s.trim());
                          if (parsed != null) val = parsed.clamp(min, max);
                        },
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline, color: Color(0xFFE5C158)),
                      onPressed: val < max
                          ? () {
                              setD(() {
                                val = (val + 1).clamp(min, max);
                                ctrl.text = '$val';
                              });
                            }
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('المدى المسموح: $min – $max $unit', style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(color: Colors.white70)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD4AF37), foregroundColor: const Color(0xFF07261E)),
                onPressed: () {
                  final parsed = int.tryParse(ctrl.text.trim()) ?? val;
                  Navigator.pop(ctx, parsed.clamp(min, max));
                },
                child: const Text('اعتماد', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _applySmartContextOnStartup() async {
    final now = DateTime.now();
    if (_autoNightBySunset) {
      try {
        final useGps = await _storage.getPrayerUseGps();
        final gpsLat = await _storage.getPrayerGpsLat();
        final gpsLng = await _storage.getPrayerGpsLng();
        final city = PrayerTimesService.findCity(await _storage.getPrayerCityId());
        final lat = (useGps && gpsLat != null) ? gpsLat : city.lat;
        final lng = (useGps && gpsLng != null) ? gpsLng : city.lng;
        final methodStr = await _storage.getPrayerMethod();
        final offsets = await _storage.getPrayerOffsets();
        final times = PrayerTimesService.calculate(
          date: now,
          lat: lat,
          lng: lng,
          method: methodStr,
          minuteOffsets: offsets,
        );
        final isNightNow = now.isAfter(times.maghrib) || now.isBefore(times.sunrise);
        final desired = isNightNow ? 'night' : 'day';
        if (mounted && _readingTheme != desired) {
          setState(() => _readingTheme = desired);
          _storage.saveReadingTheme(desired);
        }
      } catch (_) {}
    }

    if (_contextualSuggestionsEnabled && mounted) {
      if (now.weekday == DateTime.friday && now.hour >= 6 && now.hour <= 18) {
        setState(() {
          _contextualBannerText = 'جمعة مباركة — هل تود قراءة سورة الكهف الآن؟';
          _contextualBannerPage = 293;
          _contextualBannerOpenAdhkar = false;
        });
      } else if (now.hour >= 21 || now.hour < 4) {
        setState(() {
          _contextualBannerText = 'وقت المساء والنوم — سورة الملك أو أذكار النوم قبل المنام';
          _contextualBannerPage = 562;
          _contextualBannerOpenAdhkar = true;
        });
      }
    }
  }

  void _openSmartHifzReviewSheet() {
    final now = DateTime.now();
    final todayIso = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    int daysSince(int surahNum) {
      final raw = _hifzReviewDates[surahNum];
      if (raw == null || raw.isEmpty) return 9999;
      final dt = DateTime.tryParse(raw);
      if (dt == null) return 9999;
      return now.difference(dt).inDays;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0E2F25),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: Color(0x88D4AF37)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final sorted = List<SurahInfo>.from(kSurahs)
            ..sort((a, b) {
              final da = daysSince(a.number);
              final db = daysSince(b.number);
              final aReviewed = da < 9999;
              final bReviewed = db < 9999;
              if (aReviewed && !bReviewed) return -1;
              if (!aReviewed && bReviewed) return 1;
              if (aReviewed && bReviewed) return db.compareTo(da); // الأقدم مراجعة أولاً
              return a.number.compareTo(b.number);
            });
          final reviewedCount = _hifzReviewDates.length;
          final dueCount = _hifzReviewDates.keys.where((k) => daysSince(k) >= 7).length;

          return Directionality(
            textDirection: TextDirection.rtl,
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.82,
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 44,
                    height: 4.5,
                    decoration: BoxDecoration(color: Colors.white30, borderRadius: BorderRadius.circular(4)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                    child: Column(
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.psychology_outlined, color: Color(0xFFE5C158), size: 22),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'المراجعة الذكية المتباعدة للحفظ (دون نت)',
                                style: TextStyle(color: Color(0xFFE5C158), fontSize: 15.5, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'السور المسجّلة: $reviewedCount  •  تحتاج مراجعة الآن (≥ 7 أيام): $dueCount',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: Colors.white24),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      itemCount: sorted.length,
                      separatorBuilder: (_, __) => const Divider(color: Colors.white12, height: 1),
                      itemBuilder: (_, i) {
                        final s = sorted[i];
                        final d = daysSince(s.number);
                        final isNever = d >= 9999;
                        final isDue = !isNever && d >= 7;
                        final statusText = isNever
                            ? 'لم تُسجّل مراجعتها بعد'
                            : (d == 0 ? 'تمت مراجعتها اليوم ✓' : 'آخر مراجعة منذ $d يوم');
                        final statusColor = isDue
                            ? Colors.orangeAccent
                            : (d == 0 ? Colors.lightGreenAccent : Colors.white60);
                        return ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: isDue ? Colors.orange.withOpacity(0.25) : const Color(0xFF174538),
                            child: Text('${s.number}', style: const TextStyle(color: Color(0xFFE5C158), fontSize: 11.5, fontWeight: FontWeight.bold)),
                          ),
                          title: Text('سورة ${s.name}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5)),
                          subtitle: Text(statusText, style: TextStyle(color: statusColor, fontSize: 11.5)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'فتح السورة في المصحف',
                                icon: const Icon(Icons.menu_book_outlined, color: Color(0xFFE5C158), size: 20),
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  _goToPage(s.startPage);
                                },
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: d == 0 ? Colors.green.shade700 : const Color(0xFFD4AF37),
                                  foregroundColor: d == 0 ? Colors.white : const Color(0xFF07261E),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () {
                                  setState(() => _hifzReviewDates[s.number] = todayIso);
                                  setS(() {});
                                  _storage.saveHifzReviewDates(_hifzReviewDates);
                                },
                                child: Text(d == 0 ? 'مُراجَعة ✓' : 'راجعتها', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openQuickViewNavSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0E2F25),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: Color(0x88D4AF37)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.tune_rounded, color: Color(0xFFE5C158), size: 22),
                      SizedBox(width: 8),
                      Text('العرض والتصفح السريع', style: TextStyle(color: Color(0xFFE5C158), fontSize: 16, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('1. طريقة التصفح:', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('أفقي (افتراضي)'),
                        selected: _scrollMode == 'horizontal',
                        selectedColor: const Color(0xFFD4AF37),
                        labelStyle: TextStyle(color: _scrollMode == 'horizontal' ? const Color(0xFF07261E) : Colors.white, fontWeight: FontWeight.bold),
                        backgroundColor: const Color(0xFF174538),
                        onSelected: (_) {
                          _setScrollMode('horizontal');
                          _persistAllState();
                          setSheetState(() {});
                        },
                      ),
                      ChoiceChip(
                        label: const Text('عمودي صفحات'),
                        selected: _scrollMode == 'vertical_page',
                        selectedColor: const Color(0xFFD4AF37),
                        labelStyle: TextStyle(color: _scrollMode == 'vertical_page' ? const Color(0xFF07261E) : Colors.white, fontWeight: FontWeight.bold),
                        backgroundColor: const Color(0xFF174538),
                        onSelected: (_) {
                          _setScrollMode('vertical_page');
                          _persistAllState();
                          setSheetState(() {});
                        },
                      ),
                      ChoiceChip(
                        label: const Text('عمودي مستمر'),
                        selected: _scrollMode == 'vertical_continuous',
                        selectedColor: const Color(0xFFD4AF37),
                        labelStyle: TextStyle(color: _scrollMode == 'vertical_continuous' ? const Color(0xFF07261E) : Colors.white, fontWeight: FontWeight.bold),
                        backgroundColor: const Color(0xFF174538),
                        onSelected: (_) {
                          _setScrollMode('vertical_continuous');
                          _persistAllState();
                          setSheetState(() {});
                        },
                      ),
                    ],
                  ),
                  if (_isWideDesktop(context)) ...[
                    const SizedBox(height: 12),
                    const Text('عرض الكمبيوتر والشاشات العريضة:', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: const Text('صفحة كاملة'),
                          selected: !_desktopTwoPageSpread && !_desktopFitWidth,
                          selectedColor: const Color(0xFFD4AF37),
                          labelStyle: TextStyle(color: (!_desktopTwoPageSpread && !_desktopFitWidth) ? const Color(0xFF07261E) : Colors.white, fontWeight: FontWeight.bold),
                          backgroundColor: const Color(0xFF174538),
                          onSelected: (_) {
                            _setDesktopViewMode('single');
                            setSheetState(() {});
                          },
                        ),
                        ChoiceChip(
                          label: const Text('مصحف مفتوح (صفحتان)'),
                          selected: _desktopTwoPageSpread && !_desktopSpreadFitWidth,
                          selectedColor: const Color(0xFFD4AF37),
                          labelStyle: TextStyle(color: (_desktopTwoPageSpread && !_desktopSpreadFitWidth) ? const Color(0xFF07261E) : Colors.white, fontWeight: FontWeight.bold),
                          backgroundColor: const Color(0xFF174538),
                          onSelected: (_) {
                            _setDesktopViewMode('spread');
                            setSheetState(() {});
                          },
                        ),
                        ChoiceChip(
                          label: const Text('مصحف مفتوح (ملء العرض)'),
                          selected: _desktopTwoPageSpread && _desktopSpreadFitWidth,
                          selectedColor: const Color(0xFFD4AF37),
                          labelStyle: TextStyle(color: (_desktopTwoPageSpread && _desktopSpreadFitWidth) ? const Color(0xFF07261E) : Colors.white, fontWeight: FontWeight.bold),
                          backgroundColor: const Color(0xFF174538),
                          onSelected: (_) {
                            _setDesktopViewMode('spread_fit');
                            setSheetState(() {});
                          },
                        ),
                        ChoiceChip(
                          label: const Text('ملء العرض (كالهاتف الأفقي)'),
                          selected: _desktopFitWidth,
                          selectedColor: const Color(0xFFD4AF37),
                          labelStyle: TextStyle(color: _desktopFitWidth ? const Color(0xFF07261E) : Colors.white, fontWeight: FontWeight.bold),
                          backgroundColor: const Color(0xFF174538),
                          onSelected: (_) {
                            _setDesktopViewMode('fit_width');
                            setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                  ],
                  const Divider(color: Color(0x33FFFFFF), height: 22),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.volume_up_outlined, color: Color(0xFFE5C158)),
                    title: const Text('2. تقليب الصفحات بأزرار الصوت', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                    subtitle: const Text('يتوقف التقليب تلقائياً أثناء تشغيل صوت القارئ', style: TextStyle(color: Colors.white60, fontSize: 11.5)),
                    value: _volumeKeysPageTurn,
                    onChanged: (v) {
                      setState(() => _volumeKeysPageTurn = v);
                      _storage.saveVolumeKeysPageTurn(v);
                      NativeBridgeService.instance.setVolumeKeysEnabled(v);
                      _persistAllState();
                      setSheetState(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFFE5C158),
                    secondary: const Icon(Icons.screen_rotation, color: Color(0xFFE5C158)),
                    title: const Text('3. التدوير التلقائي للشاشة', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                    subtitle: const Text('عمودي / أفقي بحساس الهاتف (مغلق افتراضياً)', style: TextStyle(color: Colors.white60, fontSize: 11.5)),
                    value: _landscapeReading,
                    onChanged: (v) {
                      setState(() => _landscapeReading = v);
                      _storage.saveLandscapeReading(v);
                      _applyOrientation(v);
                      _persistAllState();
                      setSheetState(() {});
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openNumericPageKeypad() {
    final ctrl = TextEditingController(text: '$_currentPage');
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF0E2F25),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFD4AF37)),
          ),
          title: const Text('انتقال سريع لرقم الصفحة (1 - 604)', style: TextStyle(color: Color(0xFFE5C158), fontSize: 15, fontWeight: FontWeight.bold)),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0xFF174538),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onSubmitted: (v) {
              final n = int.tryParse(v.trim());
              if (n != null && n >= 1 && n <= 604) {
                Navigator.pop(ctx);
                _goToPage(n);
              }
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء', style: TextStyle(color: Colors.white70))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD4AF37), foregroundColor: const Color(0xFF07261E)),
              onPressed: () {
                final n = int.tryParse(ctrl.text.trim());
                if (n != null && n >= 1 && n <= 604) {
                  Navigator.pop(ctx);
                  _goToPage(n);
                }
              },
              child: const Text('انتقال', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  List<(IconData, String, VoidCallback)> _drawerFeatureMatches(String raw) {
    final q = raw.trim();
    if (q.length < 2) return const [];
    final all = <(List<String>, IconData, String, VoidCallback)>[
      (['مسبحة', 'تسبيح', 'سبحة'], Icons.fingerprint, 'المسبحة الرقمية (الزاد اليومي)', () => _openDailyProvision(initialTab: 1)),
      (['رمضان', 'زاد رمضان', 'امساكية', 'إمساكية', 'سحور', 'افطار', 'إفطار', 'زكاة الفطر', 'ليلة القدر'], Icons.nights_stay_outlined, 'زاد رمضان (الختمة والإمساكية والأدعية)', () => _openRamadanScreen()),
      (['اذكار', 'أذكار', 'حصن', 'صباح', 'مساء'], Icons.wb_sunny_outlined, 'أذكار حصن المسلم (15 باباً)', () => _openDailyProvision(initialTab: 0)),
      (['قبلة', 'بوصلة', 'صلاة', 'مواقيت', 'أذان', 'اذان'], Icons.explore_outlined, 'مواقيت الصلاة، القبلة والأذان', () => _openDailyProvision(initialTab: 2)),
      (['تقويم', 'هجري', 'تاريخ'], Icons.calendar_month, 'التقويم الهجري الشهري', () => _openDailyProvision(initialTab: 3)),
      (['ودجت', 'شاشة القفل', 'ويدجت'], Icons.widgets_outlined, 'إعدادات ودجت الشاشة والقفل', () => _openDailyProvision(initialTab: 4)),
      (['حفظ', 'تسميع', 'لقني', 'اختبار'], Icons.school_outlined, 'وضع الحفظ واختبار التسميع', () {
        setState(() => _hifzMaskMode = !_hifzMaskMode);
        _storage.saveHifzMaskMode(_hifzMaskMode);
      }),
      (['ليلي', 'نهاري', 'إضاءة', 'اضاءة', 'لون', 'خلفية', 'سطوع'], Icons.brightness_6_outlined, 'الإضاءة وألوان القراءة (ليلي/نهاري)', _openDisplayLightSheet),
      (['تلاوة', 'قارئ', 'قراء', 'صوت', 'تكرار'], Icons.record_voice_over, 'اختيار القارئ والتلاوة (20 قارئاً)', _openReciterSheet),
      (['تفسير', 'معاني', 'اعراب', 'إعراب', 'تجويد'], Icons.menu_book, 'التفسير والمعاني والإعراب والتجويد', () => _openTafsirSheet(initialTab: 0)),
      (['فواصل', 'علامة', 'علامات', 'مرجعية', 'ختمة'], Icons.bookmark, 'الفواصل والعلامات المرجعية', () => _openBookmarksSheet()),
      (['ملاحظات', 'مفكرة', 'تدبر'], Icons.edit_note, 'مفكرة التدبر والملاحظات', _openAllNotesSheet),
      (['تدوير', 'أفقي', 'افقي', 'عمودي', 'تصفح'], Icons.tune_rounded, 'العرض والتصفح السريع والتدوير', _openQuickViewNavSheet),
      (['دليل', 'تعليمات', 'مساعدة', 'شرح'], Icons.help_outline, 'دليل الاستخدام المصوّر بالرموز', _openUsageGuideSheet),
    ];
    final out = <(IconData, String, VoidCallback)>[];
    for (final item in all) {
      if (item.$1.any((kw) => kw.contains(q) || q.contains(kw))) {
        out.add((item.$2, item.$3, item.$4));
      }
    }
    return out.take(5).toList();
  }

  Future<void> _showExitFarewellAndPop() async {
    if (_exitingApp) {
      SystemNavigator.pop();
      return;
    }
    _exitingApp = true;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    bool popped = false;
    void exitNow() {
      if (popped) return;
      popped = true;
      SystemNavigator.pop();
    }

    if (!mounted) {
      exitNow();
      return;
    }

    Future.delayed(const Duration(milliseconds: 1900), exitNow);

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'إغلاق التطبيق',
      barrierColor: const Color(0xF507261E),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, __) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (_, __) => exitNow(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: exitNow,
              child: Material(
                color: Colors.transparent,
                child: SafeArea(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 420, maxWidth: 320),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFAF6EB),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: const Color(0xFFD4AF37), width: 2.2),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x66000000),
                                      blurRadius: 24,
                                      offset: Offset(0, 10),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.asset(
                                    'assets/extras/pdf_005.webp',
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => Image.asset(
                                      'assets/icon.png',
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),
                          const Text(
                            'صَدَقَ اللَّهُ الْعَظِيمُ',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFFE8C864),
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'لا تنسونا من خالص دعائكم',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFFF6F1E3),
                              fontSize: 17,
                              fontWeight: FontWeight.w500,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    exitNow();
  }

  @override
  Widget build(BuildContext context) {
    final surah = surahForPage(_currentPage);
    final juz = juzForPage(_currentPage);
    final filter = _pageColorFilter();
    final AyahItem? playingAyah = _isPlaying ? _playingAyahItem : null;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_scaffoldKey.currentState?.isDrawerOpen == true) {
          Navigator.of(context).pop();
          return;
        }
        if (_selectedAyah != null) {
          setState(() => _selectedAyah = null);
          return;
        }
        final now = DateTime.now();
        if (_lastBackPressed == null || now.difference(_lastBackPressed!) > const Duration(seconds: 2)) {
          _lastBackPressed = now;
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              duration: Duration(seconds: 2),
              content: Text('اضغط رجوع مرة أخرى للخروج من مصحف العابد'),
            ),
          );
          return;
        }
        _persistAllState();
        _showExitFarewellAndPop();
      },
      child: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        key: _scaffoldKey,
        resizeToAvoidBottomInset: false,
        backgroundColor: _pageBgColor(),
        drawer: _buildDrawer(),
        body: !_ready
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E)))
            : SafeArea(
          top: !_hideStatusBar,
          bottom: !_hideStatusBar,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) {
              _resetInactivityTimer();
              if (_showBars) _scheduleBarsAutoHide();
            },
            child: CallbackShortcuts(
              bindings: <ShortcutActivator, VoidCallback>{
                const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _turnPageByDelta(1),
                const SingleActivator(LogicalKeyboardKey.pageDown): () => _turnPageByDelta(1),
                const SingleActivator(LogicalKeyboardKey.arrowRight): () => _turnPageByDelta(-1),
                const SingleActivator(LogicalKeyboardKey.pageUp): () => _turnPageByDelta(-1),
                const SingleActivator(LogicalKeyboardKey.arrowUp): () => _panDesktopBy(const Offset(0, 90)),
                const SingleActivator(LogicalKeyboardKey.arrowDown): () => _panDesktopBy(const Offset(0, -90)),
                const SingleActivator(LogicalKeyboardKey.equal, control: true): () => _setDesktopZoom(_desktopZoom + 0.2),
                const SingleActivator(LogicalKeyboardKey.minus, control: true): () => _setDesktopZoom(_desktopZoom - 0.2),
                const SingleActivator(LogicalKeyboardKey.digit0, control: true): () => _setDesktopZoom(1.0),
              },
              child: Focus(
                focusNode: _readerFocusNode,
                autofocus: true,
                child: Stack(
            children: [
              Positioned.fill(
                child: _wrapDesktopZoom(
                  _scrollMode == 'vertical_continuous'
                    ? Builder(
                        builder: (vcCtx) {
                          final currentExtent = _continuousPageExtent(vcCtx);
                          if (_lastContinuousPageExtent > 0 &&
                              (currentExtent - _lastContinuousPageExtent).abs() > 1.0 &&
                              _continuousScroll.hasClients) {
                            final oldExtent = _lastContinuousPageExtent;
                            final oldOffset = _continuousScroll.offset;
                            final double fractionalPage = oldOffset / oldExtent;
                            _lastContinuousPageExtent = currentExtent;
                            _adjustingContinuousResize = true;
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (!mounted || !_continuousScroll.hasClients) {
                                _adjustingContinuousResize = false;
                                return;
                              }
                              final maxOff = _continuousScroll.position.maxScrollExtent;
                              final newOffset = (fractionalPage * currentExtent).clamp(0.0, maxOff);
                              _continuousScroll.jumpTo(newOffset);
                              _savedContinuousOffset = newOffset;
                              _adjustingContinuousResize = false;
                            });
                          } else if (_lastContinuousPageExtent == 0 && currentExtent > 0) {
                            _lastContinuousPageExtent = currentExtent;
                          }
                          return NotificationListener<ScrollNotification>(
                        onNotification: (n) {
                          if (n is ScrollStartNotification && n.dragDetails != null && _showBars && _selectedAyah == null && !_splitTafsirMode) {
                            _barsAutoHideTimer?.cancel();
                            setState(() => _showBars = false);
                          }
                          if (!_adjustingContinuousResize && n is ScrollUpdateNotification && _continuousScroll.hasClients) {
                            final pageH = _continuousPageExtent(context);
                            if (pageH > 0) {
                              final est = ((_continuousScroll.offset + pageH * 0.4) / pageH).floor() + 1;
                              final totalItems = 604 + _kMushafAppendices.length;
                              if (est > 604 && est <= totalItems) {
                                final appIdx = est - 605;
                                if (_appendixIndex != appIdx) {
                                  setState(() => _appendixIndex = appIdx);
                                }
                              } else if (est >= 1 && est <= 604 && (est != _currentPage || _appendixIndex != -1)) {
                                setState(() {
                                  _appendixIndex = -1;
                                  _currentPage = est;
                                  _loadPageMeta(est);
                                });
                                _storage.saveLastPage(est);
                                _savedContinuousOffset = _continuousScroll.offset;
                                if (_isPlaying && !_programmaticTurn) {
                                  _scrollAudioDebounce?.cancel();
                                  _scrollAudioDebounce = Timer(const Duration(milliseconds: 400), () {
                                    if (mounted && _isPlaying && _pageAyahs.isNotEmpty) {
                                      final alreadyOnPage = _playingAyahItem != null && _playingAyahItem!.page == _currentPage;
                                      if (!alreadyOnPage) _playFromAyahIndex(0);
                                    }
                                  });
                                }
                              }
                            }
                          }
                          return false;
                        },
                        child: ListView.builder(
                          controller: _continuousScroll,
                          itemExtent: _continuousPageExtent(context),
                          padding: _splitTafsirMode
                              ? EdgeInsets.only(bottom: MediaQuery.of(context).size.height * 0.40)
                              : EdgeInsets.zero,
                          itemCount: 604 + _kMushafAppendices.length,
                          itemBuilder: (_, idx) => _buildReaderItem(idx, filter, playingAyah, continuous: true),
                        ),
                      );
                        },
                      )
                    : (_isWideDesktop(context) && _desktopTwoPageSpread)
                        ? PageView.builder(
                            controller: _pageController,
                            physics: _desktopZoom > 1.01 ? const NeverScrollableScrollPhysics() : null,
                            scrollDirection: Axis.horizontal,
                            itemCount: 302,
                            onPageChanged: (spreadIdx) {
                              final rightPage = (spreadIdx * 2 + 1).clamp(1, 604);
                              setState(() {
                                _appendixIndex = -1;
                                _currentPage = rightPage;
                                _loadPageMeta(rightPage);
                              });
                              _storage.saveLastPage(rightPage);
                            },
                            itemBuilder: (_, spreadIdx) {
                              final rightPage = spreadIdx * 2 + 1;
                              final leftPage = spreadIdx * 2 + 2;
                              final Widget spreadBody = Stack(
                                children: [
                                  Row(
                                    crossAxisAlignment: _desktopSpreadFitWidth
                                        ? CrossAxisAlignment.start
                                        : CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: _buildPageCard(
                                          rightPage,
                                          filter,
                                          playingAyah,
                                          continuous: false,
                                          desktopAlignment: _desktopSpreadFitWidth
                                              ? Alignment.topLeft
                                              : Alignment.centerLeft,
                                          isSpreadHalf: true,
                                        ),
                                      ),
                                      Expanded(
                                        child: leftPage <= 604
                                            ? _buildPageCard(
                                                leftPage,
                                                filter,
                                                playingAyah,
                                                continuous: false,
                                                desktopAlignment: _desktopSpreadFitWidth
                                                    ? Alignment.topRight
                                                    : Alignment.centerRight,
                                                isSpreadHalf: true,
                                              )
                                            : const SizedBox.shrink(),
                                      ),
                                    ],
                                  ),
                                  // ظل خفيف لثنية كعب المصحف في المنتصف
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: Center(
                                        child: Container(
                                          width: 22,
                                          decoration: const BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: [
                                                Color(0x00000000),
                                                Color(0x28000000),
                                                Color(0x44000000),
                                                Color(0x28000000),
                                                Color(0x00000000),
                                              ],
                                              stops: [0.0, 0.35, 0.5, 0.65, 1.0],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                              return Container(
                                color: _pageBgColor(),
                                padding: EdgeInsets.symmetric(
                                  horizontal: _desktopSpreadFitWidth ? 0 : 20,
                                  vertical: 0,
                                ),
                                child: _desktopSpreadFitWidth
                                    ? SingleChildScrollView(
                                        padding: const EdgeInsets.only(bottom: 16),
                                        child: spreadBody,
                                      )
                                    : spreadBody,
                              );
                            },
                          )
                        : PageView.builder(
                            controller: _pageController,
                            physics: ((_isWideDesktop(context) && _desktopZoom > 1.01) || _isElderlyZoomed) ? const NeverScrollableScrollPhysics() : null,
                            scrollDirection: _scrollMode == 'vertical_page' ? Axis.vertical : Axis.horizontal,
                            itemCount: 604 + _kMushafAppendices.length + 1,
                            onPageChanged: _onPageChanged,
                            itemBuilder: (_, idx) {
                              if (idx >= 604 + _kMushafAppendices.length) {
                                return Container(
                                  color: _pageBgColor(),
                                  alignment: Alignment.center,
                                  child: const CircularProgressIndicator(color: Color(0xFFD4AF37)),
                                );
                              }
                              return _buildReaderItem(idx, filter, playingAyah, continuous: false);
                            },
                          ),
                ),
              ),

              // سهما التنقل الجانبيان (للشاشات العريضة / الكمبيوتر وفي الوضع الأفقي للهاتف)
              if (_isWideDesktop(context) || MediaQuery.of(context).orientation == Orientation.landscape) ...[
                if (_currentPage > 1 || _appendixIndex >= 0)
                  Positioned(
                    right: 10,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _buildNavArrowButton(
                        isNext: false,
                        onTap: () => _turnPageByDelta(-1),
                      ),
                    ),
                  ),
                if (_currentPage < 604 || _appendixIndex < _kMushafAppendices.length - 1)
                  Positioned(
                    left: 10,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _buildNavArrowButton(
                        isNext: true,
                        onTap: () => _turnPageByDelta(1),
                      ),
                    ),
                  ),
              ],

              // شريط التكبير السريع للكمبيوتر (Ctrl + عجلة الماوس أو بالنقر)
              if (_isWideDesktop(context) && (_showBars || _desktopZoom > 1.01))
                Positioned(
                  left: 16,
                  bottom: _showBars ? 72 : 16,
                  child: Material(
                    color: const Color(0xCC0B3B2E),
                    borderRadius: BorderRadius.circular(24),
                    elevation: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0x88E5C158), width: 1),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => _setDesktopZoom(_desktopZoom - 0.2),
                            child: const Padding(
                              padding: EdgeInsets.all(6),
                              child: Icon(Icons.remove, color: Color(0xFFE5C158), size: 18),
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _setDesktopZoom(1.0),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                              child: Text(
                                '${(_desktopZoom * 100).round()}%',
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => _setDesktopZoom(_desktopZoom + 0.2),
                            child: const Padding(
                              padding: EdgeInsets.all(6),
                              child: Icon(Icons.add, color: Color(0xFFE5C158), size: 18),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // لوحة التفسير العائمة فوق أسفل الصفحة دون ضغط أو تصغير حجم صفحة المصحف
              if (_splitTafsirMode)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: MediaQuery.of(context).size.height * 0.36,
                  child: Material(
                    elevation: 14,
                    child: _buildSplitTafsirPanel(_selectedAyah ?? playingAyah),
                  ),
                ),

              // زر عائم ذكي للعودة للصفحة السابقة بعد القفز من البحث أو الفهرس أو السجدات أو العلامات
              if (_previousPage != null && _previousPage != _currentPage && _showBars && !_splitTafsirMode)
                Positioned(
                  bottom: 76,
                  left: 14,
                  right: 14,
                  child: Center(
                    child: Material(
                      color: const Color(0xEE0B3B2E),
                      elevation: 6,
                      borderRadius: BorderRadius.circular(24),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: const Color(0xFFD4AF37), width: 1.1),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () {
                                final back = _previousPage;
                                if (back != null) _goToPage(back, recordPrevious: false);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.undo_rounded, color: Color(0xFFE5C158), size: 18),
                                    const SizedBox(width: 6),
                                    Text(
                                      'العودة إلى ص $_previousPage (${surahForPage(_previousPage!).name})',
                                      style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () { _previousPageTimer?.cancel(); setState(() => _previousPage = null); },
                              child: const Padding(
                                padding: EdgeInsets.all(2),
                                child: Icon(Icons.close, color: Colors.white70, size: 16),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // Auto-scroll controls in continuous vertical mode
              if (_scrollMode == 'vertical_continuous' && _showBars)
                Positioned(
                  left: 12,
                  right: 12,
                  top: 62,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xEB0B3B2E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFD4AF37)),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(_autoScrolling ? Icons.pause_circle : Icons.play_circle, color: const Color(0xFFE5C158)),
                          onPressed: _toggleAutoScroll,
                        ),
                        const Text('تمرير تلقائي', style: TextStyle(color: Colors.white, fontSize: 12)),
                        Expanded(
                          child: Slider(
                            value: _autoScrollSpeed,
                            min: 0.5,
                            max: 4.5,
                            activeColor: const Color(0xFFE5C158),
                            onChanged: (v) => setState(() => _autoScrollSpeed = v),
                            onChangeEnd: (v) => _storage.saveAutoScrollSpeed(v),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Accidental Touch Lock overlay (optional, default OFF)
              if (_touchLockEnabled && _touchLockedNow)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          duration: Duration(seconds: 2),
                          content: Text('الشاشة مقفلة ضد اللمس العارض — اضغط مطولاً على رمز القفل لفكه'),
                        ),
                      );
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
              if (_touchLockEnabled)
                Positioned(
                  left: 12,
                  top: _showBars ? 64 : 14,
                  child: GestureDetector(
                    onTap: _touchLockedNow ? null : () => setState(() => _touchLockedNow = true),
                    onLongPress: () => setState(() => _touchLockedNow = !_touchLockedNow),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _touchLockedNow ? const Color(0xE6B71C1C) : const Color(0xCC0B3B2E),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFD4AF37)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_touchLockedNow ? Icons.lock : Icons.lock_open, color: const Color(0xFFE5C158), size: 15),
                          const SizedBox(width: 4),
                          Text(_touchLockedNow ? 'مقفل (اضغط مطولاً)' : 'قفل اللمس', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                ),

              // Hifz on-page masking controls (with manual «لقّني» hint)
              if (_hifzMaskMode)
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: (_showBars && !_splitTafsirMode) ? 72 : 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xF20B3B2E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFD4AF37)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_tasmeeHintText.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6, left: 4, right: 4),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.black26,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _tasmeeHintText,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Color(0xFFFFE082), fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: _promptNextTasmeeWords,
                              icon: const Icon(Icons.lightbulb_outline, color: Color(0xFFE5C158), size: 17),
                              label: const Text('لقّني', style: TextStyle(color: Color(0xFFE5C158), fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                setState(() {
                                  _tasmeeHintText = '';
                                  _tasmeeHintWordCount = 0;
                                });
                                _revealNextHifzAyah();
                              },
                              icon: const Icon(Icons.visibility, color: Color(0xFFE5C158), size: 17),
                              label: const Text('التالية', style: TextStyle(color: Colors.white, fontSize: 12)),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                setState(() {
                                  _hifzMaskMode = false;
                                  _revealedAyahKeys.clear();
                                  _tasmeeHintText = '';
                                  _tasmeeHintWordCount = 0;
                                });
                                _storage.saveHifzMaskMode(false);
                                _persistAllState();
                              },
                              icon: const Icon(Icons.close_rounded, color: Color(0xFFFF8A80), size: 17),
                              label: const Text('إلغاء / المصحف', style: TextStyle(color: Color(0xFFFFCDD2), fontSize: 11.5, fontWeight: FontWeight.bold)),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () => setState(() {
                                _revealedAyahKeys.clear();
                                _tasmeeHintText = '';
                                _tasmeeHintWordCount = 0;
                              }),
                              icon: const Icon(Icons.visibility_off, color: Colors.white70, size: 17),
                              label: const Text('إخفاء', style: TextStyle(color: Colors.white, fontSize: 12)),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () => setState(() {
                                for (final a in _pageAyahs) {
                                  _revealedAyahKeys.add(_ayahKey(a.surah, a.ayah));
                                }
                                _tasmeeHintText = '';
                                _tasmeeHintWordCount = 0;
                              }),
                              icon: const Icon(Icons.remove_red_eye_outlined, color: Colors.white70, size: 17),
                              label: const Text('كشف', style: TextStyle(color: Colors.white, fontSize: 12)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

              // أزرار التكبير السريع بضغطة واحدة (تظهر فقط عند تفعيل وضع كبار السن على الهاتف)
              if (_pinchZoomEnabled && !_isWideDesktop(context) && _selectedAyah == null)
                Positioned(
                  left: 10,
                  bottom: (_showBars && !_splitTafsirMode) ? 74 : 18,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xE80B3B2E),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFD4AF37), width: 1.1),
                      boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 8, offset: Offset(0, 2))],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                          tooltip: 'تكبير',
                          icon: const Icon(Icons.add, color: Color(0xFFE5C158), size: 20),
                          onPressed: () => _setElderlyZoom(_elderlyZoomScale + 0.4),
                        ),
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _setElderlyZoom(1.0),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            child: Text(
                              '${(_elderlyZoomScale * 100).round()}%',
                              style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                          tooltip: 'تصغير',
                          icon: const Icon(Icons.remove, color: Color(0xFFE5C158), size: 20),
                          onPressed: () => _setElderlyZoom(_elderlyZoomScale - 0.4),
                        ),
                      ],
                    ),
                  ),
                ),

              // شريط خيارات الآية المضغوط جداً بتموضع ذكي (في رأس الصفحة للآيات السفلية وفي الأسفل للآيات العلوية)
              if (_selectedAyah != null)
                Builder(
                  builder: (_) {
                    final bool showAtTop = _isSelectedAyahInLowerHalf();
                    return Positioned(
                      left: 8,
                      right: 8,
                      top: showAtTop ? (_showBars ? 58 : 10) : null,
                      bottom: showAtTop ? null : ((_showBars && !_splitTafsirMode) ? 66 : 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xF50B3B2E),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFD4AF37), width: 1.2),
                          boxShadow: const [
                            BoxShadow(color: Color(0x55000000), blurRadius: 10, offset: Offset(0, 3)),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0x28D4AF37),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${surahNameByNumber(_selectedAyah!.surah)}:${_selectedAyah!.ayah}',
                                style: const TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 11),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _ActionPill(
                                      icon: Icons.color_lens_outlined,
                                      label: 'تجويد',
                                      onTap: () => _openTafsirSheet(focusAyah: _selectedAyah, initialTab: 4),
                                    ),
                                    const SizedBox(width: 4),
                                    _ActionPill(
                                      icon: Icons.copy,
                                      label: 'نسخ',
                                      onTap: () => _openCopyAyahDialog(_selectedAyah!),
                                    ),
                                    const SizedBox(width: 4),
                                    _ActionPill(
                                      icon: Icons.edit_note,
                                      label: 'ملاحظة',
                                      onTap: () => _openAyahNoteDialog(_selectedAyah!),
                                    ),
                                    const SizedBox(width: 4),
                                    _ActionPill(
                                      icon: Icons.bookmark_add,
                                      label: 'فاصل',
                                      onTap: () => _openBookmarksSheet(
                                        prefillNote: 'سورة ${surahNameByNumber(_selectedAyah!.surah)} آية ${_selectedAyah!.ayah}',
                                        focusAyah: _selectedAyah,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            GestureDetector(
                              onTap: () { setState(() => _selectedAyah = null); _scheduleBarsAutoHide(); },
                              child: const Padding(
                                padding: EdgeInsets.all(2),
                                child: Icon(Icons.close, color: Colors.white70, size: 17),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),

              // Top overlay bar
              if (_showBars)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    color: const Color(0xEB0B3B2E),
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Row(
                      children: [
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                          icon: const Icon(Icons.menu, color: Color(0xFFE5C158), size: 22),
                          tooltip: 'القائمة الرئيسية',
                          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: InkWell(
                                      onTap: _appendixIndex >= 0
                                          ? null
                                          : () {
                                              if (_quickTitleJump) {
                                                _openQuickIndexSheet();
                                              } else {
                                                _openSurahInfoSheet(surah);
                                              }
                                            },
                                      child: Text(
                                        _appendixIndex >= 0
                                            ? _kMushafAppendices[_appendixIndex].title
                                            : 'سورة ${surah.name}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                      ),
                                    ),
                                  ),
                                  if (_appendixIndex < 0)
                                    InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () => _openSurahInfoSheet(surah),
                                      child: const Padding(
                                        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                        child: Icon(Icons.info_outline, color: Color(0xCCE5C158), size: 15),
                                      ),
                                    ),
                                ],
                              ),
                              InkWell(
                                onTap: (_appendixIndex >= 0 || !_quickTitleJump) ? null : _openNumericPageKeypad,
                                child: Text(
                                  _appendixIndex >= 0
                                      ? 'ملحق المصحف المخطوط • صفحة ${kExtraPageLetters[_kMushafAppendices[_appendixIndex].file] ?? ""}'
                                      : AppLocaleService.instance.isEnglish ? '${surah.type == "مكية" ? "Meccan" : "Medinan"} • Juz $juz • p. $_currentPage${_sleepMinutesLeft > 0 ? " • ⏱ ${_sleepMinutesLeft}m" : ""}' : '${surah.type} • الجزء $juz • ص $_currentPage${_sleepMinutesLeft > 0 ? " • ⏱ $_sleepMinutesLeftد" : ""}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0xFFE5C158), fontSize: 11.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 36),
                          icon: const Icon(Icons.brightness_6_outlined, color: Color(0xFFE5C158), size: 19),
                          tooltip: 'الإضاءة وألوان القراءة',
                          onPressed: () => _maybeShowFirstTapHint(
                            'btn_light',
                            'الإضاءة وألوان القراءة',
                            'غيّر خلفية المصحف (أبيض، كريمي، أخضر هادئ، ليلي) واضبط درجة السطوع المناسبة لعينيك.',
                            Icons.brightness_6_outlined,
                            _openDisplayLightSheet,
                          ),
                        ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
                          tooltip: 'بحث نصي وصوتي',
                          icon: const SizedBox(
                            width: 24,
                            height: 24,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Icon(Icons.search, color: Colors.white, size: 20),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: Icon(Icons.mic, color: Color(0xFFE5C158), size: 12),
                                ),
                              ],
                            ),
                          ),
                          onPressed: () => _maybeShowFirstTapHint(
                            'btn_search',
                            'البحث النصي والصوتي المدمج',
                            'ابحث بالكتابة (دون إنترنت) أو بالصوت عبر زر الميكروفون داخل نافذة البحث مباشرة.',
                            Icons.search,
                            () => _openSearchSheet(),
                          ),
                        ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 36),
                          icon: Icon(
                            Icons.tune_rounded,
                            color: (_volumeKeysPageTurn || _landscapeReading || _scrollMode != 'horizontal')
                                ? const Color(0xFFE5C158)
                                : Colors.white,
                            size: 20,
                          ),
                          tooltip: 'العرض والتصفح (أفقي/عمودي • أزرار الصوت • التدوير)',
                          onPressed: () => _maybeShowFirstTapHint(
                            'btn_nav_menu',
                            'قائمة العرض والتصفح السريعة',
                            'تحكّم بلمسة واحدة في: طريقة التصفح (أفقي/عمودي)، تقليب الصفحات بأزرار الصوت، والتدوير التلقائي للشاشة.',
                            Icons.tune_rounded,
                            _openQuickViewNavSheet,
                          ),
                        ),
                        if (_isWideDesktop(context) && _scrollMode != 'vertical_continuous')
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                            icon: Icon(
                              _desktopTwoPageSpread ? Icons.menu_book : Icons.menu_book_outlined,
                              color: (_desktopTwoPageSpread || _desktopFitWidth) ? const Color(0xFFE5C158) : Colors.white,
                              size: 20,
                            ),
                            tooltip: _desktopTwoPageSpread
                                ? 'التبديل إلى ملء العرض'
                                : (_desktopFitWidth ? 'التبديل إلى صفحة واحدة كاملة' : 'التبديل إلى مصحف مفتوح (صفحتان)'),
                            onPressed: () {
                              if (!_desktopTwoPageSpread && !_desktopFitWidth) {
                                _setDesktopViewMode('spread');
                              } else if (_desktopTwoPageSpread && !_desktopSpreadFitWidth) {
                                _setDesktopViewMode('spread_fit');
                              } else if (_desktopTwoPageSpread && _desktopSpreadFitWidth) {
                                _setDesktopViewMode('fit_width');
                              } else {
                                _setDesktopViewMode('single');
                              }
                            },
                          ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 36),
                          icon: const Icon(Icons.bookmark, color: Color(0xFFE5C158), size: 19),
                          tooltip: 'الفواصل وموضع الختمة',
                          onPressed: () => _maybeShowFirstTapHint(
                            'btn_bookmarks',
                            'الفواصل وموضع الختمة',
                            'احفظ علامة موضع الختمة بضغطة واحدة أو أنشئ فواصل ملونة للمراجعة والحفظ.',
                            Icons.bookmark,
                            () => _openBookmarksSheet(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Bottom overlay bar
              if (_showBars && !_splitTafsirMode)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    color: const Color(0xEB0B3B2E),
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _BarBtn(
                          icon: _isPlaying ? Icons.stop_circle : Icons.play_circle,
                          label: _isPlaying ? _t('إيقاف', 'Stop') : _t('تلاوة', 'Recite'),
                          onTap: _togglePlayPage,
                        ),
                        _BarBtn(
                          icon: Icons.record_voice_over,
                          label: _t('القراء', 'Reciters'),
                          onTap: _openReciterSheet,
                        ),
                        _BarBtn(
                          icon: Icons.menu_book,
                          label: _t('التفسير والمعاني\nوالإعراب', 'Tafsir &\nMeanings'),
                          onTap: () => _openTafsirSheet(focusAyah: _selectedAyah ?? _playingAyahItem, initialTab: 0),
                        ),
                        _BarBtn(
                          icon: Icons.compare_arrows,
                          label: _t('المتشابهات', 'Similarities'),
                          active: _mutashabihatMode,
                          onTap: _openMutashabihatOptionsSheet,
                        ),
                        _BarBtn(
                          icon: Icons.format_list_bulleted,
                          label: _t('الفهرس', 'Index'),
                          onTap: _openQuickIndexSheet,
                        ),
                      ],
                    ),
                  ),
                ),

              // شريط تذكير الورد اليومي أو سورة الكهف يوم الجمعة (اختياري)
              if (_wirdReminderBannerText.isNotEmpty)
                Positioned(
                  top: _showBars ? 62 : 10,
                  left: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xF50B3B2E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFD4AF37), width: 1.3),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.notifications_active, color: Color(0xFFE5C158), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _wirdReminderBannerText,
                            style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: Size.zero),
                          onPressed: () async {
                            final isKahf = _wirdReminderIsKahf;
                            await _storage.saveLastWirdDismissDate(_todayKey());
                            setState(() => _wirdReminderBannerText = '');
                            if (isKahf) _goToPage(293);
                          },
                          child: Text(
                            _wirdReminderIsKahf ? 'سورة الكهف' : 'متابعة',
                            style: const TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                          icon: const Icon(Icons.close, color: Colors.white70, size: 17),
                          onPressed: () async {
                            await _storage.saveLastWirdDismissDate(_todayKey());
                            setState(() => _wirdReminderBannerText = '');
                          },
                        ),
                      ],
                    ),
                  ),
                ),

              // شريط الاقتراحات الذكية حسب الوقت واليوم (اختياري ومغلق افتراضياً)
              if (_contextualBannerText.isNotEmpty && _wirdReminderBannerText.isEmpty)
                Positioned(
                  top: _showBars ? 62 : 10,
                  left: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xF50B3B2E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFD4AF37), width: 1.2),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.tips_and_updates_outlined, color: Color(0xFFE5C158), size: 19),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _contextualBannerText,
                            style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (_contextualBannerPage != null)
                          TextButton(
                            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: Size.zero),
                            onPressed: () {
                              final p = _contextualBannerPage!;
                              setState(() => _contextualBannerText = '');
                              _goToPage(p);
                            },
                            child: const Text('فتح السورة', style: TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                        if (_contextualBannerOpenAdhkar)
                          TextButton(
                            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: Size.zero),
                            onPressed: () {
                              setState(() => _contextualBannerText = '');
                              _openDailyProvision(initialTab: 0);
                            },
                            child: const Text('الأذكار', style: TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                          icon: const Icon(Icons.close, color: Colors.white70, size: 17),
                          onPressed: () => setState(() => _contextualBannerText = ''),
                        ),
                      ],
                    ),
                  ),
                ),

              // شريطة الوجه الأيمن (أعلى اليسار) والوجه الأيسر (أعلى اليمين) - ظاهرة دائماً في الوضع العادي وملء الشاشة
              if (_showSideRibbon && _appendixIndex < 0)
                Positioned(
                  top: _showBars ? 58 : 0,
                  left: _currentPage.isOdd ? 0 : null,
                  right: _currentPage.isOdd ? null : 0,
                  child: IgnorePointer(
                    child: const _PageSideRibbon(),
                  ),
                ),

              // Smooth in-app brightness dimmer overlay (pass-through touches)
              if (_brightness < 0.99)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      color: Colors.black.withOpacity((1.0 - _brightness).clamp(0.0, 0.7)),
                    ),
                  ),
                ),
            ],
          ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _AyahOverlayPainter extends CustomPainter {
  final List<AyahBox> boxes;
  final String? playingKey;
  final String? selectedKey;
  final bool hifzMaskMode;
  final Set<String> revealedKeys;
  final Map<String, int> mutashabihatCounts;
  final bool isNight;
  final Rect innerBox;
  final Rect outerBox;
  final bool hideBorder;

  // مواضع السجدات الـ 15 في المصحف الشريف (رواية حفص عن عاصم)
  static const Set<String> kSajdahKeys = {
    '7:206', '13:15', '16:50', '17:109', '19:58',
    '22:18', '22:77', '25:60', '27:26', '32:15',
    '38:24', '41:38', '53:62', '84:21', '96:19',
  };

  // مواضع السكتات اللطيفة في رواية حفص عن عاصم
  static const Map<String, String> kSaktahLabels = {
    '18:1': 'سكتة لطيفة',
    '36:52': 'سكتة لطيفة',
    '75:27': 'سكتة لطيفة',
    '83:14': 'سكتة لطيفة',
    '69:28': 'سكتة جائزة',
  };

  _AyahOverlayPainter({
    required this.boxes,
    required this.playingKey,
    required this.selectedKey,
    required this.hifzMaskMode,
    required this.revealedKeys,
    required this.mutashabihatCounts,
    required this.isNight,
    required this.innerBox,
    required this.outerBox,
    required this.hideBorder,
  });

  void _drawMarkerBadge(
    Canvas canvas,
    Size size,
    Rect anchorRect,
    String label,
    Color bgColor,
    Color borderColor,
    Color textColor,
  ) {
    final double frameLeft = outerBox.left * size.width;
    final double frameRight = innerBox.left * size.width;
    final double frameW = (frameRight - frameLeft).clamp(24.0, 70.0);
    final double badgeThick = (frameW - 8.0).clamp(22.0, 36.0);

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.bold,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();

    final double padLen = 10;
    final double badgeLen = tp.width + padLen * 2;
    final double cx = (frameLeft + frameRight) / 2.0;
    final double cy = (anchorRect.top + anchorRect.height / 2.0).clamp(
      innerBox.top * size.height + badgeLen / 2.0 + 4,
      innerBox.bottom * size.height - badgeLen / 2.0 - 4,
    );

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(-1.57079632679); // -90 deg: vertical strictly along the ornamental frame (0px over Quranic text!)
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: badgeLen, height: badgeThick),
      const Radius.circular(10),
    );
    canvas.drawRRect(badgeRect, Paint()..color = bgColor);
    canvas.drawRRect(
      badgeRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    tp.paint(canvas, Offset(-tp.width / 2.0, -tp.height / 2.0));
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final playPaint = Paint()..color = const Color(0x4AD4AF37);
    final selectPaint = Paint()..color = const Color(0x4D1E88E5);
    final mutPaint = Paint()..color = const Color(0x3600897B);
    final mutBorder = Paint()
      ..color = const Color(0x7500695C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    final maskPaint = Paint()..color = isNight ? const Color(0xF41A201D) : const Color(0xF4EFE7D5);
    final maskBorder = Paint()
      ..color = const Color(0x88D4AF37)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final sajdahUnderline = Paint()
      ..color = const Color(0xBB0B3B2E)
      ..strokeWidth = 2.4;
    final saktahUnderline = Paint()
      ..color = const Color(0xBB8E1C1C)
      ..strokeWidth = 2.4;

    for (final box in boxes) {
      final key = '${box.surah}:${box.ayah}';
      final isPlaying = key == playingKey;
      final isSelected = key == selectedKey;
      final isMasked = hifzMaskMode && !revealedKeys.contains(key);
      final isSajdah = kSajdahKeys.contains(key);
      final saktahLabel = kSaktahLabels[key];
      final mutCount = mutashabihatCounts[key] ?? 0;

      if (!isPlaying && !isSelected && !isMasked && !isSajdah && saktahLabel == null && mutCount == 0) continue;

      Rect? firstRect;
      Rect? lastRect;
      for (final nr in box.rects) {
        final r = Rect.fromLTWH(
          nr.left * size.width,
          nr.top * size.height,
          nr.width * size.width,
          nr.height * size.height,
        );
        firstRect ??= r;
        lastRect = r;
        final rr = RRect.fromRectAndRadius(r, const Radius.circular(4));
        final insetY = r.height * 0.06;
        final hlRect = Rect.fromLTWH(r.left, r.top + insetY, r.width, (r.height - insetY * 2).clamp(4.0, r.height));
        final hlRR = RRect.fromRectAndRadius(hlRect, const Radius.circular(5));
        if (isMasked) {
          canvas.drawRRect(rr, maskPaint);
          canvas.drawRRect(rr, maskBorder);
        } else if (isPlaying) {
          canvas.drawRRect(hlRR, playPaint);
        } else if (isSelected) {
          canvas.drawRRect(hlRR, selectPaint);
        } else if (mutCount > 0) {
          canvas.drawRRect(hlRR, mutPaint);
          canvas.drawRRect(hlRR, mutBorder);
        }


      }

      if (!isMasked && isSajdah && lastRect != null) {
        _drawMarkerBadge(
          canvas,
          size,
          lastRect,
          '۩ سجدة',
          const Color(0xE80B3B2E),
          const Color(0xFFE5C158),
          const Color(0xFFFFE082),
        );
      }
      if (!isMasked && saktahLabel != null && firstRect != null) {
        _drawMarkerBadge(
          canvas,
          size,
          firstRect,
          saktahLabel,
          const Color(0xE87A1C1C),
          const Color(0xFFFFD54F),
          const Color(0xFFFFFFFF),
        );
      }
      if (!isMasked && mutCount > 0 && !isSajdah && saktahLabel == null && firstRect != null) {
        _drawMarkerBadge(
          canvas,
          size,
          firstRect,
          'متشابه ×$mutCount',
          const Color(0xE800695C),
          const Color(0xFF80CBC4),
          const Color(0xFFFFFFFF),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AyahOverlayPainter old) =>
      old.playingKey != playingKey ||
      old.selectedKey != selectedKey ||
      old.hifzMaskMode != hifzMaskMode ||
      old.revealedKeys.length != revealedKeys.length ||
      old.mutashabihatCounts.length != mutashabihatCounts.length ||
      old.isNight != isNight ||
      old.hideBorder != hideBorder ||
      old.boxes != boxes;
}

class _BarBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  const _BarBtn({required this.icon, required this.label, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: active
            ? BoxDecoration(color: const Color(0x33D4AF37), borderRadius: BorderRadius.circular(10))
            : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFFE5C158), size: 22),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: TextStyle(color: Colors.white, fontSize: label.length > 10 ? 9.0 : 11.0, height: 1.12),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionPill({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: const Color(0xFF145241), borderRadius: BorderRadius.circular(20)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFFE5C158), size: 15),
            const SizedBox(width: 4),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  const _DrawerTile({required this.icon, required this.title, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      leading: Icon(icon, color: const Color(0xFFE5C158), size: 20),
      title: Text(title, style: const TextStyle(color: Colors.white, fontSize: 14)),
      onTap: onTap,
    );
  }
}

class _DrawerDropdown<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  const _DrawerDropdown({required this.label, required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF143D31),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x55D4AF37)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          dropdownColor: const Color(0xFF143D31),
          style: const TextStyle(color: Colors.white, fontSize: 13),
          iconEnabledColor: const Color(0xFFE5C158),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _ThemeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _ThemeChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 12, color: selected ? Colors.black : Colors.white)),
      selected: selected,
      selectedColor: const Color(0xFFE5C158),
      backgroundColor: const Color(0xFF143D31),
      onSelected: (_) => onTap(),
    );
  }
}


class _PageSideRibbon extends StatelessWidget {
  const _PageSideRibbon();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(15, 52),
      painter: _RibbonPainter(),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFC62828);
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width / 2, size.height - 9)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
