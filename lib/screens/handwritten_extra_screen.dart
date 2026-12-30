import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// إحداثيات الإطار الخارجي الدقيقة المقاسة لكل صفحة ملحقة (ملء الشاشة تماماً على حدود الإطار دون فراغ أبيض أو أثر للرقم القديم)
const Map<String, Rect> kExtraOuterBoxes = {
  'pdf_003.webp': Rect.fromLTRB(0.012, 0.175, 0.988, 0.835),
  'pdf_004.webp': Rect.fromLTRB(0.012, 0.175, 0.988, 0.835),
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
