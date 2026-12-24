import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class BookmarkItem {
  final String id;
  final int page;
  final String category;
  final String note;
  final int createdAt;

  BookmarkItem({
    required this.id,
    required this.page,
    required this.category,
    required this.note,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'page': page,
        'category': category,
        'note': note,
        'createdAt': createdAt,
      };

  factory BookmarkItem.fromJson(Map<String, dynamic> j) => BookmarkItem(
        id: j['id'] as String,
        page: j['page'] as int,
        category: j['category'] as String,
        note: (j['note'] ?? '') as String,
        createdAt: (j['createdAt'] ?? 0) as int,
      );
}

class StorageService {
  static const _kLastPage = 'last_page';
  static const _kTheme = 'reading_theme';
  static const _kBookmarks = 'bookmarks_list';
  static const _kHideBorder = 'hide_border_frame';
  static const _kBrightness = 'screen_dimmer';
  static const _kScrollMode = 'scroll_mode'; // horizontal, vertical_page, vertical_continuous
  static const _kShowRibbon = 'show_side_ribbon';
  static const _kReciterId = 'selected_reciter_id';
  static const _kStreamOnline = 'audio_stream_online';
  static const _kTafsirId = 'selected_tafsir_id';
  static const _kUsePlainEdition = 'use_rasm_edition_v2';

  Future<int> getLastPage() async => (await SharedPreferences.getInstance()).getInt(_kLastPage) ?? 1;
  Future<void> saveLastPage(int page) async => (await SharedPreferences.getInstance()).setInt(_kLastPage, page);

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
}
