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

class AyahBox {
  final int surah;
  final int ayah;
  final List<Rect> rects; // normalized 0..1

  AyahBox({required this.surah, required this.ayah, required this.rects});
}

class TafsirEdition {
  final String id;
  final String name;
  final bool builtIn;
  const TafsirEdition(this.id, this.name, {this.builtIn = false});
}

const List<TafsirEdition> kTafsirEditions = [
  TafsirEdition('ar.muyassar', 'التفسير الميسر (مدمج دون إنترنت)', builtIn: true),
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
  final Map<int, List<AyahBox>> _coords = {};
  final Map<int, List<AyahBox>> _coordsRasm = {};
  final Map<int, Rect> _pageBoxes = {};
  final Map<int, Rect> _pageOuterBoxes = {};
  final Map<int, Rect> _pageBoxesRasm = {};
  final Map<int, Rect> _pageOuterBoxesRasm = {};
  final List<AyahItem> _allAyahs = [];
  bool _loaded = false;

  static final RegExp _diacritics = RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]');

  static String stripDiacritics(String input) => input.replaceAll(_diacritics, '').trim();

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
    } catch (_) {}

    try {
      final rawC = await rootBundle.loadString('assets/data/ayah_coords.json');
      final Map<String, dynamic> decC = json.decode(rawC);
      decC.forEach((pKey, list) {
        final p = int.tryParse(pKey) ?? 1;
        final boxes = <AyahBox>[];
        for (final row in (list as List)) {
          final rects = <Rect>[];
          for (final r in (row['r'] as List)) {
            rects.add(Rect.fromLTWH(
              (r[0] as num).toDouble(),
              (r[1] as num).toDouble(),
              (r[2] as num).toDouble(),
              (r[3] as num).toDouble(),
            ));
          }
          boxes.add(AyahBox(surah: row['s'] as int, ayah: row['a'] as int, rects: rects));
        }
        _coords[p] = boxes;
      });
    } catch (_) {}

    try {
      final rawB = await rootBundle.loadString('assets/data/page_boxes.json');
      final Map<String, dynamic> decB = json.decode(rawB);
      decB.forEach((pKey, arr) {
        final p = int.tryParse(pKey) ?? 1;
        final l = (arr as List);
        if (l.length >= 4) {
          _pageBoxes[p] = Rect.fromLTRB(
            (l[0] as num).toDouble(),
            (l[1] as num).toDouble(),
            (l[2] as num).toDouble(),
            (l[3] as num).toDouble(),
          );
        }
        if (l.length >= 8) {
          _pageOuterBoxes[p] = Rect.fromLTRB(
            (l[4] as num).toDouble(),
            (l[5] as num).toDouble(),
            (l[6] as num).toDouble(),
            (l[7] as num).toDouble(),
          );
        }
      });
    } catch (_) {}

    try {
      final rawCR = await rootBundle.loadString('assets/data/ayah_coords_rasm.json');
      final Map<String, dynamic> decCR = json.decode(rawCR);
      decCR.forEach((pKey, list) {
        final p = int.tryParse(pKey) ?? 1;
        final boxes = <AyahBox>[];
        for (final row in (list as List)) {
          final rects = <Rect>[];
          for (final r in (row['r'] as List)) {
            rects.add(Rect.fromLTWH(
              (r[0] as num).toDouble(),
              (r[1] as num).toDouble(),
              (r[2] as num).toDouble(),
              (r[3] as num).toDouble(),
            ));
          }
          boxes.add(AyahBox(surah: row['s'] as int, ayah: row['a'] as int, rects: rects));
        }
        _coordsRasm[p] = boxes;
      });
    } catch (_) {}

    try {
      final rawBR = await rootBundle.loadString('assets/data/page_boxes_rasm.json');
      final Map<String, dynamic> decBR = json.decode(rawBR);
      decBR.forEach((pKey, arr) {
        final p = int.tryParse(pKey) ?? 1;
        final l = (arr as List);
        if (l.length >= 4) {
          _pageBoxesRasm[p] = Rect.fromLTRB(
            (l[0] as num).toDouble(),
            (l[1] as num).toDouble(),
            (l[2] as num).toDouble(),
            (l[3] as num).toDouble(),
          );
        }
        if (l.length >= 8) {
          _pageOuterBoxesRasm[p] = Rect.fromLTRB(
            (l[4] as num).toDouble(),
            (l[5] as num).toDouble(),
            (l[6] as num).toDouble(),
            (l[7] as num).toDouble(),
          );
        }
      });
    } catch (_) {}

    _loaded = true;
  }

  List<AyahItem> getPageAyahs(int page) => _pages[page] ?? const [];
  List<AyahBox> getPageBoxes(int page, {bool useRasm = false}) =>
      (useRasm && _coordsRasm.containsKey(page)) ? _coordsRasm[page]! : (_coords[page] ?? const []);
  Rect getPageInnerBox(int page, {bool useRasm = false}) =>
      (useRasm && _pageBoxesRasm.containsKey(page))
          ? _pageBoxesRasm[page]!
          : (_pageBoxes[page] ?? const Rect.fromLTRB(0.180, 0.132, 0.830, 0.870));
  Rect getPageOuterBox(int page, {bool useRasm = false}) {
    final o = (useRasm && _pageOuterBoxesRasm.containsKey(page))
        ? _pageOuterBoxesRasm[page]
        : _pageOuterBoxes[page];
    if (o != null) return o;
    final i = getPageInnerBox(page, useRasm: useRasm);
    return Rect.fromLTRB(
      (i.left - 0.050).clamp(0.0, 0.4),
      (i.top - 0.038).clamp(0.0, 0.4),
      (i.right + 0.050).clamp(0.6, 1.0),
      (i.bottom + 0.038).clamp(0.6, 1.0),
    );
  }
  List<AyahItem> get allAyahs => _allAyahs;

  AyahItem? findAyah(int page, int surah, int ayah) {
    for (final a in getPageAyahs(page)) {
      if (a.surah == surah && a.ayah == ayah) return a;
    }
    return null;
  }

  static String normalizeVoiceQuery(String input) {
    return normalizeArabic(input)
        .replaceAll('الرحمان', 'الرحمن')
        .replaceAll('السماوات', 'السموت')
        .replaceAll('الصلاه', 'الصلوه')
        .replaceAll('الزكاه', 'الزكوه')
        .replaceAll('الحياه', 'الحيوه')
        .replaceAll('هاؤلاء', 'هؤلاء')
        .replaceAll('هؤلاء', 'هؤلاء')
        .replaceAll('لاكن', 'لكن')
        .replaceAll('ذالك', 'ذلك')
        .replaceAll('هاذا', 'هذا')
        .replaceAll('هاذه', 'هذه')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  List<AyahItem> search(String query, {int limit = 80}) {
    final q = normalizeVoiceQuery(query);
    if (q.length < 2) return const [];
    final exact = <AyahItem>[];
    for (final item in _allAyahs) {
      if (item.clean.contains(q)) {
        exact.add(item);
        if (exact.length >= limit) return exact;
      }
    }
    if (exact.isNotEmpty) return exact;

    // Fallback for voice recognition: match ayahs containing most spoken words
    final words = q.split(' ').where((w) => w.length >= 2).toList();
    if (words.length < 2) return exact;
    final scored = <MapEntry<int, AyahItem>>[];
    final minMatch = words.length == 2 ? 2 : (words.length * 0.65).ceil();
    for (final item in _allAyahs) {
      int hits = 0;
      for (final w in words) {
        if (item.clean.contains(w)) hits++;
      }
      if (hits >= minMatch) {
        scored.add(MapEntry(hits, item));
      }
    }
    scored.sort((a, b) => b.key.compareTo(a.key));
    return scored.take(limit).map((e) => e.value).toList();
  }

  Future<File> _fullTafsirFile(String editionId) async {
    final dir = await getApplicationDocumentsDirectory();
    final d = Directory('${dir.path}/tafsir_full');
    if (!await d.exists()) await d.create(recursive: true);
    return File('${d.path}/$editionId.json');
  }

  Future<bool> isFullTafsirDownloaded(String editionId) async {
    if (editionId == 'ar.muyassar') return true;
    final f = await _fullTafsirFile(editionId);
    return f.exists();
  }

  Future<void> downloadFullTafsir(String editionId) async {
    if (editionId == 'ar.muyassar') return;
    final resp = await http
        .get(Uri.parse('https://api.alquran.cloud/v1/quran/$editionId'))
        .timeout(const Duration(seconds: 60));
    if (resp.statusCode != 200) throw Exception('تعذر تحميل التفسير');
    final surahs = json.decode(resp.body)['data']['surahs'] as List;
    final map = <String, String>{};
    for (final s in surahs) {
      final sNum = s['number'];
      for (final a in (s['ayahs'] as List)) {
        map['$sNum:${a['numberInSurah']}'] = a['text'].toString();
      }
    }
    final f = await _fullTafsirFile(editionId);
    await f.writeAsString(json.encode(map));
  }

  Future<void> deleteFullTafsir(String editionId) async {
    final f = await _fullTafsirFile(editionId);
    if (await f.exists()) await f.delete();
  }

  final Map<String, Map<String, String>> _memFullTafsir = {};

  Future<Map<String, String>> loadExtraTafsirForPage(int page, String editionId) async {
    if (editionId == 'ar.muyassar') {
      return {for (final a in getPageAyahs(page)) '${a.surah}:${a.ayah}': a.muyassar};
    }
    if (_memFullTafsir.containsKey(editionId)) {
      return _memFullTafsir[editionId]!;
    }
    final fullFile = await _fullTafsirFile(editionId);
    if (await fullFile.exists()) {
      final decoded = json.decode(await fullFile.readAsString()) as Map<String, dynamic>;
      final m = decoded.map((k, v) => MapEntry(k, v.toString()));
      _memFullTafsir[editionId] = m;
      return m;
    }
    // Page-level online fallback + cache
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
    if (resp.statusCode != 200) throw Exception('تحقق من الإنترنت أو نزّل التفسير مسبقاً');
    final data = json.decode(resp.body)['data']['ayahs'] as List;
    final map = <String, String>{};
    for (final a in data) {
      map['${a['surah']['number']}:${a['numberInSurah']}'] = a['text'].toString();
    }
    await file.writeAsString(json.encode(map));
    return map;
  }
}
