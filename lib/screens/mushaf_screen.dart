import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../data/madinah_index.dart';
import '../services/audio_service.dart';
import '../services/quran_data_service.dart';
import '../services/storage_service.dart';
import '../services/page_image_service.dart';
import 'khatm_dua_screen.dart';
import 'handwritten_extra_screen.dart';
import 'virtues_screen.dart';
import 'audio_download_screen.dart';

class MushafScreen extends StatefulWidget {
  const MushafScreen({super.key});

  @override
  State<MushafScreen> createState() => _MushafScreenState();
}

class _MushafScreenState extends State<MushafScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final StorageService _storage = StorageService();
  final MushafAudioService _audio = MushafAudioService();
  late PageController _pageController;

  bool _ready = false;
  int _currentPage = 1;
  bool _showBars = true;
  String _readingTheme = 'day'; // day, sepia, mint, night
  bool _hideBorder = false; // إخفاء النقش/الإطار لتكبير الخط
  double _brightness = 1.0; // 0.3 .. 1.0
  bool _splitTafsirMode = false; // الشاشة المقسومة (المصحف فوق والتفسير تحت)
  String _scrollMode = 'horizontal'; // horizontal, vertical_page, vertical_continuous
  bool _showSideRibbon = true; // الشريطة الحمراء للوجه الأيمن/الأيسر
  bool _usePlainEdition = false; // التبديل بين مصحف العابد بدون رسم (افتراضي) وبالرسم
  Timer? _barsAutoHideTimer;
  final ScrollController _continuousScroll = ScrollController();
  Timer? _autoScrollTimer;
  bool _autoScrolling = false;
  double _autoScrollSpeed = 1.5; // pixels per tick
  List<BookmarkItem> _bookmarks = [];

  List<AyahItem> _pageAyahs = [];
  List<AyahBox> _pageBoxes = [];
  AyahItem? _selectedAyah;

  bool _isPlaying = false;
  int _playingIndex = -1;
  AyahItem? _playingAyahItem;
  bool _programmaticTurn = false;
  Timer? _scrollAudioDebounce;
  bool _playingBasmalahFirst = false;
  int _currentRepeatDone = 0;
  StreamSubscription? _completeSub;

  bool _hifzMaskMode = false;
  final Set<String> _revealedAyahKeys = {};

  String _selectedTafsirId = 'ar.muyassar';

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: 0);
    WakelockPlus.enable();
    _initAll();
    _completeSub = _audio.player.onPlayerComplete.listen((_) => _handleAyahFinished());
  }

  Future<void> _initAll() async {
    await PageImageService.instance.init();
    await QuranDataService.instance.init();
    final last = await _storage.getLastPage();
    final theme = await _storage.getReadingTheme();
    final hideB = await _storage.getHideBorder();
    final bright = await _storage.getBrightness();
    final smode = await _storage.getScrollMode();
    final srib = await _storage.getShowRibbon();
    final bms = await _storage.getBookmarks();
    final savedRecId = await _storage.getReciterId();
    final savedOnline = await _storage.getStreamOnline();
    final savedTafsir = await _storage.getTafsirId();
    final savedPlain = await _storage.getUsePlainEdition();
    PageImageService.instance.usePlainEdition = savedPlain;
    if (savedRecId != null) {
      for (final r in kReciters) {
        if (r.id == savedRecId) {
          _audio.currentReciter = r;
          break;
        }
      }
    }
    _audio.streamOnlineMode = savedOnline;
    if (!mounted) return;
    setState(() {
      _currentPage = last.clamp(1, 604);
      _readingTheme = theme;
      _hideBorder = hideB;
      _brightness = bright.clamp(0.3, 1.0);
      _scrollMode = smode;
      _showSideRibbon = srib;
      _selectedTafsirId = savedTafsir;
      _usePlainEdition = savedPlain;
      _bookmarks = bms;
      _loadPageMeta(_currentPage);
      _ready = true;
    });
    _pageController.jumpToPage(_currentPage - 1);
    _scheduleBarsAutoHide();
  }

  void _loadPageMeta(int page) {
    _pageAyahs = QuranDataService.instance.getPageAyahs(page);
    _pageBoxes = QuranDataService.instance.getPageBoxes(page, useRasm: _usePlainEdition);
  }

  @override
  void dispose() {
    _completeSub?.cancel();
    _audio.dispose();
    _scrollAudioDebounce?.cancel();
    _barsAutoHideTimer?.cancel();
    _autoScrollTimer?.cancel();
    _continuousScroll.dispose();
    _pageController.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  void _scheduleBarsAutoHide() {
    _barsAutoHideTimer?.cancel();
    if (!_showBars) return;
    _barsAutoHideTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      if (_showBars && _selectedAyah == null && !_splitTafsirMode) {
        setState(() => _showBars = false);
      }
    });
  }

  double _continuousPageExtent(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    return w * (_hideBorder ? 1.585 : 1.525);
  }

  void _goToPage(int page) {
    final target = page.clamp(1, 604);
    if (_scrollMode == 'vertical_continuous') {
      final pageHeight = _continuousPageExtent(context);
      if (_continuousScroll.hasClients) {
        _continuousScroll.jumpTo((target - 1) * pageHeight);
      }
      _onPageChanged(target - 1);
    } else if (_pageController.hasClients) {
      _pageController.jumpToPage(target - 1);
    }
  }

  void _setScrollMode(String mode) {
    _stopAutoScroll();
    setState(() => _scrollMode = mode);
    _storage.saveScrollMode(mode);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _goToPage(_currentPage);
    });
  }

  void _toggleAutoScroll() {
    if (_autoScrolling) {
      _stopAutoScroll();
    } else {
      setState(() => _autoScrolling = true);
      _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 30), (_) {
        if (!_continuousScroll.hasClients) return;
        final next = _continuousScroll.offset + _autoScrollSpeed;
        if (next >= _continuousScroll.position.maxScrollExtent) {
          _stopAutoScroll();
        } else {
          _continuousScroll.jumpTo(next);
        }
      });
    }
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    if (_autoScrolling && mounted) {
      setState(() => _autoScrolling = false);
    }
  }

  void _onPageChanged(int index) {
    final page = index + 1;
    final bool wasProgrammatic = _programmaticTurn;
    _programmaticTurn = false;
    setState(() {
      _currentPage = page;
      _selectedAyah = null;
      _revealedAyahKeys.clear();
      _loadPageMeta(page);
      if (!_isPlaying) {
        _playingIndex = -1;
        _playingAyahItem = null;
      }
    });
    _storage.saveLastPage(page);
    // إذا قلب المستخدم الصفحة يدوياً أثناء التلاوة -> ينتقل القارئ والتظليل تلقائياً لأول آية في الصفحة الجديدة
    if (_isPlaying && !wasProgrammatic && _pageAyahs.isNotEmpty) {
      _playFromAyahIndex(0);
    }
  }

  String _ayahKey(int s, int a) => '$s:$a';

  Future<File> _stampMushafWatermark(File srcFile, int pageNum, String surahName) async {
    try {
      final bytes = await srcFile.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final ui.Image img = frame.image;
      final int w = img.width;
      final int h = img.height;
      const int footerH = 68;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w.toDouble(), (h + footerH).toDouble()));
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w.toDouble(), (h + footerH).toDouble()),
        Paint()..color = const Color(0xFFFFFFFF),
      );
      canvas.drawImage(img, Offset.zero, Paint());

      // شريط توقيع «مصحف العابد» الأنيق أسفل الصفحة دون المساس بأي حرف من الآيات
      canvas.drawRect(
        Rect.fromLTWH(0, h.toDouble(), w.toDouble(), footerH.toDouble()),
        Paint()..color = const Color(0xFF0B3B2E),
      );
      canvas.drawRect(
        Rect.fromLTWH(0, h.toDouble(), w.toDouble(), 3.0),
        Paint()..color = const Color(0xFFD4AF37),
      );

      final tp = TextPainter(
        text: TextSpan(
          text: 'مصحف العابد  •  سورة $surahName  •  صفحة $pageNum',
          style: const TextStyle(
            color: Color(0xFFE5C158),
            fontSize: 26,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: w.toDouble() - 32);
      tp.paint(
        canvas,
        Offset((w - tp.width) / 2, h + (footerH - tp.height) / 2),
      );

      final picture = recorder.endRecording();
      final outImg = await picture.toImage(w, h + footerH);
      final pngData = await outImg.toByteData(format: ui.ImageByteFormat.png);
      if (pngData != null) {
        final tmpDir = await getTemporaryDirectory();
        final branded = File('${tmpDir.path}/mushaf_alabad_p${pageNum}_shared.png');
        await branded.writeAsBytes(pngData.buffer.asUint8List());
        return branded;
      }
    } catch (_) {}
    return srcFile;
  }

  Future<void> _shareCurrentPage() async {
    try {
      final rawFile = await PageImageService.instance.getShareablePageFile(_currentPage);
      if (rawFile == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تجهيز صورة الصفحة للمشاركة')));
        }
        return;
      }
      final surah = surahForPage(_currentPage);
      final brandedFile = await _stampMushafWatermark(rawFile, _currentPage, surah.name);
      await Share.shareXFiles(
        [XFile(brandedFile.path)],
        text: 'صفحة $_currentPage — سورة ${surah.name} | من تطبيق مصحف العابد',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذرت مشاركة الصفحة: $e')));
      }
    }
  }

  Future<void> _playFromAyahIndex(int idx, {bool skipBasmalah = false}) async {
    if (_pageAyahs.isEmpty || idx < 0 || idx >= _pageAyahs.length) return;
    final item = _pageAyahs[idx];
    final bool needBasmalah = !skipBasmalah && item.ayah == 1 && item.surah != 1 && item.surah != 9;
    setState(() {
      _isPlaying = true;
      _playingIndex = idx;
      _playingAyahItem = item;
      _playingBasmalahFirst = needBasmalah;
      _currentRepeatDone = 0;
      if (_hifzMaskMode) {
        _revealedAyahKeys.add(_ayahKey(item.surah, item.ayah));
      }
    });
    final AyahItem toPlay = needBasmalah
        ? AyahItem(surah: 1, ayah: 1, page: 1, text: 'بسم الله الرحمن الرحيم', clean: 'بسم الله الرحمن الرحيم', muyassar: '')
        : item;
    final err = await _audio.playAyah(toPlay);
    if (err != null && mounted) {
      setState(() {
        _isPlaying = false;
        _playingIndex = -1;
        _playingAyahItem = null;
        _playingBasmalahFirst = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Future<void> _handleAyahFinished() async {
    if (!_isPlaying || !mounted) return;
    if (_playingBasmalahFirst) {
      _playingBasmalahFirst = false;
      if (_playingIndex >= 0 && _playingIndex < _pageAyahs.length) {
        await _playFromAyahIndex(_playingIndex, skipBasmalah: true);
      }
      return;
    }
    _currentRepeatDone++;
    if (_currentRepeatDone < _audio.repeatCount) {
      await _audio.playAyah(_pageAyahs[_playingIndex]);
      return;
    }
    _currentRepeatDone = 0;
    if (_selectedAyah != null) setState(() => _selectedAyah = null);
    if (_playingIndex + 1 < _pageAyahs.length) {
      await _playFromAyahIndex(_playingIndex + 1);
    } else if (_currentPage < 604) {
      _programmaticTurn = true;
      _goToPage(_currentPage + 1);
      await Future.delayed(const Duration(milliseconds: 280));
      if (mounted && _pageAyahs.isNotEmpty) {
        await _playFromAyahIndex(0);
      }
    } else {
      setState(() {
        _isPlaying = false;
        _playingIndex = -1;
        _playingAyahItem = null;
      });
    }
  }

  Future<void> _togglePlayPage() async {
    if (_isPlaying) {
      await _audio.stop();
      setState(() {
        _isPlaying = false;
        _playingIndex = -1;
        _playingAyahItem = null;
      });
    } else {
      int startIdx = 0;
      if (_selectedAyah != null) {
        final found = _pageAyahs.indexWhere(
          (a) => a.surah == _selectedAyah!.surah && a.ayah == _selectedAyah!.ayah,
        );
        if (found >= 0) startIdx = found;
      }
      await _playFromAyahIndex(startIdx);
    }
  }

  void _revealNextHifzAyah() {
    for (final a in _pageAyahs) {
      final k = _ayahKey(a.surah, a.ayah);
      if (!_revealedAyahKeys.contains(k)) {
        setState(() => _revealedAyahKeys.add(k));
        return;
      }
    }
  }

  AyahBox? _hitTestAyah(Offset localPos, Size boxSize, List<AyahBox> boxes) {
    if (boxSize.width <= 0 || boxSize.height <= 0) return null;
    final nx = localPos.dx / boxSize.width;
    final ny = localPos.dy / boxSize.height;
    for (final b in boxes) {
      for (final r in b.rects) {
        if (r.inflate(0.008).contains(Offset(nx, ny))) return b;
      }
    }
    return null;
  }

  void _setTheme(String mode) {
    setState(() => _readingTheme = mode);
    _storage.saveReadingTheme(mode);
  }

  void _toggleBorder() {
    setState(() => _hideBorder = !_hideBorder);
    _storage.saveHideBorder(_hideBorder);
  }

  ColorFilter? _pageColorFilter() {
    if (_readingTheme == 'night') {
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
    if (_readingTheme == 'mint') {
      return const ColorFilter.matrix([
        0.88, 0, 0, 0, 0,
        0, 0.96, 0, 0, 0,
        0, 0, 0.90, 0, 0,
        0, 0, 0, 1, 0,
      ]);
    }
    return null;
  }

  Color _pageBgColor() {
    switch (_readingTheme) {
      case 'night':
        return const Color(0xFF121413);
      case 'sepia':
        return const Color(0xFFF3EAD8);
      case 'mint':
        return const Color(0xFFE7F3EA);
      default:
        return Colors.white;
    }
  }

  void _copyAyah(AyahItem a, {required bool withTashkeel, String? tafsir}) {
    final text = withTashkeel ? a.text : QuranDataService.stripDiacritics(a.text);
    final ref = '﴿$text﴾ [${surahNameByNumber(a.surah)}: ${a.ayah}]';
    final full = tafsir != null ? '$ref\n\nالتفسير:\n$tafsir' : ref;
    Clipboard.setData(ClipboardData(text: full));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(withTashkeel ? 'تم النسخ بالتشكيل' : 'تم النسخ بدون تشكيل')),
    );
  }

  void _openTafsirSheet({AyahItem? focusAyah}) {
    final ayahs = focusAyah != null ? [focusAyah] : QuranDataService.instance.getPageAyahs(_currentPage);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _readingTheme == 'night' ? const Color(0xFF1A1D1B) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        bool downloadingTafsir = false;
        return StatefulBuilder(builder: (ctx, setSheetState) {
          final isDark = _readingTheme == 'night';
          final textColor = isDark ? Colors.white : Colors.black87;
          return Directionality(
            textDirection: TextDirection.rtl,
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: focusAyah != null ? 0.58 : 0.74,
              maxChildSize: 0.92,
              minChildSize: 0.38,
              builder: (_, scrollCtrl) {
                return FutureBuilder<Map<String, String>>(
                  future: QuranDataService.instance.loadExtraTafsirForPage(_currentPage, _selectedTafsirId),
                  builder: (_, snap) {
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                          child: Row(
                            children: [
                              const Icon(Icons.menu_book, color: Color(0xFFD4AF37)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButton<String>(
                                  value: _selectedTafsirId,
                                  isExpanded: true,
                                  dropdownColor: isDark ? const Color(0xFF232825) : Colors.white,
                                  style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 14),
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
                              if (_selectedTafsirId != 'ar.muyassar')
                                FutureBuilder<bool>(
                                  future: QuranDataService.instance.isFullTafsirDownloaded(_selectedTafsirId),
                                  builder: (_, dlSnap) {
                                    final downloaded = dlSnap.data == true;
                                    if (downloadingTafsir) {
                                      return const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      );
                                    }
                                    return IconButton(
                                      tooltip: downloaded ? 'منزّل للعمل دون نت' : 'تنزيل التفسير كاملاً دون نت',
                                      icon: Icon(
                                        downloaded ? Icons.download_done : Icons.download,
                                        color: downloaded ? Colors.green : const Color(0xFFD4AF37),
                                      ),
                                      onPressed: downloaded
                                          ? null
                                          : () async {
                                              setSheetState(() => downloadingTafsir = true);
                                              try {
                                                await QuranDataService.instance.downloadFullTafsir(_selectedTafsirId);
                                                if (mounted) {
                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    const SnackBar(content: Text('تم تنزيل التفسير كاملاً للعمل دون إنترنت')),
                                                  );
                                                }
                                              } catch (e) {
                                                if (mounted) {
                                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                                                }
                                              } finally {
                                                setSheetState(() => downloadingTafsir = false);
                                              }
                                            },
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                        if (snap.connectionState == ConnectionState.waiting)
                          const Expanded(child: Center(child: CircularProgressIndicator()))
                        else if (snap.hasError)
                          Expanded(child: Center(child: Text('${snap.error}', style: TextStyle(color: textColor))))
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
                                final pageIdx = _pageAyahs.indexWhere((x) => x.surah == a.surah && x.ayah == a.ayah);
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
                                          icon: const Icon(Icons.play_circle_fill, color: Color(0xFF0B3B2E)),
                                          onPressed: () {
                                            Navigator.pop(ctx);
                                            if (pageIdx >= 0) _playFromAyahIndex(pageIdx);
                                          },
                                        ),
                                        PopupMenuButton<String>(
                                          icon: Icon(Icons.copy, size: 20, color: textColor.withOpacity(0.75)),
                                          onSelected: (v) {
                                            if (v == 'tashkeel') _copyAyah(a, withTashkeel: true);
                                            if (v == 'plain') _copyAyah(a, withTashkeel: false);
                                            if (v == 'with_tafsir') _copyAyah(a, withTashkeel: true, tafsir: tafsir);
                                          },
                                          itemBuilder: (_) => const [
                                            PopupMenuItem(value: 'tashkeel', child: Text('نسخ بالتشكيل')),
                                            PopupMenuItem(value: 'plain', child: Text('نسخ بدون تشكيل')),
                                            PopupMenuItem(value: 'with_tafsir', child: Text('نسخ مع التفسير')),
                                          ],
                                        ),
                                      ],
                                    ),
                                    Text(a.text, style: TextStyle(fontSize: 19, height: 1.8, color: textColor)),
                                    const SizedBox(height: 8),
                                    Text(
                                      tafsir,
                                      style: TextStyle(
                                        fontSize: 15,
                                        height: 1.7,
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
    final currentSurah = surahForPage(_currentPage);
    String? downloadingReciterId;
    int dlDone = 0;
    int dlTotal = 1;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.84,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('القراء (20 قارئاً) وإدارة التنزيل',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      Switch(
                        value: _audio.streamOnlineMode,
                        activeColor: const Color(0xFF0B3B2E),
                        onChanged: (v) {
                          setState(() => _audio.streamOnlineMode = v);
                          _storage.saveStreamOnline(v);
                          setS(() {});
                        },
                      ),
                      Text(_audio.streamOnlineMode ? 'بالنت' : 'أوفلاين', style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final r in [1, 3, 5, 999])
                        ChoiceChip(
                          label: Text(r == 999 ? 'تكرار ∞' : 'تكرار $r×'),
                          selected: _audio.repeatCount == r,
                          onSelected: (_) => setS(() => _audio.repeatCount = r),
                        ),
                    ],
                  ),
                  if (downloadingReciterId != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('جاري تنزيل سورة ${currentSurah.name}: $dlDone / $dlTotal آية...',
                              style: const TextStyle(fontSize: 12, color: Color(0xFF0B3B2E))),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(value: dlDone / dlTotal),
                        ],
                      ),
                    ),
                  const Divider(),
                  Expanded(
                    child: ListView.separated(
                      itemCount: kReciters.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final rec = kReciters[i];
                        final selected = _audio.currentReciter.id == rec.id;
                        return FutureBuilder<int>(
                          future: _audio.countDownloadedInSurah(rec, currentSurah.number),
                          builder: (_, cntSnap) {
                            final downloadedCount = cntSnap.data ?? 0;
                            final isFullSurah = downloadedCount >= currentSurah.ayahs;
                            return ListTile(
                              dense: true,
                              leading: Icon(
                                selected ? Icons.check_circle : Icons.headphones,
                                color: selected ? const Color(0xFF0B3B2E) : Colors.grey,
                              ),
                              title: Text(rec.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                '${rec.style} • سورة ${currentSurah.name}: ${isFullSurah ? "منزّلة بالكامل ✓" : "$downloadedCount / ${currentSurah.ayahs} آية"}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      isFullSurah ? Icons.download_done : Icons.download,
                                      color: isFullSurah ? Colors.green : const Color(0xFF0B3B2E),
                                    ),
                                    onPressed: downloadingReciterId != null
                                        ? null
                                        : () async {
                                            setS(() {
                                              downloadingReciterId = rec.id;
                                              dlDone = 0;
                                              dlTotal = currentSurah.ayahs;
                                            });
                                            try {
                                              await _audio.downloadSurah(rec, currentSurah, onProgress: (d, t) {
                                                setS(() {
                                                  dlDone = d;
                                                  dlTotal = t;
                                                });
                                              });
                                            } finally {
                                              setS(() => downloadingReciterId = null);
                                            }
                                          },
                                  ),
                                  if (downloadedCount > 0)
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                      onPressed: () async {
                                        await _audio.deleteReciterDownloads(rec);
                                        setS(() {});
                                      },
                                    ),
                                ],
                              ),
                              onTap: () {
                                setState(() => _audio.currentReciter = rec);
                                _storage.saveReciterId(rec.id);
                                Navigator.pop(ctx);
                                if (_isPlaying && _playingIndex >= 0) _playFromAyahIndex(_playingIndex);
                              },
                            );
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
      }),
    );
  }

  List<SurahInfo> _matchSurahsByVoiceOrText(String raw) {
    var cleaned = QuranDataService.normalizeArabic(raw)
        .replaceAll('اريد ', '')
        .replaceAll('افتح ', '')
        .replaceAll('سوره ', '')
        .replaceAll('سورة ', '')
        .trim();
    if (cleaned.length < 2) return const [];
    final noAl = cleaned.startsWith('ال') ? cleaned.substring(2) : cleaned;
    final out = <SurahInfo>[];
    for (final s in kSurahs) {
      final sn = QuranDataService.normalizeArabic(s.name);
      final snNoAl = sn.startsWith('ال') ? sn.substring(2) : sn;
      if (sn == cleaned || snNoAl == noAl || sn.contains(cleaned) || (noAl.length >= 2 && snNoAl.contains(noAl))) {
        out.add(s);
      }
    }
    return out.take(5).toList();
  }

  void _openSearchSheet({bool startVoiceImmediately = false}) {
    final ctrl = TextEditingController();
    final speech = stt.SpeechToText();
    bool listening = false;
    bool voiceInitStarted = false;
    String voiceStatus = 'اضغط الميكروفون وانطق اسم السورة أو اتلُ بداية الآية (يعمل دون نت عند توفر حزمة العربية)';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        String q = '';
        return StatefulBuilder(builder: (ctx, setS) {
          Future<void> toggleVoice() async {
            if (listening) {
              await speech.stop();
              if (ctx.mounted) {
                setS(() {
                  listening = false;
                  voiceStatus = 'تم إيقاف الاستماع';
                });
              }
              return;
            }
            final ok = await speech.initialize(
              onStatus: (st) {
                if ((st == 'done' || st == 'notListening') && ctx.mounted) {
                  setS(() => listening = false);
                }
              },
              onError: (err) {
                if (ctx.mounted) {
                  setS(() {
                    listening = false;
                    voiceStatus = 'تعذر التعرف الصوتي — تأكد من إذن الميكروفون أو حزمة العربية دون إنترنت';
                  });
                }
              },
            );
            if (!ok) {
              if (ctx.mounted) {
                setS(() => voiceStatus = 'التعرف الصوتي غير متاح على هذا الجهاز أو يحتاج إذن الميكروفون');
              }
              return;
            }
            if (ctx.mounted) {
              setS(() {
                listening = true;
                voiceStatus = 'جاري الاستماع الآن... انطق اسم السورة أو اتلُ الآية';
              });
            }
            // Prefer on-device offline Arabic recognition first; Android automatically uses offline pack if installed
            await speech.listen(
              localeId: 'ar_SA',
              listenMode: stt.ListenMode.search,
              partialResults: true,
              onDevice: false,
              onResult: (res) {
                if (!ctx.mounted) return;
                final spoken = res.recognizedWords.trim();
                if (spoken.isNotEmpty) {
                  ctrl.text = spoken;
                  ctrl.selection = TextSelection.fromPosition(TextPosition(offset: spoken.length));
                  setS(() {
                    q = spoken;
                    if (res.finalResult) {
                      listening = false;
                      voiceStatus = 'تم التعرف: «$spoken»';
                    }
                  });
                }
              },
            );
          }

          if (startVoiceImmediately && !voiceInitStarted) {
            voiceInitStarted = true;
            Future.microtask(toggleVoice);
          }

          final matchedSurahs = _matchSurahsByVoiceOrText(q);
          final results = QuranDataService.instance.search(q);

          return Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.82,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: ctrl,
                              autofocus: !startVoiceImmediately,
                              decoration: InputDecoration(
                                hintText: 'ابحث بكتابة أو بنطق اسم السورة أو الآية...',
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: q.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.clear, size: 18),
                                        onPressed: () {
                                          ctrl.clear();
                                          setS(() => q = '');
                                        },
                                      )
                                    : null,
                                border: const OutlineInputBorder(),
                              ),
                              onChanged: (val) => setS(() => q = val),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Material(
                            color: listening ? Colors.red.shade700 : const Color(0xFF0B3B2E),
                            shape: const CircleBorder(),
                            child: IconButton(
                              tooltip: listening ? 'إيقاف الاستماع' : 'بحث صوتي',
                              icon: Icon(
                                listening ? Icons.stop : Icons.mic,
                                color: const Color(0xFFE5C158),
                              ),
                              onPressed: toggleVoice,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      child: Row(
                        children: [
                          Icon(
                            listening ? Icons.graphic_eq : Icons.mic_none,
                            size: 16,
                            color: listening ? Colors.red.shade700 : const Color(0xFF0B3B2E),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              voiceStatus,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: listening ? Colors.red.shade700 : Colors.black54,
                                fontWeight: listening ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (matchedSurahs.isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        color: const Color(0x180B3B2E),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: matchedSurahs.map((s) {
                            return ActionChip(
                              avatar: const Icon(Icons.menu_book, size: 16, color: Color(0xFFE5C158)),
                              backgroundColor: const Color(0xFF0B3B2E),
                              label: Text('سورة ${s.name} (ص ${s.startPage})',
                                  style: const TextStyle(color: Colors.white, fontSize: 12)),
                              onPressed: () {
                                speech.stop();
                                Navigator.pop(ctx);
                                _goToPage(s.startPage);
                              },
                            );
                          }).toList(),
                        ),
                      ),
                    const Divider(height: 1),
                    Expanded(
                      child: results.isEmpty
                          ? Center(
                              child: Text(
                                q.length < 2
                                    ? 'اكتب أو اضغط الميكروفون وانطق اسم السورة أو بداية الآية'
                                    : (matchedSurahs.isNotEmpty ? 'اختر السورة من الأعلى' : 'لا توجد نتائج مطابقة'),
                                textAlign: TextAlign.center,
                              ),
                            )
                          : ListView.separated(
                              itemCount: results.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (_, i) {
                                final a = results[i];
                                return ListTile(
                                  title: Text(a.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                                  subtitle: Text('سورة ${surahNameByNumber(a.surah)} • آية ${a.ayah} • صفحة ${a.page}'),
                                  onTap: () {
                                    speech.stop();
                                    Navigator.pop(ctx);
                                    _goToPage(a.page);
                                    Future.delayed(const Duration(milliseconds: 220), () {
                                      if (mounted) setState(() => _selectedAyah = a);
                                    });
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
    ).whenComplete(() {
      speech.stop();
      ctrl.dispose();
    });
  }

  void _openBookmarksSheet({String? prefillNote}) {
    final noteCtrl = TextEditingController(text: prefillNote ?? '');
    String selectedCat = 'حفظ';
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
                Text('الفواصل المرجعية (صفحة $_currentPage)',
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
                    hintText: 'ملاحظة اختيارية...',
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

  void _openPagesDownloadDialog() {
    bool downloading = false;
    int done = PageImageService.instance.countOfflinePages();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('تنزيل صفحات المصحف (604 صفحة)'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('الصفحات المتوفرة دون إنترنت حالياً: $done / 604'),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: done / 604.0, color: const Color(0xFF0B3B2E)),
                  const SizedBox(height: 8),
                  const Text(
                    'يمكنك التوقف في أي وقت واستكمال التنزيل لاحقاً دون إعادة ما تم حفظه.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    if (downloading) PageImageService.instance.cancelDownloadAll();
                    Navigator.pop(ctx);
                  },
                  child: Text(downloading ? 'إيقاف وإغلاق' : 'إغلاق'),
                ),
                if (!downloading && done < 604)
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
                    onPressed: () async {
                      setD(() => downloading = true);
                      await PageImageService.instance.downloadAllPages(
                        onProgress: (d, t) {
                          if (ctx.mounted) setD(() => done = d);
                        },
                      );
                      if (ctx.mounted) setD(() => downloading = false);
                    },
                    child: const Text('بدء التنزيل'),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _toWesternDigits(String s) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    const fa = '۰۱۲۳۴۵۶۷۸۹';
    var out = s;
    for (int i = 0; i < 10; i++) {
      out = out.replaceAll(ar[i], '$i').replaceAll(fa[i], '$i');
    }
    return out;
  }

  int? _resolveQuickJumpPage(String raw) {
    final cleaned = _toWesternDigits(raw).trim();
    if (cleaned.isEmpty) return null;
    final norm = QuranDataService.normalizeArabic(cleaned);
    final numMatch = RegExp(r'\d+').firstMatch(cleaned);
    final numVal = numMatch != null ? int.tryParse(numMatch.group(0)!) : null;

    if (numVal != null) {
      if (norm.contains('جزء') || norm.startsWith('ج ')) {
        if (numVal >= 1 && numVal <= 30) return kJuzStartPages[numVal - 1];
      }
      if (norm.contains('حزب') || norm.startsWith('ح ')) {
        if (numVal >= 1 && numVal <= 60) return kHizbStartPages[numVal - 1];
      }
      if (norm.contains('صفح') || norm.contains('ص ') || RegExp(r'^\d+$').hasMatch(cleaned)) {
        if (numVal >= 1 && numVal <= 604) return numVal;
      }
      if (norm.contains('سور') && numVal >= 1 && numVal <= 114) {
        return kSurahs[numVal - 1].startPage;
      }
    }

    final surahQuery = norm.replaceFirst(RegExp(r'^سوره\s*'), '').trim();
    if (surahQuery.isNotEmpty) {
      for (final s in kSurahs) {
        if (QuranDataService.normalizeArabic(s.name) == surahQuery) return s.startPage;
      }
      for (final s in kSurahs) {
        if (QuranDataService.normalizeArabic(s.name).contains(surahQuery)) return s.startPage;
      }
    }
    return null;
  }

  List<MapEntry<String, int>> _quickJumpSuggestions(String raw) {
    final cleaned = _toWesternDigits(raw).trim();
    if (cleaned.isEmpty) return const [];
    final norm = QuranDataService.normalizeArabic(cleaned);
    final res = <MapEntry<String, int>>[];
    final numMatch = RegExp(r'\d+').firstMatch(cleaned);
    final numVal = numMatch != null ? int.tryParse(numMatch.group(0)!) : null;

    if (numVal != null) {
      if (numVal >= 1 && numVal <= 604) {
        final s = surahForPage(numVal);
        res.add(MapEntry('صفحة $numVal — سورة ${s.name}', numVal));
      }
      if (numVal >= 1 && numVal <= 30) {
        res.add(MapEntry('الجزء $numVal (صفحة ${kJuzStartPages[numVal - 1]})', kJuzStartPages[numVal - 1]));
      }
      if (numVal >= 1 && numVal <= 60) {
        res.add(MapEntry('الحزب $numVal (صفحة ${kHizbStartPages[numVal - 1]})', kHizbStartPages[numVal - 1]));
      }
      if (numVal >= 1 && numVal <= 114) {
        final s = kSurahs[numVal - 1];
        res.add(MapEntry('سورة ${s.name} ($numVal) — صفحة ${s.startPage}', s.startPage));
      }
    }

    final surahQuery = norm.replaceFirst(RegExp(r'^سوره\s*'), '').trim();
    if (surahQuery.isNotEmpty && !RegExp(r'^\d+$').hasMatch(cleaned)) {
      for (final s in kSurahs) {
        if (QuranDataService.normalizeArabic(s.name).contains(surahQuery)) {
          res.add(MapEntry('سورة ${s.name} (${s.type}) — صفحة ${s.startPage}', s.startPage));
          if (res.length >= 6) break;
        }
      }
    }
    return res;
  }

  Widget _buildDrawer() {
    final surah = surahForPage(_currentPage);
    final juz = juzForPage(_currentPage);
    final hizb = hizbForPage(_currentPage);
    final quickCtrl = TextEditingController();
    return Drawer(
      backgroundColor: const Color(0xFF0E2921),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          children: [
            const ListTile(
              leading: Icon(Icons.auto_stories, color: Color(0xFFE5C158), size: 30),
              title: Text('مصحف العابد', style: TextStyle(color: Color(0xFFE5C158), fontSize: 20, fontWeight: FontWeight.bold)),
              subtitle: Text('مصحف مخطوط بالرسم العثماني', style: TextStyle(color: Colors.white70, fontSize: 12)),
            ),
            const Divider(color: Color(0x55D4AF37)),
            // فهرس ذكي بالكتابة: اسم السورة، رقم الصفحة، الجزء، أو الحزب
            StatefulBuilder(
              builder: (ctx, setJumpState) {
                final suggestions = _quickJumpSuggestions(quickCtrl.text);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: quickCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      textInputAction: TextInputAction.go,
                      decoration: InputDecoration(
                        hintText: 'اكتب سورة أو صفحة أو جزء أو حزب...',
                        hintStyle: const TextStyle(color: Colors.white54, fontSize: 12),
                        prefixIcon: const Icon(Icons.manage_search, color: Color(0xFFE5C158), size: 20),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.arrow_circle_left, color: Color(0xFFE5C158)),
                          onPressed: () {
                            final p = _resolveQuickJumpPage(quickCtrl.text);
                            if (p != null) {
                              Navigator.pop(context);
                              _goToPage(p);
                            }
                          },
                        ),
                        filled: true,
                        fillColor: const Color(0xFF143C30),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0x55D4AF37)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0x55D4AF37)),
                        ),
                      ),
                      onChanged: (_) => setJumpState(() {}),
                      onSubmitted: (val) {
                        final p = _resolveQuickJumpPage(val);
                        if (p != null) {
                          Navigator.pop(context);
                          _goToPage(p);
                        }
                      },
                    ),
                    if (suggestions.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF143C30),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0x55D4AF37)),
                        ),
                        child: Column(
                          children: suggestions
                              .map(
                                (item) => ListTile(
                                  dense: true,
                                  visualDensity: const VisualDensity(vertical: -3),
                                  leading: const Icon(Icons.menu_book, color: Color(0xFFE5C158), size: 16),
                                  title: Text(item.key, style: const TextStyle(color: Colors.white, fontSize: 12)),
                                  onTap: () {
                                    Navigator.pop(context);
                                    _goToPage(item.value);
                                  },
                                ),
                              )
                              .toList(),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            // قوائم منسدلة للفهرس: السورة / الجزء / الحزب / الصفحة
            Row(
              children: [
                Expanded(
                  child: _DrawerDropdown<int>(
                    label: 'السورة',
                    value: surah.number,
                    items: kSurahs.map((s) => DropdownMenuItem(value: s.number, child: Text(s.name, overflow: TextOverflow.ellipsis))).toList(),
                    onChanged: (v) {
                      if (v != null) {
                        Navigator.pop(context);
                        _goToPage(kSurahs[v - 1].startPage);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _DrawerDropdown<int>(
                    label: 'الجزء',
                    value: juz,
                    items: List.generate(30, (i) => DropdownMenuItem(value: i + 1, child: Text('الجزء ${i + 1}'))),
                    onChanged: (v) {
                      if (v != null) {
                        Navigator.pop(context);
                        _goToPage(kJuzStartPages[v - 1]);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _DrawerDropdown<int>(
                    label: 'الحزب',
                    value: hizb,
                    items: List.generate(60, (i) => DropdownMenuItem(value: i + 1, child: Text('الحزب ${i + 1}'))),
                    onChanged: (v) {
                      if (v != null) {
                        Navigator.pop(context);
                        _goToPage(kHizbStartPages[v - 1]);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _DrawerDropdown<int>(
                    label: 'الصفحة',
                    value: _currentPage,
                    items: List.generate(604, (i) => DropdownMenuItem(value: i + 1, child: Text('صفحة ${i + 1}'))),
                    onChanged: (v) {
                      if (v != null) {
                        Navigator.pop(context);
                        _goToPage(v);
                      }
                    },
                  ),
                ),
              ],
            ),
            const Divider(color: Color(0x33FFFFFF)),
            _DrawerTile(icon: Icons.search, title: 'بحث في نصوص الآيات', onTap: () { Navigator.pop(context); _openSearchSheet(); }),
            _DrawerTile(icon: Icons.mic, title: 'البحث الصوتي (سورة أو آية)', onTap: () { Navigator.pop(context); _openSearchSheet(startVoiceImmediately: true); }),
            _DrawerTile(icon: Icons.bookmark, title: 'العلامات المرجعية', onTap: () { Navigator.pop(context); _openBookmarksSheet(); }),
            _DrawerTile(icon: Icons.splitscreen, title: _splitTafsirMode ? 'إغلاق الشاشة المقسومة للتفسير' : 'عرض التفسير أسفل الصفحة', onTap: () {
              Navigator.pop(context);
              setState(() => _splitTafsirMode = !_splitTafsirMode);
            }),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('نسخة المصحف:', style: TextStyle(color: Color(0xFFE5C158), fontSize: 12, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      _ThemeChip(
                        label: 'بدون رسم (تلقائي)',
                        selected: !_usePlainEdition,
                        onTap: () {
                          setState(() {
                            _usePlainEdition = false;
                            PageImageService.instance.usePlainEdition = false;
                            _loadPageMeta(_currentPage);
                          });
                          _storage.saveUsePlainEdition(false);
                        },
                      ),
                      _ThemeChip(
                        label: 'مصحف العابد بالرسم',
                        selected: _usePlainEdition,
                        onTap: () {
                          setState(() {
                            _usePlainEdition = true;
                            PageImageService.instance.usePlainEdition = true;
                            _loadPageMeta(_currentPage);
                          });
                          _storage.saveUsePlainEdition(true);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(color: Color(0x33FFFFFF)),
            _DrawerTile(icon: Icons.crop_free, title: _hideBorder ? 'إظهار النقش والإطار الزخرفي' : 'إخفاء النقش (تكبير الخط)', onTap: () {
              Navigator.pop(context);
              _toggleBorder();
            }),
            _DrawerTile(icon: Icons.share, title: 'مشاركة الصفحة القرآنية كصورة', onTap: () {
              Navigator.pop(context);
              _shareCurrentPage();
            }),
            _DrawerTile(icon: Icons.record_voice_over, title: 'اختيار القارئ والتكرار', onTap: () { Navigator.pop(context); _openReciterSheet(); }),
            _DrawerTile(icon: Icons.download_for_offline, title: 'تنزيل التلاوات (من سورة إلى سورة)', onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => AudioDownloadScreen(audioService: _audio, currentSurah: surahForPage(_currentPage).number)));
            }),
            if (!PageImageService.instance.isBundledOffline)
              _DrawerTile(
                icon: Icons.cloud_download,
                title: 'تنزيل صفحات المصحف (دون نت)',
                onTap: () {
                  Navigator.pop(context);
                  _openPagesDownloadDialog();
                },
              ),
            _DrawerTile(icon: Icons.menu_book, title: 'التفاسير وتنزيلها', onTap: () { Navigator.pop(context); _openTafsirSheet(); }),
            _DrawerTile(icon: Icons.volunteer_activism, title: 'دعاء ختم القرآن (بخط الكاتب)', onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => HandwrittenExtraScreen(
                    title: 'دعاء ختم القرآن الكريم',
                    fileNames: const ['pdf_610.webp', 'pdf_611.webp'],
                    readingTheme: _readingTheme,
                    textFallbackAction: IconButton(
                      tooltip: 'عرض النص المقروء',
                      icon: const Icon(Icons.article_outlined),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => KhatmDuaScreen(readingTheme: _readingTheme)),
                        );
                      },
                    ),
                  ),
                ),
              );
            }),
            _DrawerTile(icon: Icons.auto_awesome, title: 'أسماء الله الحسنى (بخط الكاتب)', onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => HandwrittenExtraScreen(
                    title: 'أسماء الله الحسنى',
                    fileNames: const ['pdf_612.webp'],
                    readingTheme: _readingTheme,
                  ),
                ),
              );
            }),
            _DrawerTile(icon: Icons.info_outline, title: 'تعريف بمصحف العابد وروايته', onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => HandwrittenExtraScreen(
                    title: 'تعريف بمصحف العابد وروايته',
                    fileNames: const ['pdf_616.webp', 'pdf_613.webp'],
                    readingTheme: _readingTheme,
                  ),
                ),
              );
            }),
            _DrawerTile(icon: Icons.rule, title: 'اصطلاحات الضبط وعلامات الوقف', onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => HandwrittenExtraScreen(
                    title: 'اصطلاحات الضبط وعلامات الوقف',
                    fileNames: const ['pdf_614.webp'],
                    readingTheme: _readingTheme,
                  ),
                ),
              );
            }),
            _DrawerTile(icon: Icons.list_alt, title: 'فهرس السور المصوّر (بخط الكاتب)', onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => HandwrittenExtraScreen(
                    title: 'فهرس أسماء السور والمكي والمدني',
                    fileNames: const ['pdf_615.webp'],
                    readingTheme: _readingTheme,
                  ),
                ),
              );
            }),
            _DrawerTile(icon: Icons.favorite_outline, title: 'فضل قراءة القرآن', onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => VirtuesScreen(readingTheme: _readingTheme)));
            }),
            const Divider(color: Color(0x33FFFFFF)),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text('طريقة تمرير الصفحات:', style: TextStyle(color: Color(0xFFE5C158), fontSize: 13)),
            ),
            Wrap(
              spacing: 6,
              children: [
                _ThemeChip(label: 'يمين - يسار', selected: _scrollMode == 'horizontal', onTap: () => _setScrollMode('horizontal')),
                _ThemeChip(label: 'عمودي صفحات', selected: _scrollMode == 'vertical_page', onTap: () => _setScrollMode('vertical_page')),
                _ThemeChip(label: 'عمودي متصل', selected: _scrollMode == 'vertical_continuous', onTap: () => _setScrollMode('vertical_continuous')),
              ],
            ),
            SwitchListTile(
              dense: true,
              activeColor: const Color(0xFFE5C158),
              title: const Text('شريطة الوجه الأيمن / الأيسر', style: TextStyle(color: Colors.white, fontSize: 13)),
              value: _showSideRibbon,
              onChanged: (v) {
                setState(() => _showSideRibbon = v);
                _storage.saveShowRibbon(v);
              },
            ),
            const Divider(color: Color(0x33FFFFFF)),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text('خلفية الصفحة:', style: TextStyle(color: Color(0xFFE5C158), fontSize: 13)),
            ),
            Wrap(
              spacing: 6,
              children: [
                _ThemeChip(label: 'أبيض', selected: _readingTheme == 'day', onTap: () => _setTheme('day')),
                _ThemeChip(label: 'كريمي', selected: _readingTheme == 'sepia', onTap: () => _setTheme('sepia')),
                _ThemeChip(label: 'أخضر هادئ', selected: _readingTheme == 'mint', onTap: () => _setTheme('mint')),
                _ThemeChip(label: 'ليلي', selected: _readingTheme == 'night', onTap: () => _setTheme('night')),
              ],
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  const Icon(Icons.brightness_6, color: Color(0xFFE5C158), size: 18),
                  const SizedBox(width: 8),
                  const Text('سطوع الشاشة', style: TextStyle(color: Colors.white, fontSize: 13)),
                  Expanded(
                    child: Slider(
                      value: _brightness,
                      min: 0.3,
                      max: 1.0,
                      activeColor: const Color(0xFFE5C158),
                      onChanged: (v) {
                        setState(() => _brightness = v);
                        _storage.saveBrightness(v);
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Divider(color: Color(0x1FFFFFFF)),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'تصميم التطبيق: حذيفة زايد',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0x55FFFFFF), fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSplitTafsirPanel(AyahItem? activeAyah) {
    final isDark = _readingTheme == 'night';
    final bg = isDark ? const Color(0xFF181C1A) : const Color(0xFFEBF5FB);
    final fg = isDark ? Colors.white : Colors.black87;
    final ayahs = activeAyah != null ? [activeAyah] : _pageAyahs;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: const Border(top: BorderSide(color: Color(0xFFD4AF37), width: 1.5)),
      ),
      child: Column(
        children: [
          Container(
            color: const Color(0xFF0B3B2E),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: Row(
              children: [
                const Icon(Icons.menu_book, color: Color(0xFFE5C158), size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    kTafsirEditions.firstWhere((e) => e.id == _selectedTafsirId, orElse: () => kTafsirEditions.first).name,
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.settings, color: Color(0xFFE5C158), size: 18),
                  onPressed: () => _openTafsirSheet(),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, color: Colors.white, size: 18),
                  onPressed: () => setState(() => _splitTafsirMode = false),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<Map<String, String>>(
              future: QuranDataService.instance.loadExtraTafsirForPage(_currentPage, _selectedTafsirId),
              builder: (_, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                return ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  itemCount: ayahs.length,
                  separatorBuilder: (_, __) => const Divider(height: 14),
                  itemBuilder: (_, i) {
                    final a = ayahs[i];
                    final t = snap.data?['${a.surah}:${a.ayah}'] ?? a.muyassar;
                    return Text(
                      '( ${a.ayah} )  $t',
                      style: TextStyle(fontSize: 16, height: 1.7, color: fg),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _jumpAudioToHit(int pageNum, AyahBox hit) {
    if (pageNum != _currentPage) {
      setState(() {
        _currentPage = pageNum;
        _loadPageMeta(pageNum);
      });
      _storage.saveLastPage(pageNum);
    }
    final idx = _pageAyahs.indexWhere((a) => a.surah == hit.surah && a.ayah == hit.ayah);
    if (idx >= 0) {
      _playFromAyahIndex(idx);
    }
  }

  Widget _buildPageCard(int pageNum, ColorFilter? filter, AyahItem? playingAyah, {required bool continuous}) {
    final boxes = pageNum == _currentPage ? _pageBoxes : QuranDataService.instance.getPageBoxes(pageNum, useRasm: _usePlainEdition);

    Widget img = PageImageService.instance.buildPageImage(pageNum);
    if (filter != null) img = ColorFiltered(colorFilter: filter, child: img);

    Widget pageStack = AspectRatio(
      aspectRatio: 1000 / 1400,
      child: LayoutBuilder(
        builder: (_, constraints) {
          final sz = Size(constraints.maxWidth, constraints.maxHeight);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              if (_hifzMaskMode) {
                final hit = _hitTestAyah(details.localPosition, sz, boxes);
                if (hit != null) {
                  final key = _ayahKey(hit.surah, hit.ayah);
                  setState(() {
                    if (_revealedAyahKeys.contains(key)) {
                      _revealedAyahKeys.remove(key);
                    } else {
                      _revealedAyahKeys.add(key);
                    }
                  });
                  return;
                }
              }
              setState(() {
                if (_selectedAyah != null) {
                  _selectedAyah = null;
                } else {
                  _showBars = !_showBars;
                }
              });
              if (_showBars) {
                _scheduleBarsAutoHide();
              } else {
                _barsAutoHideTimer?.cancel();
              }
            },
            onLongPressStart: (details) {
              final hit = _hitTestAyah(details.localPosition, sz, boxes);
              if (hit != null) {
                final found = QuranDataService.instance.findAyah(pageNum, hit.surah, hit.ayah);
                if (found != null) {
                  HapticFeedback.mediumImpact();
                  setState(() {
                    _selectedAyah = found;
                    _showBars = true;
                  });
                  if (_isPlaying) {
                    _jumpAudioToHit(pageNum, hit);
                  }
                }
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                img,
                CustomPaint(
                  painter: _AyahOverlayPainter(
                    boxes: boxes,
                    playingKey: playingAyah != null ? _ayahKey(playingAyah.surah, playingAyah.ayah) : null,
                    selectedKey: _selectedAyah != null ? _ayahKey(_selectedAyah!.surah, _selectedAyah!.ayah) : null,
                    hifzMaskMode: _hifzMaskMode,
                    revealedKeys: _revealedAyahKeys,
                    isNight: _readingTheme == 'night',
                    innerBox: QuranDataService.instance.getPageInnerBox(pageNum, useRasm: _usePlainEdition),
                    outerBox: QuranDataService.instance.getPageOuterBox(pageNum, useRasm: _usePlainEdition),
                    hideBorder: _hideBorder,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    Widget cropBox(double left, double top, double right, double bottom) {
      final double l = left.clamp(0.0, 0.45);
      final double r = right.clamp(0.55, 1.0);
      final double t = top.clamp(0.0, 0.45);
      final double b = bottom.clamp(0.55, 1.0);
      final double wf = (r - l).clamp(0.35, 1.0);
      final double hf = (b - t).clamp(0.35, 1.0);
      final double ax = wf >= 0.999 ? 0.0 : ((2.0 * l) / (1.0 - wf)) - 1.0;
      final double ay = hf >= 0.999 ? 0.0 : ((2.0 * t) / (1.0 - hf)) - 1.0;
      return ClipRect(
        child: Align(
          alignment: Alignment(ax.clamp(-1.0, 1.0), ay.clamp(-1.0, 1.0)),
          widthFactor: wf,
          heightFactor: hf,
          child: SizedBox(width: 1000, height: 1400, child: pageStack),
        ),
      );
    }

    final bool isOpening = pageNum == 1 || pageNum == 2;
    final Rect innerBox = QuranDataService.instance.getPageInnerBox(pageNum, useRasm: _usePlainEdition);
    final Rect outerBox = QuranDataService.instance.getPageOuterBox(pageNum, useRasm: _usePlainEdition);

    // 1. وضع التمرير العمودي المتواصل (ارتفاع موحد 100% يمنع أي انحراف في اسم السورة ورقم الصفحة)
    if (continuous) {
      final double screenW = MediaQuery.of(context).size.width;
      final double pageH = _continuousPageExtent(context);
      if (isOpening) {
        final openingCropped = cropBox(outerBox.left, outerBox.top, outerBox.right, outerBox.bottom);
        return SizedBox(
          width: screenW,
          height: pageH,
          child: FittedBox(fit: BoxFit.contain, child: openingCropped),
        );
      }
      if (_hideBorder) {
        // نص صافٍ 100% بدون أي طرف إطار جانبي أو فاصل متعرج
        final cleanInner = cropBox(
          innerBox.left + 0.001,
          innerBox.top + 0.001,
          innerBox.right - 0.001,
          innerBox.bottom - 0.001,
        );
        return SizedBox(
          width: screenW,
          height: pageH,
          child: Column(
            children: [
              Expanded(
                child: SizedBox(
                  width: screenW,
                  child: FittedBox(fit: BoxFit.fill, child: cleanInner),
                ),
              ),
              Container(height: 1.0, color: const Color(0x44D4AF37)),
            ],
          ),
        );
      } else {
        // الإطار الزخرفي كامل ومتزن وملتصق تماماً بين الصفحات (فراغ 0px)
        final balancedOuter = cropBox(outerBox.left, outerBox.top, outerBox.right, outerBox.bottom);
        return SizedBox(
          width: screenW,
          height: pageH,
          child: FittedBox(fit: BoxFit.fill, child: balancedOuter),
        );
      }
    }

    final bool isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;

    // 2. وضع التكبير (عند النقر مرتين): إخفاء الإطار تماماً 100% دون ظهور أي طرف منه
    if (_hideBorder) {
      final Widget cleanInner = isOpening
          ? cropBox(innerBox.left, innerBox.top, innerBox.right, innerBox.bottom)
          : cropBox(
              innerBox.left + 0.001,
              innerBox.top + 0.001,
              innerBox.right - 0.001,
              innerBox.bottom - 0.001,
            );
      if (_splitTafsirMode || isLandscape) {
        return SingleChildScrollView(
          padding: _splitTafsirMode
              ? EdgeInsets.only(bottom: MediaQuery.of(context).size.height * 0.40)
              : const EdgeInsets.symmetric(vertical: 8),
          child: SizedBox(
            width: MediaQuery.of(context).size.width,
            child: FittedBox(fit: BoxFit.fitWidth, child: cleanInner),
          ),
        );
      }
      return InteractiveViewer(
        minScale: 1.0,
        maxScale: 3.0,
        child: SizedBox.expand(
          child: FittedBox(
            fit: isOpening ? BoxFit.contain : BoxFit.fill,
            child: cleanInner,
          ),
        ),
      );
    }

    // 3. الوضع العادي الافتراضي: الصفحة بإطارها الكامل بكافة تفاصيله تملأ واجهة الهاتف تماماً
    final Widget fullFrame = cropBox(outerBox.left, outerBox.top, outerBox.right, outerBox.bottom);
    if (_splitTafsirMode || isLandscape) {
      return SingleChildScrollView(
        padding: _splitTafsirMode
            ? EdgeInsets.only(bottom: MediaQuery.of(context).size.height * 0.40)
            : const EdgeInsets.symmetric(vertical: 6),
        child: SizedBox(
          width: MediaQuery.of(context).size.width,
          child: FittedBox(fit: BoxFit.fitWidth, child: fullFrame),
        ),
      );
    }

    return InteractiveViewer(
      minScale: 1.0,
      maxScale: 3.0,
      child: SizedBox.expand(
        child: FittedBox(
          fit: isOpening ? BoxFit.contain : BoxFit.fill,
          child: fullFrame,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surah = surahForPage(_currentPage);
    final juz = juzForPage(_currentPage);
    final filter = _pageColorFilter();
    final AyahItem? playingAyah = _isPlaying ? _playingAyahItem : null;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: _pageBgColor(),
        drawer: _buildDrawer(),
        body: !_ready
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E)))
            : SafeArea(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) {
              if (_showBars) _scheduleBarsAutoHide();
            },
            child: Stack(
            children: [
              Positioned.fill(
                child: _scrollMode == 'vertical_continuous'
                    ? NotificationListener<ScrollNotification>(
                        onNotification: (n) {
                          if (n is ScrollUpdateNotification && _continuousScroll.hasClients) {
                            final pageH = _continuousPageExtent(context);
                            if (pageH > 0) {
                              final est = ((_continuousScroll.offset + pageH * 0.4) / pageH).floor() + 1;
                              if (est >= 1 && est <= 604 && est != _currentPage) {
                                setState(() {
                                  _currentPage = est;
                                  _loadPageMeta(est);
                                });
                                _storage.saveLastPage(est);
                                if (_isPlaying && !_programmaticTurn) {
                                  _scrollAudioDebounce?.cancel();
                                  _scrollAudioDebounce = Timer(const Duration(milliseconds: 400), () {
                                    if (mounted && _isPlaying && _pageAyahs.isNotEmpty) {
                                      final alreadyOnPage = _playingAyahItem != null && _playingAyahItem!.page == _currentPage;
                                      if (!alreadyOnPage) _playFromAyahIndex(0);
                                    }
                                  });
                                }
                              }
                            }
                          }
                          return false;
                        },
                        child: ListView.builder(
                          controller: _continuousScroll,
                          itemExtent: _continuousPageExtent(context),
                          padding: _splitTafsirMode
                              ? EdgeInsets.only(bottom: MediaQuery.of(context).size.height * 0.40)
                              : EdgeInsets.zero,
                          itemCount: 604,
                          itemBuilder: (_, idx) => _buildPageCard(idx + 1, filter, playingAyah, continuous: true),
                        ),
                      )
                    : PageView.builder(
                        controller: _pageController,
                        scrollDirection: _scrollMode == 'vertical_page' ? Axis.vertical : Axis.horizontal,
                        itemCount: 604,
                        onPageChanged: _onPageChanged,
                        itemBuilder: (_, idx) => _buildPageCard(idx + 1, filter, playingAyah, continuous: false),
                      ),
              ),

              // لوحة التفسير العائمة فوق أسفل الصفحة دون ضغط أو تصغير حجم صفحة المصحف
              if (_splitTafsirMode)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: MediaQuery.of(context).size.height * 0.36,
                  child: Material(
                    elevation: 14,
                    child: _buildSplitTafsirPanel(_selectedAyah ?? playingAyah),
                  ),
                ),

              // Auto-scroll controls in continuous vertical mode
              if (_scrollMode == 'vertical_continuous' && _showBars)
                Positioned(
                  left: 12,
                  right: 12,
                  top: 62,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xEB0B3B2E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFD4AF37)),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(_autoScrolling ? Icons.pause_circle : Icons.play_circle, color: const Color(0xFFE5C158)),
                          onPressed: _toggleAutoScroll,
                        ),
                        const Text('تمرير تلقائي', style: TextStyle(color: Colors.white, fontSize: 12)),
                        Expanded(
                          child: Slider(
                            value: _autoScrollSpeed,
                            min: 0.5,
                            max: 4.5,
                            activeColor: const Color(0xFFE5C158),
                            onChanged: (v) => setState(() => _autoScrollSpeed = v),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Hifz on-page masking controls
              if (_hifzMaskMode)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: (_showBars && !_splitTafsirMode) ? 72 : 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xF00B3B2E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFD4AF37)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        TextButton.icon(
                          onPressed: _revealNextHifzAyah,
                          icon: const Icon(Icons.visibility, color: Color(0xFFE5C158), size: 18),
                          label: const Text('الآية التالية', style: TextStyle(color: Colors.white, fontSize: 12)),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() => _revealedAyahKeys.clear()),
                          icon: const Icon(Icons.visibility_off, color: Colors.white70, size: 18),
                          label: const Text('إخفاء الكل', style: TextStyle(color: Colors.white, fontSize: 12)),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() {
                            for (final a in _pageAyahs) {
                              _revealedAyahKeys.add(_ayahKey(a.surah, a.ayah));
                            }
                          }),
                          icon: const Icon(Icons.remove_red_eye_outlined, color: Colors.white70, size: 18),
                          label: const Text('كشف الكل', style: TextStyle(color: Colors.white, fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                ),

              // Selected Ayah action bar on Long Press
              if (_selectedAyah != null)
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: (_showBars && !_splitTafsirMode) ? 74 : 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xF50B3B2E),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFD4AF37), width: 1.4),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'سورة ${surahNameByNumber(_selectedAyah!.surah)} • آية ${_selectedAyah!.ayah}',
                                style: const TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ),
                            GestureDetector(
                              onTap: () { setState(() => _selectedAyah = null); _scheduleBarsAutoHide(); },
                              child: const Icon(Icons.close, color: Colors.white70, size: 18),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          alignment: WrapAlignment.center,
                          children: [
                            _ActionPill(
                              icon: Icons.play_arrow,
                              label: 'تلاوة',
                              onTap: () {
                                final idx = _pageAyahs.indexWhere(
                                  (a) => a.surah == _selectedAyah!.surah && a.ayah == _selectedAyah!.ayah,
                                );
                                if (idx >= 0) _playFromAyahIndex(idx);
                              },
                            ),
                            _ActionPill(
                              icon: Icons.menu_book,
                              label: 'تفسيرها',
                              onTap: () => _openTafsirSheet(focusAyah: _selectedAyah),
                            ),
                            _ActionPill(
                              icon: Icons.copy,
                              label: 'نسخ بتشكيل',
                              onTap: () => _copyAyah(_selectedAyah!, withTashkeel: true),
                            ),
                            _ActionPill(
                              icon: Icons.content_copy,
                              label: 'بدون تشكيل',
                              onTap: () => _copyAyah(_selectedAyah!, withTashkeel: false),
                            ),
                            _ActionPill(
                              icon: Icons.bookmark_add,
                              label: 'فاصل',
                              onTap: () => _openBookmarksSheet(
                                prefillNote: 'سورة ${surahNameByNumber(_selectedAyah!.surah)} آية ${_selectedAyah!.ayah}',
                              ),
                            ),
                          ],
                        ),
                      ],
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
                    color: const Color(0xEB0B3B2E),
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.menu, color: Color(0xFFE5C158)),
                          tooltip: 'القائمة الرئيسية',
                          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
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
                          icon: Icon(_hideBorder ? Icons.fit_screen : Icons.crop_free, color: Colors.white),
                          tooltip: _hideBorder ? 'إظهار النقش' : 'إخفاء النقش وتكبير الخط',
                          onPressed: _toggleBorder,
                        ),
                        IconButton(
                          icon: const Icon(Icons.share, color: Colors.white),
                          tooltip: 'مشاركة الصفحة',
                          onPressed: _shareCurrentPage,
                        ),
                        IconButton(
                          icon: const Icon(Icons.mic, color: Color(0xFFE5C158)),
                          tooltip: 'بحث صوتي',
                          onPressed: () => _openSearchSheet(startVoiceImmediately: true),
                        ),
                        IconButton(
                          icon: const Icon(Icons.search, color: Colors.white),
                          tooltip: 'بحث',
                          onPressed: _openSearchSheet,
                        ),
                        IconButton(
                          icon: const Icon(Icons.bookmark, color: Color(0xFFE5C158)),
                          tooltip: 'الفواصل',
                          onPressed: () => _openBookmarksSheet(),
                        ),
                      ],
                    ),
                  ),
                ),

              // Bottom overlay bar
              if (_showBars && !_splitTafsirMode)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    color: const Color(0xEB0B3B2E),
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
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
                          label: 'القراء',
                          onTap: _openReciterSheet,
                        ),
                        _BarBtn(
                          icon: Icons.splitscreen,
                          label: 'تفسير مقسوم',
                          onTap: () => setState(() => _splitTafsirMode = true),
                        ),
                        _BarBtn(
                          icon: _hifzMaskMode ? Icons.visibility_off : Icons.school,
                          label: _hifzMaskMode ? 'إنهاء التسميع' : 'اختبار الحفظ',
                          active: _hifzMaskMode,
                          onTap: () => setState(() {
                            _hifzMaskMode = !_hifzMaskMode;
                            _revealedAyahKeys.clear();
                            _selectedAyah = null;
                          }),
                        ),
                      ],
                    ),
                  ),
                ),

              // شريطة الوجه الأيمن (أعلى اليسار) والوجه الأيسر (أعلى اليمين) - ظاهرة دائماً في الوضع العادي وملء الشاشة
              if (_showSideRibbon)
                Positioned(
                  top: _showBars ? 58 : 0,
                  left: _currentPage.isOdd ? 0 : null,
                  right: _currentPage.isOdd ? null : 0,
                  child: IgnorePointer(
                    child: const _PageSideRibbon(),
                  ),
                ),

              // Smooth in-app brightness dimmer overlay (pass-through touches)
              if (_brightness < 0.99)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      color: Colors.black.withOpacity((1.0 - _brightness).clamp(0.0, 0.7)),
                    ),
                  ),
                ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

class _AyahOverlayPainter extends CustomPainter {
  final List<AyahBox> boxes;
  final String? playingKey;
  final String? selectedKey;
  final bool hifzMaskMode;
  final Set<String> revealedKeys;
  final bool isNight;
  final Rect innerBox;
  final Rect outerBox;
  final bool hideBorder;

  // مواضع السجدات الـ 15 في المصحف الشريف (رواية حفص عن عاصم)
  static const Set<String> kSajdahKeys = {
    '7:206', '13:15', '16:50', '17:109', '19:58',
    '22:18', '22:77', '25:60', '27:26', '32:15',
    '38:24', '41:38', '53:62', '84:21', '96:19',
  };

  // مواضع السكتات اللطيفة في رواية حفص عن عاصم
  static const Map<String, String> kSaktahLabels = {
    '18:1': 'سكتة لطيفة',
    '36:52': 'سكتة لطيفة',
    '75:27': 'سكتة لطيفة',
    '83:14': 'سكتة لطيفة',
    '69:28': 'سكتة جائزة',
  };

  _AyahOverlayPainter({
    required this.boxes,
    required this.playingKey,
    required this.selectedKey,
    required this.hifzMaskMode,
    required this.revealedKeys,
    required this.isNight,
    required this.innerBox,
    required this.outerBox,
    required this.hideBorder,
  });

  void _drawMarkerBadge(
    Canvas canvas,
    Size size,
    Rect anchorRect,
    String label,
    Color bgColor,
    Color borderColor,
    Color textColor,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.bold,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();

    final double padX = 8;
    final double padY = 4;
    final double bw = tp.width + padX * 2;
    final double bh = tp.height + padY * 2;
    final double leftAnchor = (hideBorder ? innerBox.left : outerBox.left) * size.width + 4;
    final double topY = (anchorRect.top + (anchorRect.height - bh) / 2)
        .clamp(innerBox.top * size.height + 2, innerBox.bottom * size.height - bh - 2);
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(leftAnchor, topY, bw, bh),
      const Radius.circular(10),
    );
    canvas.drawRRect(badgeRect, Paint()..color = bgColor);
    canvas.drawRRect(
      badgeRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    tp.paint(canvas, Offset(leftAnchor + padX, topY + padY));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final playPaint = Paint()..color = const Color(0x4AD4AF37);
    final selectPaint = Paint()..color = const Color(0x4D1E88E5);
    final maskPaint = Paint()..color = isNight ? const Color(0xF41A201D) : const Color(0xF4EFE7D5);
    final maskBorder = Paint()
      ..color = const Color(0x88D4AF37)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final sajdahUnderline = Paint()
      ..color = const Color(0xBB0B3B2E)
      ..strokeWidth = 2.4;
    final saktahUnderline = Paint()
      ..color = const Color(0xBB8E1C1C)
      ..strokeWidth = 2.4;

    for (final box in boxes) {
      final key = '${box.surah}:${box.ayah}';
      final isPlaying = key == playingKey;
      final isSelected = key == selectedKey;
      final isMasked = hifzMaskMode && !revealedKeys.contains(key);
      final isSajdah = kSajdahKeys.contains(key);
      final saktahLabel = kSaktahLabels[key];

      if (!isPlaying && !isSelected && !isMasked && !isSajdah && saktahLabel == null) continue;

      Rect? firstRect;
      Rect? lastRect;
      for (final nr in box.rects) {
        final r = Rect.fromLTWH(
          nr.left * size.width,
          nr.top * size.height,
          nr.width * size.width,
          nr.height * size.height,
        );
        firstRect ??= r;
        lastRect = r;
        final rr = RRect.fromRectAndRadius(r, const Radius.circular(4));
        if (isMasked) {
          canvas.drawRRect(rr, maskPaint);
          canvas.drawRRect(rr, maskBorder);
        } else if (isPlaying) {
          canvas.drawRRect(rr, playPaint);
        } else if (isSelected) {
          canvas.drawRRect(rr, selectPaint);
        }

        if (!isMasked && isSajdah) {
          canvas.drawLine(Offset(r.left, r.bottom - 1), Offset(r.right, r.bottom - 1), sajdahUnderline);
        } else if (!isMasked && saktahLabel != null) {
          canvas.drawLine(Offset(r.left, r.bottom - 1), Offset(r.right, r.bottom - 1), saktahUnderline);
        }
      }

      if (!isMasked && isSajdah && lastRect != null) {
        _drawMarkerBadge(
          canvas,
          size,
          lastRect,
          '۩ سجدة',
          const Color(0xE80B3B2E),
          const Color(0xFFE5C158),
          const Color(0xFFFFE082),
        );
      }
      if (!isMasked && saktahLabel != null && firstRect != null) {
        _drawMarkerBadge(
          canvas,
          size,
          firstRect,
          saktahLabel,
          const Color(0xE87A1C1C),
          const Color(0xFFFFD54F),
          const Color(0xFFFFFFFF),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AyahOverlayPainter old) =>
      old.playingKey != playingKey ||
      old.selectedKey != selectedKey ||
      old.hifzMaskMode != hifzMaskMode ||
      old.revealedKeys.length != revealedKeys.length ||
      old.isNight != isNight ||
      old.hideBorder != hideBorder ||
      old.boxes != boxes;
}

class _BarBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  const _BarBtn({required this.icon, required this.label, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: active
            ? BoxDecoration(color: const Color(0x33D4AF37), borderRadius: BorderRadius.circular(10))
            : null,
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

class _ActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionPill({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: const Color(0xFF145241), borderRadius: BorderRadius.circular(20)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFFE5C158), size: 15),
            const SizedBox(width: 4),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  const _DrawerTile({required this.icon, required this.title, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      leading: Icon(icon, color: const Color(0xFFE5C158), size: 20),
      title: Text(title, style: const TextStyle(color: Colors.white, fontSize: 14)),
      onTap: onTap,
    );
  }
}

class _DrawerDropdown<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  const _DrawerDropdown({required this.label, required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF143D31),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x55D4AF37)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          dropdownColor: const Color(0xFF143D31),
          style: const TextStyle(color: Colors.white, fontSize: 13),
          iconEnabledColor: const Color(0xFFE5C158),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _ThemeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _ThemeChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 12, color: selected ? Colors.black : Colors.white)),
      selected: selected,
      selectedColor: const Color(0xFFE5C158),
      backgroundColor: const Color(0xFF143D31),
      onSelected: (_) => onTap(),
    );
  }
}


class _PageSideRibbon extends StatelessWidget {
  const _PageSideRibbon();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(15, 52),
      painter: _RibbonPainter(),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFC62828);
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width / 2, size.height - 9)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
