import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class BookmarkItem {
  final String id;
  final int page;
  final String category; // ختمة، حفظ، مراجعة، ملاحظة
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
  static const _kTheme = 'reading_theme'; // day, night, sepia
  static const _kBookmarks = 'bookmarks_list';

  Future<int> getLastPage() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_kLastPage) ?? 1;
  }

  Future<void> saveLastPage(int page) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kLastPage, page);
  }

  Future<String> getReadingTheme() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kTheme) ?? 'day';
  }

  Future<void> saveReadingTheme(String mode) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kTheme, mode);
  }

  Future<List<BookmarkItem>> getBookmarks() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kBookmarks);
    if (raw == null) return [];
    final list = json.decode(raw) as List;
    return list.map((e) => BookmarkItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> saveBookmarks(List<BookmarkItem> items) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kBookmarks, json.encode(items.map((e) => e.toJson()).toList()));
  }
}
