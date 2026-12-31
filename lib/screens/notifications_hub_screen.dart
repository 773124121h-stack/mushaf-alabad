import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import '../services/storage_service.dart';
import '../services/prayer_times_service.dart';
import '../services/hijri_calendar_service.dart';
import '../services/native_bridge_service.dart';

class NotificationsHubScreen extends StatefulWidget {
  final String readingTheme;
  final int currentPage;
  const NotificationsHubScreen({
    super.key,
    required this.readingTheme,
    required this.currentPage,
  });

  @override
  State<NotificationsHubScreen> createState() => _NotificationsHubScreenState();
}

class _NotificationsHubScreenState extends State<NotificationsHubScreen> {
  final _storage = StorageService();
  final AudioPlayer _previewPlayer = AudioPlayer();

  bool _loading = true;
  bool _saving = false;
  List<Map<String, dynamic>> _customAlarms = [];

  // Master mute
  bool _mutedAll = false;

  // Adhan & Prayer
  String _cityId = 'sanaa';
  String _calcMethod = 'umm_al_qura';
  bool _useGps = false;
  double? _gpsLat;
  double? _gpsLng;
  Map<String, int> _prayerOffsets = {'fajr': 0, 'dhuhr': 0, 'asr': 0, 'maghrib': 0, 'isha': 0};
  int _hijriOffset = 0;

  bool _adhanEnabled = false;
  int _adhanDurationSec = 15;
  String _adhanMuezzinId = 'makkah';
  String _adhanPrayersMask = '11111';
  double _adhanVolume = 0.85;
  bool _adhanVibrate = true;
  bool _adhanFadeIn = false;
  bool _preAdhan10Min = false;

  // Muezzin preview & download with real % progress
  String _previewingId = '';
  final Map<String, bool> _downloadedMuezzins = {};
  final Map<String, double> _downloadProgress = {};

  // Wird
  bool _wirdEnabled = false;
  int _wirdHour = 20;
  int _wirdMinute = 0;
  List<int> _wirdDays = [1, 2, 3, 4, 5, 6, 7];
  int _khatmahPage = 1;

  // Other Islamic reminders (all OFF by default)
  bool _kahfEn = false;
  int _kahfH = 9, _kahfM = 0;
  bool _morningEn = false;
  int _morningH = 6, _morningM = 30;
  bool _eveningEn = false;
  int _eveningH = 17, _eveningM = 0;
  bool _mulkEn = false;
  int _mulkH = 22, _mulkM = 0;
  bool _fastMonThuEn = false;
  int _fastH = 20, _fastM = 30;
  bool _fastWhiteEn = false;

  bool get _isDark => widget.readingTheme == 'night';
  Color get _bg => _isDark ? const Color(0xFF111514) : const Color(0xFFF6F3EB);
  Color get _card => _isDark ? const Color(0xFF1A211F) : Colors.white;
  Color get _txt => _isDark ? const Color(0xFFF1EFE8) : const Color(0xFF1A1A1A);
  Color get _subTxt => _isDark ? Colors.white70 : Colors.black54;

  @override
  void initState() {
    super.initState();
    _previewPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _previewingId = '');
    });
    _loadAll();
  }

  @override
  void dispose() {
    _previewPlayer.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    final muted = await _storage.getRemindersMuted();
    final cAlarms = await _storage.getCustomAlarms();
    final city = await _storage.getPrayerCityId();
    final method = await _storage.getPrayerMethod();
    final useGps = await _storage.getPrayerUseGps();
    final lat = await _storage.getPrayerGpsLat();
    final lng = await _storage.getPrayerGpsLng();
    final pOff = await _storage.getPrayerOffsets();
    final hOff = await _storage.getHijriDayOffset();

    final adhanEn = await _storage.getAdhanEnabled();
    final adhanDur = await _storage.getAdhanDurationSec();
    final adhanM = await _storage.getAdhanMuezzinId();
    final adhanMask = await _storage.getAdhanPrayersMask();
    final aVol = await _storage.getAdhanVolume();
    final aVib = await _storage.getAdhanVibrate();
    final aFade = await _storage.getAdhanFadeIn();
    final pre10 = await _storage.getPreAdhan10Min();

    final wEn = await _storage.getWirdReminderEnabled();
    final wHour = await _storage.getWirdReminderHour();
    final wMin = await _storage.getWirdReminderMinute();
    final wDays = await _storage.getWirdWeekdays();
    final kPage = await _storage.getKhatmahPage();

    final kEn = await _storage.getRemKahfEnabled();
    final kT = await _storage.getRemKahfTime();
    final mEn = await _storage.getRemMorningEnabled();
    final mT = await _storage.getRemMorningTime();
    final eEn = await _storage.getRemEveningEnabled();
    final eT = await _storage.getRemEveningTime();
    final mkEn = await _storage.getRemMulkEnabled();
    final mkT = await _storage.getRemMulkTime();
    final fEn = await _storage.getRemFastMonThuEnabled();
    final fT = await _storage.getRemFastTime();
    final fwEn = await _storage.getRemFastWhiteEnabled();

    if (!mounted) return;
    setState(() {
      _mutedAll = muted;
      _customAlarms = cAlarms;
      _cityId = city;
      _calcMethod = method;
      _useGps = useGps && lat != null && lng != null;
      _gpsLat = lat;
      _gpsLng = lng;
      _prayerOffsets = pOff;
      _hijriOffset = hOff;

      _adhanEnabled = adhanEn;
      _adhanDurationSec = adhanDur;
      _adhanMuezzinId = adhanM;
      _adhanPrayersMask = adhanMask.length == 5 ? adhanMask : '11111';
      _adhanVolume = aVol;
      _adhanVibrate = aVib;
      _adhanFadeIn = aFade;
      _preAdhan10Min = pre10;

      _wirdEnabled = wEn;
      _wirdHour = wHour;
      _wirdMinute = wMin;
      _wirdDays = List<int>.from(wDays);
      _khatmahPage = kPage > 0 ? kPage : widget.currentPage;

      _kahfEn = kEn;
      _kahfH = kT.$1;
      _kahfM = kT.$2;
      _morningEn = mEn;
      _morningH = mT.$1;
      _morningM = mT.$2;
      _eveningEn = eEn;
      _eveningH = eT.$1;
      _eveningM = eT.$2;
      _mulkEn = mkEn;
      _mulkH = mkT.$1;
      _mulkM = mkT.$2;
      _fastMonThuEn = fEn;
      _fastH = fT.$1;
      _fastM = fT.$2;
      _fastWhiteEn = fwEn;
      _loading = false;
    });
    _refreshDownloadedMuezzins();
  }

  PrayerDayTimes _todayPrayerTimes() {
    if (_useGps && _gpsLat != null && _gpsLng != null) {
      return PrayerTimesService.calculate(
        date: DateTime.now(),
        lat: _gpsLat!,
        lng: _gpsLng!,
        method: _calcMethod,
        minuteOffsets: _prayerOffsets,
      );
    }
    final c = PrayerTimesService.findCity(_cityId);
    return PrayerTimesService.calculate(
      date: DateTime.now(),
      lat: c.lat,
      lng: c.lng,
      tzOffsetHours: c.tzOffset,
      method: _calcMethod,
      minuteOffsets: _prayerOffsets,
    );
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

  Future<void> _stopPreview() async {
    try {
      await _previewPlayer.stop();
    } catch (_) {}
    if (mounted) setState(() => _previewingId = '');
  }

  Future<void> _previewMuezzin(String id) async {
    if (_previewingId == id) {
      await _stopPreview();
      return;
    }
    await _stopPreview();
    if (id == 'default') return;
    final m = kAdhanMuezzins.firstWhere((e) => e['id'] == id, orElse: () => kAdhanMuezzins.first);
    final cdn = m['cdn'] ?? '';
    final url = m['url'] ?? '';
    setState(() => _previewingId = id);
    await _previewPlayer.setVolume(_adhanVolume);
    try {
      if (!kIsWeb) {
        final dir = await getApplicationDocumentsDirectory();
        final f = File('${dir.path}/adhan_$id.mp3');
        if (await f.exists() && (await f.length()) > 2048) {
          await _previewPlayer.play(DeviceFileSource(f.path));
          return;
        }
      }
      // Try fast compressed jsDelivr CDN first, then fallback
      for (final u in [if (cdn.isNotEmpty) cdn, if (url.isNotEmpty) url]) {
        try {
          await _previewPlayer.play(UrlSource(u));
          return;
        } catch (_) {}
      }
      if (mounted) setState(() => _previewingId = '');
    } catch (_) {
      if (mounted) setState(() => _previewingId = '');
    }
  }

  Future<String> _downloadMuezzinWithProgress(
    Map<String, String> m, [
    void Function(VoidCallback)? sheetSet,
  ]) async {
    if (kIsWeb) return '';
    final id = m['id'] ?? '';
    if (id.isEmpty || id == 'default') return '';
    final dir = await getApplicationDocumentsDirectory();
    final f = File('${dir.path}/adhan_$id.mp3');
    if (await f.exists() && (await f.length()) > 2048) return f.path;

    final cdn = m['cdn'] ?? '';
    final rawCdn = '$kAdhanRawBase/$id.mp3';
    final fallback = m['url'] ?? '';
    final urls = [
      if (cdn.isNotEmpty) cdn,
      rawCdn,
      if (fallback.isNotEmpty) fallback,
    ];

    setState(() => _downloadProgress[id] = 0.02);
    sheetSet?.call(() {});

    for (final u in urls) {
      final client = http.Client();
      try {
        final req = http.Request('GET', Uri.parse(u));
        final resp = await client.send(req).timeout(const Duration(seconds: 45));
        if (resp.statusCode != 200) {
          client.close();
          continue;
        }
        final total = resp.contentLength ?? 0;
        final bytes = <int>[];
        await for (final chunk in resp.stream.timeout(const Duration(seconds: 35))) {
          bytes.addAll(chunk);
          if (total > 0 && mounted) {
            final p = (bytes.length / total).clamp(0.02, 0.99);
            setState(() => _downloadProgress[id] = p);
            sheetSet?.call(() {});
          }
        }
        client.close();
        if (bytes.length > 2048) {
          await f.writeAsBytes(bytes, flush: true);
          if (mounted) {
            setState(() {
              _downloadedMuezzins[id] = true;
              _downloadProgress.remove(id);
            });
            sheetSet?.call(() {});
          }
          return f.path;
        }
      } catch (_) {
        client.close();
      }
    }
    if (mounted) {
      setState(() => _downloadProgress.remove(id));
      sheetSet?.call(() {});
    }
    return '';
  }

  Future<void> _deleteMuezzin(Map<String, String> m, void Function(VoidCallback) sheetSet) async {
    if (kIsWeb) return;
    final id = m['id'] ?? '';
    if (id.isEmpty) return;
    if (_previewingId == id) await _stopPreview();
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/adhan_$id.mp3');
      if (await f.exists()) await f.delete();
      if (mounted) {
        setState(() => _downloadedMuezzins[id] = false);
        sheetSet(() {});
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
          child: SafeArea(
            top: false,
            bottom: true,
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.78,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                    child: Row(
                      children: [
                        const Icon(Icons.mosque_outlined, color: Color(0xFFD4AF37), size: 22),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'معاينة وتنزيل صوت المؤذن (${kAdhanMuezzins.length - 1} صوتاً)',
                            style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ),
                        if (_previewingId.isNotEmpty)
                          TextButton.icon(
                            onPressed: () async {
                              await _stopPreview();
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
                      'اضغط ▶ للاستماع الفوري قبل التنزيل، ثم نزّل الصوت الذي يعجبك فقط (خفيف وسريع ~350 كيلوبايت).',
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
                        final prog = _downloadProgress[id];
                        final isPreviewing = _previewingId == id;
                        return Card(
                          color: isSelected
                              ? (_isDark ? const Color(0xFF14382B) : const Color(0xFFEAF4EE))
                              : (_isDark ? const Color(0xFF1A2220) : Colors.white),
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
                                    tooltip: isPreviewing ? 'إيقاف المعاينة' : 'استماع للمؤذن قبل التنزيل',
                                    icon: Icon(
                                      isPreviewing ? Icons.stop_circle : Icons.play_circle_fill,
                                      color: isPreviewing ? Colors.redAccent : const Color(0xFF0B3B2E),
                                      size: 28,
                                    ),
                                    onPressed: () async {
                                      await _previewMuezzin(id);
                                      setS(() {});
                                    },
                                  ),
                            title: Text(name, style: TextStyle(color: _txt, fontWeight: FontWeight.w600, fontSize: 13.5)),
                            subtitle: Text(
                              isDefault
                                  ? 'تكبير مدمج • يعمل دون نت'
                                  : prog != null
                                      ? 'جاري التنزيل… ${(prog * 100).round()}%'
                                      : (kIsWeb
                                          ? 'معاينة فورية عبر المتصفح'
                                          : (isSaved ? 'محفوظ على الجهاز ✓' : 'اضغط ▶ للمعاينة أو ↓ للتنزيل')),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isSaved ? Colors.green.shade700 : _subTxt,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!isDefault && !kIsWeb) ...[
                                  if (prog != null)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 6),
                                      child: SizedBox(
                                        width: 30,
                                        height: 30,
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            CircularProgressIndicator(value: prog, strokeWidth: 2.5, color: const Color(0xFF0B3B2E)),
                                            Text('${(prog * 100).round()}', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: _txt)),
                                          ],
                                        ),
                                      ),
                                    )
                                  else if (isSaved)
                                    IconButton(
                                      tooltip: 'حذف من الجهاز',
                                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                      onPressed: () => _deleteMuezzin(m, setS),
                                    )
                                  else
                                    IconButton(
                                      tooltip: 'تنزيل للعمل دون إنترنت',
                                      icon: const Icon(Icons.download_for_offline_outlined, color: Color(0xFF0B3B2E), size: 22),
                                      onPressed: () async {
                                        final path = await _downloadMuezzinWithProgress(m, setS);
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                path.isNotEmpty
                                                    ? 'تم تنزيل صوت «$name» بنجاح ✓'
                                                    : 'تعذّر التنزيل حالياً، تأكد من اتصال الإنترنت',
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                ],
                                Icon(
                                  isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                                  color: isSelected ? const Color(0xFFD4AF37) : Colors.grey,
                                  size: 21,
                                ),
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
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0B3B2E),
                          foregroundColor: const Color(0xFFE5C158),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('تأكيد اختيار المؤذن', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _fmtTime(int h, int m) {
    final isPm = h >= 12;
    int hh = h % 12;
    if (hh == 0) hh = 12;
    return '$hh:${m.toString().padLeft(2, '0')} ${isPm ? "م" : "ص"}';
  }

  Future<void> _pickTime(int curH, int curM, void Function(int h, int m) onPicked) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: curH, minute: curM),
    );
    if (picked != null && mounted) {
      setState(() => onPicked(picked.hour, picked.minute));
    }
  }

  Future<void> _saveAndApplyAll() async {
    setState(() => _saving = true);
    try {
      await _storage.saveRemindersMuted(_mutedAll);
      await _storage.saveAdhanEnabled(_adhanEnabled);
      await _storage.saveAdhanDurationSec(_adhanDurationSec);
      await _storage.saveAdhanMuezzinId(_adhanMuezzinId);
      await _storage.saveAdhanPrayersMask(_adhanPrayersMask);
      await _storage.saveAdhanVolume(_adhanVolume);
      await _storage.saveAdhanVibrate(_adhanVibrate);
      await _storage.saveAdhanFadeIn(_adhanFadeIn);
      await _storage.savePreAdhan10Min(_preAdhan10Min);

      await _storage.saveWirdReminderEnabled(_wirdEnabled);
      await _storage.saveWirdReminderTime(_wirdHour, _wirdMinute);
      await _storage.saveWirdWeekdays(_wirdDays);

      await _storage.saveRemKahfEnabled(_kahfEn);
      await _storage.saveRemKahfTime(_kahfH, _kahfM);
      await _storage.saveRemMorningEnabled(_morningEn);
      await _storage.saveRemMorningTime(_morningH, _morningM);
      await _storage.saveRemEveningEnabled(_eveningEn);
      await _storage.saveRemEveningTime(_eveningH, _eveningM);
      await _storage.saveRemMulkEnabled(_mulkEn);
      await _storage.saveRemMulkTime(_mulkH, _mulkM);
      await _storage.saveRemFastMonThuEnabled(_fastMonThuEn);
      await _storage.saveRemFastTime(_fastH, _fastM);
      await _storage.saveRemFastWhiteEnabled(_fastWhiteEn);

      final times = _todayPrayerTimes();
      final mask = _adhanPrayersMask.padRight(5, '1');
      final prayerEntries = [
        ('الفجر', times.fajr, mask[0] == '1'),
        ('الظهر', times.dhuhr, mask[1] == '1'),
        ('العصر', times.asr, mask[2] == '1'),
        ('المغرب', times.maghrib, mask[3] == '1'),
        ('العشاء', times.isha, mask[4] == '1'),
      ];

      // 1. Adhan schedule
      String audioPath = '';
      if (!_mutedAll && _adhanEnabled && _adhanMuezzinId != 'default') {
        final m = kAdhanMuezzins.firstWhere((e) => e['id'] == _adhanMuezzinId, orElse: () => kAdhanMuezzins.first);
        audioPath = await _downloadMuezzinWithProgress(m);
      }
      await NativeBridgeService.instance.scheduleAdhanAlarms(
        enabled: !_mutedAll && _adhanEnabled,
        prayers: prayerEntries
            .map((e) => {'name': e.$1, 'hour': e.$2.hour, 'minute': e.$2.minute, 'enabled': e.$3})
            .toList(),
        durationSec: _adhanDurationSec,
        audioPath: audioPath,
        volume: _adhanVolume,
        vibrate: _adhanVibrate,
        fadeIn: _adhanFadeIn,
      );

      // 2. Wird reminder
      await NativeBridgeService.instance.scheduleWirdReminder(
        enabled: !_mutedAll && _wirdEnabled,
        hour: _wirdHour,
        minute: _wirdMinute,
        weekdays: _wirdDays,
        targetPage: _khatmahPage,
        title: 'وردك اليومي من مصحف العابد',
        body: 'حان موعد تلاوتك اليومية — اضغط للمتابعة من صفحة $_khatmahPage',
      );

      // 3. All additional daily/weekly/Hijri reminders
      final extraReminders = <Map<String, dynamic>>[];
      if (!_mutedAll) {
        if (_kahfEn) {
          extraReminders.add({
            'id': 9101,
            'title': 'جمعة مباركة — سورة الكهف',
            'body': 'لا تنسَ قراءة سورة الكهف والإكثار من الصلاة على النبي ﷺ',
            'hour': _kahfH,
            'minute': _kahfM,
            'weekday': 6, // Calendar.FRIDAY = 6
            'targetPage': 293,
            'shortcut': '',
          });
        }
        if (_morningEn) {
          extraReminders.add({
            'id': 9102,
            'title': 'أذكار الصباح — الزاد اليومي',
            'body': 'ابدأ يومك بذكر الله وحصن المسلم',
            'hour': _morningH,
            'minute': _morningM,
            'weekday': 0,
            'targetPage': 0,
            'shortcut': 'adhkar',
          });
        }
        if (_eveningEn) {
          extraReminders.add({
            'id': 9103,
            'title': 'أذكار المساء — الزاد اليومي',
            'body': 'حصّن مساءك بأذكار المساء المباركة',
            'hour': _eveningH,
            'minute': _eveningM,
            'weekday': 0,
            'targetPage': 0,
            'shortcut': 'adhkar',
          });
        }
        if (_mulkEn) {
          extraReminders.add({
            'id': 9104,
            'title': 'سورة الملك قبل النوم',
            'body': 'هي المانعة المنجية — اضغط للقراءة الآن (ص 562)',
            'hour': _mulkH,
            'minute': _mulkM,
            'weekday': 0,
            'targetPage': 562,
            'shortcut': '',
          });
        }
        if (_fastMonThuEn) {
          // Calendar.SUNDAY = 1 (reminds Sunday night for Monday), Calendar.WEDNESDAY = 4 (reminds Wednesday night for Thursday)
          extraReminders.add({
            'id': 9105,
            'title': 'تذكير صيام غدٍ الإثنين',
            'body': 'إن نويت صيام الإثنين غداً فاعقد النية وتذكّر السحور',
            'hour': _fastH,
            'minute': _fastM,
            'weekday': 1,
            'targetPage': 0,
            'shortcut': '',
          });
          extraReminders.add({
            'id': 9106,
            'title': 'تذكير صيام غدٍ الخميس',
            'body': 'إن نويت صيام الخميس غداً فاعقد النية وتذكّر السحور',
            'hour': _fastH,
            'minute': _fastM,
            'weekday': 4,
            'targetPage': 0,
            'shortcut': '',
          });
        }
        if (_fastWhiteEn) {
          // Find next upcoming nights of 12, 13, 14 Hijri within next 35 days (to fast 13, 14, 15)
          final now = DateTime.now();
          int whiteIdx = 0;
          for (int d = 0; d <= 35 && whiteIdx < 3; d++) {
            final dt = DateTime(now.year, now.month, now.day + d, _fastH, _fastM);
            if (!dt.isAfter(now)) continue;
            final hTomorrow = HijriCalendarService.fromGregorian(dt.add(const Duration(days: 1)), dayOffset: _hijriOffset);
            if (hTomorrow.day == 13 || hTomorrow.day == 14 || hTomorrow.day == 15) {
              extraReminders.add({
                'id': 9107 + whiteIdx,
                'title': 'تذكير صيام الأيام البيض (غداً ${hTomorrow.day} ${hTomorrow.monthName})',
                'body': 'إن نويت صيام غدٍ من الأيام البيض فاعقد النية وتذكّر السحور',
                'hour': _fastH,
                'minute': _fastM,
                'epochMs': dt.millisecondsSinceEpoch,
                'targetPage': 0,
                'shortcut': '',
              });
              whiteIdx++;
            }
          }
        }
        if (_preAdhan10Min && _adhanEnabled) {
          for (int i = 0; i < prayerEntries.length; i++) {
            if (!prayerEntries[i].$3) continue;
            final pre = prayerEntries[i].$2.subtract(const Duration(minutes: 10));
            extraReminders.add({
              'id': 9110 + i,
              'title': 'اقترب أذان ${prayerEntries[i].$1} (بعد 10 دقائق)',
              'body': 'وقت الاستعداد والوضوء لصلاة ${prayerEntries[i].$1}',
              'hour': pre.hour,
              'minute': pre.minute,
              'weekday': 0,
              'targetPage': 0,
              'shortcut': 'prayers',
            });
          }
        }
      }
      await NativeBridgeService.instance.scheduleDailyReminders(extraReminders);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_mutedAll ? 'تم كتم جميع التنبيهات مؤقتاً ✓' : 'تم حفظ وتفعيل التنبيهات بنجاح ✓'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _timeChip(String label, int h, int m, void Function(int, int) onSet) {
    return ActionChip(
      avatar: const Icon(Icons.access_time, size: 16, color: Color(0xFF0B3B2E)),
      label: Text('$label: ${_fmtTime(h, m)}', style: TextStyle(color: _txt, fontSize: 12, fontWeight: FontWeight.bold)),
      backgroundColor: _isDark ? const Color(0xFF22302B) : const Color(0xFFFAF6EB),
      side: const BorderSide(color: Color(0x55D4AF37)),
      onPressed: () => _pickTime(h, m, onSet),
    );
  }

  @override
  Widget build(BuildContext context) {
    const pNames = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
    const dayLabels = [(7, 'أحد'), (1, 'إثن'), (2, 'ثلا'), (3, 'أرب'), (4, 'خمي'), (5, 'جمع'), (6, 'سبت')];
    final mask = _adhanPrayersMask.padRight(5, '1');
    final activeM = kAdhanMuezzins.firstWhere((m) => m['id'] == _adhanMuezzinId, orElse: () => kAdhanMuezzins.first);
    final activeMId = activeM['id'] ?? 'default';
    final isMSaved = activeMId == 'default' || _downloadedMuezzins[activeMId] == true;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
          title: const Text('التنبيهات والتذكيرات', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E)))
            : SafeArea(
                top: false,
                bottom: true,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                  children: [
                    // Master Mute Card
                    Card(
                      color: _mutedAll ? const Color(0xFF4A2525) : _card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: _mutedAll ? Colors.redAccent : const Color(0x55D4AF37)),
                      ),
                      child: SwitchListTile(
                        activeColor: Colors.redAccent,
                        secondary: Icon(
                          _mutedAll ? Icons.notifications_off : Icons.notifications_active_outlined,
                          color: _mutedAll ? Colors.white : const Color(0xFFD4AF37),
                        ),
                        title: Text(
                          'كتم مؤقت لكل التنبيهات',
                          style: TextStyle(color: _mutedAll ? Colors.white : _txt, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        subtitle: Text(
                          _mutedAll
                              ? 'جميع التنبيهات متوقفة مؤقتاً مع حفظ إعداداتك'
                              : 'مفيد أثناء السفر أو الاجتماعات (تُعاد إعداداتك عند إلغائه)',
                          style: TextStyle(color: _mutedAll ? Colors.white70 : _subTxt, fontSize: 11.5),
                        ),
                        value: _mutedAll,
                        onChanged: (v) async {
                          setState(() => _mutedAll = v);
                          await _saveAndApplyAll();
                        },
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 1. Adhan Card
                    Card(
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
                              secondary: const Icon(Icons.mosque_outlined, color: Color(0xFFD4AF37)),
                              title: Text('تنبيهات الأذان والصلوات الخمس', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 14.5)),
                              subtitle: Text('مغلق افتراضياً • مع 16 مؤذناً وبداية هادئة تدريجية', style: TextStyle(color: _subTxt, fontSize: 11.5)),
                              value: _adhanEnabled,
                              onChanged: (v) => setState(() => _adhanEnabled = v),
                            ),
                            if (_adhanEnabled) ...[
                              const Divider(height: 14),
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
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0x66D4AF37)),
                                  color: _isDark ? const Color(0xFF15251F) : const Color(0xFFFAF6EB),
                                ),
                                child: Row(
                                  children: [
                                    if (activeMId != 'default')
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                        icon: Icon(
                                          _previewingId == activeMId ? Icons.stop_circle : Icons.play_circle_fill,
                                          color: _previewingId == activeMId ? Colors.redAccent : const Color(0xFF0B3B2E),
                                          size: 28,
                                        ),
                                        onPressed: () => _previewMuezzin(activeMId),
                                      ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(activeM['name'] ?? '', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13)),
                                          Text(
                                            activeMId == 'default'
                                                ? 'مدمج ✓'
                                                : (isMSaved ? 'محفوظ دون نت ✓' : 'معاينة وتنزيل سريع (~350 ك.ب)'),
                                            style: TextStyle(fontSize: 11, color: isMSaved ? Colors.green.shade700 : _subTxt),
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
                                      label: const Text('تغيير / معاينة', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                    ),
                                  ],
                                ),
                              ),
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
                                  _previewPlayer.setVolume(v);
                                },
                              ),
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
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: const [
                                  (5, '5 ثوانٍ'),
                                  (15, '15 ثانية'),
                                  (30, '30 ثانية'),
                                  (0, 'كاملاً'),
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
                              SwitchListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                activeColor: const Color(0xFFD4AF37),
                                title: Text('الاهتزاز مع الأذان', style: TextStyle(color: _txt, fontSize: 12.5)),
                                value: _adhanVibrate,
                                onChanged: (v) => setState(() => _adhanVibrate = v),
                              ),
                              SwitchListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                activeColor: const Color(0xFFD4AF37),
                                title: Text('تذكير لطيف قبل الأذان بـ 10 دقائق', style: TextStyle(color: _txt, fontSize: 12.5)),
                                subtitle: Text('للاستعداد والوضوء قبل دخول الوقت', style: TextStyle(color: _subTxt, fontSize: 11)),
                                value: _preAdhan10Min,
                                onChanged: (v) => setState(() => _preAdhan10Min = v),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 2. Wird Reminder Card
                    Card(
                      color: _card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: Color(0x33D4AF37)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              activeColor: const Color(0xFFD4AF37),
                              secondary: const Icon(Icons.menu_book_outlined, color: Color(0xFFD4AF37)),
                              title: Text('تذكير الورد اليومي من القرآن', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 14)),
                              subtitle: Text('يفتح مباشرة على صفحة ختمتك (ص $_khatmahPage)', style: TextStyle(color: _subTxt, fontSize: 11.5)),
                              value: _wirdEnabled,
                              onChanged: (v) => setState(() => _wirdEnabled = v),
                            ),
                            if (_wirdEnabled) ...[
                              _timeChip('وقت الورد', _wirdHour, _wirdMinute, (h, m) {
                                _wirdHour = h;
                                _wirdMinute = m;
                              }),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 5,
                                runSpacing: 4,
                                children: dayLabels.map((d) {
                                  final sel = _wirdDays.contains(d.$1);
                                  return FilterChip(
                                    label: Text(d.$2, style: const TextStyle(fontSize: 11)),
                                    selected: sel,
                                    selectedColor: const Color(0xFF0B3B2E),
                                    labelStyle: TextStyle(color: sel ? const Color(0xFFE5C158) : _txt),
                                    onSelected: (v) {
                                      setState(() {
                                        if (v) {
                                          if (!_wirdDays.contains(d.$1)) _wirdDays.add(d.$1);
                                        } else if (_wirdDays.length > 1) {
                                          _wirdDays.remove(d.$1);
                                        }
                                      });
                                    },
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 3. Friday Kahf + Adhkar + Night Mulk Card
                    Card(
                      color: _card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: Color(0x33D4AF37)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              activeColor: const Color(0xFFD4AF37),
                              secondary: const Icon(Icons.auto_stories_outlined, color: Color(0xFFD4AF37)),
                              title: Text('تذكير يوم الجمعة (سورة الكهف)', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13.5)),
                              subtitle: Text('يفتح سورة الكهف مباشرة مع التذكير بالصلاة على النبي ﷺ', style: TextStyle(color: _subTxt, fontSize: 11)),
                              value: _kahfEn,
                              onChanged: (v) => setState(() => _kahfEn = v),
                            ),
                            if (_kahfEn)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _timeChip('صباح الجمعة', _kahfH, _kahfM, (h, m) {
                                  _kahfH = h;
                                  _kahfM = m;
                                }),
                              ),
                            const Divider(height: 10),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              activeColor: const Color(0xFFD4AF37),
                              secondary: const Icon(Icons.wb_sunny_outlined, color: Color(0xFFD4AF37)),
                              title: Text('تذكير أذكار الصباح', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13.5)),
                              value: _morningEn,
                              onChanged: (v) => setState(() => _morningEn = v),
                            ),
                            if (_morningEn)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _timeChip('الصباح', _morningH, _morningM, (h, m) {
                                  _morningH = h;
                                  _morningM = m;
                                }),
                              ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              activeColor: const Color(0xFFD4AF37),
                              secondary: const Icon(Icons.wb_twilight, color: Color(0xFFD4AF37)),
                              title: Text('تذكير أذكار المساء', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13.5)),
                              value: _eveningEn,
                              onChanged: (v) => setState(() => _eveningEn = v),
                            ),
                            if (_eveningEn)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _timeChip('المساء', _eveningH, _eveningM, (h, m) {
                                  _eveningH = h;
                                  _eveningM = m;
                                }),
                              ),
                            const Divider(height: 10),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              activeColor: const Color(0xFFD4AF37),
                              secondary: const Icon(Icons.nights_stay_outlined, color: Color(0xFFD4AF37)),
                              title: Text('تذكير سورة الملك قبل النوم', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13.5)),
                              subtitle: Text('يفتح سورة الملك مباشرة (ص 562)', style: TextStyle(color: _subTxt, fontSize: 11)),
                              value: _mulkEn,
                              onChanged: (v) => setState(() => _mulkEn = v),
                            ),
                            if (_mulkEn)
                              _timeChip('قبل النوم', _mulkH, _mulkM, (h, m) {
                                _mulkH = h;
                                _mulkM = m;
                              }),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 4. Voluntary Fasting Card (Mon/Thu + White Days)
                    Card(
                      color: _card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: Color(0x33D4AF37)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              activeColor: const Color(0xFFD4AF37),
                              secondary: const Icon(Icons.dark_mode_outlined, color: Color(0xFFD4AF37)),
                              title: Text('تذكير صيام الإثنين والخميس', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13.5)),
                              subtitle: Text('يذكّرك مساء الأحد ومساء الأربعاء قبل النوم للنية والسحور', style: TextStyle(color: _subTxt, fontSize: 11)),
                              value: _fastMonThuEn,
                              onChanged: (v) => setState(() => _fastMonThuEn = v),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              activeColor: const Color(0xFFD4AF37),
                              secondary: const Icon(Icons.brightness_3_outlined, color: Color(0xFFD4AF37)),
                              title: Text('تذكير صيام الأيام البيض (13 و14 و15 هجرياً)', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13.5)),
                              subtitle: Text('يذكّرك في المساء الذي يسبق كل يوم من الأيام البيض', style: TextStyle(color: _subTxt, fontSize: 11)),
                              value: _fastWhiteEn,
                              onChanged: (v) => setState(() => _fastWhiteEn = v),
                            ),
                            if (_fastMonThuEn || _fastWhiteEn)
                              _timeChip('وقت التذكير المسائي', _fastH, _fastM, (h, m) {
                                _fastH = h;
                                _fastM = m;
                              }),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ===== المنبّهات المخصّصة باسم من اختيار القارئ (إيقاف + غفوة 10 د) =====
                    Card(
                      color: _card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: Color(0x55D4AF37)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.alarm_add, color: Color(0xFFD4AF37), size: 22),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'منبّهاتك المخصّصة (مع إيقاف وغفوة 10 د)',
                                    style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () async {
                                    final ctrl = TextEditingController();
                                    TimeOfDay picked = const TimeOfDay(hour: 6, minute: 0);
                                    final ok = await showDialog<bool>(
                                      context: context,
                                      builder: (dCtx) => StatefulBuilder(
                                        builder: (dCtx, setD) => Directionality(
                                          textDirection: TextDirection.rtl,
                                          child: AlertDialog(
                                            backgroundColor: const Color(0xFF0E2F25),
                                            title: const Text('إضافة منبّه مخصّص', style: TextStyle(color: Color(0xFFE5C158), fontSize: 16)),
                                            content: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                TextField(
                                                  controller: ctrl,
                                                  style: const TextStyle(color: Colors.white),
                                                  decoration: const InputDecoration(
                                                    labelText: 'اسم المنبّه (مثال: قيام الليل، مراجعة)',
                                                    labelStyle: TextStyle(color: Colors.white70, fontSize: 12.5),
                                                  ),
                                                ),
                                                const SizedBox(height: 12),
                                                OutlinedButton.icon(
                                                  style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFE5C158)),
                                                  onPressed: () async {
                                                    final t = await showTimePicker(context: dCtx, initialTime: picked);
                                                    if (t != null) setD(() => picked = t);
                                                  },
                                                  icon: const Icon(Icons.access_time, size: 18),
                                                  label: Text('الوقت: ${picked.hour.toString().padLeft(2, "0")}:${picked.minute.toString().padLeft(2, "0")}'),
                                                ),
                                              ],
                                            ),
                                            actions: [
                                              TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('إلغاء', style: TextStyle(color: Colors.white70))),
                                              ElevatedButton(
                                                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFD4AF37), foregroundColor: const Color(0xFF07261E)),
                                                onPressed: () => Navigator.pop(dCtx, true),
                                                child: const Text('إضافة', style: TextStyle(fontWeight: FontWeight.bold)),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                    if (ok == true) {
                                      final lbl = ctrl.text.trim().isEmpty ? 'منبّه مخصّص' : ctrl.text.trim();
                                      setState(() {
                                        _customAlarms.add({'label': lbl, 'hour': picked.hour, 'minute': picked.minute, 'enabled': true});
                                      });
                                      await _storage.saveCustomAlarms(_customAlarms);
                                      await NativeBridgeService.instance.scheduleCustomAlarms(_customAlarms);
                                    }
                                    ctrl.dispose();
                                  },
                                  icon: const Icon(Icons.add, size: 18, color: Color(0xFFD4AF37)),
                                  label: const Text('إضافة', style: TextStyle(color: Color(0xFFD4AF37), fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                            if (_customAlarms.isEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  'أضف منبّهاً باسم من اختيارك (مثال: مراجعة سورة البقرة، الضحى، قيام الليل) مع أزرار إيقاف وغفوة.',
                                  style: TextStyle(color: _subTxt, fontSize: 12),
                                ),
                              )
                            else
                              for (int i = 0; i < _customAlarms.length; i++)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text('${_customAlarms[i]["label"]}', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13.5)),
                                  subtitle: Text(
                                    '${(_customAlarms[i]["hour"] as int).toString().padLeft(2, "0")}:${(_customAlarms[i]["minute"] as int).toString().padLeft(2, "0")} يومياً • إيقاف / غفوة 10 د',
                                    style: TextStyle(color: _subTxt, fontSize: 11.5),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Switch(
                                        activeColor: const Color(0xFFD4AF37),
                                        value: (_customAlarms[i]['enabled'] as bool?) ?? true,
                                        onChanged: (v) async {
                                          setState(() => _customAlarms[i]['enabled'] = v);
                                          await _storage.saveCustomAlarms(_customAlarms);
                                          await NativeBridgeService.instance.scheduleCustomAlarms(_customAlarms);
                                        },
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                        onPressed: () async {
                                          setState(() => _customAlarms.removeAt(i));
                                          await _storage.saveCustomAlarms(_customAlarms);
                                          await NativeBridgeService.instance.scheduleCustomAlarms(_customAlarms);
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0B3B2E),
                          foregroundColor: const Color(0xFFE5C158),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: _saving ? null : _saveAndApplyAll,
                        icon: _saving
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFE5C158)))
                            : const Icon(Icons.check_circle_outline),
                        label: Text(_saving ? 'جاري حفظ التنبيهات…' : 'حفظ وتطبيق جميع التنبيهات', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
