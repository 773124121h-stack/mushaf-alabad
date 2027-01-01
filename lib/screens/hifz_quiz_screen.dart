import 'dart:math';
import 'package:flutter/material.dart';
import '../data/madinah_index.dart';
import '../services/quran_data_service.dart';
import '../services/storage_service.dart';

/// شاشة «اختبار الحفظ والمراجعة» — تقرأ مباشرة من آيات المصحف المحفوظة دون إنترنت (0 بايت بيانات إضافية)
class HifzQuizScreen extends StatefulWidget {
  const HifzQuizScreen({super.key});

  @override
  State<HifzQuizScreen> createState() => _HifzQuizScreenState();
}

class _HifzQuizScreenState extends State<HifzQuizScreen> {
  final Random _rng = Random();

  // النطاق: 'all' | 'juz' | 'surah'
  String _scope = 'all';
  int _selectedJuz = 30;
  int _selectedSurah = 18;

  // نوع السؤال: 'next_ayah' | 'which_surah'
  String _mode = 'next_ayah';

  final StorageService _storage = StorageService();
  int _correct = 0;
  int _wrong = 0;
  int _bestScore = 0;
  bool _revealed = false;
  int? _pickedChoiceIdx;

  AyahItem? _promptAyah;
  AyahItem? _nextAyah;
  List<String> _choices = [];
  int _answerIdx = 0;

  @override
  void initState() {
    super.initState();
    _loadBest();
    _loadQuestion();
  }

  Future<void> _loadBest() async {
    final b = await _storage.getHifzBestScore();
    if (mounted) setState(() => _bestScore = b);
  }

  List<AyahItem> _pool() {
    final all = QuranDataService.instance.allAyahs;
    if (all.isEmpty) return const [];
    if (_scope == 'surah') {
      return all.where((a) => a.surah == _selectedSurah).toList();
    }
    if (_scope == 'juz') {
      final int startPage = kJuzStartPages[(_selectedJuz - 1).clamp(0, 29)];
      final int endPage = _selectedJuz < 30 ? kJuzStartPages[_selectedJuz] - 1 : 604;
      return all.where((a) => a.page >= startPage && a.page <= endPage).toList();
    }
    return all;
  }

  String _firstWords(String text, {int count = 4}) {
    final words = text.trim().split(RegExp(r'\s+'));
    if (words.length <= count) return text.trim();
    return '${words.take(count).join(' ')} ...';
  }

  void _loadQuestion() {
    final pool = _pool();
    final all = QuranDataService.instance.allAyahs;
    if (pool.isEmpty || all.isEmpty) {
      setState(() {
        _promptAyah = null;
        _nextAyah = null;
        _choices = [];
      });
      return;
    }

    if (_mode == 'next_ayah') {
      // نختار آية لها آية تالية داخل نفس السورة
      final candidates = pool.where((a) {
        final s = kSurahs[(a.surah - 1).clamp(0, 113)];
        return a.ayah < s.ayahs;
      }).toList();
      if (candidates.isEmpty) {
        setState(() {
          _promptAyah = null;
          _nextAyah = null;
          _choices = [];
        });
        return;
      }
      final prompt = candidates[_rng.nextInt(candidates.length)];
      final next = all.firstWhere(
        (a) => a.surah == prompt.surah && a.ayah == prompt.ayah + 1,
        orElse: () => prompt,
      );
      final correctLabel = _firstWords(next.text);
      final Set<String> opts = {correctLabel};
      int guard = 0;
      while (opts.length < 4 && guard < 60) {
        guard++;
        final d = pool[_rng.nextInt(pool.length)];
        if (d.surah == next.surah && d.ayah == next.ayah) continue;
        final lbl = _firstWords(d.text);
        if (lbl.isNotEmpty) opts.add(lbl);
      }
      final list = opts.toList()..shuffle(_rng);
      setState(() {
        _promptAyah = prompt;
        _nextAyah = next;
        _choices = list;
        _answerIdx = list.indexOf(correctLabel);
        _revealed = false;
        _pickedChoiceIdx = null;
      });
    } else {
      final prompt = pool[_rng.nextInt(pool.length)];
      final correctLabel = 'سورة ${surahNameByNumber(prompt.surah)}';
      final Set<String> opts = {correctLabel};
      int guard = 0;
      while (opts.length < 4 && guard < 60) {
        guard++;
        final s = kSurahs[_rng.nextInt(kSurahs.length)];
        opts.add('سورة ${s.name}');
      }
      final list = opts.toList()..shuffle(_rng);
      setState(() {
        _promptAyah = prompt;
        _nextAyah = null;
        _choices = list;
        _answerIdx = list.indexOf(correctLabel);
        _revealed = false;
        _pickedChoiceIdx = null;
      });
    }
  }

  void _pickChoice(int idx) {
    if (_revealed) return;
    setState(() {
      _pickedChoiceIdx = idx;
      _revealed = true;
      if (idx == _answerIdx) {
        _correct++;
        if (_correct > _bestScore) {
          _bestScore = _correct;
          _storage.saveHifzBestScore(_bestScore);
        }
      } else {
        _wrong++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final targetAyah = _nextAyah ?? _promptAyah;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A241C),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
          title: const Text(
            'اختبار الحفظ والمراجعة',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
          ),
          actions: [
            if (_correct > 0 || _wrong > 0)
              TextButton(
                onPressed: () => setState(() {
                  _correct = 0;
                  _wrong = 0;
                }),
                child: const Text('تصفير', style: TextStyle(color: Color(0xFFE5C158))),
              ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // شريط النتيجة
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10382C),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0x55E5C158)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _ScoreBadge(label: 'صحيح', count: _correct, color: const Color(0xFF66BB6A)),
                      _ScoreBadge(label: 'خطأ', count: _wrong, color: const Color(0xFFEF5350)),
                      _ScoreBadge(
                        label: 'الدقة',
                        count: (_correct + _wrong) == 0 ? 0 : ((_correct * 100) / (_correct + _wrong)).round(),
                        suffix: '%',
                        color: const Color(0xFFE5C158),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // نمط السؤال
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('الآية التي تليها'),
                      selected: _mode == 'next_ayah',
                      selectedColor: const Color(0xFFD4AF37),
                      labelStyle: TextStyle(
                        color: _mode == 'next_ayah' ? const Color(0xFF07261E) : Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                      ),
                      backgroundColor: const Color(0xFF174538),
                      onSelected: (_) {
                        setState(() => _mode = 'next_ayah');
                        _loadQuestion();
                      },
                    ),
                    ChoiceChip(
                      label: const Text('في أي سورة؟'),
                      selected: _mode == 'which_surah',
                      selectedColor: const Color(0xFFD4AF37),
                      labelStyle: TextStyle(
                        color: _mode == 'which_surah' ? const Color(0xFF07261E) : Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                      ),
                      backgroundColor: const Color(0xFF174538),
                      onSelected: (_) {
                        setState(() => _mode = 'which_surah');
                        _loadQuestion();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // النطاق
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('القرآن كاملاً'),
                      selected: _scope == 'all',
                      selectedColor: const Color(0xFF2E7D63),
                      labelStyle: const TextStyle(color: Colors.white, fontSize: 12),
                      backgroundColor: const Color(0xFF13362B),
                      onSelected: (_) {
                        setState(() => _scope = 'all');
                        _loadQuestion();
                      },
                    ),
                    ChoiceChip(
                      label: const Text('جزء محدّد'),
                      selected: _scope == 'juz',
                      selectedColor: const Color(0xFF2E7D63),
                      labelStyle: const TextStyle(color: Colors.white, fontSize: 12),
                      backgroundColor: const Color(0xFF13362B),
                      onSelected: (_) {
                        setState(() => _scope = 'juz');
                        _loadQuestion();
                      },
                    ),
                    ChoiceChip(
                      label: const Text('سورة محدّدة'),
                      selected: _scope == 'surah',
                      selectedColor: const Color(0xFF2E7D63),
                      labelStyle: const TextStyle(color: Colors.white, fontSize: 12),
                      backgroundColor: const Color(0xFF13362B),
                      onSelected: (_) {
                        setState(() => _scope = 'surah');
                        _loadQuestion();
                      },
                    ),
                  ],
                ),
                if (_scope == 'juz') ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    value: _selectedJuz,
                    dropdownColor: const Color(0xFF0E2F25),
                    decoration: InputDecoration(
                      labelText: 'اختر الجزء',
                      labelStyle: const TextStyle(color: Color(0xFFE5C158)),
                      filled: true,
                      fillColor: const Color(0xFF13362B),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    items: List.generate(
                      30,
                      (i) => DropdownMenuItem(
                        value: i + 1,
                        child: Text('الجزء ${i + 1}', style: const TextStyle(color: Colors.white)),
                      ),
                    ),
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _selectedJuz = v);
                      _loadQuestion();
                    },
                  ),
                ],
                if (_scope == 'surah') ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    value: _selectedSurah,
                    dropdownColor: const Color(0xFF0E2F25),
                    decoration: InputDecoration(
                      labelText: 'اختر السورة',
                      labelStyle: const TextStyle(color: Color(0xFFE5C158)),
                      filled: true,
                      fillColor: const Color(0xFF13362B),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    items: kSurahs
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.number,
                            child: Text('${s.number}. سورة ${s.name}', style: const TextStyle(color: Colors.white)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _selectedSurah = v);
                      _loadQuestion();
                    },
                  ),
                ],
                const SizedBox(height: 16),

                // بطاقة السؤال
                if (_promptAyah == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        'لا توجد آيات متاحة لهذا النطاق حالياً.',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF11392D),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0x88D4AF37)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _mode == 'next_ayah'
                              ? 'ما بداية الآية التي تلي هذه الآية؟'
                              : 'في أي سورة وردت هذه الآية؟',
                          style: const TextStyle(
                            color: Color(0xFFE5C158),
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '﴿ ${_promptAyah!.text} ﴾',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            height: 1.9,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // الخيارات الأربعة
                  for (int i = 0; i < _choices.length; i++) ...[
                    Builder(builder: (_) {
                      final bool isCorrect = i == _answerIdx;
                      final bool isPicked = i == _pickedChoiceIdx;
                      Color bg = const Color(0xFF144234);
                      Color border = const Color(0x44E5C158);
                      if (_revealed) {
                        if (isCorrect) {
                          bg = const Color(0xFF1B5E20);
                          border = const Color(0xFF66BB6A);
                        } else if (isPicked && !isCorrect) {
                          bg = const Color(0xFF7F1D1D);
                          border = const Color(0xFFEF5350);
                        }
                      }
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _pickChoice(i),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: border, width: 1.2),
                          ),
                          child: Text(
                            _choices[i],
                            style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.5),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      );
                    }),
                  ],

                  const SizedBox(height: 6),

                  // الإجابة الكاملة بعد الكشف
                  if (_revealed)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0E2F25),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0x6666BB6A)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'سورة ${surahNameByNumber(_promptAyah!.surah)} — الآية ${_promptAyah!.ayah}'
                            '${_nextAyah != null ? " (التالية: ${_nextAyah!.ayah})" : ""}',
                            style: const TextStyle(
                              color: Color(0xFFE5C158),
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          if (_nextAyah != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              '﴿ ${_nextAyah!.text} ﴾',
                              style: const TextStyle(color: Colors.white, fontSize: 16.5, height: 1.8),
                              textAlign: TextAlign.center,
                            ),
                          ],
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFE5C158),
                              side: const BorderSide(color: Color(0x88E5C158)),
                            ),
                            onPressed: () {
                              if (targetAyah != null) {
                                Navigator.pop(context, targetAyah.page);
                              }
                            },
                            icon: const Icon(Icons.menu_book_outlined, size: 18),
                            label: Text('افتحها في المصحف (ص ${targetAyah?.page ?? 1})'),
                          ),
                        ],
                      ),
                    ),

                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (!_revealed)
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFE5C158),
                              side: const BorderSide(color: Color(0x88E5C158)),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: () => setState(() => _revealed = true),
                            child: const Text('اكشف الإجابة'),
                          ),
                        ),
                      if (!_revealed) const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFD4AF37),
                            foregroundColor: const Color(0xFF07261E),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: _loadQuestion,
                          icon: const Icon(Icons.refresh, size: 19),
                          label: const Text('سؤال جديد', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScoreBadge extends StatelessWidget {
  final String label;
  final int count;
  final String suffix;
  final Color color;

  const _ScoreBadge({
    required this.label,
    required this.count,
    this.suffix = '',
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$count$suffix',
          style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
      ],
    );
  }
}
