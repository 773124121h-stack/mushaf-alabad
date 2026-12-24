import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class AyahItem {
  final int surah;
  final int ayah;
  final int page;
  final String text;
  final String clean;
  final String muyassar;

  AyahItem({
    required this.surah,
    required this.ayah,
    required this.page,
    required this.text,
    required this.clean,
    required this.muyassar,
  });
}

class TafsirEdition {
  final String id;
  final String name;
  final bool builtIn;
  const TafsirEdition(this.id, this.name, {this.builtIn = false});
}

const List<TafsirEdition> kTafsirEditions = [
  TafsirEdition('ar.muyassar', 'التفسير الميسر (مدمج)', builtIn: true),
  TafsirEdition('ar.jalalayn', 'تفسير الجلالين'),
  TafsirEdition('ar.waseet', 'التفسير الوسيط لطنطاوي'),
  TafsirEdition('ar.baghawi', 'تفسير البغوي'),
  TafsirEdition('ar.qurtubi', 'تفسير القرطبي'),
  TafsirEdition('ar.miqbas', 'تنوير المقباس (ابن عباس)'),
];

class QuranDataService {
  static final QuranDataService instance = QuranDataService._();
  QuranDataService._();

  final Map<int, List<AyahItem>> _pages = {};
  final List<AyahItem> _allAyahs = [];
  bool _loaded = false;

  static final RegExp _diacritics = RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]');

  static String normalizeArabic(String input) {
    return input
        .replaceAll(_diacritics, '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ٱ', 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .trim();
  }

  Future<void> init() async {
    if (_loaded) return;
    try {
      final raw = await rootBundle.loadString('assets/data/quran_data.json');
      final Map<String, dynamic> decoded = json.decode(raw);
      decoded.forEach((pKey, list) {
        final p = int.tryParse(pKey) ?? 1;
        final items = <AyahItem>[];
        for (final row in (list as List)) {
          final item = AyahItem(
            surah: row['s'] as int,
            ayah: row['a'] as int,
            page: p,
            text: row['t'] as String,
            clean: row['c'] as String,
            muyassar: row['m'] as String,
          );
          items.add(item);
          _allAyahs.add(item);
        }
        _pages[p] = items;
      });
      _loaded = true;
    } catch (_) {
      _loaded = true;
    }
  }

  List<AyahItem> getPageAyahs(int page) => _pages[page] ?? const [];
  List<AyahItem> get allAyahs => _allAyahs;

  List<AyahItem> search(String query, {int limit = 80}) {
    final q = normalizeArabic(query);
    if (q.length < 2) return const [];
    final results = <AyahItem>[];
    for (final item in _allAyahs) {
      if (item.clean.contains(q)) {
        results.add(item);
        if (results.length >= limit) break;
      }
    }
    return results;
  }

  Future<Map<String, String>> loadExtraTafsirForPage(int page, String editionId) async {
    if (editionId == 'ar.muyassar') {
      final map = <String, String>{};
      for (final a in getPageAyahs(page)) {
        map['${a.surah}:${a.ayah}'] = a.muyassar;
      }
      return map;
    }
    final dir = await getApplicationDocumentsDirectory();
    final cacheDir = Directory('${dir.path}/tafsir/$editionId');
    if (!await cacheDir.exists()) await cacheDir.create(recursive: true);
    final file = File('${cacheDir.path}/page_$page.json');
    if (await file.exists()) {
      final decoded = json.decode(await file.readAsString()) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    }
    final resp = await http
        .get(Uri.parse('https://api.alquran.cloud/v1/page/$page/$editionId'))
        .timeout(const Duration(seconds: 20));
    if (resp.statusCode != 200) {
      throw Exception('تعذر تحميل التفسير، تحقق من الإنترنت');
    }
    final data = json.decode(resp.body)['data']['ayahs'] as List;
    final map = <String, String>{};
    for (final a in data) {
      final s = a['surah']['number'];
      final n = a['numberInSurah'];
      map['$s:$n'] = a['text'].toString();
    }
    await file.writeAsString(json.encode(map));
    return map;
  }
}
