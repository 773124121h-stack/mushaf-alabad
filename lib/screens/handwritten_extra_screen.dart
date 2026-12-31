import 'dart:async';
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

const String kAsmaCdnBase =
    'https://cdn.jsdelivr.net/gh/itqan-tech-app/mushaf-alabad@main/assets/cdn_audio/asma';
const String kAsmaRawBase =
    'https://raw.githubusercontent.com/itqan-tech-app/mushaf-alabad/main/assets/cdn_audio/asma';

/// أصوات أسماء الله الحسنى:
/// 1) الشيخ سيد النقشبندي — مدمج ومقصوص باحتراف داخل التطبيق (يعمل 100% دون إنترنت)
/// 2) صوتان إضافيان مضغوطان وسريعان جداً عبر jsDelivr مع بديل احتياطي
const List<Map<String, String>> kAsmaAlHusnaVoices = [
  {
    'id': 'naqshbandi',
    'name': 'الشيخ سيد النقشبندي',
    'bundled': 'true',
    'asset': 'audio/asma_naqshbandi.mp3',
  },
  {
    'id': 'fayoumi',
    'name': 'الشيخ محمد الفيومي وبطانته',
    'cdn': '$kAsmaCdnBase/fayoumi.mp3',
    'raw': '$kAsmaRawBase/fayoumi.mp3',
    'url':
        'https://archive.org/download/54696850/%D8%A3%D8%B3%D9%85%D8%A7%D8%A1%20%D8%A7%D9%84%D9%84%D9%87%20%D8%A7%D9%84%D8%AD%D8%B3%D9%86%D9%89%20-%D8%A8%D8%B5%D9%88%D8%AA%20%D8%A7%D9%84%D8%B4%D9%8A%D8%AE%20%D9%85%D8%AD%D9%85%D8%AF%20%D8%A7%D9%84%D9%81%D9%8A%D9%88%D9%85%D9%89%20%D9%88%D8%A8%D8%B7%D8%A7%D9%86%D8%AA%D9%87-99911489.mp3',
  },
  {
    'id': 'complete99',
    'name': 'تلاوة أسماء الله الحسنى (99 اسماً كاملة)',
    'cdn': '$kAsmaCdnBase/complete99.mp3',
    'raw': '$kAsmaRawBase/complete99.mp3',
    'url':
        'https://archive.org/download/AsmaUlHusna99NamesofALLAH_201808/Asma-ul-Husna-99Nam-Download-From-YTPak.com.mp3',
  },
];

/// أسماء الله الحسنى التسعة والتسعون بترتيب لوحة مصحف العابد المخطوطة (pdf_612.webp)
const List<String> kAsma99Names = [
  'الله',
  'الرحمن', 'الرحيم', 'الملك', 'القدوس', 'السلام', 'المؤمن', 'المهيمن', 'العزيز', 'الجبار', 'المتكبر',
  'الخالق', 'البارئ', 'المصور', 'الغفار', 'القهار', 'الوهاب', 'الرزاق', 'الفتاح', 'العليم', 'القابض',
  'الباسط', 'الخافض', 'الرافع', 'المعز', 'المذل', 'السميع', 'البصير', 'الحكم', 'العدل', 'اللطيف',
  'الخبير', 'الحليم', 'العظيم',
  'الغفور', 'الشكور', 'العلي', 'الكبير', 'الحفيظ', 'المقيت', 'الحسيب', 'الجليل', 'الكريم', 'الرقيب',
  'المجيب', 'الواسع', 'الحكيم', 'الودود', 'المجيد', 'الباعث', 'الشهيد', 'الحق', 'الوكيل', 'القوي',
  'المتين', 'الولي', 'الحميد', 'المحصي', 'المبدئ', 'المعيد', 'المحيي', 'المميت', 'الحي', 'القيوم',
  'الواجد', 'الماجد', 'الواحد',
  'الصمد', 'القادر', 'المقتدر', 'المقدم', 'المؤخر', 'الأول', 'الآخر', 'الظاهر', 'الباطن', 'الوالي',
  'المتعالي', 'البر', 'التواب', 'المنتقم', 'العفو', 'الرؤوف', 'مالك الملك', 'ذو الجلال والإكرام',
  'المقسط', 'الجامع', 'الغني', 'المغني', 'المانع', 'الضار', 'النافع', 'النور', 'الهادي', 'البديع',
  'الباقي', 'الوارث', 'الرشيد', 'الصبور',
];

/// إحداثيات الخلايا الدقيقة لجدول أسماء الله الحسنى على صفحة pdf_612.webp (نسبية 0..1)
final List<Rect> kAsma99Rects = _buildAsma99Rects();

List<Rect> _buildAsma99Rects() {
  final rects = <Rect>[];
  // 0: لفظ الجلالة «الله» بالأحمر في رأس اللوحة
  rects.add(const Rect.fromLTRB(0.555, 0.180, 0.640, 0.228));

  const double gridLeft = 0.1655;
  const double gridRight = 0.8240;
  const double gridTop = 0.2309;
  const double gridBottom = 0.8737;
  const double colW = (gridRight - gridLeft) / 9.0;
  const double rowH = (gridBottom - gridTop) / 11.0;

  Rect cell(int rtlCol, int row, {int colSpan = 1}) {
    final double xRight = gridRight - rtlCol * colW;
    final double xLeft = (gridRight - (rtlCol + colSpan) * colW).clamp(gridLeft, gridRight);
    final double yTop = gridTop + row * rowH;
    final double yBot = yTop + rowH;
    return Rect.fromLTRB(xLeft, yTop, xRight, yBot);
  }

  // الكتلة اليمنى (أعمدة RTL 0..2 × صفوف 0..10 = 33 اسماً: الرحمن..العظيم)
  for (int r = 0; r < 11; r++) {
    for (int c = 0; c < 3; c++) {
      rects.add(cell(c, r));
    }
  }
  // الكتلة الوسطى (أعمدة RTL 3..5 × صفوف 0..10 = 33 اسماً: الغفور..الواحد)
  for (int r = 0; r < 11; r++) {
    for (int c = 3; c < 6; c++) {
      rects.add(cell(c, r));
    }
  }
  // الكتلة اليسرى (أعمدة RTL 6..8 × صفوف 0..10 = 32 اسماً مع خلية «مالك الملك» المدمجة)
  for (int r = 0; r < 11; r++) {
    if (r == 5) {
      rects.add(cell(6, r)); // الرؤوف (82)
      rects.add(cell(7, r, colSpan: 2)); // مالك الملك (83)
    } else {
      for (int c = 6; c < 9; c++) {
        rects.add(cell(c, r));
      }
    }
  }
  return rects;
}

Widget _buildCroppedExtraWithLetterBadge(
  Widget img,
  String fileName, {
  required bool isNight,
  int? activeAsmaIndex,
  ValueChanged<int>? onTapAsmaIndex,
}) {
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

  final bool isAsmaPage = fileName == 'pdf_612.webp';
  final Rect? hlRect = (isAsmaPage &&
          activeAsmaIndex != null &&
          activeAsmaIndex >= 0 &&
          activeAsmaIndex < kAsma99Rects.length)
      ? kAsma99Rects[activeAsmaIndex]
      : null;

  final Widget fullStack = SizedBox(
    width: 1000,
    height: 1400,
    child: Stack(
      fit: StackFit.expand,
      children: [
        img,
        if (hlRect != null)
          Positioned(
            left: hlRect.left * 1000.0,
            top: hlRect.top * 1400.0,
            width: hlRect.width * 1000.0,
            height: hlRect.height * 1400.0,
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                decoration: BoxDecoration(
                  color: isNight ? const Color(0x55E5C158) : const Color(0x4AD4AF37),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isNight ? const Color(0xFFFFD966) : const Color(0xFFB8860B),
                    width: 3.2,
                  ),
                  boxShadow: const [
                    BoxShadow(color: Color(0x55D4AF37), blurRadius: 10, spreadRadius: 1),
                  ],
                ),
              ),
            ),
          ),
        if (isAsmaPage && onTapAsmaIndex != null)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTapUp: (details) {
                final double nx = details.localPosition.dx / 1000.0;
                final double ny = details.localPosition.dy / 1400.0;
                final pt = Offset(nx, ny);
                for (int i = 0; i < kAsma99Rects.length; i++) {
                  if (kAsma99Rects[i].contains(pt)) {
                    onTapAsmaIndex(i);
                    return;
                  }
                }
              },
            ),
          ),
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

/// متحكم مشترك لصوت أسماء الله الحسنى وتظليل الأسماء المتزامن
/// يُستخدم في كل من الشاشة المستقلة (من القائمة) وبطاقة الملحق بعد سورة الناس
class _AsmaPlaybackController extends ChangeNotifier {
  final AudioPlayer player = AudioPlayer();
  String selectedVoiceId = 'naqshbandi';
  bool playing = false;
  bool loading = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  int? activeNameIndex;
  final Map<String, bool> downloaded = {};
  final Map<String, double> downloadProgress = {};

  StreamSubscription<PlayerState>? _stSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<void>? _cmpSub;
  bool _disposed = false;

  _AsmaPlaybackController() {
    _stSub = player.onPlayerStateChanged.listen((st) {
      playing = st == PlayerState.playing;
      if (st == PlayerState.playing || st == PlayerState.stopped || st == PlayerState.completed) {
        loading = false;
      }
      _safeNotify();
    });
    _durSub = player.onDurationChanged.listen((d) {
      if (d.inMilliseconds > 0) {
        duration = d;
        _updateActiveIndexFromPosition();
        _safeNotify();
      }
    });
    _posSub = player.onPositionChanged.listen((p) {
      position = p;
      _updateActiveIndexFromPosition();
      _safeNotify();
    });
    _cmpSub = player.onPlayerComplete.listen((_) {
      playing = false;
      position = Duration.zero;
      activeNameIndex = null;
      _safeNotify();
    });
    refreshDownloaded();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  Map<String, String> get activeVoice => kAsmaAlHusnaVoices.firstWhere(
        (v) => v['id'] == selectedVoiceId,
        orElse: () => kAsmaAlHusnaVoices.first,
      );

  bool isBundled(Map<String, String> v) => v['bundled'] == 'true';

  void _updateActiveIndexFromPosition() {
    final totalMs = duration.inMilliseconds;
    if (totalMs <= 0) return;
    // هامش بداية/نهاية خفيف يتناسب مع التسجيل المقصوص
    final introMs = selectedVoiceId == 'naqshbandi' ? 3200 : (totalMs * 0.02).round();
    final outroMs = selectedVoiceId == 'naqshbandi' ? 2200 : (totalMs * 0.02).round();
    final usableMs = (totalMs - introMs - outroMs).clamp(1000, totalMs);
    final posMs = (position.inMilliseconds - introMs).clamp(0, usableMs);
    final idx = ((posMs / usableMs) * kAsma99Names.length).floor().clamp(0, kAsma99Names.length - 1);
    activeNameIndex = null; // تم إلغاء التأشير التلقائي غير الدقيق أثناء الصوت
  }

  Future<void> seekToNameIndex(int index, {required BuildContext context}) async {
    final clamped = index.clamp(0, kAsma99Names.length - 1);
    activeNameIndex = null; // تم إلغاء التأشير التلقائي غير الدقيق أثناء الصوت
    _safeNotify();
    if (!playing && duration.inMilliseconds <= 0) {
      await togglePlay(context);
    }
    final totalMs = duration.inMilliseconds > 0
        ? duration.inMilliseconds
        : (selectedVoiceId == 'naqshbandi' ? 173600 : 180000);
    final introMs = selectedVoiceId == 'naqshbandi' ? 3200 : (totalMs * 0.02).round();
    final outroMs = selectedVoiceId == 'naqshbandi' ? 2200 : (totalMs * 0.02).round();
    final usableMs = (totalMs - introMs - outroMs).clamp(1000, totalMs);
    final targetMs = introMs + ((clamped / kAsma99Names.length) * usableMs).round();
    try {
      await player.seek(Duration(milliseconds: targetMs.clamp(0, totalMs)));
    } catch (_) {}
  }

  Future<void> refreshDownloaded() async {
    if (kIsWeb) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final map = <String, bool>{};
      for (final v in kAsmaAlHusnaVoices) {
        final id = v['id'] ?? '';
        if (isBundled(v)) {
          map[id] = true;
          continue;
        }
        final f = File('${dir.path}/asma_$id.mp3');
        map[id] = await f.exists() && (await f.length()) > 2048;
      }
      downloaded
        ..clear()
        ..addAll(map);
      _safeNotify();
    } catch (_) {}
  }

  Future<void> togglePlay(BuildContext context) async {
    if (playing) {
      await player.pause();
      playing = false;
      _safeNotify();
      return;
    }
    final v = activeVoice;
    final id = v['id'] ?? '';
    loading = true;
    _safeNotify();
    try {
      await player.stop();
      if (isBundled(v)) {
        final assetPath = v['asset'] ?? 'audio/asma_naqshbandi.mp3';
        await player.play(AssetSource(assetPath));
        return;
      }
      if (!kIsWeb) {
        final dir = await getApplicationDocumentsDirectory();
        final f = File('${dir.path}/asma_$id.mp3');
        if (await f.exists() && (await f.length()) > 2048) {
          await player.play(DeviceFileSource(f.path));
          return;
        }
      }
      final candidates = <String>[
        if ((v['cdn'] ?? '').isNotEmpty) v['cdn']!,
        if ((v['raw'] ?? '').isNotEmpty) v['raw']!,
        if ((v['url'] ?? '').isNotEmpty) v['url']!,
      ];
      bool started = false;
      for (final u in candidates) {
        try {
          await player.play(UrlSource(u));
          started = true;
          break;
        } catch (_) {}
      }
      if (!started) throw Exception('no_source');
    } catch (_) {
      loading = false;
      playing = false;
      _safeNotify();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تشغيل الصوت حالياً، تأكد من اتصال الإنترنت')),
        );
      }
    }
  }

  Future<void> downloadVoice(Map<String, String> v, BuildContext context,
      [void Function(VoidCallback)? sheetSet]) async {
    if (kIsWeb || isBundled(v)) return;
    final id = v['id'] ?? '';
    if (id.isEmpty) return;
    final candidates = <String>[
      if ((v['cdn'] ?? '').isNotEmpty) v['cdn']!,
      if ((v['raw'] ?? '').isNotEmpty) v['raw']!,
      if ((v['url'] ?? '').isNotEmpty) v['url']!,
    ];
    if (candidates.isEmpty) return;

    downloadProgress[id] = 0.02;
    _safeNotify();
    sheetSet?.call(() {});

    bool ok = false;
    final client = http.Client();
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/asma_$id.mp3');
      for (final u in candidates) {
        try {
          final req = http.Request('GET', Uri.parse(u));
          final resp = await client.send(req).timeout(const Duration(seconds: 25));
          if (resp.statusCode != 200) continue;
          final total = resp.contentLength ?? 0;
          final bytes = <int>[];
          int received = 0;
          await for (final chunk in resp.stream.timeout(const Duration(seconds: 25))) {
            bytes.addAll(chunk);
            received += chunk.length;
            if (total > 0) {
              downloadProgress[id] = (received / total).clamp(0.02, 0.99);
              _safeNotify();
              sheetSet?.call(() {});
            }
          }
          if (bytes.length > 2048) {
            await f.writeAsBytes(bytes, flush: true);
            ok = true;
            break;
          }
        } catch (_) {}
      }
      if (ok) {
        downloaded[id] = true;
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تم تنزيل «${v['name']}» للعمل دون إنترنت ✓')),
          );
        }
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر التنزيل حالياً، تأكد من اتصال الإنترنت')),
        );
      }
    } finally {
      client.close();
      downloadProgress.remove(id);
      _safeNotify();
      sheetSet?.call(() {});
    }
  }

  Future<void> deleteVoice(Map<String, String> v, BuildContext context,
      [void Function(VoidCallback)? sheetSet]) async {
    if (kIsWeb || isBundled(v)) return;
    final id = v['id'] ?? '';
    if (id.isEmpty) return;
    if (selectedVoiceId == id && playing) {
      await player.stop();
      playing = false;
    }
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/asma_$id.mp3');
      if (await f.exists()) await f.delete();
      downloaded[id] = false;
      _safeNotify();
      sheetSet?.call(() {});
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم حذف صوت «${v['name']}» من الجهاز')),
        );
      }
    } catch (_) {}
  }

  void openVoiceSheet(BuildContext context) {
    refreshDownloaded();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0B3B2E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            top: false,
            bottom: true,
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
                      Text(
                        'اختيار صوت أسماء الله الحسنى',
                        style: TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...kAsmaAlHusnaVoices.map((v) {
                    final id = v['id'] ?? '';
                    final name = v['name'] ?? '';
                    final sel = id == selectedVoiceId;
                    final bundled = isBundled(v);
                    final saved = bundled || downloaded[id] == true;
                    final prog = downloadProgress[id];
                    final busy = prog != null;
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
                          bundled
                              ? 'مدمج داخل التطبيق • يعمل 100% دون إنترنت ✓'
                              : (kIsWeb
                                  ? 'تشغيل مباشر عبر المتصفح'
                                  : (busy
                                      ? 'جاري التنزيل ${(prog * 100).round()}%...'
                                      : (saved ? 'محفوظ دون إنترنت ✓' : 'تنزيل سريع (~350 ك.ب) أو تشغيل مباشر'))),
                          style: TextStyle(
                            color: saved ? const Color(0xFF8CE6A8) : Colors.white60,
                            fontSize: 11,
                          ),
                        ),
                        trailing: (kIsWeb || bundled)
                            ? (bundled ? const Icon(Icons.offline_pin, color: Color(0xFF8CE6A8), size: 20) : null)
                            : busy
                                ? SizedBox(
                                    width: 34,
                                    height: 34,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        CircularProgressIndicator(
                                          value: prog,
                                          strokeWidth: 2.5,
                                          color: const Color(0xFFE5C158),
                                          backgroundColor: Colors.white24,
                                        ),
                                        Text(
                                          '${(prog * 100).round()}%',
                                          style: const TextStyle(color: Color(0xFFE5C158), fontSize: 8.5, fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                                  )
                                : saved
                                    ? IconButton(
                                        tooltip: 'حذف من الجهاز',
                                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                        onPressed: () => deleteVoice(v, context, setS),
                                      )
                                    : IconButton(
                                        tooltip: 'تنزيل للعمل دون نت',
                                        icon: const Icon(Icons.download_for_offline_outlined, color: Color(0xFFE5C158), size: 22),
                                        onPressed: () => downloadVoice(v, context, setS),
                                      ),
                        onTap: () async {
                          final changed = selectedVoiceId != id;
                          selectedVoiceId = id;
                          _safeNotify();
                          setS(() {});
                          if (changed && playing) {
                            await player.stop();
                            playing = false;
                            _safeNotify();
                            if (context.mounted) await togglePlay(context);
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

  Widget buildBar(BuildContext context, {bool compact = false}) {
    final v = activeVoice;
    final id = v['id'] ?? '';
    final bundled = isBundled(v);
    final saved = bundled || downloaded[id] == true;
    final prog = downloadProgress[id];
    final busy = prog != null;
    final activeName = (activeNameIndex != null &&
            activeNameIndex! >= 0 &&
            activeNameIndex! < kAsma99Names.length)
        ? kAsma99Names[activeNameIndex!]
        : null;

    return Container(
      color: const Color(0xFF0B3B2E),
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: compact ? 6 : 8),
      child: SafeArea(
        top: false,
        bottom: true,
        child: Row(
          children: [
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              onPressed: loading ? null : () => togglePlay(context),
              icon: loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFFE5C158)),
                    )
                  : Icon(
                      playing ? Icons.pause_circle_filled : Icons.play_circle_filled,
                      color: const Color(0xFFE5C158),
                      size: compact ? 34 : 36,
                    ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: InkWell(
                onTap: () => openVoiceSheet(context),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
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
                          if (activeName != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                              decoration: BoxDecoration(
                                color: const Color(0x33E5C158),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFE5C158), width: 0.9),
                              ),
                              child: Text(
                                activeName,
                                style: const TextStyle(
                                  color: Color(0xFFE5C158),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        playing
                            ? 'اضغط على أي اسم في اللوحة للانتقال إليه'
                            : (bundled
                                ? 'مدمج دون إنترنت ✓ • اضغط لتغيير القارئ'
                                : (saved ? 'محفوظ دون إنترنت ✓ • اضغط لتغيير القارئ' : 'استماع لأسماء الله الحسنى • اضغط لتغيير القارئ')),
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!kIsWeb && !bundled)
              busy
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CircularProgressIndicator(
                              value: prog,
                              strokeWidth: 2.2,
                              color: const Color(0xFFE5C158),
                              backgroundColor: Colors.white24,
                            ),
                            Text(
                              '${(prog * 100).round()}%',
                              style: const TextStyle(color: Color(0xFFE5C158), fontSize: 8, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    )
                  : saved
                      ? IconButton(
                          tooltip: 'إدارة الأصوات',
                          icon: const Icon(Icons.check_circle, color: Color(0xFF8CE6A8), size: 22),
                          onPressed: () => openVoiceSheet(context),
                        )
                      : IconButton(
                          tooltip: 'تنزيل للعمل دون إنترنت',
                          icon: const Icon(Icons.download_for_offline_outlined, color: Color(0xFFE5C158), size: 24),
                          onPressed: () => downloadVoice(v, context),
                        ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _stSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _cmpSub?.cancel();
    player.dispose();
    super.dispose();
  }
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
  _AsmaPlaybackController? _asmaCtrl;

  bool get _isAsmaScreen => widget.fileNames.contains('pdf_612.webp');

  @override
  void initState() {
    super.initState();
    if (_isAsmaScreen) {
      _asmaCtrl = _AsmaPlaybackController()..addListener(_onAsmaChanged);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) precacheExtraPages(context, widget.fileNames, 0);
    });
  }

  void _onAsmaChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _asmaCtrl?.removeListener(_onAsmaChanged);
    _asmaCtrl?.dispose();
    super.dispose();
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
          bottom: !_isAsmaScreen,
          child: Builder(
            builder: (ctx) {
              final isLandscape = MediaQuery.of(ctx).orientation == Orientation.landscape;
              Widget buildTile(String fn) {
                final isAsmaFn = fn == 'pdf_612.webp';
                final tile = _ExtraPageTile(
                  fileName: fn,
                  filter: filter,
                  isNight: isNight,
                  fillScreen: !isLandscape,
                  activeAsmaIndex: isAsmaFn ? _asmaCtrl?.activeNameIndex : null,
                  onTapAsmaIndex: isAsmaFn && _asmaCtrl != null
                      ? (idx) => _asmaCtrl!.seekToNameIndex(idx, context: context)
                      : null,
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
        bottomNavigationBar: _isAsmaScreen && _asmaCtrl != null ? _asmaCtrl!.buildBar(context) : null,
      ),
    );
  }
}

final Map<String, ImageProvider> _kExtraProviderCache = {};
final Map<String, Future<ImageProvider?>> _kExtraFutureCache = {};

ImageProvider _optimizedProvider(ImageProvider raw) {
  return ResizeImage.resizeIfNeeded(1200, null, raw);
}

Future<ImageProvider?> _resolveExtraImageCached(String fileName) {
  final cached = _kExtraProviderCache[fileName];
  if (cached != null) return Future.value(cached);
  return _kExtraFutureCache.putIfAbsent(fileName, () async {
    const cdnBase = 'https://cdn.jsdelivr.net/gh/itqan-tech-app/mushaf-alabad@main/assets/extras';
    const rawBase = 'https://raw.githubusercontent.com/itqan-tech-app/mushaf-alabad/main/assets/extras';
    if (kIsWeb) {
      final p = _optimizedProvider(NetworkImage('$cdnBase/$fileName'));
      _kExtraProviderCache[fileName] = p;
      return p;
    }
    final assetPath = 'assets/extras/$fileName';
    try {
      await rootBundle.load(assetPath);
      final p = _optimizedProvider(AssetImage(assetPath));
      _kExtraProviderCache[fileName] = p;
      return p;
    } catch (_) {}

    final dir = await getApplicationDocumentsDirectory();
    final cacheDir = Directory('${dir.path}/extras_cache');
    if (!await cacheDir.exists()) await cacheDir.create(recursive: true);
    final f = File('${cacheDir.path}/$fileName');
    if (await f.exists()) {
      final p = _optimizedProvider(FileImage(f));
      _kExtraProviderCache[fileName] = p;
      return p;
    }
    for (final base in [cdnBase, rawBase]) {
      try {
        final resp = await http.get(Uri.parse('$base/$fileName')).timeout(const Duration(seconds: 20));
        if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
          await f.writeAsBytes(resp.bodyBytes);
          final p = _optimizedProvider(FileImage(f));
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
  final int? activeAsmaIndex;
  final ValueChanged<int>? onTapAsmaIndex;

  const _ExtraPageTile({
    required this.fileName,
    required this.filter,
    required this.isNight,
    this.fillScreen = true,
    this.activeAsmaIndex,
    this.onTapAsmaIndex,
  });

  @override
  State<_ExtraPageTile> createState() => _ExtraPageTileState();
}

class _ExtraPageTileState extends State<_ExtraPageTile> {
  int _retryTick = 0;

  Widget _renderProvider(BuildContext context, ImageProvider prov) {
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
    final croppedExtra = _buildCroppedExtraWithLetterBadge(
      img,
      widget.fileName,
      isNight: widget.isNight,
      activeAsmaIndex: widget.activeAsmaIndex,
      onTapAsmaIndex: widget.onTapAsmaIndex,
    );
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    if (widget.fillScreen && !isLandscape) {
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
  }

  @override
  Widget build(BuildContext context) {
    // قراءة متزامنة فورية من الكاش لمنع أي وميض أو شاشة تحميل عند التقليب
    final syncProv = _kExtraProviderCache[widget.fileName];
    if (syncProv != null) return _renderProvider(context, syncProv);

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
        return _renderProvider(context, prov);
      },
    );
  }
}

/// بطاقة ملحق مخطوط تُعرض مباشرة بعد سورة الناس داخل قارئ المصحف بملء المساحة الآمنة على حدود الإطار مع الترقيم بالحروف (أ - ز)
/// وتُظهر شريط صوت أسماء الله الحسنى والتظليل المتزامن تلقائياً على صفحة أسماء الله الحسنى (pdf_612.webp)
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
  _AsmaPlaybackController? _asmaCtrl;

  bool get _isAsmaPage => widget.fileName == 'pdf_612.webp';

  @override
  void initState() {
    super.initState();
    if (_isAsmaPage) {
      _asmaCtrl = _AsmaPlaybackController()..addListener(_onAsmaChanged);
    }
  }

  @override
  void didUpdateWidget(covariant HandwrittenExtraPageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fileName != widget.fileName) {
      if (_isAsmaPage && _asmaCtrl == null) {
        _asmaCtrl = _AsmaPlaybackController()..addListener(_onAsmaChanged);
      } else if (!_isAsmaPage && _asmaCtrl != null) {
        _asmaCtrl?.removeListener(_onAsmaChanged);
        _asmaCtrl?.dispose();
        _asmaCtrl = null;
      }
    }
  }

  void _onAsmaChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _asmaCtrl?.removeListener(_onAsmaChanged);
    _asmaCtrl?.dispose();
    super.dispose();
  }

  Widget _renderProvider(BuildContext context, ImageProvider prov, double screenW) {
    Widget img = Image(image: prov, fit: BoxFit.fill, gaplessPlayback: true, filterQuality: FilterQuality.medium);
    if (widget.filter != null) img = ColorFiltered(colorFilter: widget.filter!, child: img);
    final cropped = _buildCroppedExtraWithLetterBadge(
      img,
      widget.fileName,
      isNight: widget.isNight,
      activeAsmaIndex: _isAsmaPage ? _asmaCtrl?.activeNameIndex : null,
      onTapAsmaIndex: _isAsmaPage && _asmaCtrl != null
          ? (idx) => _asmaCtrl!.seekToNameIndex(idx, context: context)
          : null,
    );
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    if (widget.continuous) {
      final pageWidget = isLandscape
          ? SizedBox(width: screenW, child: FittedBox(fit: BoxFit.fitWidth, child: cropped))
          : SizedBox(
              width: screenW,
              height: widget.continuousHeight ?? screenW * 1.4,
              child: FittedBox(fit: BoxFit.fill, child: cropped),
            );
      if (_isAsmaPage && _asmaCtrl != null) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            pageWidget,
            _asmaCtrl!.buildBar(context, compact: true),
          ],
        );
      }
      return pageWidget;
    }
    if (isLandscape) {
      final scroll = SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: SizedBox(
          width: screenW,
          child: FittedBox(fit: BoxFit.fitWidth, child: cropped),
        ),
      );
      if (_isAsmaPage && _asmaCtrl != null) {
        return Column(
          children: [
            Expanded(child: scroll),
            _asmaCtrl!.buildBar(context, compact: true),
          ],
        );
      }
      return scroll;
    }
    if (_isAsmaPage && _asmaCtrl != null) {
      return Column(
        children: [
          Expanded(
            child: SizedBox.expand(
              child: FittedBox(fit: BoxFit.fill, child: cropped),
            ),
          ),
          _asmaCtrl!.buildBar(context, compact: true),
        ],
      );
    }
    return SafeArea(
      top: false,
      bottom: true,
      child: SizedBox.expand(
        child: FittedBox(fit: BoxFit.fill, child: cropped),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    // قراءة متزامنة فورية من الكاش لمنع أي وميض أو دائرة تحميل أثناء التقليب السريع
    final syncProv = _kExtraProviderCache[widget.fileName];
    if (syncProv != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: _renderProvider(context, syncProv, screenW),
      );
    }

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
                    const Text(
                      'تعذر تحميل صفحة الملحق — تأكد من الاتصال ثم أعد المحاولة',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey, fontSize: 13),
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
          return _renderProvider(context, prov, screenW);
        },
      ),
    );
  }
}
