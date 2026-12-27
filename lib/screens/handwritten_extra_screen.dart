import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class HandwrittenExtraScreen extends StatelessWidget {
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

  ColorFilter? _filter() {
    if (readingTheme == 'night') {
      return const ColorFilter.matrix([
        -0.90, 0, 0, 0, 238,
        0, -0.90, 0, 0, 234,
        0, 0, -0.88, 0, 224,
        0, 0, 0, 1, 0,
      ]);
    }
    if (readingTheme == 'sepia') {
      return const ColorFilter.matrix([
        0.96, 0, 0, 0, 0,
        0, 0.92, 0, 0, 0,
        0, 0, 0.80, 0, 0,
        0, 0, 0, 1, 0,
      ]);
    }
    if (readingTheme == 'mint') {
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
    switch (readingTheme) {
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
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bgColor(),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
          title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          actions: textFallbackAction != null ? [textFallbackAction!] : null,
        ),
        body: InteractiveViewer(
          minScale: 1.0,
          maxScale: 4.0,
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: fileNames.length,
            itemBuilder: (_, i) => _ExtraPageTile(fileName: fileNames[i], filter: filter),
          ),
        ),
      ),
    );
  }
}

class _ExtraPageTile extends StatefulWidget {
  final String fileName;
  final ColorFilter? filter;
  const _ExtraPageTile({required this.fileName, required this.filter});

  @override
  State<_ExtraPageTile> createState() => _ExtraPageTileState();
}

class _ExtraPageTileState extends State<_ExtraPageTile> {
  int _retryTick = 0;

  static const _cdnBase = 'https://cdn.jsdelivr.net/gh/773124121h-stack/mushaf-alabad@main/assets/extras';
  static const _rawBase = 'https://raw.githubusercontent.com/773124121h-stack/mushaf-alabad/main/assets/extras';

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
      future: _resolve(),
      builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 360,
            child: Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E))),
          );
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
                    'لم يتم العثور على الصفحة المخطوطة بعد.\nتأكد من رفع صور assets/extras ثم اضغط إعادة المحاولة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _retryTick++),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          );
        }
        Widget img = Image(image: prov, fit: BoxFit.fill);
        if (widget.filter != null) img = ColorFiltered(colorFilter: widget.filter!, child: img);
        // قصّ الهوامش البيضاء الخارجية لتملأ صفحات الملاحق (دعاء الختم، اصطلاحات الضبط، إلخ) عرض شاشة الهاتف بالكامل
        final croppedExtra = ClipRect(
          child: Align(
            alignment: const Alignment(0.0, 0.02),
            widthFactor: 0.785,
            heightFactor: 0.875,
            child: SizedBox(width: 1000, height: 1400, child: img),
          ),
        );
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: SizedBox(
            width: MediaQuery.of(context).size.width,
            child: FittedBox(fit: BoxFit.fitWidth, child: croppedExtra),
          ),
        );
      },
    );
  }
}

/// بطاقة ملحق مخطوط تُعرض مباشرة بعد سورة الناس داخل قارئ المصحف بنفس التناسق (دون احتسابها كصفحة من 604)
class HandwrittenExtraPageCard extends StatefulWidget {
  final String fileName;
  final String title;
  final ColorFilter? filter;
  final bool continuous;
  final double? continuousHeight;
  final VoidCallback? onTap;

  const HandwrittenExtraPageCard({
    super.key,
    required this.fileName,
    required this.title,
    required this.filter,
    required this.continuous,
    this.continuousHeight,
    this.onTap,
  });

  @override
  State<HandwrittenExtraPageCard> createState() => _HandwrittenExtraPageCardState();
}

class _HandwrittenExtraPageCardState extends State<HandwrittenExtraPageCard> {
  int _retryTick = 0;

  static const _cdnBase = 'https://cdn.jsdelivr.net/gh/773124121h-stack/mushaf-alabad@main/assets/extras';
  static const _rawBase = 'https://raw.githubusercontent.com/773124121h-stack/mushaf-alabad/main/assets/extras';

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
        future: _resolve(),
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
                      onPressed: () => setState(() => _retryTick++),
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
          final cropped = ClipRect(
            child: Align(
              alignment: const Alignment(0.0, 0.02),
              widthFactor: 0.785,
              heightFactor: 0.875,
              child: SizedBox(width: 1000, height: 1400, child: img),
            ),
          );
          if (widget.continuous) {
            return SizedBox(
              width: screenW,
              height: widget.continuousHeight ?? screenW * 1.4,
              child: FittedBox(fit: BoxFit.fill, child: cropped),
            );
          }
          return SizedBox.expand(
            child: FittedBox(fit: BoxFit.fill, child: cropped),
          );
        },
      ),
    );
  }
}
