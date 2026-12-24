import 'dart:math';
import 'package:flutter/material.dart';
import '../data/madinah_index.dart';
import '../services/quran_data_service.dart';

class HifzQuizScreen extends StatefulWidget {
  final int initialPage;
  const HifzQuizScreen({super.key, required this.initialPage});

  @override
  State<HifzQuizScreen> createState() => _HifzQuizScreenState();
}

class _HifzQuizScreenState extends State<HifzQuizScreen> {
  late int _selectedSurah;
  AyahItem? _questionAyah;
  AyahItem? _answerAyah;
  List<AyahItem> _options = [];
  int? _pickedIndex;
  int _score = 0;
  int _total = 0;
  final _rng = Random();

  @override
  void initState() {
    super.initState();
    _selectedSurah = surahForPage(widget.initialPage).number;
    _nextQuestion();
  }

  void _nextQuestion() {
    final ayahs = QuranDataService.instance.allAyahs
        .where((a) => a.surah == _selectedSurah)
        .toList();
    if (ayahs.length < 3) {
      setState(() {
        _questionAyah = null;
        _answerAyah = null;
        _options = [];
      });
      return;
    }
    final qIdx = _rng.nextInt(ayahs.length - 1);
    final q = ayahs[qIdx];
    final ans = ayahs[qIdx + 1];

    final distractors = <AyahItem>[];
    final pool = ayahs.where((a) => a.ayah != ans.ayah && a.ayah != q.ayah).toList()..shuffle(_rng);
    for (final d in pool) {
      distractors.add(d);
      if (distractors.length == 2) break;
    }
    final opts = [ans, ...distractors]..shuffle(_rng);

    setState(() {
      _questionAyah = q;
      _answerAyah = ans;
      _options = opts;
      _pickedIndex = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('اختبار الحفظ'),
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
          actions: [
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text('النتيجة: $_score / $_total', style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<int>(
                value: _selectedSurah,
                decoration: const InputDecoration(
                  labelText: 'اختر السورة للاختبار',
                  border: OutlineInputBorder(),
                ),
                items: kSurahs
                    .map((s) => DropdownMenuItem(
                          value: s.number,
                          child: Text('${s.number}. سورة ${s.name}'),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    _selectedSurah = val;
                    _score = 0;
                    _total = 0;
                    _nextQuestion();
                  }
                },
              ),
              const SizedBox(height: 18),
              if (_questionAyah == null)
                const Expanded(
                  child: Center(child: Text('اختر سورة تحتوي على أكثر من 3 آيات لبدء الاختبار.')),
                )
              else
                Expanded(
                  child: ListView(
                    children: [
                      const Text('ما هي الآية التي تلي هذه الآية مباشرة؟',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0B3B2E))),
                      const SizedBox(height: 10),
                      Card(
                        color: const Color(0xFFF6F1E3),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            '${_questionAyah!.text} ﴿${_questionAyah!.ayah}﴾',
                            style: const TextStyle(fontSize: 20, height: 1.8),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      ...List.generate(_options.length, (idx) {
                        final opt = _options[idx];
                        final isCorrect = opt.ayah == _answerAyah!.ayah;
                        Color? bg;
                        if (_pickedIndex != null) {
                          if (isCorrect) {
                            bg = Colors.green.shade100;
                          } else if (_pickedIndex == idx) {
                            bg = Colors.red.shade100;
                          }
                        }
                        return Card(
                          color: bg,
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            title: Text(opt.text, style: const TextStyle(fontSize: 17, height: 1.6)),
                            onTap: _pickedIndex != null
                                ? null
                                : () {
                                    setState(() {
                                      _pickedIndex = idx;
                                      _total++;
                                      if (isCorrect) _score++;
                                    });
                                  },
                          ),
                        );
                      }),
                      if (_pickedIndex != null) ...[
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0B3B2E),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: _nextQuestion,
                          icon: const Icon(Icons.arrow_forward),
                          label: const Text('السؤال التالي'),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
