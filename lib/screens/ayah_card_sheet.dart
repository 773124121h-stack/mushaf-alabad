import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// نافذة معاينة ومشاركة بطاقة آية مصممة فاخرة (من النص المشكول مباشرة دون قص المصحف)
class AyahCardSheet extends StatefulWidget {
  final String ayahText;
  final String surahName;
  final int ayahNumber;
  final String? tafsirText;

  const AyahCardSheet({
    super.key,
    required this.ayahText,
    required this.surahName,
    required this.ayahNumber,
    this.tafsirText,
  });

  static Future<void> show(
    BuildContext context, {
    required String ayahText,
    required String surahName,
    required int ayahNumber,
    String? tafsirText,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AyahCardSheet(
        ayahText: ayahText,
        surahName: surahName,
        ayahNumber: ayahNumber,
        tafsirText: tafsirText,
      ),
    );
  }

  @override
  State<AyahCardSheet> createState() => _AyahCardSheetState();
}

class _AyahCardSheetState extends State<AyahCardSheet> {
  final GlobalKey _cardKey = GlobalKey();
  int _styleIndex = 0; // 0: زمردي، 1: كريمي، 2: ليلي
  bool _includeTafsir = false;
  bool _sharing = false;

  Future<void> _shareAsImage() async {
    if (_sharing) return;
    if (kIsWeb) {
      await Share.share(
        '﴿${widget.ayahText}﴾\n[سورة ${widget.surahName}: ${widget.ayahNumber}] | مصحف العابد • إتقان للتقنية',
      );
      return;
    }
    setState(() => _sharing = true);
    try {
      await Future.delayed(const Duration(milliseconds: 60));
      final boundary = _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final dir = await getTemporaryDirectory();
      final out = File('${dir.path}/ayah_card_${DateTime.now().millisecondsSinceEpoch}.png');
      await out.writeAsBytes(byteData.buffer.asUint8List());
      await Share.shareXFiles(
        [XFile(out.path)],
        text: '﴿${widget.ayahText}﴾ [سورة ${widget.surahName}: ${widget.ayahNumber}] • مصحف العابد',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تصدير البطاقة، يمكنك المحاولة مجدداً.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Color> bgColors = [
      const Color(0xFF0B3B2E),
      const Color(0xFFFAF6EB),
      const Color(0xFF141817),
    ];
    final List<Color> textColors = [
      Colors.white,
      const Color(0xFF1A140B),
      const Color(0xFFF3EFE6),
    ];
    final List<Color> accentColors = [
      const Color(0xFFE5C158),
      const Color(0xFF0B3B2E),
      const Color(0xFFD4AF37),
    ];
    final bg = bgColors[_styleIndex];
    final txt = textColors[_styleIndex];
    final acc = accentColors[_styleIndex];
    final hasTafsir = widget.tafsirText != null && widget.tafsirText!.trim().isNotEmpty;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF102A22),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.of(context).padding.bottom + 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(color: Colors.white30, borderRadius: BorderRadius.circular(4)),
              ),
              const Text(
                'مشاركة الآية كبطاقة مصممة',
                style: TextStyle(color: Color(0xFFE5C158), fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              RepaintBoundary(
                key: _cardKey,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFD4AF37), width: 2.2),
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: acc.withOpacity(0.35), width: 1),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          decoration: BoxDecoration(
                            color: acc.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: acc.withOpacity(0.55)),
                          ),
                          child: Text(
                            'سورة ${widget.surahName}  •  الآية ${widget.ayahNumber}',
                            style: TextStyle(color: acc, fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          '﴿${widget.ayahText}﴾',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: txt,
                            fontSize: widget.ayahText.length > 180 ? 17 : 21,
                            height: 1.85,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (_includeTafsir && hasTafsir) ...[
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: acc.withOpacity(0.10),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              widget.tafsirText!.trim(),
                              textAlign: TextAlign.justify,
                              style: TextStyle(color: txt.withOpacity(0.88), fontSize: 12.5, height: 1.6),
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        Divider(color: acc.withOpacity(0.30), height: 1),
                        const SizedBox(height: 10),
                        Text(
                          'مصحف العابد  •  إتقان للتقنية',
                          style: TextStyle(color: acc, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final entry in [(0, 'زمردي'), (1, 'كريمي'), (2, 'ليلي')])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(entry.$2),
                        selected: _styleIndex == entry.$1,
                        selectedColor: const Color(0xFFE5C158),
                        onSelected: (_) => setState(() => _styleIndex = entry.$1),
                      ),
                    ),
                ],
              ),
              if (hasTafsir)
                SwitchListTile(
                  dense: true,
                  activeColor: const Color(0xFFE5C158),
                  title: const Text('تضمين التفسير المختصر في البطاقة', style: TextStyle(color: Colors.white, fontSize: 13)),
                  value: _includeTafsir,
                  onChanged: (v) => setState(() => _includeTafsir = v),
                ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE5C158),
                    foregroundColor: const Color(0xFF0B3B2E),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: _sharing
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.share),
                  label: Text(
                    _sharing ? 'جارٍ تجهيز البطاقة...' : 'مشاركة البطاقة كصورة',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  onPressed: _sharing ? null : _shareAsImage,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
