import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// إحداثيات الإطار الخارجي الدقيقة المقاسة لكل صفحة ملحقة (ملء الشاشة تماماً على حدود الإطار دون فراغ أبيض أو أثر للرقم القديم)
const Map<String, Rect> kExtraOuterBoxes = {
  'pdf_003.webp': Rect.fromLTRB(0.0, 0.0, 1.0, 1.0),
  'pdf_004.webp': Rect.fromLTRB(0.0, 0.0, 1.0, 1.0),
  'pdf_005.webp': Rect.fromLTRB(0.0, 0.0, 1.0, 1.0),
  'pdf_610.webp': Rect.fromLTRB(0.1230, 0.0878, 0.8760, 0.9044),
  'pdf_611.webp': Rect.fromLTRB(0.1260, 0.0942, 0.8770, 0.9101),
  'pdf_612.webp': Rect.fromLTRB(0.1240, 0.0871, 0.8770, 0.9044),
  'pdf_613.webp': Rect.fromLTRB(0.1240, 0.0885, 0.8770, 0.9036),
  'pdf_614.webp': Rect.fromLTRB(0.1280, 0.0936, 0.8800, 0.9107),
  'pdf_615.webp': Rect.fromLTRB(0.1080, 0.0225, 0.8820, 0.9107),
  'pdf_616.webp': Rect.fromLTRB(0.1220, 0.0844, 0.8920, 0.9163),
};

/// ترقيم صفحات الملاحق بالحروف الأبجدية (أ، ب، ج، د، هـ، و، ز)
const Map<String, String> kExtraPageLetters = {
  'pdf_610.webp': 'أ',
  'pdf_611.webp': 'ب',
  'pdf_612.webp': 'ج',
  'pdf_613.webp': 'د',
  'pdf_614.webp': 'هـ',
  'pdf_615.webp': 'و',
  'pdf_616.webp': 'ز',
};

const Set<String> _kUncroppedCoverFiles = {
  'pdf_003.webp',
  'pdf_004.webp',
  'pdf_005.webp',
};

const List<Map<String, String>> kAsmaAlHusnaVoices = [
  {
    'id': 'naqshbandi',
    'name': 'الشيخ سيد النقشبندي',
    'url': 'https://archive.org/download/54696850/%D8%A3%D8%B3%D9%85%D8%A7%D8%A1%20%D8%A7%D9%84%D9%84%D9%87%20%D8%A7%D9%84%D8%AD%D8%B3%D9%86%D9%89%20-%20%D8%A7%D9%84%D8%B4%D9%8A%D8%AE%20%D8%B3%D9%8A%D8%AF%20%D8%A7%D9%84%D9%86%D9%82%D8%B4%D8%A8%D9%86%D8%AF%D9%8A-55752784.mp3',
  },
  {
    'id': 'fayoumi',
    'name': 'الشيخ محمد الفيومي وبطانته',
    'url': 'https://archive.org/download/54696850/%D8%A3%D8%B3%D9%85%D8%A7%D8%A1%20%D8%A7%D9%84%D9%84%D9%87%20%D8%A7%D9%84%D8%AD%D8%B3%D9%86%D9%89%20-%D8%A8%D8%B5%D9%88%D8%AA%20%D8%A7%D9%84%D8%B4%D9%8A%D8%AE%20%D9%85%D8%AD%D9%85%D8%AF%20%D8%A7%D9%84%D9%81%D9%8A%D9%88%D9%85%D9%89%20%D9%88%D8%A8%D8%B7%D8%A7%D9%86%D8%AA%D9%87-99911489.mp3',
  },
  {
    'id': 'complete99',
    'name': 'تلاوة أسماء الله الحسنى (99 اسماً كاملة)',
    'url': 'https://archive.org/download/AsmaUlHusna99NamesofALLAH_201808/Asma-ul-Husna-99Nam-Download-From-YTPak.com.mp3',
  },
  {
    'id': 'saeed',
    'name': 'الشيخ سعيد محمود — أسماء الله الحسنى',
    'url': 'https://archive.org/download/alasmaa-alhosna/alasmaa-alhosna/001.mp3',
  },
];


Widget _buildCroppedExtraWithLetterBadge(Widget img, String fileName, {required bool isNight}) {
  final Rect ob = kExtraOuterBoxes[fileName] ?? const Rect.fromLTRB(0.124, 0.088, 0.878, 0.908);
  final String letter = kExtraPageLetters[fileName] ?? '';

  final double l = ob.left.clamp(0.0, 0.45);
  final double r = ob.right.clamp(0.55, 1.0);
  final double t = ob.top.clamp(0.0, 0.45);
  final double b = ob.bottom.clamp(0.55, 1.0);
  final double wf = (r - l).clamp(0.35, 1.0);
  final double hf = (b - t).clamp(0.35, 1.0);
  final double ax = wf >= 0.999 ? 0.0 : ((2.0 * l) / (1.0 - wf)) - 1.0;
  final double ay = hf >= 0.999 ? 0.0 : ((2.0 * t) / (1.0 - hf)) - 1.0;

  final double cx = ((ob.left + ob.right) / 2.0) * 1000.0;
  final double cy = (ob.bottom - 0.0185) * 1400.0;
  const double badgeW = 112.0;
  const double badgeH = 42.0;

  final Widget fullStack = SizedBox(
    width: 1000,
    height: 1400,
    child: Stack(
      fit: StackFit.expand,
      children: [
        img,
        if (letter.isNotEmpty)
          Positioned(
            left: cx - badgeW / 2,
            top: cy - badgeH / 2,
            width: badgeW,
            height: badgeH,
            child: IgnorePointer(
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isNight ? const Color(0xFF1A1E1C) : const Color(0xFFFAF6EB),
                  borderRadius: BorderRadius.circular(badgeH),
                  border: Border.all(
                    color: isNight ? const Color(0xFFD4AF37) : const Color(0xFF2B2418),
                    width: 1.8,
                  ),
                  boxShadow: const [
                    BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, 1)),
                  ],
                ),
                child: Container(
                  margin: const EdgeInsets.all(2.2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(badgeH),
                    border: Border.all(
                      color: isNight ? const Color(0x88D4AF37) : const Color(0x998B6F3E),
                      width: 1.0,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        letter,
                        style: TextStyle(
                          color: isNight ? const Color(0xFFE5C158) : const Color(0xFF1A140B),
                          fontSize: badgeH * 0.60,
                          fontWeight: FontWeight.bold,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  return ClipRect(
    child: Align(
      alignment: Alignment(ax.clamp(-1.0, 1.0), ay.clamp(-1.0, 1.0)),
      widthFactor: wf,
      heightFactor: hf,
      child: fullStack,
    ),
  );
}

class HandwrittenExtraScreen extends StatefulWidget {
  final String title;
  final List<String> fileNames; // e.g. ['pdf_610.webp', 'pdf_611.webp']
  final String readingTheme;
  final Widget? textFallbackAction;

  const HandwrittenExtraScreen({
    super.key,
    required this.title,
    required this.fileNames,
    required this.readingTheme,
    this.textFallbackAction,
  });

  @override
  State<HandwrittenExtraScreen> createState() => _HandwrittenExtraScreenState();
}

class _HandwrittenExtraScreenState extends State<HandwrittenExtraScreen> {
  int _currentIndex = 0;
  final AudioPlayer _asmaPlayer = AudioPlayer();
  String _selectedAsmaVoiceId = 'naqshbandi';
  bool _asmaPlaying = false;
  bool _asmaLoading = false;
  final Map<String, bool> _asmaDownloaded = {};
  final Set<String> _asmaDownloading = {};

  bool get _isAsmaScreen => widget.fileNames.contains('pdf_612.webp');

  @override
  void initState() {
    super.initState();
    if (_isAsmaScreen) {
      _asmaPlayer.onPlayerStateChanged.listen((st) {
        if (mounted) {
          setState(() {
            _asmaPlaying = st == PlayerState.playing;
            if (st == PlayerState.playing || st == PlayerState.stopped || st == PlayerState.completed) {
              _asmaLoading = false;
            }
          });
        }
      });
      _asmaPlayer.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _asmaPlaying = false);
      });
      _refreshAsmaDownloaded();
    }
  }

  @override
  void dispose() {
    _asmaPlayer.dispose();
    super.dispose();
  }

  Future<void> _refreshAsmaDownloaded() async {
    if (kIsWeb) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final map = <String, bool>{};
      for (final v in kAsmaAlHusnaVoices) {
        final id = v['id'] ?? '';
        final f = File('${dir.path}/asma_$id.mp3');
        map[id] = await f.exists() && (await f.length()) > 2048;
      }
      if (mounted) {
        setState(() {
          _asmaDownloaded
            ..clear()
            ..addAll(map);
        });
      }
    } catch (_) {}
  }

  Map<String, String> get _activeAsmaVoice => kAsmaAlHusnaVoices.firstWhere(
        (v) => v['id'] == _selectedAsmaVoiceId,
        orElse: () => kAsmaAlHusnaVoices.first,
      );

  Future<void> _toggleAsmaPlay() async {
    if (_asmaPlaying) {
      await _asmaPlayer.pause();
      if (mounted) setState(() => _asmaPlaying = false);
      return;
    }
    final v = _activeAsmaVoice;
    final id = v['id'] ?? '';
    final url = v['url'] ?? '';
    if (url.isEmpty) return;
    setState(() => _asmaLoading = true);
    try {
      await _asmaPlayer.stop();
      if (!kIsWeb) {
        final dir = await getApplicationDocumentsDirectory();
        final f = File('${dir.path}/asma_$id.mp3');
        if (await f.exists() && (await f.length()) > 2048) {
          await _asmaPlayer.play(DeviceFileSource(f.path));
          return;
        }
      }
      await _asmaPlayer.play(UrlSource(url));
    } catch (_) {
      if (mounted) {
        setState(() {
          _asmaLoading = false;
          _asmaPlaying = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تشغيل الصوت حالياً، تأكد من اتصال الإنترنت')),
        );
      }
    }
  }

  Future<void> _downloadAsmaVoice(Map<String, String> v, [void Function(VoidCallback)? sheetSet]) async {
    if (kIsWeb) return;
    final id = v['id'] ?? '';
    final url = v['url'] ?? '';
    if (id.isEmpty || url.isEmpty) return;
    setState(() => _asmaDownloading.add(id));
    sheetSet?.call(() {});
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/asma_$id.mp3');
      final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 35));
      if (res.statusCode == 200 && res.bodyBytes.length > 2048) {
        await f.writeAsBytes(res.bodyBytes, flush: true);
        if (mounted) {
          setState(() => _asmaDownloaded[id] = true);
          sheetSet?.call(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تم تنزيل «${v['name']}» للعمل دون إنترنت ✓')),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر التنزيل حالياً، تأكد من اتصال الإنترنت')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر التنزيل حالياً، تأكد من اتصال الإنترنت')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _asmaDownloading.remove(id));
        sheetSet?.call(() {});
      }
    }
  }

  Future<void> _deleteAsmaVoice(Map<String, String> v, [void Function(VoidCallback)? sheetSet]) async {
    if (kIsWeb) return;
    final id = v['id'] ?? '';
    if (id.isEmpty) return;
    if (_selectedAsmaVoiceId == id && _asmaPlaying) {
      await _asmaPlayer.stop();
      if (mounted) setState(() => _asmaPlaying = false);
    }
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/asma_$id.mp3');
      if (await f.exists()) await f.delete();
      if (mounted) {
        setState(() => _asmaDownloaded[id] = false);
        sheetSet?.call(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم حذف صوت «${v['name']}» من الجهاز')),
        );
      }
    } catch (_) {}
  }

  void _openAsmaVoiceSheet() {
    _refreshAsmaDownloaded();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0B3B2E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.record_voice_over, color: Color(0xFFE5C158), size: 20),
                      SizedBox(width: 8),
                      Text('اختيار صوت أسماء الله الحسنى', style: TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 15)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...kAsmaAlHusnaVoices.map((v) {
                    final id = v['id'] ?? '';
                    final name = v['name'] ?? '';
                    final sel = id == _selectedAsmaVoiceId;
                    final saved = _asmaDownloaded[id] == true;
                    final busy = _asmaDownloading.contains(id);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: sel ? const Color(0x28E5C158) : const Color(0x14FFFFFF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: sel ? const Color(0xFFE5C158) : const Color(0x22FFFFFF)),
                      ),
                      child: ListTile(
                        dense: true,
                        leading: Icon(
                          sel ? Icons.check_circle : Icons.radio_button_unchecked,
                          color: sel ? const Color(0xFFE5C158) : Colors.white54,
                        ),
                        title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13.5)),
                        subtitle: Text(
                          kIsWeb ? 'تشغيل مباشر' : (saved ? 'محفوظ دون إنترنت ✓' : 'تشغيل عبر الإنترنت أو تنزيل'),
                          style: TextStyle(color: saved ? const Color(0xFF8CE6A8) : Colors.white60, fontSize: 11),
                        ),
                        trailing: kIsWeb
                            ? null
                            : busy
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFE5C158)))
                                : saved
                                    ? IconButton(
                                        tooltip: 'حذف من الجهاز',
                                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                        onPressed: () => _deleteAsmaVoice(v, setS),
                                      )
                                    : IconButton(
                                        tooltip: 'تنزيل للعمل دون نت',
                                        icon: const Icon(Icons.download_for_offline_outlined, color: Color(0xFFE5C158), size: 22),
                                        onPressed: () => _downloadAsmaVoice(v, setS),
                                      ),
                        onTap: () async {
                          final changed = _selectedAsmaVoiceId != id;
                          setState(() => _selectedAsmaVoiceId = id);
                          setS(() {});
                          if (changed && _asmaPlaying) {
                            await _asmaPlayer.stop();
                            setState(() => _asmaPlaying = false);
                            await _toggleAsmaPlay();
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAsmaAudioBar() {
    final v = _activeAsmaVoice;
    final id = v['id'] ?? '';
    final saved = _asmaDownloaded[id] == true;
    final busy = _asmaDownloading.contains(id);
    return Container(
      color: const Color(0xFF0B3B2E),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            IconButton(
              onPressed: _asmaLoading ? null : _toggleAsmaPlay,
              icon: _asmaLoading
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFFE5C158)))
                  : Icon(
                      _asmaPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                      color: const Color(0xFFE5C158),
                      size: 36,
                    ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: InkWell(
                onTap: _openAsmaVoiceSheet,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              v['name'] ?? 'أسماء الله الحسنى',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.keyboard_arrow_up, color: Color(0xFFE5C158), size: 18),
                        ],
                      ),
                      Text(
                        _asmaPlaying
                            ? 'جاري التشغيل • اضغط لتغيير القارئ'
                            : (saved ? 'محفوظ دون إنترنت ✓ • اضغط لتغيير القارئ' : 'استماع لأسماء الله الحسنى • اضغط لتغيير القارئ'),
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!kIsWeb)
              busy
                  ? const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFE5C158))),
                    )
                  : saved
                      ? IconButton(
                          tooltip: 'حذف الصوت المحفوظ',
                          icon: const Icon(Icons.check_circle, color: Color(0xFF8CE6A8), size: 22),
                          onPressed: _openAsmaVoiceSheet,
                        )
                      : IconButton(
                          tooltip: 'تنزيل للعمل دون إنترنت',
                          icon: const Icon(Icons.download_for_offline_outlined, color: Color(0xFFE5C158), size: 24),
                          onPressed: () => _downloadAsmaVoice(v),
                        ),
          ],
        ),
      ),
    );
  }

  ColorFilter? _filter() {
    if (widget.readingTheme == 'night') {
      return const ColorFilter.matrix([
        -0.90, 0, 0, 0, 238,
        0, -0.90, 0, 0, 234,
        0, 0, -0.88, 0, 224,
        0, 0, 0, 1, 0,
      ]);
    }
    if (widget.readingTheme == 'sepia') {
      return const ColorFilter.matrix([
        0.96, 0, 0, 0, 0,
        0, 0.92, 0, 0, 0,
        0, 0, 0.80, 0, 0,
        0, 0, 0, 1, 0,
      ]);
    }
    if (widget.readingTheme == 'mint') {
      return const ColorFilter.matrix([
        0.88, 0, 0, 0, 0,
        0, 0.96, 0, 0, 0,
        0, 0, 0.90, 0, 0,
        0, 0, 0, 1, 0,
      ]);
    }
    return null;
  }

  Color _bgColor() {
    switch (widget.readingTheme) {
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

  @override
  Widget build(BuildContext context) {
    final filter = _filter();
    final isNight = widget.readingTheme == 'night';
    final currentFile = widget.fileNames[_currentIndex.clamp(0, widget.fileNames.length - 1)];
    final currentLetter = kExtraPageLetters[currentFile] ?? '';

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bgColor(),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (currentLetter.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0x22E5C158),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5C158), width: 1),
                  ),
                  child: Text(
                    'صفحة $currentLetter',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFE5C158)),
                  ),
                ),
            ],
          ),
          actions: widget.textFallbackAction != null ? [widget.textFallbackAction!] : null,
        ),
        body: SafeArea(
          top: false,
          bottom: true,
          child: Builder(
            builder: (ctx) {
              final isLandscape = MediaQuery.of(ctx).orientation == Orientation.landscape;
              Widget buildTile(String fn) {
                final tile = _ExtraPageTile(
                  fileName: fn,
                  filter: filter,
                  isNight: isNight,
                  fillScreen: !isLandscape,
                );
                if (isLandscape) return tile;
                return InteractiveViewer(minScale: 1.0, maxScale: 4.0, child: tile);
              }
              if (widget.fileNames.length == 1) return buildTile(widget.fileNames.first);
              return PageView.builder(
                itemCount: widget.fileNames.length,
                onPageChanged: (idx) {
                  setState(() => _currentIndex = idx);
                  precacheExtraPages(context, widget.fileNames, idx);
                },
                itemBuilder: (_, i) => buildTile(widget.fileNames[i]),
              );
            },
          ),
        ),
        bottomNavigationBar: _isAsmaScreen ? _buildAsmaAudioBar() : null,
      ),
    );
  }
}


final Map<String, ImageProvider> _kExtraProviderCache = {};
final Map<String, Future<ImageProvider?>> _kExtraFutureCache = {};

Future<ImageProvider?> _resolveExtraImageCached(String fileName) {
  final cached = _kExtraProviderCache[fileName];
  if (cached != null) return Future.value(cached);
  return _kExtraFutureCache.putIfAbsent(fileName, () async {
    const cdnBase = 'https://cdn.jsdelivr.net/gh/itqan-tech-app/mushaf-alabad@main/assets/extras';
    const rawBase = 'https://raw.githubusercontent.com/itqan-tech-app/mushaf-alabad/main/assets/extras';
    if (kIsWeb) {
      final p = NetworkImage('$cdnBase/$fileName');
      _kExtraProviderCache[fileName] = p;
      return p;
    }
    final assetPath = 'assets/extras/$fileName';
    try {
      await rootBundle.load(assetPath);
      final p = AssetImage(assetPath);
      _kExtraProviderCache[fileName] = p;
      return p;
    } catch (_) {}

    final dir = await getApplicationDocumentsDirectory();
    final cacheDir = Directory('${dir.path}/extras_cache');
    if (!await cacheDir.exists()) await cacheDir.create(recursive: true);
    final f = File('${cacheDir.path}/$fileName');
    if (await f.exists()) {
      final p = FileImage(f);
      _kExtraProviderCache[fileName] = p;
      return p;
    }
    for (final base in [cdnBase, rawBase]) {
      try {
        final resp = await http.get(Uri.parse('$base/$fileName')).timeout(const Duration(seconds: 20));
        if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
          await f.writeAsBytes(resp.bodyBytes);
          final p = FileImage(f);
          _kExtraProviderCache[fileName] = p;
          return p;
        }
      } catch (_) {}
    }
    _kExtraFutureCache.remove(fileName);
    return null;
  });
}

void precacheExtraPages(BuildContext context, List<String> fileNames, int centerIdx) {
  for (final idx in [centerIdx, centerIdx + 1, centerIdx - 1]) {
    if (idx < 0 || idx >= fileNames.length) continue;
    _resolveExtraImageCached(fileNames[idx]).then((prov) {
      if (prov != null && context.mounted) {
        precacheImage(prov, context).catchError((_) {});
      }
    });
  }
}

class _ExtraPageTile extends StatefulWidget {
  final String fileName;
  final ColorFilter? filter;
  final bool isNight;
  final bool fillScreen;
  const _ExtraPageTile({
    required this.fileName,
    required this.filter,
    required this.isNight,
    this.fillScreen = true,
  });

  @override
  State<_ExtraPageTile> createState() => _ExtraPageTileState();
}

class _ExtraPageTileState extends State<_ExtraPageTile> {
  int _retryTick = 0;

  static const _cdnBase = 'https://cdn.jsdelivr.net/gh/itqan-tech-app/mushaf-alabad@main/assets/extras';
  static const _rawBase = 'https://raw.githubusercontent.com/itqan-tech-app/mushaf-alabad/main/assets/extras';

  Future<ImageProvider?> _resolve() async {
    if (kIsWeb) return NetworkImage('$_cdnBase/${widget.fileName}');
    final assetPath = 'assets/extras/${widget.fileName}';
    try {
      await rootBundle.load(assetPath);
      return AssetImage(assetPath);
    } catch (_) {}

    final dir = await getApplicationDocumentsDirectory();
    final cacheDir = Directory('${dir.path}/extras_cache');
    if (!await cacheDir.exists()) await cacheDir.create(recursive: true);
    final f = File('${cacheDir.path}/${widget.fileName}');
    if (await f.exists()) return FileImage(f);

    for (final base in [_cdnBase, _rawBase]) {
      try {
        final resp = await http.get(Uri.parse('$base/${widget.fileName}')).timeout(const Duration(seconds: 20));
        if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
          await f.writeAsBytes(resp.bodyBytes);
          return FileImage(f);
        }
      } catch (_) {}
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ImageProvider?>(
      key: ValueKey('${widget.fileName}_$_retryTick'),
      future: _resolveExtraImageCached(widget.fileName),
      builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E)));
        }
        final prov = snap.data;
        if (prov == null) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'لم يتم العثور على الصفحة المخطوطة بعد.\nتأكد من الاتصال ثم اضغط إعادة المحاولة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () {
                      _kExtraFutureCache.remove(widget.fileName);
                      _kExtraProviderCache.remove(widget.fileName);
                      setState(() => _retryTick++);
                    },
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          );
        }
        if (_kUncroppedCoverFiles.contains(widget.fileName)) {
          Widget coverImg = Image(image: prov, fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.medium);
          if (widget.filter != null) coverImg = ColorFiltered(colorFilter: widget.filter!, child: coverImg);
          return Container(
            color: widget.isNight ? const Color(0xFF0A0D0C) : const Color(0xFF080A09),
            alignment: Alignment.center,
            child: SizedBox.expand(child: coverImg),
          );
        }
        Widget img = Image(image: prov, fit: BoxFit.fill, gaplessPlayback: true, filterQuality: FilterQuality.medium);
        if (widget.filter != null) img = ColorFiltered(colorFilter: widget.filter!, child: img);
        final croppedExtra = _buildCroppedExtraWithLetterBadge(img, widget.fileName, isNight: widget.isNight);
        final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
        if (widget.fillScreen && !isLandscape) {
          // ملء المساحة الآمنة تماماً على حدود الإطار المزخرف (دون فراغ أبيض ودون قص خلف أزرار النظام)
          return SizedBox.expand(
            child: FittedBox(fit: BoxFit.fill, child: croppedExtra),
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: SizedBox(
            width: MediaQuery.of(context).size.width,
            child: FittedBox(fit: BoxFit.fitWidth, child: croppedExtra),
          ),
        );
      },
    );
  }
}

/// بطاقة ملحق مخطوط تُعرض مباشرة بعد سورة الناس داخل قارئ المصحف بملء المساحة الآمنة على حدود الإطار مع الترقيم بالحروف (أ - ز)
class HandwrittenExtraPageCard extends StatefulWidget {
  final String fileName;
  final String title;
  final ColorFilter? filter;
  final bool isNight;
  final bool continuous;
  final double? continuousHeight;
  final VoidCallback? onTap;

  const HandwrittenExtraPageCard({
    super.key,
    required this.fileName,
    required this.title,
    required this.filter,
    this.isNight = false,
    required this.continuous,
    this.continuousHeight,
    this.onTap,
  });

  @override
  State<HandwrittenExtraPageCard> createState() => _HandwrittenExtraPageCardState();
}

class _HandwrittenExtraPageCardState extends State<HandwrittenExtraPageCard> {
  int _retryTick = 0;

  static const _cdnBase = 'https://cdn.jsdelivr.net/gh/itqan-tech-app/mushaf-alabad@main/assets/extras';
  static const _rawBase = 'https://raw.githubusercontent.com/itqan-tech-app/mushaf-alabad/main/assets/extras';

  Future<ImageProvider?> _resolve() async {
    if (kIsWeb) return NetworkImage('$_cdnBase/${widget.fileName}');
    final assetPath = 'assets/extras/${widget.fileName}';
    try {
      await rootBundle.load(assetPath);
      return AssetImage(assetPath);
    } catch (_) {}

    final dir = await getApplicationDocumentsDirectory();
    final cacheDir = Directory('${dir.path}/extras_cache');
    if (!await cacheDir.exists()) await cacheDir.create(recursive: true);
    final f = File('${cacheDir.path}/${widget.fileName}');
    if (await f.exists()) return FileImage(f);

    for (final base in [_cdnBase, _rawBase]) {
      try {
        final resp = await http.get(Uri.parse('$base/${widget.fileName}')).timeout(const Duration(seconds: 20));
        if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
          await f.writeAsBytes(resp.bodyBytes);
          return FileImage(f);
        }
      } catch (_) {}
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: FutureBuilder<ImageProvider?>(
        key: ValueKey('appendix_${widget.fileName}_$_retryTick'),
        future: _resolveExtraImageCached(widget.fileName),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return SizedBox(
              width: screenW,
              height: widget.continuous ? (widget.continuousHeight ?? 520) : double.infinity,
              child: const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E))),
            );
          }
          final prov = snap.data;
          if (prov == null) {
            return SizedBox(
              width: screenW,
              height: widget.continuous ? (widget.continuousHeight ?? 520) : double.infinity,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(widget.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 8),
                    const Text('تعذر تحميل صفحة الملحق — تأكد من الاتصال ثم أعد المحاولة', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 13)),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () {
                      _kExtraFutureCache.remove(widget.fileName);
                      _kExtraProviderCache.remove(widget.fileName);
                      setState(() => _retryTick++);
                    },
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              ),
            );
          }
          Widget img = Image(image: prov, fit: BoxFit.fill, gaplessPlayback: true, filterQuality: FilterQuality.medium);
          if (widget.filter != null) img = ColorFiltered(colorFilter: widget.filter!, child: img);
          final cropped = _buildCroppedExtraWithLetterBadge(img, widget.fileName, isNight: widget.isNight);
          final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
          if (widget.continuous) {
            if (isLandscape) {
              return SizedBox(
                width: screenW,
                child: FittedBox(fit: BoxFit.fitWidth, child: cropped),
              );
            }
            return SizedBox(
              width: screenW,
              height: widget.continuousHeight ?? screenW * 1.4,
              child: FittedBox(fit: BoxFit.fill, child: cropped),
            );
          }
          if (isLandscape) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: SizedBox(
                width: screenW,
                child: FittedBox(fit: BoxFit.fitWidth, child: cropped),
              ),
            );
          }
          return SafeArea(
            top: false,
            bottom: true,
            child: SizedBox.expand(
              child: FittedBox(fit: BoxFit.fill, child: cropped),
            ),
          );
        },
      ),
    );
  }
}
