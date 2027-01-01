import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// جسر موحد لقنوات أندرويد الأصلية (بدون أي مكتبات خارجية إضافية)
class NativeBridgeService {
  static final NativeBridgeService instance = NativeBridgeService._();
  NativeBridgeService._() {
    _nativeChannel.setMethodCallHandler(_handleNativeCall);
  }

  static const MethodChannel _orientationChannel =
      MethodChannel('com.alabad.mushaf/orientation');
  static const MethodChannel _nativeChannel =
      MethodChannel('com.alabad.mushaf/native');

  final StreamController<String> _volumeKeyCtrl = StreamController<String>.broadcast();
  final StreamController<double> _compassCtrl = StreamController<double>.broadcast();
  final StreamController<int> _openPageCtrl = StreamController<int>.broadcast();
  final StreamController<String> _compassAccuracyCtrl = StreamController<String>.broadcast();
  final StreamController<String> _shortcutCtrl = StreamController<String>.broadcast();
  final StreamController<String> _bgAudioActionCtrl = StreamController<String>.broadcast();

  Stream<String> get volumeKeyStream => _volumeKeyCtrl.stream;
  Stream<double> get compassHeadingStream => _compassCtrl.stream;
  Stream<int> get openPageStream => _openPageCtrl.stream;
  Stream<String> get compassAccuracyStream => _compassAccuracyCtrl.stream;
  Stream<String> get shortcutStream => _shortcutCtrl.stream;
  Stream<String> get bgAudioActionStream => _bgAudioActionCtrl.stream;

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onVolumeKey':
        final dir = call.arguments as String?;
        if (dir != null) _volumeKeyCtrl.add(dir);
        return true;
      case 'onCompassHeading':
        final h = (call.arguments as num?)?.toDouble();
        if (h != null) _compassCtrl.add(h);
        return true;
      case 'onOpenWirdPage':
        final p = (call.arguments as num?)?.toInt();
        if (p != null && p >= 1 && p <= 604) _openPageCtrl.add(p);
        return true;
      case 'onCompassAccuracy':
        final acc = call.arguments as String?;
        if (acc != null) _compassAccuracyCtrl.add(acc);
        return true;
      case 'onOpenShortcut':
        final sc = call.arguments as String?;
        if (sc != null) _shortcutCtrl.add(sc);
        return true;
      case 'onBgAudioAction':
        final act = call.arguments as String?;
        if (act != null) _bgAudioActionCtrl.add(act);
        return true;
      default:
        return null;
    }
  }

  Future<void> setSensorAutoRotate(bool enabled) async {
    if (kIsWeb) return;
    try {
      await _orientationChannel.invokeMethod('setSensorAutoRotate', {'enabled': enabled});
    } catch (_) {}
  }

  Future<void> setVolumeKeysEnabled(bool enabled) async {
    if (kIsWeb) return;
    try {
      await _nativeChannel.invokeMethod('setVolumeKeysEnabled', {'enabled': enabled});
    } catch (_) {}
  }

  /// إعلام أندرويد بحالة تشغيل التلاوة: عند true تعود أزرار الصوت لرفع/خفض الصوت تلقائياً
  Future<void> setAudioPlaying(bool playing) async {
    if (kIsWeb) return;
    try {
      await _nativeChannel.invokeMethod('setAudioPlaying', {'playing': playing});
    } catch (_) {}
  }

  Future<bool> startCompass() async {
    if (kIsWeb) return false;
    try {
      final ok = await _nativeChannel.invokeMethod<bool>('startCompass');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopCompass() async {
    if (kIsWeb) return;
    try {
      await _nativeChannel.invokeMethod('stopCompass');
    } catch (_) {}
  }

  /// يطلب إذن الموقع لحظة النقر فقط ويعيد الإحداثيات أو null
  Future<(double lat, double lng)?> getCurrentLocation() async {
    if (kIsWeb) return null;
    try {
      final res = await _nativeChannel.invokeMethod<Map<dynamic, dynamic>>('getCurrentLocation');
      if (res == null) return null;
      final lat = (res['lat'] as num?)?.toDouble();
      final lng = (res['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;
      return (lat, lng);
    } catch (_) {
      return null;
    }
  }

  Future<int?> consumeLaunchWirdPage() async {
    if (kIsWeb) return null;
    try {
      final p = await _nativeChannel.invokeMethod<int>('consumeLaunchWirdPage');
      return (p != null && p >= 1 && p <= 604) ? p : null;
    } catch (_) {
      return null;
    }
  }

  /// جدولة إشعار الورد اليومي المحلي (مع طلب إذن الإشعارات عند التفعيل فقط)
  Future<bool> scheduleWirdReminder({
    required bool enabled,
    required int hour,
    required int minute,
    required List<int> weekdays,
    required int targetPage,
    required String title,
    required String body,
  }) async {
    if (kIsWeb) return false;
    try {
      final ok = await _nativeChannel.invokeMethod<bool>('scheduleWirdReminder', {
        'enabled': enabled,
        'hour': hour,
        'minute': minute,
        'weekdays': weekdays,
        'targetPage': targetPage,
        'title': title,
        'body': body,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// تحديث إعدادات وبيانات ودجت الشاشة الرئيسية وشاشة القفل فوراً
  Future<bool> updateWidgetData({
    required bool showAyah,
    required bool showDate,
    bool showClock = true,
    bool showRamadanCountdown = false,
    int hijriMonth = 0,
    required bool showPrayers,
    required int intervalHours,
    required String widgetTheme, // auto, transparent_dark, transparent_light, emerald
    required String hijriDate,
    required String gregorianDate,
    required String nextPrayerName,
    required String nextPrayerTime,
    required String prayersSummary,
    required String cityName,
    required List<String> ayahTexts,
    required List<String> ayahRefs,
    List<Map<String, dynamic>>? prayerSchedule,
    bool forceNextAyah = false,
  }) async {
    if (kIsWeb) return false;
    try {
      final ok = await _nativeChannel.invokeMethod<bool>('updateWidgetData', {
        'showAyah': showAyah,
        'showDate': showDate,
        'showClock': showClock,
        'showRamadanCountdown': showRamadanCountdown,
        'hijriMonth': hijriMonth,
        'showPrayers': showPrayers,
        'intervalHours': intervalHours,
        'widgetTheme': widgetTheme,
        'hijriDate': hijriDate,
        'gregorianDate': gregorianDate,
        'nextPrayerName': nextPrayerName,
        'nextPrayerTime': nextPrayerTime,
        'prayersSummary': prayersSummary,
        'cityName': cityName,
        'ayahTexts': ayahTexts,
        'ayahRefs': ayahRefs,
        if (prayerSchedule != null) 'prayerSchedule': jsonEncode(prayerSchedule),
        'forceNextAyah': forceNextAyah,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setCompassLocation(double lat, double lng) async {
    if (kIsWeb) return;
    try {
      await _nativeChannel.invokeMethod('setCompassLocation', {'lat': lat, 'lng': lng});
    } catch (_) {}
  }

  Future<String?> consumeLaunchShortcut() async {
    if (kIsWeb) return null;
    try {
      return await _nativeChannel.invokeMethod<String>('consumeLaunchShortcut');
    } catch (_) {
      return null;
    }
  }

  Future<bool> scheduleAdhanAlarms({
    required bool enabled,
    required List<Map<String, dynamic>> prayers,
    required int durationSec,
    required String audioPath,
    double volume = 0.85,
    bool vibrate = true,
    bool fadeIn = false,
  }) async {
    if (kIsWeb) return false;
    try {
      final ok = await _nativeChannel.invokeMethod<bool>('scheduleAdhanAlarms', {
        'enabled': enabled,
        'prayers': prayers,
        'durationSec': durationSec,
        'audioPath': audioPath,
        'volume': volume.clamp(0.0, 1.0),
        'vibrate': vibrate,
        'fadeIn': fadeIn,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopAdhanNow() async {
    if (kIsWeb) return;
    try {
      await _nativeChannel.invokeMethod('stopAdhanNow');
    } catch (_) {}
  }

  Future<void> setBackgroundAudioNotification({
    required bool show,
    required String title,
    required String subtitle,
    bool isPlaying = true,
  }) async {
    if (kIsWeb) return;
    try {
      await _nativeChannel.invokeMethod('setBackgroundAudioNotification', {
        'show': show,
        'title': title,
        'subtitle': subtitle,
        'isPlaying': isPlaying,
      });
    } catch (_) {}
  }

  Future<void> setAutoBrightnessEnabled(bool enabled) async {
    if (kIsWeb) return;
    try {
      await _nativeChannel.invokeMethod('setAutoBrightnessEnabled', {'enabled': enabled});
    } catch (_) {}
  }

  Future<bool> scheduleDailyReminders(List<Map<String, dynamic>> reminders) async {
    if (kIsWeb) return false;
    try {
      final ok = await _nativeChannel.invokeMethod<bool>('scheduleDailyReminders', {
        'reminders': reminders,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> scheduleCustomAlarms(List<Map<String, dynamic>> alarms) async {
    if (kIsWeb) return false;
    try {
      final ok = await _nativeChannel.invokeMethod<bool>('scheduleCustomAlarms', {
        'alarmsJson': jsonEncode(alarms),
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}
