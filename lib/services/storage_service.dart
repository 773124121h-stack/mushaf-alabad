import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class BookmarkItem {
  final String id;
  final int page;
  final String category;
  final String note;
  final int createdAt;
  final int? surah;
  final int? ayah;

  BookmarkItem({
    required this.id,
    required this.page,
    required this.category,
    required this.note,
    required this.createdAt,
    this.surah,
    this.ayah,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'page': page,
        'category': category,
        'note': note,
        'createdAt': createdAt,
        if (surah != null) 'surah': surah,
        if (ayah != null) 'ayah': ayah,
      };

  factory BookmarkItem.fromJson(Map<String, dynamic> j) => BookmarkItem(
        id: j['id'] as String,
        page: j['page'] as int,
        category: j['category'] as String,
        note: (j['note'] ?? '') as String,
        createdAt: (j['createdAt'] ?? 0) as int,
        surah: j['surah'] as int?,
        ayah: j['ayah'] as int?,
      );
}

class AyahNote {
  final String id;
  final int surah;
  final int ayah;
  final int page;
  final String note;
  final int updatedAt;

  AyahNote({
    required this.id,
    required this.surah,
    required this.ayah,
    required this.page,
    required this.note,
    required this.updatedAt,
  });

  String get key => '$surah:$ayah';

  Map<String, dynamic> toJson() => {
        'id': id,
        'surah': surah,
        'ayah': ayah,
        'page': page,
        'note': note,
        'updatedAt': updatedAt,
      };

  factory AyahNote.fromJson(Map<String, dynamic> j) => AyahNote(
        id: j['id'] as String,
        surah: j['surah'] as int,
        ayah: j['ayah'] as int,
        page: j['page'] as int,
        note: (j['note'] ?? '') as String,
        updatedAt: (j['updatedAt'] ?? 0) as int,
      );
}

class KhatmahPlan {
  final String id;
  final String title;
  final int targetDays;
  final int startPage;
  final int currentPage;
  final int completedDays;
  final int createdAt;

  KhatmahPlan({
    required this.id,
    required this.title,
    required this.targetDays,
    required this.startPage,
    required this.currentPage,
    required this.completedDays,
    required this.createdAt,
  });

  int get totalPages => (604 - startPage + 1).clamp(1, 604);
  int get pagesRead => (currentPage - startPage).clamp(0, totalPages);
  int get remainingPages => (totalPages - pagesRead).clamp(0, totalPages);
  int get pagesPerDay => (totalPages / targetDays.clamp(1, 365)).ceil().clamp(1, 604);
  double get progress => (pagesRead / totalPages).clamp(0.0, 1.0);
  int get nextWirdEndPage => (currentPage + pagesPerDay - 1).clamp(1, 604);
  bool get isCompleted => pagesRead >= totalPages;

  KhatmahPlan copyWith({
    String? title,
    int? targetDays,
    int? startPage,
    int? currentPage,
    int? completedDays,
  }) =>
      KhatmahPlan(
        id: id,
        title: title ?? this.title,
        targetDays: targetDays ?? this.targetDays,
        startPage: startPage ?? this.startPage,
        currentPage: currentPage ?? this.currentPage,
        completedDays: completedDays ?? this.completedDays,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'targetDays': targetDays,
        'startPage': startPage,
        'currentPage': currentPage,
        'completedDays': completedDays,
        'createdAt': createdAt,
      };

  factory KhatmahPlan.fromJson(Map<String, dynamic> j) => KhatmahPlan(
        id: j['id'] as String,
        title: (j['title'] ?? 'ختمة جديدة') as String,
        targetDays: (j['targetDays'] ?? 30) as int,
        startPage: (j['startPage'] ?? 1) as int,
        currentPage: (j['currentPage'] ?? 1) as int,
        completedDays: (j['completedDays'] ?? 0) as int,
        createdAt: (j['createdAt'] ?? 0) as int,
      );
}

class StorageService {
  static const _kLastPage = 'last_page';
  static const _kLastAyahSurah = 'last_ayah_surah';
  static const _kLastAyahNum = 'last_ayah_num';
  static const _kLastContinuousOffset = 'last_continuous_offset';
  static const _kTheme = 'reading_theme';
  static const _kBookmarks = 'bookmarks_list';
  static const _kAyahNotes = 'ayah_notes_list';
  static const _kKhatmahPlans = 'khatmah_plans_list';
  static const _kHideBorder = 'hide_border_frame';
  static const _kBrightness = 'screen_dimmer';
  static const _kScrollMode = 'scroll_mode'; // horizontal, vertical_page, vertical_continuous
  static const _kShowRibbon = 'show_side_ribbon';
  static const _kReciterId = 'selected_reciter_id';
  static const _kStreamOnline = 'audio_stream_online';
  static const _kTafsirId = 'selected_tafsir_id';
  static const _kUsePlainEdition = 'use_rasm_edition_v2';
  static const _kRepeatCount = 'audio_repeat_count';
  static const _kPlaybackRate = 'audio_playback_rate';
  static const _kInterAyahPause = 'audio_inter_ayah_pause_sec';
  static const _kVolumeKeysPageTurn = 'volume_keys_page_turn';
  static const _kAutoScrollSpeed = 'auto_scroll_speed';
  static const _kSplitTafsirMode = 'split_tafsir_mode';
  static const _kHifzMaskMode = 'hifz_mask_mode';
  static const _kMutashabihatMode = 'mutashabihat_highlight_mode';
  static const _kIrabId = 'selected_irab_id';
  static const _kGharibId = 'selected_gharib_id';

  Future<int> getLastPage() async => (await SharedPreferences.getInstance()).getInt(_kLastPage) ?? 1;
  Future<void> saveLastPage(int page) async => (await SharedPreferences.getInstance()).setInt(_kLastPage, page);

  Future<(int, int)> getLastAyah() async {
    final p = await SharedPreferences.getInstance();
    return (p.getInt(_kLastAyahSurah) ?? 0, p.getInt(_kLastAyahNum) ?? 0);
  }

  Future<void> saveLastAyah(int surah, int ayah) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kLastAyahSurah, surah);
    await p.setInt(_kLastAyahNum, ayah);
  }

  Future<double> getLastContinuousOffset() async =>
      (await SharedPreferences.getInstance()).getDouble(_kLastContinuousOffset) ?? -1.0;
  Future<void> saveLastContinuousOffset(double offset) async =>
      (await SharedPreferences.getInstance()).setDouble(_kLastContinuousOffset, offset);

  Future<String> getReadingTheme() async => (await SharedPreferences.getInstance()).getString(_kTheme) ?? 'day';
  Future<void> saveReadingTheme(String mode) async => (await SharedPreferences.getInstance()).setString(_kTheme, mode);

  Future<bool> getHideBorder() async => (await SharedPreferences.getInstance()).getBool(_kHideBorder) ?? false;
  Future<void> saveHideBorder(bool val) async => (await SharedPreferences.getInstance()).setBool(_kHideBorder, val);

  Future<double> getBrightness() async => (await SharedPreferences.getInstance()).getDouble(_kBrightness) ?? 1.0;
  Future<void> saveBrightness(double val) async => (await SharedPreferences.getInstance()).setDouble(_kBrightness, val);

  Future<String> getScrollMode() async => (await SharedPreferences.getInstance()).getString(_kScrollMode) ?? 'horizontal';
  Future<void> saveScrollMode(String mode) async => (await SharedPreferences.getInstance()).setString(_kScrollMode, mode);

  Future<bool> getShowRibbon() async => (await SharedPreferences.getInstance()).getBool(_kShowRibbon) ?? true;
  Future<void> saveShowRibbon(bool val) async => (await SharedPreferences.getInstance()).setBool(_kShowRibbon, val);

  Future<String?> getReciterId() async => (await SharedPreferences.getInstance()).getString(_kReciterId);
  Future<void> saveReciterId(String id) async => (await SharedPreferences.getInstance()).setString(_kReciterId, id);

  Future<bool> getStreamOnline() async => (await SharedPreferences.getInstance()).getBool(_kStreamOnline) ?? true;
  Future<void> saveStreamOnline(bool val) async => (await SharedPreferences.getInstance()).setBool(_kStreamOnline, val);

  Future<String> getTafsirId() async => (await SharedPreferences.getInstance()).getString(_kTafsirId) ?? 'ar.muyassar';
  Future<void> saveTafsirId(String id) async => (await SharedPreferences.getInstance()).setString(_kTafsirId, id);

  Future<bool> getUsePlainEdition() async => (await SharedPreferences.getInstance()).getBool(_kUsePlainEdition) ?? false;
  Future<void> saveUsePlainEdition(bool val) async => (await SharedPreferences.getInstance()).setBool(_kUsePlainEdition, val);

  Future<int> getRepeatCount() async => (await SharedPreferences.getInstance()).getInt(_kRepeatCount) ?? 1;
  Future<void> saveRepeatCount(int val) async => (await SharedPreferences.getInstance()).setInt(_kRepeatCount, val);

  Future<double> getPlaybackRate() async => (await SharedPreferences.getInstance()).getDouble(_kPlaybackRate) ?? 1.0;
  Future<void> savePlaybackRate(double val) async => (await SharedPreferences.getInstance()).setDouble(_kPlaybackRate, val);

  Future<int> getInterAyahPause() async => (await SharedPreferences.getInstance()).getInt(_kInterAyahPause) ?? 0;
  Future<void> saveInterAyahPause(int sec) async => (await SharedPreferences.getInstance()).setInt(_kInterAyahPause, sec);

  Future<bool> getVolumeKeysPageTurn() async => (await SharedPreferences.getInstance()).getBool(_kVolumeKeysPageTurn) ?? false;
  Future<void> saveVolumeKeysPageTurn(bool val) async => (await SharedPreferences.getInstance()).setBool(_kVolumeKeysPageTurn, val);

  Future<double> getAutoScrollSpeed() async => (await SharedPreferences.getInstance()).getDouble(_kAutoScrollSpeed) ?? 1.5;
  Future<void> saveAutoScrollSpeed(double val) async => (await SharedPreferences.getInstance()).setDouble(_kAutoScrollSpeed, val);

  Future<bool> getSplitTafsirMode() async => (await SharedPreferences.getInstance()).getBool(_kSplitTafsirMode) ?? false;
  Future<void> saveSplitTafsirMode(bool val) async => (await SharedPreferences.getInstance()).setBool(_kSplitTafsirMode, val);

  Future<bool> getHifzMaskMode() async => (await SharedPreferences.getInstance()).getBool(_kHifzMaskMode) ?? false;
  Future<void> saveHifzMaskMode(bool val) async => (await SharedPreferences.getInstance()).setBool(_kHifzMaskMode, val);

  Future<bool> getMutashabihatMode() async => (await SharedPreferences.getInstance()).getBool(_kMutashabihatMode) ?? false;
  Future<void> saveMutashabihatMode(bool val) async => (await SharedPreferences.getInstance()).setBool(_kMutashabihatMode, val);

  Future<String> getIrabId() async => (await SharedPreferences.getInstance()).getString(_kIrabId) ?? '';
  Future<void> saveIrabId(String id) async => (await SharedPreferences.getInstance()).setString(_kIrabId, id);

  Future<String> getGharibId() async => (await SharedPreferences.getInstance()).getString(_kGharibId) ?? '';
  Future<void> saveGharibId(String id) async => (await SharedPreferences.getInstance()).setString(_kGharibId, id);

  Future<void> saveFullStateSnapshot({
    required int page,
    required int ayahSurah,
    required int ayahNum,
    required double continuousOffset,
    required String theme,
    required double brightness,
    required String scrollMode,
    required bool showRibbon,
    required String reciterId,
    required bool streamOnline,
    required String tafsirId,
    required bool usePlainEdition,
    required int repeatCount,
    required double playbackRate,
    required double autoScrollSpeed,
    required bool splitTafsirMode,
    required bool hifzMaskMode,
    required bool mutashabihatMode,
    required String irabId,
    required String gharibId,
    bool? landscapeReading,
    bool? hideStatusBar,
    bool? volumeKeysPageTurn,
    int? interAyahPause,
  }) async {
    final p = await SharedPreferences.getInstance();
    await Future.wait([
      p.setInt(_kLastPage, page),
      p.setInt(_kLastAyahSurah, ayahSurah),
      p.setInt(_kLastAyahNum, ayahNum),
      p.setDouble(_kLastContinuousOffset, continuousOffset),
      p.setString(_kTheme, theme),
      p.setDouble(_kBrightness, brightness),
      p.setString(_kScrollMode, scrollMode),
      p.setBool(_kShowRibbon, showRibbon),
      p.setString(_kReciterId, reciterId),
      p.setBool(_kStreamOnline, streamOnline),
      p.setString(_kTafsirId, tafsirId),
      p.setBool(_kUsePlainEdition, usePlainEdition),
      p.setInt(_kRepeatCount, repeatCount),
      p.setDouble(_kPlaybackRate, playbackRate),
      p.setDouble(_kAutoScrollSpeed, autoScrollSpeed),
      p.setBool(_kSplitTafsirMode, splitTafsirMode),
      p.setBool(_kHifzMaskMode, hifzMaskMode),
      p.setBool(_kMutashabihatMode, mutashabihatMode),
      p.setString(_kIrabId, irabId),
      p.setString(_kGharibId, gharibId),
      if (landscapeReading != null) p.setBool(_kLandscapeReading, landscapeReading),
      if (hideStatusBar != null) p.setBool(_kHideStatusBar, hideStatusBar),
      if (volumeKeysPageTurn != null) p.setBool(_kVolumeKeysPageTurn, volumeKeysPageTurn),
      if (interAyahPause != null) p.setInt(_kInterAyahPause, interAyahPause),
    ]);
  }

  Future<List<BookmarkItem>> getBookmarks() async {
    final raw = (await SharedPreferences.getInstance()).getString(_kBookmarks);
    if (raw == null) return [];
    final list = json.decode(raw) as List;
    return list.map((e) => BookmarkItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> saveBookmarks(List<BookmarkItem> items) async {
    await (await SharedPreferences.getInstance())
        .setString(_kBookmarks, json.encode(items.map((e) => e.toJson()).toList()));
  }

  Future<List<AyahNote>> getAyahNotes() async {
    final raw = (await SharedPreferences.getInstance()).getString(_kAyahNotes);
    if (raw == null) return [];
    final list = json.decode(raw) as List;
    return list.map((e) => AyahNote.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> saveAyahNotes(List<AyahNote> items) async {
    await (await SharedPreferences.getInstance())
        .setString(_kAyahNotes, json.encode(items.map((e) => e.toJson()).toList()));
  }

  Future<List<KhatmahPlan>> getKhatmahPlans() async {
    final raw = (await SharedPreferences.getInstance()).getString(_kKhatmahPlans);
    if (raw == null) return [];
    final list = json.decode(raw) as List;
    return list.map((e) => KhatmahPlan.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> saveKhatmahPlans(List<KhatmahPlan> items) async {
    await (await SharedPreferences.getInstance())
        .setString(_kKhatmahPlans, json.encode(items.map((e) => e.toJson()).toList()));
  }

  // --- إعدادات تذكير الورد اليومي، آية اليوم، وسجل القراءة المتتالي ---
  static const _kWirdEnabled = 'wird_reminder_enabled';
  static const _kWirdHour = 'wird_reminder_hour';
  static const _kWirdMinute = 'wird_reminder_minute';
  static const _kWirdWeekdays = 'wird_reminder_weekdays';
  static const _kFridayKahf = 'friday_kahf_reminder';
  static const _kLastWirdDismiss = 'last_wird_dismiss_date';
  static const _kDailyAyahOnOpen = 'show_daily_ayah_on_open';
  static const _kLastDailyAyahDate = 'last_daily_ayah_shown_date';
  static const _kStreakDays = 'reading_streak_days';
  static const _kStreakLastDate = 'reading_streak_last_date';

  Future<bool> getWirdReminderEnabled() async => (await SharedPreferences.getInstance()).getBool(_kWirdEnabled) ?? false;
  Future<void> saveWirdReminderEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kWirdEnabled, v);

  Future<int> getWirdReminderHour() async => (await SharedPreferences.getInstance()).getInt(_kWirdHour) ?? 20;
  Future<int> getWirdReminderMinute() async => (await SharedPreferences.getInstance()).getInt(_kWirdMinute) ?? 0;
  Future<void> saveWirdReminderTime(int h, int m) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kWirdHour, h);
    await p.setInt(_kWirdMinute, m);
  }

  Future<List<int>> getWirdWeekdays() async {
    final raw = (await SharedPreferences.getInstance()).getStringList(_kWirdWeekdays);
    if (raw == null || raw.isEmpty) return [1, 2, 3, 4, 5, 6, 7];
    final out = raw.map((e) => int.tryParse(e) ?? 0).where((d) => d >= 1 && d <= 7).toList();
    return out.isEmpty ? [1, 2, 3, 4, 5, 6, 7] : out;
  }

  Future<void> saveWirdWeekdays(List<int> days) async {
    await (await SharedPreferences.getInstance())
        .setStringList(_kWirdWeekdays, days.map((d) => '$d').toList());
  }

  Future<bool> getFridayKahfReminder() async => (await SharedPreferences.getInstance()).getBool(_kFridayKahf) ?? true;
  Future<void> saveFridayKahfReminder(bool v) async => (await SharedPreferences.getInstance()).setBool(_kFridayKahf, v);

  Future<String> getLastWirdDismissDate() async => (await SharedPreferences.getInstance()).getString(_kLastWirdDismiss) ?? '';
  Future<void> saveLastWirdDismissDate(String d) async => (await SharedPreferences.getInstance()).setString(_kLastWirdDismiss, d);

  Future<bool> getShowDailyAyahOnOpen() async => (await SharedPreferences.getInstance()).getBool(_kDailyAyahOnOpen) ?? false;
  Future<void> saveShowDailyAyahOnOpen(bool v) async => (await SharedPreferences.getInstance()).setBool(_kDailyAyahOnOpen, v);

  Future<String> getLastDailyAyahShownDate() async => (await SharedPreferences.getInstance()).getString(_kLastDailyAyahDate) ?? '';
  Future<void> saveLastDailyAyahShownDate(String d) async => (await SharedPreferences.getInstance()).setString(_kLastDailyAyahDate, d);

  Future<int> getReadingStreak() async => (await SharedPreferences.getInstance()).getInt(_kStreakDays) ?? 0;

  Future<int> recordTodayReading() async {
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final last = p.getString(_kStreakLastDate) ?? '';
    int streak = p.getInt(_kStreakDays) ?? 0;
    if (last == today) return streak;
    final yest = now.subtract(const Duration(days: 1));
    final yestStr = '${yest.year}-${yest.month.toString().padLeft(2, '0')}-${yest.day.toString().padLeft(2, '0')}';
    streak = (last == yestStr) ? (streak + 1) : 1;
    await p.setInt(_kStreakDays, streak);
    await p.setString(_kStreakLastDate, today);
    return streak;
  }

  static const _kLandscapeReading = 'landscape_reading_mode';
  static const _kHideStatusBar = 'hide_system_status_bar';

  Future<bool> getLandscapeReading() async => (await SharedPreferences.getInstance()).getBool(_kLandscapeReading) ?? false;
  Future<void> saveLandscapeReading(bool v) async => (await SharedPreferences.getInstance()).setBool(_kLandscapeReading, v);

  Future<bool> getHideStatusBar() async => (await SharedPreferences.getInstance()).getBool(_kHideStatusBar) ?? false;
  Future<void> saveHideStatusBar(bool v) async => (await SharedPreferences.getInstance()).setBool(_kHideStatusBar, v);

  static const _kSurahReadCounts = 'surah_read_counts_map';

  Future<Map<int, int>> getSurahReadCounts() async {
    final raw = (await SharedPreferences.getInstance()).getString(_kSurahReadCounts);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final out = <int, int>{};
      decoded.forEach((k, v) {
        final sNum = int.tryParse(k);
        final cnt = v is int ? v : int.tryParse('$v');
        if (sNum != null && cnt != null && sNum >= 1 && sNum <= 114 && cnt > 0) {
          out[sNum] = cnt;
        }
      });
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveSurahReadCounts(Map<int, int> counts) async {
    final enc = <String, int>{};
    counts.forEach((k, v) {
      if (v > 0) enc['$k'] = v;
    });
    await (await SharedPreferences.getInstance()).setString(_kSurahReadCounts, jsonEncode(enc));
  }

  // --- الزاد اليومي: المسبحة، الصلاة والقبلة، التقويم الهجري، والودجت (V1.1.0) ---
  static const _kTasbihTotal = 'tasbih_total_count';
  static const _kTasbihDaily = 'tasbih_daily_count';
  static const _kTasbihDailyDate = 'tasbih_daily_date';
  static const _kTasbihTarget = 'tasbih_target';
  static const _kTasbihIndex = 'tasbih_selected_index';

  static const _kPrayerCityId = 'prayer_city_id';
  static const _kPrayerMethod = 'prayer_calc_method';
  static const _kPrayerUseGps = 'prayer_use_gps';
  static const _kPrayerGpsLat = 'prayer_gps_lat';
  static const _kPrayerGpsLng = 'prayer_gps_lng';

  static const _kHijriOffset = 'hijri_day_offset';

  static const _kWidgetShowAyah = 'widget_show_ayah';
  static const _kWidgetShowDate = 'widget_show_date';
  static const _kWidgetShowPrayers = 'widget_show_prayers';
  static const _kWidgetIntervalHours = 'widget_interval_hours';
  static const _kWidgetTheme = 'widget_theme_mode';
  static const _kQuickTitleJump = 'opt_quick_title_jump';
  static const _kPinchZoomEnabled = 'opt_pinch_zoom_enabled';
  static const _kTouchLockEnabled = 'opt_touch_lock_enabled';
  static const _kKeepScreenTimeout15 = 'opt_keep_screen_timeout_15';
  static const _kBackgroundAudioEnabled = 'opt_bg_audio_enabled';
  static const _kKhatmahTrackerEnabled = 'opt_khatmah_tracker_enabled';
  static const _kAdhanEnabled = 'opt_adhan_enabled';
  static const _kAdhanDurationSec = 'opt_adhan_duration_sec';
  static const _kAdhanMuezzinId = 'opt_adhan_muezzin_id';
  static const _kAdhanPrayersMask = 'opt_adhan_prayers_mask';
  static const _kWelcomeShown = 'ui_welcome_shown';
  static const _kSkipAllHints = 'ui_skip_all_hints';
  static const _kSeenHints = 'ui_seen_hints';
  static const _kKhatmahPage = 'khatmah_primary_page';
  static const _kTodayPagesCount = 'reading_today_pages';

  Future<int> getTasbihTotal() async => (await SharedPreferences.getInstance()).getInt(_kTasbihTotal) ?? 0;
  Future<void> saveTasbihTotal(int v) async => (await SharedPreferences.getInstance()).setInt(_kTasbihTotal, v);

  Future<int> getTasbihDaily() async {
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final today = '${now.year}-${now.month}-${now.day}';
    if ((p.getString(_kTasbihDailyDate) ?? '') != today) return 0;
    return p.getInt(_kTasbihDaily) ?? 0;
  }

  Future<void> saveTasbihDaily(int v) async {
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final today = '${now.year}-${now.month}-${now.day}';
    await p.setString(_kTasbihDailyDate, today);
    await p.setInt(_kTasbihDaily, v);
  }

  Future<int> getTasbihTarget() async => (await SharedPreferences.getInstance()).getInt(_kTasbihTarget) ?? 33;
  Future<void> saveTasbihTarget(int v) async => (await SharedPreferences.getInstance()).setInt(_kTasbihTarget, v);

  Future<int> getTasbihIndex() async => (await SharedPreferences.getInstance()).getInt(_kTasbihIndex) ?? 0;
  Future<void> saveTasbihIndex(int v) async => (await SharedPreferences.getInstance()).setInt(_kTasbihIndex, v);

  Future<String> getPrayerCityId() async => (await SharedPreferences.getInstance()).getString(_kPrayerCityId) ?? 'sanaa';
  Future<void> savePrayerCityId(String v) async => (await SharedPreferences.getInstance()).setString(_kPrayerCityId, v);

  Future<String> getPrayerMethod() async => (await SharedPreferences.getInstance()).getString(_kPrayerMethod) ?? 'umm_al_qura';
  Future<void> savePrayerMethod(String v) async => (await SharedPreferences.getInstance()).setString(_kPrayerMethod, v);

  Future<bool> getPrayerUseGps() async => (await SharedPreferences.getInstance()).getBool(_kPrayerUseGps) ?? false;
  Future<double?> getPrayerGpsLat() async => (await SharedPreferences.getInstance()).getDouble(_kPrayerGpsLat);
  Future<double?> getPrayerGpsLng() async => (await SharedPreferences.getInstance()).getDouble(_kPrayerGpsLng);
  Future<void> savePrayerGps(bool enabled, {double? lat, double? lng}) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kPrayerUseGps, enabled);
    if (lat != null) await p.setDouble(_kPrayerGpsLat, lat);
    if (lng != null) await p.setDouble(_kPrayerGpsLng, lng);
  }

  Future<int> getHijriDayOffset() async => (await SharedPreferences.getInstance()).getInt(_kHijriOffset) ?? 0;
  Future<void> saveHijriDayOffset(int v) async => (await SharedPreferences.getInstance()).setInt(_kHijriOffset, v.clamp(-2, 2));

  Future<bool> getWidgetShowAyah() async => (await SharedPreferences.getInstance()).getBool(_kWidgetShowAyah) ?? true;
  Future<void> saveWidgetShowAyah(bool v) async => (await SharedPreferences.getInstance()).setBool(_kWidgetShowAyah, v);

  Future<bool> getWidgetShowDate() async => (await SharedPreferences.getInstance()).getBool(_kWidgetShowDate) ?? true;
  Future<void> saveWidgetShowDate(bool v) async => (await SharedPreferences.getInstance()).setBool(_kWidgetShowDate, v);

  Future<bool> getWidgetShowPrayers() async => (await SharedPreferences.getInstance()).getBool(_kWidgetShowPrayers) ?? true;
  Future<void> saveWidgetShowPrayers(bool v) async => (await SharedPreferences.getInstance()).setBool(_kWidgetShowPrayers, v);

  Future<int> getWidgetIntervalHours() async => (await SharedPreferences.getInstance()).getInt(_kWidgetIntervalHours) ?? 1;
  Future<void> saveWidgetIntervalHours(int h) async => (await SharedPreferences.getInstance()).setInt(_kWidgetIntervalHours, h);

  Future<String> getWidgetTheme() async => (await SharedPreferences.getInstance()).getString(_kWidgetTheme) ?? 'auto';
  Future<void> saveWidgetTheme(String t) async => (await SharedPreferences.getInstance()).setString(_kWidgetTheme, t);

  // ── الإعدادات الاختيارية (مغلقة افتراضياً من الضبط) ──
  Future<bool> getQuickTitleJump() async => (await SharedPreferences.getInstance()).getBool(_kQuickTitleJump) ?? false;
  Future<void> saveQuickTitleJump(bool v) async => (await SharedPreferences.getInstance()).setBool(_kQuickTitleJump, v);

  Future<bool> getPinchZoomEnabled() async => (await SharedPreferences.getInstance()).getBool(_kPinchZoomEnabled) ?? false;
  Future<void> savePinchZoomEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kPinchZoomEnabled, v);

  Future<bool> getTouchLockEnabled() async => (await SharedPreferences.getInstance()).getBool(_kTouchLockEnabled) ?? false;
  Future<void> saveTouchLockEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kTouchLockEnabled, v);

  Future<bool> getKeepScreenTimeout15() async => (await SharedPreferences.getInstance()).getBool(_kKeepScreenTimeout15) ?? false;
  Future<void> saveKeepScreenTimeout15(bool v) async => (await SharedPreferences.getInstance()).setBool(_kKeepScreenTimeout15, v);

  Future<bool> getBackgroundAudioEnabled() async => (await SharedPreferences.getInstance()).getBool(_kBackgroundAudioEnabled) ?? false;
  Future<void> saveBackgroundAudioEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kBackgroundAudioEnabled, v);

  Future<bool> getKhatmahTrackerEnabled() async => (await SharedPreferences.getInstance()).getBool(_kKhatmahTrackerEnabled) ?? false;
  Future<void> saveKhatmahTrackerEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kKhatmahTrackerEnabled, v);

  // ── تنبيهات الأذان الاختيارية (مغلقة افتراضياً) ──
  Future<bool> getAdhanEnabled() async => (await SharedPreferences.getInstance()).getBool(_kAdhanEnabled) ?? false;
  Future<void> saveAdhanEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kAdhanEnabled, v);

  Future<int> getAdhanDurationSec() async => (await SharedPreferences.getInstance()).getInt(_kAdhanDurationSec) ?? 15;
  Future<void> saveAdhanDurationSec(int s) async => (await SharedPreferences.getInstance()).setInt(_kAdhanDurationSec, s);

  Future<String> getAdhanMuezzinId() async => (await SharedPreferences.getInstance()).getString(_kAdhanMuezzinId) ?? 'makkah';
  Future<void> saveAdhanMuezzinId(String id) async => (await SharedPreferences.getInstance()).setString(_kAdhanMuezzinId, id);

  Future<String> getAdhanPrayersMask() async => (await SharedPreferences.getInstance()).getString(_kAdhanPrayersMask) ?? '11111';
  Future<void> saveAdhanPrayersMask(String mask) async => (await SharedPreferences.getInstance()).setString(_kAdhanPrayersMask, mask);

  // ── الجولة الترحيبية والشروحات الذكية عند أول ضغط ──
  Future<bool> getWelcomeShown() async => (await SharedPreferences.getInstance()).getBool(_kWelcomeShown) ?? false;
  Future<void> saveWelcomeShown(bool v) async => (await SharedPreferences.getInstance()).setBool(_kWelcomeShown, v);

  Future<bool> getSkipAllHints() async => (await SharedPreferences.getInstance()).getBool(_kSkipAllHints) ?? false;
  Future<void> saveSkipAllHints(bool v) async => (await SharedPreferences.getInstance()).setBool(_kSkipAllHints, v);

  Future<Set<String>> getSeenHints() async {
    final list = (await SharedPreferences.getInstance()).getStringList(_kSeenHints) ?? const [];
    return list.toSet();
  }

  Future<void> markHintSeen(String key) async {
    final p = await SharedPreferences.getInstance();
    final set = (p.getStringList(_kSeenHints) ?? const []).toSet()..add(key);
    await p.setStringList(_kSeenHints, set.toList());
  }

  Future<void> resetAllHints() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kSkipAllHints, false);
    await p.setStringList(_kSeenHints, const []);
  }

  // ── موضع الختمة والمداومة اليومية ──
  Future<int> getKhatmahPage() async => (await SharedPreferences.getInstance()).getInt(_kKhatmahPage) ?? 0;
  Future<void> saveKhatmahPage(int page) async => (await SharedPreferences.getInstance()).setInt(_kKhatmahPage, page);

  Future<Map<String, int>> recordDailyPageRead() async {
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final todayKey = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final yest = now.subtract(const Duration(days: 1));
    final yestKey = '${yest.year}-${yest.month.toString().padLeft(2, '0')}-${yest.day.toString().padLeft(2, '0')}';
    final last = p.getString(_kStreakLastDate) ?? '';
    int streak = p.getInt(_kStreakDays) ?? 0;
    int todayPages = p.getInt(_kTodayPagesCount) ?? 0;
    if (last == todayKey) {
      todayPages += 1;
    } else if (last == yestKey) {
      streak = (streak < 1 ? 1 : streak) + 1;
      todayPages = 1;
    } else {
      streak = 1;
      todayPages = 1;
    }
    await p.setString(_kStreakLastDate, todayKey);
    await p.setInt(_kStreakDays, streak);
    await p.setInt(_kTodayPagesCount, todayPages);
    return {'streak': streak, 'todayPages': todayPages};
  }

  Future<Map<String, int>> getReadingStreakStats() async {
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final todayKey = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final last = p.getString(_kStreakLastDate) ?? '';
    return {
      'streak': p.getInt(_kStreakDays) ?? 0,
      'todayPages': last == todayKey ? (p.getInt(_kTodayPagesCount) ?? 0) : 0,
    };
  }

  /// إعادة إعدادات العرض والتحسينات الفنية للوضع الافتراضي دون مسح العلامات أو الملاحظات
  Future<void> resetDisplaySettingsToDefaults() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kScrollMode, 'horizontal');
    await saveReadingTheme('day');
    await p.setDouble(_kBrightness, 1.0);
    await p.setBool(_kLandscapeReading, false);
    await p.setBool(_kHideStatusBar, false);
    await p.setBool(_kVolumeKeysPageTurn, false);
    await p.setBool(_kQuickTitleJump, false);
    await p.setBool(_kPinchZoomEnabled, false);
    await p.setBool(_kTouchLockEnabled, false);
    await p.setBool(_kKeepScreenTimeout15, false);
    await p.setBool(_kBackgroundAudioEnabled, false);
    await p.setBool(_kKhatmahTrackerEnabled, false);
  }

  static const _kAdhanVolume = 'adhan_volume_v1';
  static const _kAdhanVibrate = 'adhan_vibrate_v1';
  static const _kAdhanFadeIn = 'adhan_fade_in_v1';
  static const _kPrayerOffsets = 'prayer_offsets_v1';
  static const _kAutoNightSunset = 'opt_auto_night_sunset';
  static const _kContextHints = 'opt_contextual_suggestions';
  static const _kAutoBrightness = 'opt_auto_brightness';
  static const _kHifzReviewDates = 'hifz_review_dates_v1';

  Future<double> getAdhanVolume() async => (await SharedPreferences.getInstance()).getDouble(_kAdhanVolume) ?? 0.85;
  Future<void> saveAdhanVolume(double v) async => (await SharedPreferences.getInstance()).setDouble(_kAdhanVolume, v.clamp(0.0, 1.0));

  Future<bool> getAdhanVibrate() async => (await SharedPreferences.getInstance()).getBool(_kAdhanVibrate) ?? true;
  Future<void> saveAdhanVibrate(bool v) async => (await SharedPreferences.getInstance()).setBool(_kAdhanVibrate, v);

  Future<bool> getAdhanFadeIn() async => (await SharedPreferences.getInstance()).getBool(_kAdhanFadeIn) ?? false;
  Future<void> saveAdhanFadeIn(bool v) async => (await SharedPreferences.getInstance()).setBool(_kAdhanFadeIn, v);

  Future<Map<String, int>> getPrayerOffsets() async {
    final raw = (await SharedPreferences.getInstance()).getString(_kPrayerOffsets);
    if (raw == null || raw.isEmpty) return {'fajr': 0, 'dhuhr': 0, 'asr': 0, 'maghrib': 0, 'isha': 0};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return {
        'fajr': ((m['fajr'] as num?)?.toInt() ?? 0).clamp(-15, 15),
        'dhuhr': ((m['dhuhr'] as num?)?.toInt() ?? 0).clamp(-15, 15),
        'asr': ((m['asr'] as num?)?.toInt() ?? 0).clamp(-15, 15),
        'maghrib': ((m['maghrib'] as num?)?.toInt() ?? 0).clamp(-15, 15),
        'isha': ((m['isha'] as num?)?.toInt() ?? 0).clamp(-15, 15),
      };
    } catch (_) {
      return {'fajr': 0, 'dhuhr': 0, 'asr': 0, 'maghrib': 0, 'isha': 0};
    }
  }

  Future<void> savePrayerOffsets(Map<String, int> offsets) async =>
      (await SharedPreferences.getInstance()).setString(_kPrayerOffsets, jsonEncode(offsets));

  Future<bool> getAutoNightBySunset() async => (await SharedPreferences.getInstance()).getBool(_kAutoNightSunset) ?? false;
  Future<void> saveAutoNightBySunset(bool v) async => (await SharedPreferences.getInstance()).setBool(_kAutoNightSunset, v);

  Future<bool> getContextualSuggestionsEnabled() async => (await SharedPreferences.getInstance()).getBool(_kContextHints) ?? false;
  Future<void> saveContextualSuggestionsEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kContextHints, v);

  Future<bool> getAutoBrightnessEnabled() async => (await SharedPreferences.getInstance()).getBool(_kAutoBrightness) ?? false;
  Future<void> saveAutoBrightnessEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kAutoBrightness, v);

  Future<Map<int, String>> getHifzReviewDates() async {
    final raw = (await SharedPreferences.getInstance()).getString(_kHifzReviewDates);
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final out = <int, String>{};
      m.forEach((k, v) {
        final sNum = int.tryParse(k);
        if (sNum != null && v is String) out[sNum] = v;
      });
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveHifzReviewDates(Map<int, String> dates) async {
    final enc = <String, String>{};
    dates.forEach((k, v) => enc['$k'] = v);
    await (await SharedPreferences.getInstance()).setString(_kHifzReviewDates, jsonEncode(enc));
  }


  // ── التنبيهات الموحّدة وسجل البحث وفحص التحديثات (V1.0.0+70) ──
  static const _kRemindersMuted = 'rem_muted_all_v1';
  static const _kPreAdhan10Min = 'rem_pre_adhan_10m_v1';
  static const _kRemKahfEn = 'rem_kahf_en_v1';
  static const _kRemKahfHour = 'rem_kahf_h_v1';
  static const _kRemKahfMin = 'rem_kahf_m_v1';
  static const _kRemMorningEn = 'rem_morning_en_v1';
  static const _kRemMorningHour = 'rem_morning_h_v1';
  static const _kRemMorningMin = 'rem_morning_m_v1';
  static const _kRemEveningEn = 'rem_evening_en_v1';
  static const _kRemEveningHour = 'rem_evening_h_v1';
  static const _kRemEveningMin = 'rem_evening_m_v1';
  static const _kRemMulkEn = 'rem_mulk_en_v1';
  static const _kRemMulkHour = 'rem_mulk_h_v1';
  static const _kRemMulkMin = 'rem_mulk_m_v1';
  static const _kRemFastMonThuEn = 'rem_fast_monthu_en_v1';
  static const _kRemFastHour = 'rem_fast_h_v1';
  static const _kRemFastMin = 'rem_fast_m_v1';
  static const _kRemFastWhiteEn = 'rem_fast_white_en_v1';
  static const _kSearchHistory = 'search_history_v1';
  static const _kLastUpdateCheckDay = 'last_update_check_day_v1';

  Future<bool> getRemindersMuted() async => (await SharedPreferences.getInstance()).getBool(_kRemindersMuted) ?? false;
  Future<void> saveRemindersMuted(bool v) async => (await SharedPreferences.getInstance()).setBool(_kRemindersMuted, v);

  Future<bool> getPreAdhan10Min() async => (await SharedPreferences.getInstance()).getBool(_kPreAdhan10Min) ?? false;
  Future<void> savePreAdhan10Min(bool v) async => (await SharedPreferences.getInstance()).setBool(_kPreAdhan10Min, v);

  Future<bool> getRemKahfEnabled() async => (await SharedPreferences.getInstance()).getBool(_kRemKahfEn) ?? false;
  Future<void> saveRemKahfEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kRemKahfEn, v);
  Future<(int, int)> getRemKahfTime() async {
    final p = await SharedPreferences.getInstance();
    return (p.getInt(_kRemKahfHour) ?? 9, p.getInt(_kRemKahfMin) ?? 0);
  }
  Future<void> saveRemKahfTime(int h, int m) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kRemKahfHour, h);
    await p.setInt(_kRemKahfMin, m);
  }

  Future<bool> getRemMorningEnabled() async => (await SharedPreferences.getInstance()).getBool(_kRemMorningEn) ?? false;
  Future<void> saveRemMorningEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kRemMorningEn, v);
  Future<(int, int)> getRemMorningTime() async {
    final p = await SharedPreferences.getInstance();
    return (p.getInt(_kRemMorningHour) ?? 6, p.getInt(_kRemMorningMin) ?? 30);
  }
  Future<void> saveRemMorningTime(int h, int m) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kRemMorningHour, h);
    await p.setInt(_kRemMorningMin, m);
  }

  Future<bool> getRemEveningEnabled() async => (await SharedPreferences.getInstance()).getBool(_kRemEveningEn) ?? false;
  Future<void> saveRemEveningEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kRemEveningEn, v);
  Future<(int, int)> getRemEveningTime() async {
    final p = await SharedPreferences.getInstance();
    return (p.getInt(_kRemEveningHour) ?? 17, p.getInt(_kRemEveningMin) ?? 0);
  }
  Future<void> saveRemEveningTime(int h, int m) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kRemEveningHour, h);
    await p.setInt(_kRemEveningMin, m);
  }

  Future<bool> getRemMulkEnabled() async => (await SharedPreferences.getInstance()).getBool(_kRemMulkEn) ?? false;
  Future<void> saveRemMulkEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kRemMulkEn, v);
  Future<(int, int)> getRemMulkTime() async {
    final p = await SharedPreferences.getInstance();
    return (p.getInt(_kRemMulkHour) ?? 22, p.getInt(_kRemMulkMin) ?? 0);
  }
  Future<void> saveRemMulkTime(int h, int m) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kRemMulkHour, h);
    await p.setInt(_kRemMulkMin, m);
  }

  Future<bool> getRemFastMonThuEnabled() async => (await SharedPreferences.getInstance()).getBool(_kRemFastMonThuEn) ?? false;
  Future<void> saveRemFastMonThuEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kRemFastMonThuEn, v);
  Future<(int, int)> getRemFastTime() async {
    final p = await SharedPreferences.getInstance();
    return (p.getInt(_kRemFastHour) ?? 20, p.getInt(_kRemFastMin) ?? 30);
  }
  Future<void> saveRemFastTime(int h, int m) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kRemFastHour, h);
    await p.setInt(_kRemFastMin, m);
  }

  Future<bool> getRemFastWhiteEnabled() async => (await SharedPreferences.getInstance()).getBool(_kRemFastWhiteEn) ?? false;
  Future<void> saveRemFastWhiteEnabled(bool v) async => (await SharedPreferences.getInstance()).setBool(_kRemFastWhiteEn, v);

  Future<List<String>> getSearchHistory() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_kSearchHistory) ?? <String>[];
  }

  Future<List<String>> addSearchHistory(String query) async {
    final q = query.trim();
    if (q.length < 2) return getSearchHistory();
    final p = await SharedPreferences.getInstance();
    final list = List<String>.from(p.getStringList(_kSearchHistory) ?? <String>[]);
    list.removeWhere((e) => e == q);
    list.insert(0, q);
    if (list.length > 12) list.removeRange(12, list.length);
    await p.setStringList(_kSearchHistory, list);
    return list;
  }

  Future<List<String>> removeSearchHistory(String query) async {
    final p = await SharedPreferences.getInstance();
    final list = List<String>.from(p.getStringList(_kSearchHistory) ?? <String>[]);
    list.remove(query);
    await p.setStringList(_kSearchHistory, list);
    return list;
  }

  Future<void> clearSearchHistory() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kSearchHistory);
  }

  Future<String> getLastUpdateCheckDay() async => (await SharedPreferences.getInstance()).getString(_kLastUpdateCheckDay) ?? '';
  Future<void> saveLastUpdateCheckDay(String day) async => (await SharedPreferences.getInstance()).setString(_kLastUpdateCheckDay, day);

  static const _kNawawiDoneIds = 'nawawi40_done_ids_v1';

  Future<Set<int>> getNawawiDoneIds() async {
    final list = (await SharedPreferences.getInstance()).getStringList(_kNawawiDoneIds) ?? const [];
    return list.map((e) => int.tryParse(e) ?? 0).where((v) => v > 0).toSet();
  }

  Future<void> saveNawawiDoneIds(Set<int> ids) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_kNawawiDoneIds, ids.map((e) => '$e').toList());
  }

  static const _kCustomAlarms = 'custom_alarms_v1';

  Future<List<Map<String, dynamic>>> getCustomAlarms() async {
    final raw = (await SharedPreferences.getInstance()).getString(_kCustomAlarms) ?? '[]';
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveCustomAlarms(List<Map<String, dynamic>> alarms) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kCustomAlarms, jsonEncode(alarms));
  }

  static const _kWidgetShowClock = 'widget_show_clock_v1';
  Future<bool> getWidgetShowClock() async =>
      (await SharedPreferences.getInstance()).getBool(_kWidgetShowClock) ?? true;
  Future<void> saveWidgetShowClock(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_kWidgetShowClock, v);

  static const _kOnboardingSeen = 'onboarding_seen_v1';
  Future<bool> getOnboardingSeen() async =>
      (await SharedPreferences.getInstance()).getBool(_kOnboardingSeen) ?? false;
  Future<void> saveOnboardingSeen(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_kOnboardingSeen, v);

  static const _kHifzBestScore = 'hifz_best_score_v1';
  Future<int> getHifzBestScore() async =>
      (await SharedPreferences.getInstance()).getInt(_kHifzBestScore) ?? 0;
  Future<void> saveHifzBestScore(int v) async =>
      (await SharedPreferences.getInstance()).setInt(_kHifzBestScore, v);

  static const _kWidgetShowRamadanCountdown = 'widget_show_ramadan_countdown_v1';
  Future<bool> getWidgetShowRamadanCountdown() async =>
      (await SharedPreferences.getInstance()).getBool(_kWidgetShowRamadanCountdown) ?? false;
  Future<void> saveWidgetShowRamadanCountdown(bool v) async =>
      (await SharedPreferences.getInstance()).setBool(_kWidgetShowRamadanCountdown, v);

  static const _kRamadanKhatmaTarget = 'ramadan_khatma_target_v1';
  Future<int> getRamadanKhatmaTarget() async =>
      (await SharedPreferences.getInstance()).getInt(_kRamadanKhatmaTarget) ?? 1;
  Future<void> saveRamadanKhatmaTarget(int v) async =>
      (await SharedPreferences.getInstance()).setInt(_kRamadanKhatmaTarget, v.clamp(0, 3));

  static const _kRamadanCustomPages = 'ramadan_custom_pages_v1';
  Future<int> getRamadanCustomPages() async =>
      (await SharedPreferences.getInstance()).getInt(_kRamadanCustomPages) ?? 20;
  Future<void> saveRamadanCustomPages(int v) async =>
      (await SharedPreferences.getInstance()).setInt(_kRamadanCustomPages, v.clamp(2, 120));

  static const _kRamadanKhatmaPage = 'ramadan_khatma_page_v1';
  Future<int> getRamadanKhatmaPage() async =>
      (await SharedPreferences.getInstance()).getInt(_kRamadanKhatmaPage) ?? 1;
  Future<void> saveRamadanKhatmaPage(int v) async =>
      (await SharedPreferences.getInstance()).setInt(_kRamadanKhatmaPage, v.clamp(1, 604));

  static const _kRamadanLastTenChecklist = 'ramadan_last_ten_checklist_v1';
  Future<Map<String, bool>> getRamadanLastTenChecklist() async {
    final raw = (await SharedPreferences.getInstance()).getString(_kRamadanLastTenChecklist) ?? '{}';
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, v == true));
    } catch (_) {
      return {};
    }
  }
  Future<void> saveRamadanLastTenChecklist(Map<String, bool> m) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kRamadanLastTenChecklist, jsonEncode(m));
  }

  static const _kRamadanZakatFamily = 'ramadan_zakat_family_v1';
  Future<int> getRamadanZakatFamily() async =>
      (await SharedPreferences.getInstance()).getInt(_kRamadanZakatFamily) ?? 1;
  Future<void> saveRamadanZakatFamily(int v) async =>
      (await SharedPreferences.getInstance()).setInt(_kRamadanZakatFamily, v.clamp(1, 99));

  static const _kRamadanZakatSaaPrice = 'ramadan_zakat_saa_price_v1';
  Future<double> getRamadanZakatSaaPrice() async =>
      (await SharedPreferences.getInstance()).getDouble(_kRamadanZakatSaaPrice) ?? 1000.0;
  Future<void> saveRamadanZakatSaaPrice(double v) async =>
      (await SharedPreferences.getInstance()).setDouble(_kRamadanZakatSaaPrice, v < 0 ? 0.0 : v);

  static const _kRamadanCustomKhatmas = 'ramadan_custom_khatmas_v1';
  Future<double> getRamadanCustomKhatmas() async =>
      (await SharedPreferences.getInstance()).getDouble(_kRamadanCustomKhatmas) ?? 4.0;
  Future<void> saveRamadanCustomKhatmas(double v) async =>
      (await SharedPreferences.getInstance()).setDouble(_kRamadanCustomKhatmas, v.clamp(0.5, 30.0));

  static const _kRamadanTodayReadDate = 'ramadan_today_read_date_v1';
  static const _kRamadanTodayReadPages = 'ramadan_today_read_pages_v1';
  Future<int> getRamadanTodayReadPages(String todayKey) async {
    final p = await SharedPreferences.getInstance();
    final savedDate = p.getString(_kRamadanTodayReadDate) ?? '';
    if (savedDate != todayKey) return 0;
    return p.getInt(_kRamadanTodayReadPages) ?? 0;
  }
  Future<void> saveRamadanTodayReadPages(String todayKey, int pages) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kRamadanTodayReadDate, todayKey);
    await p.setInt(_kRamadanTodayReadPages, pages < 0 ? 0 : pages);
  }

  static const _kRamadanQadaMissed = 'ramadan_qada_missed_v1';
  Future<int> getRamadanQadaMissed() async =>
      (await SharedPreferences.getInstance()).getInt(_kRamadanQadaMissed) ?? 0;
  Future<void> saveRamadanQadaMissed(int v) async =>
      (await SharedPreferences.getInstance()).setInt(_kRamadanQadaMissed, v.clamp(0, 30));

  static const _kRamadanQadaDone = 'ramadan_qada_done_v1';
  Future<int> getRamadanQadaDone() async =>
      (await SharedPreferences.getInstance()).getInt(_kRamadanQadaDone) ?? 0;
  Future<void> saveRamadanQadaDone(int v) async =>
      (await SharedPreferences.getInstance()).setInt(_kRamadanQadaDone, v.clamp(0, 30));

  static const _kRamadanShawwalDone = 'ramadan_shawwal_done_v1';
  Future<int> getRamadanShawwalDone() async =>
      (await SharedPreferences.getInstance()).getInt(_kRamadanShawwalDone) ?? 0;
  Future<void> saveRamadanShawwalDone(int v) async =>
      (await SharedPreferences.getInstance()).setInt(_kRamadanShawwalDone, v.clamp(0, 6));

  static const _kRamadanGreetingName = 'ramadan_greeting_name_v1';
  Future<String> getRamadanGreetingName() async =>
      (await SharedPreferences.getInstance()).getString(_kRamadanGreetingName) ?? '';
  Future<void> saveRamadanGreetingName(String v) async =>
      (await SharedPreferences.getInstance()).setString(_kRamadanGreetingName, v);
}
