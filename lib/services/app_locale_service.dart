import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// خدمة لغة التطبيق (العربية افتراضياً + الإنجليزية) مع حفظ تلقائي وتغيير فوري للواجهة
class AppLocaleService {
  AppLocaleService._();
  static final AppLocaleService instance = AppLocaleService._();

  static const String _kAppLangKey = 'app_lang_v1';

  final ValueNotifier<String> langNotifier = ValueNotifier<String>('ar');

  String get lang => langNotifier.value;
  bool get isEnglish => langNotifier.value == 'en';
  bool get isArabic => langNotifier.value != 'en';
  Locale get locale => Locale(isEnglish ? 'en' : 'ar');
  TextDirection get textDirection => isEnglish ? TextDirection.ltr : TextDirection.rtl;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_kAppLangKey) ?? 'ar';
      langNotifier.value = (saved == 'en') ? 'en' : 'ar';
    } catch (_) {}
  }

  Future<void> setLanguage(String code) async {
    final normalized = (code == 'en') ? 'en' : 'ar';
    langNotifier.value = normalized;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kAppLangKey, normalized);
    } catch (_) {}
  }

  /// ترجمة سريعة بين العربية والإنجليزية
  String t(String ar, String en) => isEnglish ? en : ar;
}
