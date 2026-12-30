import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import '../data/madinah_index.dart';
import '../services/audio_service.dart';
import '../services/prayer_times_service.dart';

class AudioDownloadScreen extends StatefulWidget {
  final MushafAudioService audioService;
  final int currentSurah;
  const AudioDownloadScreen({super.key, required this.audioService, required this.currentSurah});

  @override
  State<AudioDownloadScreen> createState() => _AudioDownloadScreenState();
}

class _AudioDownloadScreenState extends State<AudioDownloadScreen> {
  late ReciterInfo _reciter;
  late int _startSurah;
  int _startAyah = 1;
  late int _endSurah;
  late int _endAyah;

  bool _downloading = false;
  bool _cancelled = false;
  int _done = 0;
  int _total = 1;
  String _statusLabel = '';

  // Adhan muezzin offline manager
  final AudioPlayer _adhanPreviewPlayer = AudioPlayer();
  final Map<String, bool> _downloadedMuezzins = {};
  final Set<String> _downloadingMuezzins = {};
  String? _previewingMuezzinId;

  @override
  void initState() {
    super.initState();
    _reciter = widget.audioService.currentReciter;
    _startSurah = widget.currentSurah;
    _endSurah = widget.currentSurah;
    _endAyah = kSurahs[_endSurah - 1].ayahs;
    _adhanPreviewPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() => _previewingMuezzinId = null);
      }
    });
    _refreshDownloadedMuezzins();
  }

  @override
  void dispose() {
    _adhanPreviewPlayer.dispose();
    super.dispose();
  }

  Future<void> _refreshDownloadedMuezzins() async {
    if (kIsWeb) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final map = <String, bool>{};
      for (final m in kAdhanMuezzins) {
        final id = m['id'] ?? '';
        if (id.isEmpty || id == 'default') continue;
        final f = File('${dir.path}/adhan_$id.mp3');
        map[id] = await f.exists() && (await f.length()) > 1024;
      }
      if (mounted) {
        setState(() {
          _downloadedMuezzins
            ..clear()
            ..addAll(map);
        });
      }
    } catch (_) {}
  }

  Future<void> _downloadMuezzin(Map<String, String> m) async {
    if (kIsWeb) return;
    final id = m['id'] ?? '';
    final url = m['url'] ?? '';
    if (id.isEmpty || url.isEmpty) return;
    setState(() => _downloadingMuezzins.add(id));
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/adhan_$id.mp3');
      final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 25));
      if (res.statusCode == 200 && res.bodyBytes.length > 1024) {
        await f.writeAsBytes(res.bodyBytes);
        if (mounted) {
          setState(() => _downloadedMuezzins[id] = true);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تم تنزيل صوت «${m['name']}» بنجاح ✓')),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذّر تنزيل صوت المؤذن حالياً، تأكد من اتصال الإنترنت')),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تنزيل صوت المؤذن حالياً، تأكد من اتصال الإنترنت')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingMuezzins.remove(id));
    }
  }

  Future<void> _deleteMuezzin(Map<String, String> m) async {
    if (kIsWeb) return;
    final id = m['id'] ?? '';
    if (id.isEmpty) return;
    if (_previewingMuezzinId == id) {
      await _adhanPreviewPlayer.stop();
      setState(() => _previewingMuezzinId = null);
    }
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/adhan_$id.mp3');
      if (await f.exists()) await f.delete();
      if (mounted) {
        setState(() => _downloadedMuezzins[id] = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم حذف صوت «${m['name']}» من الجهاز')),
        );
      }
    } catch (_) {}
  }

  Future<void> _togglePreviewMuezzin(Map<String, String> m) async {
    final id = m['id'] ?? '';
    final url = m['url'] ?? '';
    if (id.isEmpty || url.isEmpty) return;
    if (_previewingMuezzinId == id) {
      await _adhanPreviewPlayer.stop();
      if (mounted) setState(() => _previewingMuezzinId = null);
      return;
    }
    try {
      await _adhanPreviewPlayer.stop();
      if (mounted) setState(() => _previewingMuezzinId = id);
      if (!kIsWeb) {
        final dir = await getApplicationDocumentsDirectory();
        final f = File('${dir.path}/adhan_$id.mp3');
        if (await f.exists() && (await f.length()) > 1024) {
          await _adhanPreviewPlayer.play(DeviceFileSource(f.path));
          return;
        }
      }
      await _adhanPreviewPlayer.play(UrlSource(url));
    } catch (_) {
      if (mounted) {
        setState(() => _previewingMuezzinId = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تشغيل معاينة الصوت حالياً')),
        );
      }
    }
  }

  Future<void> _startDownload() async {
    if (_endSurah < _startSurah || (_endSurah == _startSurah && _endAyah < _startAyah)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تأكد أن موضع الانتهاء بعد موضع البدء')),
      );
      return;
    }
    setState(() {
      _downloading = true;
      _cancelled = false;
      _done = 0;
      _total = 1;
      _statusLabel = 'جاري تجهيز التنزيل...';
    });
    await widget.audioService.downloadRange(
      _reciter,
      _startSurah,
      _startAyah,
      _endSurah,
      _endAyah,
      isCancelled: () => _cancelled,
      onProgress: (d, t, label) {
        if (!mounted) return;
        setState(() {
          _done = d;
          _total = t;
          _statusLabel = label;
        });
      },
    );
    if (!mounted) return;
    setState(() => _downloading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_cancelled ? 'تم إيقاف التنزيل مؤقتاً (يمكنك الاستكمال لاحقاً)' : 'اكتمل تنزيل التلاوات بنجاح!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final startMaxAyah = kSurahs[_startSurah - 1].ayahs;
    final endMaxAyah = kSurahs[_endSurah - 1].ayahs;
    final downloadableMuezzins = kAdhanMuezzins.where((m) => (m['url'] ?? '').isNotEmpty).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F2E7),
        appBar: AppBar(
          title: const Text('تنزيل التلاوات والأذان'),
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Reciter selector
            const Text('القارئ', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0B3B2E))),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              value: _reciter.id,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              items: kReciters
                  .map((r) => DropdownMenuItem(value: r.id, child: Text('${r.name} (${r.style})')))
                  .toList(),
              onChanged: _downloading
                  ? null
                  : (id) {
                      if (id != null) {
                        setState(() => _reciter = kReciters.firstWhere((r) => r.id == id));
                      }
                    },
            ),
            const SizedBox(height: 12),
            // Quick presets
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: Text('السورة الحالية (${surahNameByNumber(widget.currentSurah)})'),
                  onPressed: _downloading
                      ? null
                      : () => setState(() {
                            _startSurah = widget.currentSurah;
                            _startAyah = 1;
                            _endSurah = widget.currentSurah;
                            _endAyah = kSurahs[widget.currentSurah - 1].ayahs;
                          }),
                ),
                ActionChip(
                  label: const Text('المصحف كاملاً (الفاتحة - الناس)'),
                  onPressed: _downloading
                      ? null
                      : () => setState(() {
                            _startSurah = 1;
                            _startAyah = 1;
                            _endSurah = 114;
                            _endAyah = 6;
                          }),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Start range
            const Center(
              child: Text('تحديد البدء', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0B3B2E))),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              value: _startSurah,
              decoration: InputDecoration(
                labelText: 'السورة',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              items: kSurahs.map((s) => DropdownMenuItem(value: s.number, child: Text('${s.number}. ${s.name}'))).toList(),
              onChanged: _downloading
                  ? null
                  : (v) {
                      if (v != null) {
                        setState(() {
                          _startSurah = v;
                          _startAyah = 1;
                          if (_endSurah < _startSurah) {
                            _endSurah = _startSurah;
                            _endAyah = kSurahs[_endSurah - 1].ayahs;
                          }
                        });
                      }
                    },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              value: _startAyah.clamp(1, startMaxAyah),
              decoration: InputDecoration(
                labelText: 'الآية',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              items: List.generate(startMaxAyah, (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}'))),
              onChanged: _downloading ? null : (v) => setState(() => _startAyah = v ?? 1),
            ),

            const SizedBox(height: 18),
            // End range
            const Center(
              child: Text('تحديد الانتهاء', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0B3B2E))),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              value: _endSurah,
              decoration: InputDecoration(
                labelText: 'السورة',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              items: kSurahs.map((s) => DropdownMenuItem(value: s.number, child: Text('${s.number}. ${s.name}'))).toList(),
              onChanged: _downloading
                  ? null
                  : (v) {
                      if (v != null) {
                        setState(() {
                          _endSurah = v;
                          _endAyah = kSurahs[v - 1].ayahs;
                        });
                      }
                    },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              value: _endAyah.clamp(1, endMaxAyah),
              decoration: InputDecoration(
                labelText: 'الآية',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              items: List.generate(endMaxAyah, (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}'))),
              onChanged: _downloading ? null : (v) => setState(() => _endAyah = v ?? endMaxAyah),
            ),

            const SizedBox(height: 20),
            if (_downloading) ...[
              Text('$_statusLabel  ($_done / $_total آية)',
                  textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _done / _total, color: const Color(0xFF0B3B2E)),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                onPressed: () => setState(() => _cancelled = true),
                icon: const Icon(Icons.stop),
                label: const Text('إيقاف التنزيل'),
              ),
            ] else
              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0B3B2E),
                    foregroundColor: const Color(0xFFE5C158),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _startDownload,
                  icon: const Icon(Icons.download),
                  label: const Text('تنزيل التلاوات المحددة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),

            const SizedBox(height: 28),
            const Divider(),
            const SizedBox(height: 12),
            Row(
              children: const [
                Icon(Icons.mosque_outlined, color: Color(0xFF0B3B2E), size: 22),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'أصوات المؤذنين للأذان (بدون إنترنت)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0B3B2E)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'استمع لصوت المؤذن مباشرة أو نزّله على جهازك ليعمل الأذان بصوته تلقائياً دون الحاجة للإنترنت.',
              style: TextStyle(fontSize: 12.5, color: Colors.black54),
            ),
            const SizedBox(height: 10),
            ...downloadableMuezzins.map((m) {
              final id = m['id'] ?? '';
              final name = m['name'] ?? '';
              final isDownloaded = _downloadedMuezzins[id] == true;
              final isDownloading = _downloadingMuezzins.contains(id);
              final isPreviewing = _previewingMuezzinId == id;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  leading: IconButton(
                    tooltip: isPreviewing ? 'إيقاف المعاينة' : 'استماع للمؤذن',
                    icon: Icon(
                      isPreviewing ? Icons.stop_circle : Icons.play_circle_fill,
                      color: isPreviewing ? Colors.red.shade700 : const Color(0xFF0B3B2E),
                      size: 30,
                    ),
                    onPressed: () => _togglePreviewMuezzin(m),
                  ),
                  title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: Text(
                    kIsWeb
                        ? 'معاينة فورية عبر المتصفح'
                        : (isDownloaded ? 'محفوظ على الجهاز ✓' : 'غير منزّل بعد'),
                    style: TextStyle(
                      fontSize: 12,
                      color: isDownloaded ? Colors.green.shade800 : Colors.black54,
                    ),
                  ),
                  trailing: kIsWeb
                      ? null
                      : isDownloading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF0B3B2E)),
                            )
                          : isDownloaded
                              ? IconButton(
                                  tooltip: 'حذف من الجهاز',
                                  icon: Icon(Icons.delete_outline, color: Colors.red.shade700),
                                  onPressed: () => _deleteMuezzin(m),
                                )
                              : ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF0B3B2E),
                                    foregroundColor: const Color(0xFFE5C158),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () => _downloadMuezzin(m),
                                  icon: const Icon(Icons.download, size: 16),
                                  label: const Text('تنزيل', style: TextStyle(fontSize: 12.5)),
                                ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
