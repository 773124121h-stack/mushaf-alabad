import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../data/quran_topics_index.dart';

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


class SimilarAyahMatch {
  final AyahItem ayah;
  final int similarityPercent; // 100 = exact match
  final bool isExact;

  const SimilarAyahMatch({
    required this.ayah,
    required this.similarityPercent,
    required this.isExact,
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

/// Book from the unified library (270+ Tafsirs, I'rab, Word Meanings/Gharib, Translations)
class LibraryBook {
  final String id; // unique key used in storage & selection
  final String name;
  final String author;
  final String category; // 'tafsir', 'irab', 'gharib', 'translation'
  final String language; // e.g. 'ar', 'en'
  final String source; // 'builtin', 'alquran_cloud', 'mosahaf'
  final String folder; // for mosahaf: 'tafsir', 'irab', 'gharib', 'translation'
  final String slug; // for mosahaf: book folder id

  const LibraryBook({
    required this.id,
    required this.name,
    required this.author,
    required this.category,
    required this.language,
    required this.source,
    this.folder = '',
    this.slug = '',
  });

  bool get isArabic => language == 'ar' || language.toLowerCase().contains('arab');

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'author': author,
        'category': category,
        'language': language,
        'source': source,
        'folder': folder,
        'slug': slug,
      };

  factory LibraryBook.fromJson(Map<String, dynamic> j) => LibraryBook(
        id: (j['id'] ?? '') as String,
        name: (j['name'] ?? '') as String,
        author: (j['author'] ?? '') as String,
        category: (j['category'] ?? 'tafsir') as String,
        language: (j['language'] ?? 'ar') as String,
        source: (j['source'] ?? 'mosahaf') as String,
        folder: (j['folder'] ?? '') as String,
        slug: (j['slug'] ?? '') as String,
      );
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

  static const _mosahafCdn = 'https://cdn.jsdelivr.net/gh/meibassam/mosahaf-tafseer@main';
  static const _mosahafRaw = 'https://raw.githubusercontent.com/meibassam/mosahaf-tafseer/main';

  final Map<int, List<AyahItem>> _pages = {};
  final Map<int, List<AyahBox>> _coords = {};
  final Map<int, List<AyahBox>> _coordsRasm = {};
  final Map<int, Rect> _pageBoxes = {};
  final Map<int, Rect> _pageOuterBoxes = {};
  final Map<int, Rect> _pageBoxesRasm = {};
  final Map<int, Rect> _pageOuterBoxesRasm = {};
  final List<AyahItem> _allAyahs = [];
  bool _loaded = false;

  List<LibraryBook> _catalog = [];
  final Map<String, LibraryBook> _catalogById = {};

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

  List<LibraryBook> _baseBooks() => const [
        LibraryBook(
          id: 'ar.muyassar',
          name: 'التفسير الميسر (مدمج دون إنترنت)',
          author: 'مجمع الملك فهد',
          category: 'tafsir',
          language: 'ar',
          source: 'builtin',
        ),
        LibraryBook(
          id: 'builtin.gharib',
          name: 'السراج في بيان غريب القرآن (مدمج دون إنترنت)',
          author: 'د. محمد الخضيري',
          category: 'gharib',
          language: 'ar',
          source: 'builtin',
        ),
        LibraryBook(
          id: 'builtin.irab',
          name: 'الإعراب الميسر للقرآن الكريم (مدمج دون إنترنت)',
          author: 'دار النفائس',
          category: 'irab',
          language: 'ar',
          source: 'builtin',
        ),
        LibraryBook(
          id: 'ar.jalalayn',
          name: 'تفسير الجلالين',
          author: 'المحلي والسيوطي',
          category: 'tafsir',
          language: 'ar',
          source: 'alquran_cloud',
        ),
        LibraryBook(
          id: 'ar.waseet',
          name: 'التفسير الوسيط للقرآن الكريم',
          author: 'محمد سيد طنطاوي',
          category: 'tafsir',
          language: 'ar',
          source: 'alquran_cloud',
        ),
        LibraryBook(
          id: 'ar.baghawi',
          name: 'تفسير البغوي (معالم التنزيل)',
          author: 'الإمام البغوي',
          category: 'tafsir',
          language: 'ar',
          source: 'alquran_cloud',
        ),
        LibraryBook(
          id: 'ar.qurtubi',
          name: 'تفسير القرطبي (الجامع لأحكام القرآن)',
          author: 'الإمام القرطبي',
          category: 'tafsir',
          language: 'ar',
          source: 'alquran_cloud',
        ),
        LibraryBook(
          id: 'ar.miqbas',
          name: 'تنوير المقباس من تفسير ابن عباس',
          author: 'الفيروزآبادي',
          category: 'tafsir',
          language: 'ar',
          source: 'alquran_cloud',
        ),
      ];

  Future<void> init() async {
    if (_loaded) return;
    _setCatalog(_baseBooks());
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

    await _loadCachedCatalogOnly();
    _loaded = true;
  }

  void _setCatalog(List<LibraryBook> books) {
    _catalog = books;
    _catalogById.clear();
    for (final b in books) {
      _catalogById[b.id] = b;
    }
  }

  LibraryBook? getBookById(String id) => _catalogById[id];

  String getBookDisplayName(String id) {
    final b = _catalogById[id];
    if (b != null) return b.name;
    for (final e in kTafsirEditions) {
      if (e.id == id) return e.name;
    }
    return id;
  }

  Future<File> _catalogCacheFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/tafsir_library_catalog_v1.json');
  }

  Future<void> _loadCachedCatalogOnly() async {
    if (kIsWeb) return;
    try {
      final f = await _catalogCacheFile();
      if (await f.exists()) {
        final list = json.decode(await f.readAsString()) as List;
        final cached = list.map((e) => LibraryBook.fromJson(e as Map<String, dynamic>)).toList();
        if (cached.isNotEmpty) {
          final merged = <LibraryBook>[..._baseBooks()];
          final seen = merged.map((e) => e.id).toSet();
          for (final b in cached) {
            if (seen.add(b.id)) merged.add(b);
          }
          _setCatalog(merged);
        }
      }
    } catch (_) {}
  }

  Future<http.Response?> _getWithFallback(String relPath, {int timeoutSec = 20}) async {
    for (final base in [_mosahafCdn, _mosahafRaw]) {
      try {
        final r = await http.get(Uri.parse('$base/$relPath')).timeout(Duration(seconds: timeoutSec));
        if (r.statusCode == 200) return r;
      } catch (_) {}
    }
    return null;
  }

  /// Dynamically loads all 270+ books (166 Tafsirs + 9 I'rab + 15 Gharib/Word Meanings + 87 Translations)
  Future<List<LibraryBook>> loadLibraryCatalog({bool forceRefresh = false}) async {
    if (!forceRefresh && _catalog.length > 20) return _catalog;
    await _loadCachedCatalogOnly();
    if (!forceRefresh && _catalog.length > 20) return _catalog;

    final merged = <LibraryBook>[..._baseBooks()];
    final seen = merged.map((e) => e.id).toSet();

    for (final folder in ['tafsir', 'irab', 'gharib', 'translation']) {
      final resp = await _getWithFallback('$folder/index.json', timeoutSec: 25);
      if (resp == null) continue;
      try {
        final dec = json.decode(resp.body);
        final rawItems = <dynamic>[];
        if (dec is List) {
          rawItems.addAll(dec);
        } else if (dec is Map) {
          for (final k in ['items', 'books', 'editions', 'data', 'tafsirs', 'translations', 'list']) {
            if (dec[k] is List) {
              rawItems.addAll(dec[k] as List);
              break;
            }
          }
          if (rawItems.isEmpty) {
            for (final v in dec.values) {
              if (v is List) rawItems.addAll(v);
            }
          }
        }
        for (final row in rawItems) {
          if (row is! Map) continue;
          final slug = (row['id'] ?? row['slug'] ?? row['key'] ?? '').toString().trim();
          if (slug.isEmpty) continue;
          final lang = (row['lang'] ?? row['language'] ?? row['language_code'] ?? 'ar').toString().trim();
          final nameAr = (row['name_ar'] ?? row['arabic_name'] ?? row['title_ar'] ?? row['name'] ?? row['title'] ?? slug).toString().trim();
          final author = (row['author_ar'] ?? row['author'] ?? '').toString().trim();
          final fullId = 'mh:$folder:$lang:$slug';
          if (seen.add(fullId)) {
            merged.add(LibraryBook(
              id: fullId,
              name: nameAr,
              author: author,
              category: folder,
              language: lang,
              source: 'mosahaf',
              folder: folder,
              slug: slug,
            ));
          }
        }
      } catch (_) {}
    }

    _setCatalog(merged);
    if (!kIsWeb && merged.length > _baseBooks().length) {
      try {
        final f = await _catalogCacheFile();
        await f.writeAsString(json.encode(merged.map((e) => e.toJson()).toList()));
      } catch (_) {}
    }
    return _catalog;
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


  /// Offline Mutashabihat engine: finds exact repeated ayahs & verbally similar ayahs across all 114 Surahs.
  List<SimilarAyahMatch> findSimilarAyahs(AyahItem target, {int limit = 30}) {
    final tClean = target.clean.trim();
    if (tClean.isEmpty) return const [];
    final tWords = tClean.split(RegExp(r'\s+')).where((w) => w.length >= 2).toList();
    if (tWords.isEmpty) return const [];
    final tSet = tWords.toSet();
    final tBigrams = <String>{};
    for (int i = 0; i + 1 < tWords.length; i++) {
      tBigrams.add('${tWords[i]} ${tWords[i + 1]}');
    }

    final results = <SimilarAyahMatch>[];
    for (final cand in _allAyahs) {
      if (cand.surah == target.surah && cand.ayah == target.ayah) continue;
      final cClean = cand.clean.trim();
      if (cClean == tClean) {
        results.add(SimilarAyahMatch(ayah: cand, similarityPercent: 100, isExact: true));
        continue;
      }
      final cWords = cClean.split(RegExp(r'\s+')).where((w) => w.length >= 2).toList();
      if (cWords.length < 2) continue;
      final cSet = cWords.toSet();
      int inter = 0;
      for (final w in tSet) {
        if (cSet.contains(w)) inter++;
      }
      if (inter < 2) continue;
      final dice = (2.0 * inter) / (tSet.length + cSet.length);
      double bonus = 0.0;
      if (tBigrams.isNotEmpty) {
        int biHits = 0;
        for (int i = 0; i + 1 < cWords.length; i++) {
          if (tBigrams.contains('${cWords[i]} ${cWords[i + 1]}')) biHits++;
        }
        if (biHits > 0) {
          bonus = (biHits / tBigrams.length).clamp(0.0, 1.0) * 0.25;
        }
      }
      final score = ((dice * 0.8 + bonus) * 100).round().clamp(1, 99);
      if (score >= 42) {
        results.add(SimilarAyahMatch(ayah: cand, similarityPercent: score, isExact: false));
      }
    }
    results.sort((a, b) {
      final cmp = b.similarityPercent.compareTo(a.similarityPercent);
      if (cmp != 0) return cmp;
      return a.ayah.page.compareTo(b.ayah.page);
    });
    return results.take(limit).toList();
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

    final words = q.split(' ').where((w) => w.length >= 2).toList();
    if (words.length >= 2) {
      final scored = <MapEntry<int, AyahItem>>[];
      final minMatch = words.length == 2 ? 2 : (words.length * 0.65).ceil();
      for (final item in _allAyahs) {
        int hits = 0;
        for (final w in words) {
          final stem = _lightArabicStem(w);
          if (item.clean.contains(w) || (stem.length >= 3 && item.clean.contains(stem))) hits++;
        }
        if (hits >= minMatch) {
          scored.add(MapEntry(hits, item));
        }
      }
      if (scored.isNotEmpty) {
        scored.sort((a, b) => b.key.compareTo(a.key));
        return scored.take(limit).map((e) => e.value).toList();
      }
    }

    // بحث ذكي متسامح مع الأخطاء الإملائية (100% أوفلاين)
    final fuzzyTargets = words.isNotEmpty ? words : [q];
    final fuzzyScored = <MapEntry<int, AyahItem>>[];
    for (final item in _allAyahs) {
      final ayahWords = item.clean.split(' ');
      int score = 0;
      for (final tw in fuzzyTargets) {
        final stem = _lightArabicStem(tw);
        if (item.clean.contains(tw)) {
          score += 3;
          continue;
        }
        if (stem.length >= 3 && item.clean.contains(stem)) {
          score += 2;
          continue;
        }
        if (tw.length >= 4) {
          for (final aw in ayahWords) {
            if ((aw.length - tw.length).abs() <= 1 && _withinEditDistance1(tw, aw)) {
              score += 2;
              break;
            }
          }
        }
      }
      if (score >= (fuzzyTargets.length * 2)) {
        fuzzyScored.add(MapEntry(score, item));
      }
    }
    fuzzyScored.sort((a, b) => b.key.compareTo(a.key));
    return fuzzyScored.take(limit).map((e) => e.value).toList();
  }

  String _lightArabicStem(String w) {
    var s = w;
    for (final p in const ['وال', 'فال', 'بال', 'كال', 'لل', 'ال']) {
      if (s.startsWith(p) && s.length - p.length >= 3) {
        s = s.substring(p.length);
        break;
      }
    }
    if (s.length >= 4 && (s.startsWith('و') || s.startsWith('ف') || s.startsWith('ب') || s.startsWith('ل'))) {
      s = s.substring(1);
    }
    return s;
  }

  bool _withinEditDistance1(String a, String b) {
    final la = a.length;
    final lb = b.length;
    if ((la - lb).abs() > 1) return false;
    int i = 0, j = 0, diffs = 0;
    while (i < la && j < lb) {
      if (a.codeUnitAt(i) == b.codeUnitAt(j)) {
        i++;
        j++;
      } else {
        diffs++;
        if (diffs > 1) return false;
        if (la > lb) {
          i++;
        } else if (lb > la) {
          j++;
        } else {
          i++;
          j++;
        }
      }
    }
    if (i < la || j < lb) diffs++;
    return diffs <= 1;
  }

  /// حساب عدد مرات تكرار الكلمة أو الجملة في كامل المصحف (6236 آية) وعدد الآيات التي وردت فيها
  ({int totalOccurrences, int matchedAyahs}) countOccurrences(String query) {
    final q = normalizeVoiceQuery(query);
    if (q.length < 2) return (totalOccurrences: 0, matchedAyahs: 0);
    int total = 0;
    int ayahs = 0;
    for (final item in _allAyahs) {
      int idx = item.clean.indexOf(q);
      if (idx != -1) {
        ayahs++;
        while (idx != -1) {
          total++;
          idx = item.clean.indexOf(q, idx + q.length);
        }
      }
    }
    if (ayahs > 0) return (totalOccurrences: total, matchedAyahs: ayahs);

    final words = q.split(' ').where((w) => w.length >= 2).toList();
    if (words.length < 2) return (totalOccurrences: 0, matchedAyahs: 0);
    final minMatch = words.length == 2 ? 2 : (words.length * 0.65).ceil();
    int approxAyahs = 0;
    for (final item in _allAyahs) {
      int hits = 0;
      for (final w in words) {
        if (item.clean.contains(w)) hits++;
      }
      if (hits >= minMatch) approxAyahs++;
    }
    return (totalOccurrences: 0, matchedAyahs: approxAyahs);
  }

  AyahItem? getAyahBySurahAndNum(int surah, int ayah) {
    for (final a in _allAyahs) {
      if (a.surah == surah && a.ayah == ayah) return a;
    }
    return null;
  }

  /// بحث موضوعي وبالمعنى 100% دون إنترنت داخل نص الآيات والتفسير الميسر + المرادفات الدلالية
  List<(AyahItem, String)> searchByMeaning(String query, {int limit = 60}) {
    final q = normalizeArabic(query);
    if (q.length < 2) return const [];

    final expandedTerms = <String>{q};
    final baseWords = q.split(RegExp(r'\s+')).where((w) => w.length >= 2).toList();
    expandedTerms.addAll(baseWords);

    kSemanticSynonyms.forEach((key, syns) {
      final nk = normalizeArabic(key);
      if (q.contains(nk) || nk.contains(q) || baseWords.any((w) => nk.contains(w) && w.length >= 3)) {
        for (final s in syns) {
          expandedTerms.add(normalizeArabic(s));
        }
      }
    });

    final scored = <(int, AyahItem, String)>[];
    for (final item in _allAyahs) {
      final normTafsir = normalizeArabic(item.muyassar);
      int score = 0;
      if (item.clean.contains(q)) score += 12;
      if (normTafsir.contains(q)) score += 10;
      for (final term in expandedTerms) {
        if (term == q || term.length < 2) continue;
        if (item.clean.contains(term)) score += 4;
        if (normTafsir.contains(term)) score += 3;
      }
      if (score >= 4) {
        scored.add((score, item, item.muyassar));
      }
    }
    scored.sort((a, b) {
      final cmp = b.$1.compareTo(a.$1);
      if (cmp != 0) return cmp;
      return a.$2.page.compareTo(b.$2.page);
    });
    return scored.take(limit).map((e) => (e.$2, e.$3)).toList();
  }

  String _safeFileKey(String editionId) =>
      editionId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

  Future<File> _fullTafsirFile(String editionId) async {
    final dir = await getApplicationDocumentsDirectory();
    final d = Directory('${dir.path}/tafsir_full');
    if (!await d.exists()) await d.create(recursive: true);
    return File('${d.path}/${_safeFileKey(editionId)}.json');
  }

  Future<bool> isFullTafsirDownloaded(String editionId) async {
    if (editionId == 'ar.muyassar' || editionId == 'builtin.gharib' || editionId == 'builtin.irab') return true;
    if (kIsWeb) return (_memFullTafsir[editionId]?.isNotEmpty ?? false);
    final f = await _fullTafsirFile(editionId);
    if (!await f.exists()) return false;
    try {
      return (await f.length()) > 10;
    } catch (_) {
      return false;
    }
  }

  Map<String, String> _parseMosahafSurahJson(dynamic decoded, int surahNum) {
    final out = <String, String>{};
    void extractEntry(dynamic rawKey, dynamic v) {
      final aNum = int.tryParse(rawKey.toString().trim());
      if (aNum == null || v == null) return;
      String rawTxt = '';
      if (v is String) {
        rawTxt = v;
      } else if (v is Map) {
        rawTxt = (v['text'] ?? v['tafsir'] ?? v['content'] ?? v['value'] ?? '').toString();
      } else {
        rawTxt = v.toString();
      }
      final cleaned = _stripHtml(rawTxt);
      if (cleaned.isNotEmpty) {
        out['$surahNum:$aNum'] = cleaned;
      }
    }

    if (decoded is Map) {
      final list = decoded['ayahs'] ?? decoded['verses'] ?? decoded['data'];
      if (list is Map) {
        list.forEach((k, v) => extractEntry(k, v));
      } else if (list is List) {
        for (final item in list) {
          if (item is Map) {
            final aNum = item['ayah'] ?? item['aya'] ?? item['numberInSurah'] ?? item['verse'] ?? item['id'];
            final txt = item['text'] ?? item['tafsir'] ?? item['content'] ?? item['value'] ?? '';
            if (aNum != null && txt.toString().trim().isNotEmpty) {
              out['$surahNum:$aNum'] = _stripHtml(txt.toString());
            }
          }
        }
      } else {
        decoded.forEach((k, v) => extractEntry(k, v));
      }
    } else if (decoded is List) {
      for (int i = 0; i < decoded.length; i++) {
        final item = decoded[i];
        if (item is Map) {
          final aNum = item['ayah'] ?? item['aya'] ?? item['numberInSurah'] ?? (i + 1);
          final txt = item['text'] ?? item['tafsir'] ?? item['content'] ?? '';
          if (txt.toString().trim().isNotEmpty) {
            out['$surahNum:$aNum'] = _stripHtml(txt.toString());
          }
        } else if (item != null) {
          final cleaned = _stripHtml(item.toString());
          if (cleaned.isNotEmpty) out['$surahNum:${i + 1}'] = cleaned;
        }
      }
    }
    return out;
  }

  String _stripHtml(String raw) =>
      raw.replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  Future<(Map<String, String>, bool)> _fetchMosahafSurah(String folder, String lang, String slug, int surahNum) async {
    final padded = surahNum.toString().padLeft(3, '0');
    final candidates = [
      '$folder/$lang/$slug/$padded.json',
      '$folder/$lang/$slug/$surahNum.json',
      '$folder/$slug/$padded.json',
      '$folder/$slug/$surahNum.json',
    ];
    for (final path in candidates) {
      final resp = await _getWithFallback(path, timeoutSec: 18);
      if (resp != null) {
        try {
          final parsed = _parseMosahafSurahJson(json.decode(resp.body), surahNum);
          return (parsed, true);
        } catch (_) {}
      }
    }
    return (<String, String>{}, false);
  }

  Future<void> downloadFullTafsir(
    String editionId, {
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (editionId == 'ar.muyassar' || editionId == 'builtin.gharib' || editionId == 'builtin.irab') return;
    if (editionId.startsWith('mh:')) {
      final parts = editionId.split(':');
      if (parts.length < 4) throw Exception('معرف الكتاب غير صالح');
      final folder = parts[1];
      final lang = parts[2];
      final slug = parts.sublist(3).join(':');
      final fullMap = <String, String>{};
      int done = 0;
      const batchSize = 6;
      for (int start = 1; start <= 114; start += batchSize) {
        if (isCancelled != null && isCancelled()) return;
        final end = (start + batchSize - 1).clamp(1, 114);
        final futures = <Future<(Map<String, String>, bool)>>[];
        for (int s = start; s <= end; s++) {
          futures.add(_fetchMosahafSurah(folder, lang, slug, s));
        }
        final results = await Future.wait(futures);
        for (final r in results) {
          fullMap.addAll(r.$1);
        }
        done = end;
        onProgress?.call(done, 114);
      }
      if (fullMap.isEmpty) throw Exception('تعذر تنزيل الكتاب، تحقق من اتصال الإنترنت');
      if (!kIsWeb) {
        final f = await _fullTafsirFile(editionId);
        await f.writeAsString(json.encode(fullMap));
      }
      _memFullTafsir[editionId] = fullMap;
      return;
    }

    onProgress?.call(1, 2);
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
    if (!kIsWeb) {
      final f = await _fullTafsirFile(editionId);
      await f.writeAsString(json.encode(map));
    }
    _memFullTafsir[editionId] = map;
    onProgress?.call(2, 2);
  }

  Future<void> deleteFullTafsir(String editionId) async {
    _memFullTafsir.remove(editionId);
    if (kIsWeb) return;
    final f = await _fullTafsirFile(editionId);
    if (await f.exists()) await f.delete();
  }

  final Map<String, Map<String, String>> _memFullTafsir = {};

  Future<Map<String, String>> loadExtraTafsirForPage(int page, String editionId) async {
    if (editionId == 'ar.muyassar') {
      return {for (final a in getPageAyahs(page)) '${a.surah}:${a.ayah}': a.muyassar};
    }
    if (editionId == 'builtin.gharib' || editionId == 'builtin.irab') {
      if (_memFullTafsir.containsKey(editionId)) {
        return _memFullTafsir[editionId]!;
      }
      final assetPath = editionId == 'builtin.gharib'
          ? 'assets/data/builtin_gharib.json'
          : 'assets/data/builtin_irab.json';
      try {
        final raw = await rootBundle.loadString(assetPath);
        final decoded = json.decode(raw) as Map<String, dynamic>;
        final m = decoded.map((k, v) => MapEntry(k, v.toString()));
        _memFullTafsir[editionId] = m;
        return m;
      } catch (_) {
        // Fallback online if asset missing in dev build
        final fallbackId = editionId == 'builtin.gharib'
            ? 'mh:gharib:ar:quranpedia-tafsir-2013'
            : 'mh:irab:ar:al-i-rab-al-muyassar';
        return loadExtraTafsirForPage(page, fallbackId);
      }
    }
    if (_memFullTafsir.containsKey(editionId)) {
      return _memFullTafsir[editionId]!;
    }
    if (!kIsWeb) {
      final fullFile = await _fullTafsirFile(editionId);
      if (await fullFile.exists()) {
        try {
          final decoded = json.decode(await fullFile.readAsString()) as Map<String, dynamic>;
          final m = decoded.map((k, v) => MapEntry(k, v.toString()));
          if (m.isNotEmpty) {
            _memFullTafsir[editionId] = m;
            return m;
          }
          // Remove stale/empty cache file so fresh data can be loaded
          await fullFile.delete();
        } catch (_) {}
      }
    }
    // Page-level online fallback + cache
    File? file;
    if (!kIsWeb) {
      final dir = await getApplicationDocumentsDirectory();
      final cacheDir = Directory('${dir.path}/tafsir/${_safeFileKey(editionId)}');
      if (!await cacheDir.exists()) await cacheDir.create(recursive: true);
      file = File('${cacheDir.path}/page_$page.json');
      if (await file.exists()) {
        try {
          final decoded = json.decode(await file.readAsString()) as Map<String, dynamic>;
          final m = decoded.map((k, v) => MapEntry(k, v.toString()));
          if (m.isNotEmpty) return m;
        } catch (_) {}
      }
    }
    if (editionId.startsWith('mh:')) {
      final parts = editionId.split(':');
      if (parts.length < 4) throw Exception('معرف الكتاب غير صالح');
      final folder = parts[1];
      final lang = parts[2];
      final slug = parts.sublist(3).join(':');
      final surahNums = getPageAyahs(page).map((a) => a.surah).toSet();
      final map = <String, String>{};
      bool anyFetched = false;
      for (final sNum in surahNums) {
        final res = await _fetchMosahafSurah(folder, lang, slug, sNum);
        if (res.$2) anyFetched = true;
        map.addAll(res.$1);
      }
      if (!anyFetched && map.isEmpty) throw Exception('تحقق من الإنترنت أو نزّل الكتاب مسبقاً');
      if (file != null && map.isNotEmpty) await file.writeAsString(json.encode(map));
      return map;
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
    if (file != null) await file.writeAsString(json.encode(map));
    return map;
  }
}
