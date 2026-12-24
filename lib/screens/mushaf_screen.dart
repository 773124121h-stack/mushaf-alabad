import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../data/madinah_index.dart';
import '../services/audio_service.dart';
import '../services/quran_data_service.dart';
import '../services/storage_service.dart';
import 'hifz_quiz_screen.dart';

class MushafScreen extends StatefulWidget {
  const MushafScreen({super.key});

  @override
  State<MushafScreen> createState() => _MushafScreenState();
}

class _MushafScreenState extends State<MushafScreen> {
  final StorageService _storage = StorageService();
  final MushafAudioService _audio = MushafAudioService();
  late PageController _pageController;

  int _currentPage = 1;
  bool _showBars = true;
  String _readingTheme = 'day'; // day, night, sepia
  List<BookmarkItem> _bookmarks = [];

  // Audio state
  bool _isPlaying = false;
  int _playingIndex = -1;
  int _currentRepeatDone = 0;
  List<AyahItem> _pageAyahs = [];
  StreamSubscription? _completeSub;

  // Tafsir selection
  String _selectedTafsirId = 'ar.muyassar';

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: 0);
    WakelockPlus.enable();
    _initAll();

    _completeSub = _audio.player.onPlayerComplete.listen((_) {
      _handleAyahFinished();
    });
  }

  Future<void> _initAll() async {
    await QuranDataService.instance.init();
    final last = await _storage.getLastPage();
    final theme = await _storage.getReadingTheme();
    final bms = await _storage.getBookmarks();
    if (!mounted) return;
    setState(() {
      _currentPage = last.clamp(1, 604);
      _readingTheme = theme;
      _bookmarks = bms;
      _pageAyahs = QuranDataService.instance.getPageAyahs(_currentPage);
    });
    _pageController.jumpToPage(_currentPage - 1);
  }

  @override
  void dispose() {
    _completeSub?.cancel();
    _audio.dispose();
    _pageController.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  void _goToPage(int page) {
    final target = page.clamp(1, 604);
    _pageController.jumpToPage(target - 1);
  }

  void _onPageChanged(int index) {
    final page = index + 1;
    setState(() {
      _currentPage = page;
      _pageAyahs = QuranDataService.instance.getPageAyahs(page);
      if (!_isPlaying) _playingIndex = -1;
    });
    _storage.saveLastPage(page);
  }

  Future<void> _playFromAyahIndex(int idx) async {
    if (_pageAyahs.isEmpty || idx < 0 || idx >= _pageAyahs.length) return;
    setState(() {
      _isPlaying = true;
      _playingIndex = idx;
      _currentRepeatDone = 0;
    });
    await _audio.playAyah(_pageAyahs[idx]);
  }

  Future<void> _handleAyahFinished() async {
    if (!_isPlaying || !mounted) return;
    _currentRepeatDone++;
    if (_currentRepeatDone < _audio.repeatCount) {
      await _audio.playAyah(_pageAyahs[_playingIndex]);
      return;
    }
    _currentRepeatDone = 0;
    if (_playingIndex + 1 < _pageAyahs.length) {
      await _playFromAyahIndex(_playingIndex + 1);
    } else if (_currentPage < 604) {
      _goToPage(_currentPage + 1);
      await Future.delayed(const Duration(milliseconds: 250));
      if (mounted && _pageAyahs.isNotEmpty) {
        await _playFromAyahIndex(0);
      }
    } else {
      setState(() {
        _isPlaying = false;
        _playingIndex = -1;
      });
    }
  }

  Future<void> _togglePlayPage() async {
    if (_isPlaying) {
      await _audio.stop();
      setState(() {
        _isPlaying = false;
        _playingIndex = -1;
      });
    } else {
      await _playFromAyahIndex(0);
    }
  }

  void _cycleTheme() {
    final next = _readingTheme == 'day'
        ? 'sepia'
        : _readingTheme == 'sepia'
            ? 'night'
            : 'day';
    setState(() => _readingTheme = next);
    _storage.saveReadingTheme(next);
  }

  ColorFilter? _pageColorFilter() {
    if (_readingTheme == 'night') {
      // Soft inverted night filter (dark background, warm off-white ink)
      return const ColorFilter.matrix([
        -0.90, 0, 0, 0, 238,
        0, -0.90, 0, 0, 234,
        0, 0, -0.88, 0, 224,
        0, 0, 0, 1, 0,
      ]);
    }
    if (_readingTheme == 'sepia') {
      return const ColorFilter.matrix([
        0.96, 0, 0, 0, 0,
        0, 0.92, 0, 0, 0,
        0, 0, 0.80, 0, 0,
        0, 0, 0, 1, 0,
      ]);
    }
    return null;
  }

  void _openTafsirSheet() {
    final ayahs = QuranDataService.instance.getPageAyahs(_currentPage);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _readingTheme == 'night' ? const Color(0xFF1A1D1B) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setSheetState) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.72,
              maxChildSize: 0.92,
              minChildSize: 0.4,
              builder: (_, scrollCtrl) {
                return FutureBuilder<Map<String, String>>(
                  future: QuranDataService.instance.loadExtraTafsirForPage(_currentPage, _selectedTafsirId),
                  builder: (_, snap) {
                    final isDark = _readingTheme == 'night';
                    final textColor = isDark ? Colors.white : Colors.black87;
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                          child: Row(
                            children: [
                              const Icon(Icons.menu_book, color: Color(0xFFD4AF37)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButton<String>(
                                  value: _selectedTafsirId,
                                  isExpanded: true,
                                  dropdownColor: isDark ? const Color(0xFF232825) : Colors.white,
                                  style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 15),
                                  items: kTafsirEditions
                                      .map((e) => DropdownMenuItem(value: e.id, child: Text(e.name)))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _selectedTafsirId = v);
                                      setSheetState(() {});
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (snap.connectionState == ConnectionState.waiting)
                          const Expanded(child: Center(child: CircularProgressIndicator()))
                        else if (snap.hasError)
                          Expanded(
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Text('${snap.error}', style: TextStyle(color: textColor)),
                              ),
                            ),
                          )
                        else
                          Expanded(
                            child: ListView.separated(
                              controller: scrollCtrl,
                              padding: const EdgeInsets.all(16),
                              itemCount: ayahs.length,
                              separatorBuilder: (_, __) => const Divider(),
                              itemBuilder: (_, i) {
                                final a = ayahs[i];
                                final tafsir = snap.data?['${a.surah}:${a.ayah}'] ?? a.muyassar;
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Chip(
                                          label: Text('${surahNameByNumber(a.surah)} : ${a.ayah}',
                                              style: const TextStyle(fontSize: 12, color: Colors.white)),
                                          backgroundColor: const Color(0xFF0B3B2E),
                                        ),
                                        const Spacer(),
                                        IconButton(
                                          tooltip: 'استماع من هذه الآية',
                                          icon: const Icon(Icons.play_circle_fill, color: Color(0xFF0B3B2E)),
                                          onPressed: () {
                                            Navigator.pop(ctx);
                                            _playFromAyahIndex(i);
                                          },
                                        ),
                                        IconButton(
                                          tooltip: 'نسخ الآية وتفسيرها',
                                          icon: Icon(Icons.copy, size: 20, color: textColor.withOpacity(0.7)),
                                          onPressed: () {
                                            Clipboard.setData(ClipboardData(text: '${a.text}\n\nالتفسير:\n$tafsir'));
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(content: Text('تم نسخ الآية وتفسيرها')),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                    Text(a.text, style: TextStyle(fontSize: 19, height: 1.8, color: textColor)),
                                    const SizedBox(height: 6),
                                    Text(
                                      tafsir,
                                      style: TextStyle(
                                        fontSize: 15,
                                        height: 1.6,
                                        color: isDark ? Colors.amber.shade100 : Colors.brown.shade800,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                      ],
                    );
                  },
                );
              },
            ),
          );
        });
      },
    );
  }

  void _openReciterSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('اختر القارئ وتكرار الحفظ', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final r in [1, 3, 5, 999])
                      ChoiceChip(
                        label: Text(r == 999 ? 'تكرار مستمر' : 'تكرار $r×'),
                        selected: _audio.repeatCount == r,
                        onSelected: (_) => setS(() => _audio.repeatCount = r),
                      ),
                  ],
                ),
                const Divider(),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: kReciters.map((rec) {
                      final selected = _audio.currentReciter.id == rec.id;
                      return ListTile(
                        leading: Icon(selected ? Icons.check_circle : Icons.headphones, color: const Color(0xFF0B3B2E)),
                        title: Text(rec.name),
                        onTap: () {
                          setState(() => _audio.currentReciter = rec);
                          Navigator.pop(ctx);
                          if (_isPlaying && _playingIndex >= 0) {
                            _playFromAyahIndex(_playingIndex);
                          }
                        },
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  void _openSearchSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        String q = '';
        return StatefulBuilder(builder: (ctx, setS) {
          final results = QuranDataService.instance.search(q);
          return Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.78,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: TextField(
                        autofocus: true,
                        decoration: const InputDecoration(
                          hintText: 'ابحث عن أي آية (بدون تشكيل)...',
                          prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (val) => setS(() => q = val),
                      ),
                    ),
                    Expanded(
                      child: results.isEmpty
                          ? Center(child: Text(q.length < 2 ? 'اكتب كلمتين أو أكثر للبحث الفوري' : 'لا توجد نتائج'))
                          : ListView.separated(
                              itemCount: results.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (_, i) {
                                final a = results[i];
                                return ListTile(
                                  title: Text(a.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                                  subtitle: Text('سورة ${surahNameByNumber(a.surah)} • آية ${a.ayah} • صفحة ${a.page}'),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    _goToPage(a.page);
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        });
      },
    );
  }

  void _openBookmarksSheet() {
    final noteCtrl = TextEditingController();
    String selectedCat = 'ختمة';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('الفواصل المرجعية (الصفحة الحالية: $_currentPage)',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: ['ختمة', 'حفظ', 'مراجعة', 'تدبر'].map((c) {
                    return ChoiceChip(
                      label: Text(c),
                      selected: selectedCat == c,
                      onSelected: (_) => setS(() => selectedCat = c),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    hintText: 'ملاحظة اختيارية (مثلاً: موضع متشابه)...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
                    icon: const Icon(Icons.bookmark_add),
                    label: Text('حفظ فاصل «$selectedCat» على صفحة $_currentPage'),
                    onPressed: () {
                      final bm = BookmarkItem(
                        id: DateTime.now().millisecondsSinceEpoch.toString(),
                        page: _currentPage,
                        category: selectedCat,
                        note: noteCtrl.text.trim(),
                        createdAt: DateTime.now().millisecondsSinceEpoch,
                      );
                      setState(() => _bookmarks.insert(0, bm));
                      setS(() {});
                      _storage.saveBookmarks(_bookmarks);
                      noteCtrl.clear();
                    },
                  ),
                ),
                const Divider(),
                SizedBox(
                  height: 220,
                  child: _bookmarks.isEmpty
                      ? const Center(child: Text('لا توجد فواصل محفوظة بعد'))
                      : ListView.builder(
                          itemCount: _bookmarks.length,
                          itemBuilder: (_, i) {
                            final b = _bookmarks[i];
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFF0B3B2E),
                                child: Text('${b.page}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                              ),
                              title: Text('${b.category} — سورة ${surahForPage(b.page).name}'),
                              subtitle: b.note.isNotEmpty ? Text(b.note) : null,
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red),
                                onPressed: () {
                                  setState(() => _bookmarks.removeAt(i));
                                  setS(() {});
                                  _storage.saveBookmarks(_bookmarks);
                                },
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                _goToPage(b.page);
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  void _openIndexSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTabController(
          length: 2,
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.8,
            child: Column(
              children: [
                const TabBar(
                  labelColor: Color(0xFF0B3B2E),
                  indicatorColor: Color(0xFFD4AF37),
                  tabs: [Tab(text: 'السور (114)'), Tab(text: 'الأجزاء (30)')],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      ListView.separated(
                        itemCount: kSurahs.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final s = kSurahs[i];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFF0B3B2E),
                              child: Text('${s.number}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                            ),
                            title: Text('سورة ${s.name}', style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('${s.type} • ${s.ayahs} آية'),
                            trailing: Text('ص ${s.startPage}'),
                            onTap: () {
                              Navigator.pop(ctx);
                              _goToPage(s.startPage);
                            },
                          );
                        },
                      ),
                      ListView.separated(
                        itemCount: kJuzStartPages.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final p = kJuzStartPages[i];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFFD4AF37),
                              child: Text('${i + 1}', style: const TextStyle(color: Colors.black)),
                            ),
                            title: Text('الجزء ${i + 1}'),
                            subtitle: Text('يبدأ من سورة ${surahForPage(p).name}'),
                            trailing: Text('ص $p'),
                            onTap: () {
                              Navigator.pop(ctx);
                              _goToPage(p);
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = _readingTheme == 'night'
        ? const Color(0xFF121413)
        : _readingTheme == 'sepia'
            ? const Color(0xFFF3EAD8)
            : Colors.white;
    final surah = surahForPage(_currentPage);
    final juz = juzForPage(_currentPage);
    final filter = _pageColorFilter();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Stack(
            children: [
              // Mushaf pages
              GestureDetector(
                onTap: () => setState(() => _showBars = !_showBars),
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: 604,
                  onPageChanged: _onPageChanged,
                  itemBuilder: (_, idx) {
                    final pageNum = idx + 1;
                    final assetPath = 'assets/pages/${pageNum.toString().padLeft(3, '0')}.webp';
                    Widget img = Image.asset(
                      assetPath,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'صفحة $pageNum\n(لم تُضف صورة $assetPath بعد)',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: _readingTheme == 'night' ? Colors.white70 : Colors.black54),
                          ),
                        ),
                      ),
                    );
                    if (filter != null) {
                      img = ColorFiltered(colorFilter: filter, child: img);
                    }
                    return InteractiveViewer(
                      minScale: 1.0,
                      maxScale: 3.0,
                      child: Center(child: img),
                    );
                  },
                ),
              ),

              // Active Ayah highlight bar during playback
              if (_isPlaying && _playingIndex >= 0 && _playingIndex < _pageAyahs.length)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: _showBars ? 72 : 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xEE0B3B2E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFD4AF37)),
                    ),
                    child: Text(
                      '${_pageAyahs[_playingIndex].text} ﴿${_pageAyahs[_playingIndex].ayah}﴾',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.5),
                    ),
                  ),
                ),

              // Top overlay bar
              if (_showBars)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    color: const Color(0xE60B3B2E),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.list, color: Color(0xFFE5C158)),
                          tooltip: 'الفهرس',
                          onPressed: _openIndexSheet,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('سورة ${surah.name}',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                              Text('الجزء $juz • صفحة $_currentPage',
                                  style: const TextStyle(color: Color(0xFFE5C158), fontSize: 12)),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.search, color: Colors.white),
                          tooltip: 'بحث في الآيات',
                          onPressed: _openSearchSheet,
                        ),
                        IconButton(
                          icon: Icon(
                            _readingTheme == 'night'
                                ? Icons.light_mode
                                : _readingTheme == 'sepia'
                                    ? Icons.dark_mode
                                    : Icons.auto_stories,
                            color: Colors.white,
                          ),
                          tooltip: 'الإضاءة النهارية / الورقية / الليلية',
                          onPressed: _cycleTheme,
                        ),
                        IconButton(
                          icon: const Icon(Icons.bookmark, color: Color(0xFFE5C158)),
                          tooltip: 'الفواصل المرجعية',
                          onPressed: _openBookmarksSheet,
                        ),
                      ],
                    ),
                  ),
                ),

              // Bottom overlay bar
              if (_showBars)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    color: const Color(0xE60B3B2E),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _BarBtn(
                          icon: _isPlaying ? Icons.stop_circle : Icons.play_circle,
                          label: _isPlaying ? 'إيقاف' : 'تلاوة',
                          onTap: _togglePlayPage,
                        ),
                        _BarBtn(
                          icon: Icons.record_voice_over,
                          label: 'القارئ',
                          onTap: _openReciterSheet,
                        ),
                        _BarBtn(
                          icon: Icons.menu_book,
                          label: 'التفسير',
                          onTap: _openTafsirSheet,
                        ),
                        _BarBtn(
                          icon: Icons.quiz,
                          label: 'اختبار الحفظ',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => HifzQuizScreen(initialPage: _currentPage)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _BarBtn({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFFE5C158), size: 22),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}
