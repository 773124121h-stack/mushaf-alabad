import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class TajweedRuleInfo {
  final String code;
  final String nameAr;
  final String descriptionAr;
  final Color color;

  const TajweedRuleInfo(this.code, this.nameAr, this.descriptionAr, this.color);
}

class TajweedGuideChapter {
  final String title;
  final String summary;
  final List<TajweedGuideItem> items;

  const TajweedGuideChapter({
    required this.title,
    required this.summary,
    required this.items,
  });
}

class TajweedGuideItem {
  final String rule;
  final String letters;
  final String detail;
  final String example;
  final Color color;

  const TajweedGuideItem({
    required this.rule,
    required this.letters,
    required this.detail,
    required this.example,
    required this.color,
  });
}

class TajweedService {
  static final TajweedService instance = TajweedService._();
  TajweedService._();

  static const Map<String, TajweedRuleInfo> kRules = {
    'f': TajweedRuleInfo('f', 'إخفاء حقيقي', 'النطق بالنون الساكنة أو التنوين بحالة بين الإظهار والإدغام مع غنة حركتين.', Color(0xFF9400A8)),
    'c': TajweedRuleInfo('c', 'إخفاء شفوي', 'إخفاء الميم الساكنة عند حرف الباء مع بقاء الغنة بمقدار حركتين.', Color(0xFFD500B7)),
    'a': TajweedRuleInfo('a', 'إدغام بغنة', 'إدخال النون الساكنة أو التنوين في حروف (ينمو) مع غنة بمقدار حركتين.', Color(0xFF169777)),
    'w': TajweedRuleInfo('w', 'إدغام شفوي', 'إدغام الميم الساكنة في ميم متحركة بعدها لتصيرا ميماً مشددة بغنة.', Color(0xFF2E7D32)),
    'u': TajweedRuleInfo('u', 'إدغام بغير غنة', 'إدخال النون الساكنة أو التنوين في اللام أو الراء إدغاماً كاملاً بلا غنة.', Color(0xFF1B5E20)),
    'i': TajweedRuleInfo('i', 'إقلاب', 'قلب النون الساكنة أو التنوين ميماً مخفاة بغنة عند حرف الباء.', Color(0xFF0288D1)),
    'g': TajweedRuleInfo('g', 'غنة مشددة', 'إظهار صوت الغنة من الخيشوم بمقدار حركتين في النون والميم المشددتين.', Color(0xFFEF6C00)),
    'q': TajweedRuleInfo('q', 'قلقلة', 'اضطراب صوت الحرف الساكن من حروف (قطب جد) عند النطق به.', Color(0xFFD32F2F)),
    'm': TajweedRuleInfo('m', 'مد لازم (6 حركات)', 'مد حرف المد 6 حركات لزوماً لوجود سكون أصلي بعده.', Color(0xFF0D47A1)),
    'o': TajweedRuleInfo('o', 'مد واجب متصل (4-5 حركات)', 'أن يأتي حرف المد والهمزة بعده في كلمة واحدة.', Color(0xFF1976D2)),
    'p': TajweedRuleInfo('p', 'مد جائز منفصل / عارض', 'مد بمقدار 2 أو 4 أو 5 أو 6 حركات حسب الموضع.', Color(0xFF3949AB)),
    'n': TajweedRuleInfo('n', 'مد طبيعي (حركتان)', 'مد الحرف بمقدار حركتين من غير همز ولا سكون بعده.', Color(0xFF5C6BC0)),
    'h': TajweedRuleInfo('h', 'همزة وصل', 'تُثبت في الابتداء وتسقط في درج الكلام.', Color(0xFF78909C)),
    'l': TajweedRuleInfo('l', 'لام شمسية', 'لام التعريف التي تُدغم في الحرف الشمسي بعدها ولا تُنطق.', Color(0xFF78909C)),
    's': TajweedRuleInfo('s', 'حرف صامت (لا يُنطق)', 'حرف يُرسم في المصحف ولا يُلفظ وصلاً.', Color(0xFF90A4AE)),
    'd': TajweedRuleInfo('d', 'إدغام متجانسين', 'إدغام حرفين اتفقا مخرجاً واختلفا صفة.', Color(0xFF607D8B)),
    'b': TajweedRuleInfo('b', 'إدغام متقاربين', 'إدغام حرفين تقاربا مخرجاً وصفة.', Color(0xFF607D8B)),
  };

  static const List<TajweedRuleInfo> kLegendRules = [
    TajweedRuleInfo('q', 'قلقلة', 'ق ط ب ج د', Color(0xFFD32F2F)),
    TajweedRuleInfo('g', 'غنة مشددة', 'نّ / مّ', Color(0xFFEF6C00)),
    TajweedRuleInfo('f', 'إخفاء', '15 حرفاً', Color(0xFF9400A8)),
    TajweedRuleInfo('a', 'إدغام بغنة', 'ي ن م و', Color(0xFF169777)),
    TajweedRuleInfo('u', 'إدغام بلا غنة', 'ل / ر', Color(0xFF1B5E20)),
    TajweedRuleInfo('i', 'إقلاب', 'عند الباء', Color(0xFF0288D1)),
    TajweedRuleInfo('m', 'مد لازم/واجب', '4 إلى 6 حركات', Color(0xFF1565C0)),
    TajweedRuleInfo('h', 'صامت / وصل', 'لا يُلفظ وصلاً', Color(0xFF78909C)),
  ];

  static const List<TajweedGuideChapter> kGuideChapters = [
    TajweedGuideChapter(
      title: '1. أحكام النون الساكنة والتنوين',
      summary: 'أربعة أحكام أساسية تضبط النطق بالنون الخالية من الحركة والتنوين.',
      items: [
        TajweedGuideItem(
          rule: 'الإظهار الحلقي',
          letters: 'ء هـ ع ح غ خ',
          detail: 'إخراج النون الساكنة أو التنوين من مخرجها بوضوح من غير غنة زائدة.',
          example: 'مِنْ خَوْفٍ • سَمِيعٌ عَلِيمٌ',
          color: Color(0xFF0B3B2E),
        ),
        TajweedGuideItem(
          rule: 'الإدغام بغنة',
          letters: 'ي ن م و (ينمو)',
          detail: 'إدخال النون الساكنة أو التنوين في الحرف الذي يليها مع غنة مقدارها حركتان.',
          example: 'مَن يَعْمَلْ • خَيْراً يَرَهُ',
          color: Color(0xFF169777),
        ),
        TajweedGuideItem(
          rule: 'الإدغام بغير غنة',
          letters: 'ل ر',
          detail: 'إدخال النون الساكنة أو التنوين إدغاماً كاملاً في اللام والراء دون غنة.',
          example: 'مِن لَّدُنْهُ • غَفُورٌ رَّحِيمٌ',
          color: Color(0xFF1B5E20),
        ),
        TajweedGuideItem(
          rule: 'الإقلاب',
          letters: 'ب',
          detail: 'قلب النون الساكنة أو التنوين ميماً مخفاة بغنة حركتين قبل الباء.',
          example: 'مِن بَعْدِ • سَمِيعٌ بَصِيرٌ',
          color: Color(0xFF0288D1),
        ),
        TajweedGuideItem(
          rule: 'الإخفاء الحقيقي',
          letters: 'ص ذ ث ك ج ش ق س د ط ز ف ت ض ظ',
          detail: 'النطق بالنون بحالة وسط بين الإظهار والإدغام مع غنة بمقدار حركتين.',
          example: 'مِن قَبْلُ • كُنتُمْ',
          color: Color(0xFF9400A8),
        ),
      ],
    ),
    TajweedGuideChapter(
      title: '2. أحكام الميم الساكنة والغنة',
      summary: 'ثلاثة أحكام للميم الساكنة بالإضافة إلى حكم النون والميم المشددتين.',
      items: [
        TajweedGuideItem(
          rule: 'الإخفاء الشفوي',
          letters: 'ب',
          detail: 'إخفاء الميم الساكنة إذا جاء بعدها حرف الباء مع غنة حركتين.',
          example: 'تَرْمِيهِم بِحِجَارَةٍ',
          color: Color(0xFFD500B7),
        ),
        TajweedGuideItem(
          rule: 'الإدغام الشفوي (المثلين الصغير)',
          letters: 'م',
          detail: 'إدغام الميم الساكنة في ميم متحركة بعدها فتصيران ميماً مشددة بغنة.',
          example: 'لَهُم مَّغْفِرَةٌ',
          color: Color(0xFF2E7D32),
        ),
        TajweedGuideItem(
          rule: 'النون والميم المشددتان (الغنة)',
          letters: 'نّ / مّ',
          detail: 'وجوب إظهار الغنة من الخيشوم بمقدار حركتين عند كل نون أو ميم مشددة.',
          example: 'إِنَّ • ثُمَّ • عَمَّ',
          color: Color(0xFFEF6C00),
        ),
      ],
    ),
    TajweedGuideChapter(
      title: '3. القلقلة ومراتبها',
      summary: 'اضطراب الصوت عند النطق بالحرف الساكن ليُسمع له نبرة قوية.',
      items: [
        TajweedGuideItem(
          rule: 'حروف القلقلة',
          letters: 'ق ط ب ج د (قطب جد)',
          detail: 'تكون صغرى في وسط الكلمة أو الكلام، وكبرى عند الوقف على الحرف، وأكبر عند الوقف على المشدد.',
          example: 'يَدْخُلُونَ • الْفَلَقِ • الْحَقُّ',
          color: Color(0xFFD32F2F),
        ),
      ],
    ),
    TajweedGuideChapter(
      title: '4. أحكام المدود ومقاديرها',
      summary: 'إطالة الصوت بحروف المد الثلاثة (ا، و، ي) بشروطها.',
      items: [
        TajweedGuideItem(
          rule: 'المد الطبيعي',
          letters: 'حركتان',
          detail: 'لا يتوقف على سبب من همز أو سكون ولا تقوم ذات الحرف إلا به.',
          example: 'قَالَ • يَقُولُ • قِيلَ',
          color: Color(0xFF5C6BC0),
        ),
        TajweedGuideItem(
          rule: 'المد الواجب المتصل',
          letters: '4 أو 5 حركات',
          detail: 'أن يجتمع حرف المد والهمز في كلمة واحدة.',
          example: 'جَاءَ • السَّمَاءِ • سُوءَ',
          color: Color(0xFF1976D2),
        ),
        TajweedGuideItem(
          rule: 'المد الجائز المنفصل',
          letters: '4 أو 5 حركات (في الشاطبية)',
          detail: 'أن يكون حرف المد آخر الكلمة الأولى والهمز أول الكلمة الثانية.',
          example: 'يَا أَيُّهَا • إِنَّا أَعْطَيْنَاكَ',
          color: Color(0xFF3949AB),
        ),
        TajweedGuideItem(
          rule: 'المد اللازم (الكلمي والحرفي)',
          letters: '6 حركات لزوماً',
          detail: 'أن يأتي بعد حرف المد سكون أصلي في كلمة أو في الحروف المقطعة.',
          example: 'وَلَا الضَّالِّينَ • الم • الحَاقَّةُ',
          color: Color(0xFF0D47A1),
        ),
      ],
    ),
    TajweedGuideChapter(
      title: '5. التفخيم والترقيق',
      summary: 'تسمين صوت الحرف أو تنحيفه حسب صفته وحركته.',
      items: [
        TajweedGuideItem(
          rule: 'حروف الاستعلاء (التفخيم دائماً)',
          letters: 'خ ص ض غ ط ق ظ (خص ضغط قظ)',
          detail: 'تُفخم دائماً وأعلاها المفتوح بعده ألف ثم المفتوح ثم المضموم ثم الساكن ثم المكسور.',
          example: 'الصِّرَاطَ • خَالِدِينَ',
          color: Color(0xFF0B3B2E),
        ),
        TajweedGuideItem(
          rule: 'أحكام الراء ولام لفظ الجلالة',
          letters: 'ر / الله',
          detail: 'تُفخم لام لفظ الجلالة بعد فتح أو ضم وتُرقق بعد كسر؛ وتُفخم الراء مفتوحة ومضمومة وتُرقق مكسورة.',
          example: 'بِسْمِ اللَّهِ • قُلْ هُوَ اللَّهُ',
          color: Color(0xFF455A64),
        ),
      ],
    ),
  ];

  Map<String, String>? _memFullTajweed;

  Future<File> _fullFile() async {
    final dir = await getApplicationDocumentsDirectory();
    final d = Directory('${dir.path}/tajweed');
    if (!await d.exists()) await d.create(recursive: true);
    return File('${d.path}/quran_tajweed_full.json');
  }

  Future<bool> _ensureBundledLoaded() async {
    if (_memFullTajweed != null && _memFullTajweed!.isNotEmpty) return true;
    try {
      final raw = await rootBundle.loadString('assets/data/builtin_tajweed.json');
      if (raw.isNotEmpty) {
        final dec = json.decode(raw) as Map<String, dynamic>;
        _memFullTajweed = dec.map((k, v) => MapEntry(k, v.toString()));
        return _memFullTajweed!.isNotEmpty;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> isFullTajweedDownloaded() async {
    if (await _ensureBundledLoaded()) return true;
    if (kIsWeb) return _memFullTajweed != null;
    return (await _fullFile()).exists();
  }

  Future<void> downloadFullTajweed() async {
    final resp = await http
        .get(Uri.parse('https://api.alquran.cloud/v1/quran/quran-tajweed'))
        .timeout(const Duration(seconds: 75));
    if (resp.statusCode != 200) throw Exception('تعذر تحميل بيانات التجويد الموثّقة');
    final surahs = json.decode(resp.body)['data']['surahs'] as List;
    final map = <String, String>{};
    for (final s in surahs) {
      final sNum = s['number'];
      for (final a in (s['ayahs'] as List)) {
        map['$sNum:${a['numberInSurah']}'] = a['text'].toString();
      }
    }
    if (!kIsWeb) {
      final f = await _fullFile();
      await f.writeAsString(json.encode(map));
    }
    _memFullTajweed = map;
  }

  Future<Map<String, String>> loadPageTajweed(int page) async {
    if (await _ensureBundledLoaded()) return _memFullTajweed!;
    if (kIsWeb) {
      try {
        final resp = await http
            .get(Uri.parse('https://api.alquran.cloud/v1/page/$page/quran-tajweed'))
            .timeout(const Duration(seconds: 12));
        if (resp.statusCode == 200) {
          final ayahs = json.decode(resp.body)['data']['ayahs'] as List;
          return {for (final a in ayahs) '${a['surah']['number']}:${a['numberInSurah']}': a['text'].toString()};
        }
      } catch (_) {}
      return const {};
    }
    final f = await _fullFile();
    if (await f.exists()) {
      final dec = json.decode(await f.readAsString()) as Map<String, dynamic>;
      _memFullTajweed = dec.map((k, v) => MapEntry(k, v.toString()));
      return _memFullTajweed!;
    }
    // Page-level cache
    final dir = await getApplicationDocumentsDirectory();
    final d = Directory('${dir.path}/tajweed/pages');
    if (!await d.exists()) await d.create(recursive: true);
    final pf = File('${d.path}/p_$page.json');
    if (await pf.exists()) {
      final dec = json.decode(await pf.readAsString()) as Map<String, dynamic>;
      return dec.map((k, v) => MapEntry(k, v.toString()));
    }
    try {
      final resp = await http
          .get(Uri.parse('https://api.alquran.cloud/v1/page/$page/quran-tajweed'))
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final ayahs = json.decode(resp.body)['data']['ayahs'] as List;
        final map = <String, String>{};
        for (final a in ayahs) {
          map['${a['surah']['number']}:${a['numberInSurah']}'] = a['text'].toString();
        }
        await pf.writeAsString(json.encode(map));
        return map;
      }
    } catch (_) {}
    return const {};
  }

  /// Parses official quran-tajweed markup like `[q:123[قْ]` into colored TextSpans + found rules.
  (List<TextSpan>, List<TajweedRuleInfo>) parseOfficialMarkup(
    String tagged, {
    required TextStyle baseStyle,
  }) {
    final spans = <TextSpan>[];
    final foundCodes = <String>{};
    final reg = RegExp(r'\[([a-z])(?::\d+)?\[([^\]]*)\]');
    int lastEnd = 0;
    for (final m in reg.allMatches(tagged)) {
      if (m.start > lastEnd) {
        spans.add(TextSpan(text: tagged.substring(lastEnd, m.start), style: baseStyle));
      }
      final code = m.group(1) ?? '';
      final inner = m.group(2) ?? '';
      final rule = kRules[code];
      if (rule != null) {
        foundCodes.add(code);
        spans.add(TextSpan(
          text: inner,
          style: baseStyle.copyWith(color: rule.color, fontWeight: FontWeight.w700),
        ));
      } else {
        spans.add(TextSpan(text: inner, style: baseStyle));
      }
      lastEnd = m.end;
    }
    if (lastEnd < tagged.length) {
      spans.add(TextSpan(text: tagged.substring(lastEnd), style: baseStyle));
    }
    final rules = foundCodes.map((c) => kRules[c]!).toList();
    return (spans, rules);
  }

  /// Instant 100% offline fallback Tajweed highlighter for vocalized Arabic text.
  (List<TextSpan>, List<TajweedRuleInfo>) analyzeOfflineText(
    String text, {
    required TextStyle baseStyle,
  }) {
    final spans = <TextSpan>[];
    final foundCodes = <String>{};
    const shadda = '\u0651';
    const sukunSet = {'\u0652', '\u06E1'};
    const tanweenSet = {'\u064B', '\u064C', '\u064D'};
    const qalqalahLetters = {'ق', 'ط', 'ب', 'ج', 'د'};
    const idghamGhunnah = {'ي', 'ن', 'م', 'و'};
    const idghamNoGhunnah = {'ل', 'ر'};
    const ikhfaLetters = {'ص', 'ذ', 'ث', 'ك', 'ج', 'ش', 'ق', 'س', 'د', 'ط', 'ز', 'ف', 'ت', 'ض', 'ظ'};
    const diacriticRange = '\u064B\u064C\u064D\u064E\u064F\u0650\u0651\u0652\u0653\u0654\u0655\u0670\u06E1';

    int i = 0;
    final n = text.length;
    while (i < n) {
      // Group base char + its following diacritics
      int j = i + 1;
      while (j < n && diacriticRange.contains(text[j])) {
        j++;
      }
      final cluster = text.substring(i, j);
      final base = text[i];
      String? ruleCode;

      // 1. Maddah (~) or Alif Madda
      if (base == 'آ' || cluster.contains('\u0653')) {
        ruleCode = 'm';
      }
      // 2. Ghunnah on Noon/Meem with Shadda
      else if ((base == 'ن' || base == 'م') && cluster.contains(shadda)) {
        ruleCode = 'g';
      }
      // 3. Qalqalah on q/t/b/j/d with sukun
      else if (qalqalahLetters.contains(base) && sukunSet.any(cluster.contains)) {
        ruleCode = 'q';
      }
      // 4. Noon sakinah / Tanween rules looking at next Arabic letter
      else if ((base == 'ن' && (sukunSet.any(cluster.contains) || cluster.length == 1)) ||
          tanweenSet.any(cluster.contains)) {
        int k = j;
        while (k < n && (text[k] == ' ' || text[k] == 'ا' && tanweenSet.any(cluster.contains))) {
          k++;
        }
        if (k < n) {
          final nextCh = text[k];
          if (nextCh == 'ب') {
            ruleCode = 'i';
          } else if (idghamGhunnah.contains(nextCh)) {
            ruleCode = 'a';
          } else if (idghamNoGhunnah.contains(nextCh)) {
            ruleCode = 'u';
          } else if (ikhfaLetters.contains(nextCh)) {
            ruleCode = 'f';
          }
        }
      }
      // 5. Meem sakinah before Ba (Ikhfa Shafawi) or Meem (Idgham Shafawi)
      else if (base == 'م' && sukunSet.any(cluster.contains)) {
        int k = j;
        while (k < n && text[k] == ' ') {
          k++;
        }
        if (k < n) {
          if (text[k] == 'ب') {
            ruleCode = 'c';
          } else if (text[k] == 'م') {
            ruleCode = 'w';
          }
        }
      }
      // 6. Hamzat Wasl
      else if (base == 'ٱ') {
        ruleCode = 'h';
      }

      if (ruleCode != null && kRules.containsKey(ruleCode)) {
        foundCodes.add(ruleCode);
        spans.add(TextSpan(
          text: cluster,
          style: baseStyle.copyWith(color: kRules[ruleCode]!.color, fontWeight: FontWeight.w700),
        ));
      } else {
        spans.add(TextSpan(text: cluster, style: baseStyle));
      }
      i = j;
    }
    return (spans, foundCodes.map((c) => kRules[c]!).toList());
  }
}
