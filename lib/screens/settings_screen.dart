import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../services/app_locale_service.dart';

const int kCurrentAppBuildNumber = 76;
const String kCurrentAppVersionLabel = 'V1.1.0 (بناء 76)';
const String kItqanWebsiteUrl = 'https://itqan-tech.netlify.app';
const String kVersionCheckUrl = 'https://itqan-tech.netlify.app/mushaf/version.json';

class SettingsScreen extends StatefulWidget {
  final String readingTheme;
  final VoidCallback onOpenBackupRestore;
  final VoidCallback onOpenUsageGuide;
  final Future<void> Function() onResetDisplayDefaults;
  final Future<void> Function() onResetHints;

  const SettingsScreen({
    super.key,
    required this.readingTheme,
    required this.onOpenBackupRestore,
    required this.onOpenUsageGuide,
    required this.onResetDisplayDefaults,
    required this.onResetHints,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _scanningStorage = true;
  int _pagesBytes = 0;
  int _recitationBytes = 0;
  int _adhanBytes = 0;
  int _extrasBytes = 0;

  bool _checkingUpdate = false;
  String _updateStatusText = '';

  bool get _isDark => widget.readingTheme == 'night';
  Color get _bg => _isDark ? const Color(0xFF111514) : const Color(0xFFF6F3EB);
  Color get _card => _isDark ? const Color(0xFF1A211F) : Colors.white;
  Color get _txt => _isDark ? const Color(0xFFF1EFE8) : const Color(0xFF1A1A1A);
  Color get _subTxt => _isDark ? Colors.white70 : Colors.black54;

  @override
  void initState() {
    super.initState();
    _scanStorage();
  }

  Future<int> _dirSize(Directory d) async {
    if (!await d.exists()) return 0;
    int total = 0;
    await for (final entity in d.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }

  Future<void> _scanStorage() async {
    if (kIsWeb) {
      if (mounted) setState(() => _scanningStorage = false);
      return;
    }
    setState(() => _scanningStorage = true);
    try {
      final dir = await getApplicationDocumentsDirectory();
      final pBytes = await _dirSize(Directory('${dir.path}/pages_cache')) +
          await _dirSize(Directory('${dir.path}/pages_plain_cache'));
      final rBytes = await _dirSize(Directory('${dir.path}/audio_cache'));
      final eBytes = await _dirSize(Directory('${dir.path}/extras_cache'));
      int aBytes = 0;
      await for (final entity in dir.list(recursive: false, followLinks: false)) {
        if (entity is File) {
          final bn = entity.uri.pathSegments.isNotEmpty ? entity.uri.pathSegments.last : '';
          if (bn.startsWith('adhan_') || bn.startsWith('asma_')) {
            try {
              aBytes += await entity.length();
            } catch (_) {}
          }
        }
      }
      if (mounted) {
        setState(() {
          _pagesBytes = pBytes;
          _recitationBytes = rBytes;
          _adhanBytes = aBytes;
          _extrasBytes = eBytes;
          _scanningStorage = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _scanningStorage = false);
    }
  }

  String _fmtBytes(int b) {
    if (b < 1024) return '0 ك.ب';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} ك.ب';
    return '${(b / (1024 * 1024)).toStringAsFixed(1)} م.ب';
  }

  Future<void> _clearCategory(String kind) async {
    if (kIsWeb) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      if (kind == 'pages') {
        for (final sub in ['pages_cache', 'pages_plain_cache']) {
          final d = Directory('${dir.path}/$sub');
          if (await d.exists()) await d.delete(recursive: true);
        }
      } else if (kind == 'audio') {
        final d = Directory('${dir.path}/audio_cache');
        if (await d.exists()) await d.delete(recursive: true);
      } else if (kind == 'adhan') {
        await for (final entity in dir.list(recursive: false, followLinks: false)) {
          if (entity is File) {
            final bn = entity.uri.pathSegments.isNotEmpty ? entity.uri.pathSegments.last : '';
            if (bn.startsWith('adhan_') || bn.startsWith('asma_')) {
              await entity.delete();
            }
          }
        }
      }
      await _scanStorage();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحرير المساحة بنجاح ✓')),
        );
      }
    } catch (_) {}
  }

  Future<void> _checkForUpdates() async {
    setState(() {
      _checkingUpdate = true;
      _updateStatusText = '';
    });
    try {
      final resp = await http.get(Uri.parse(kVersionCheckUrl)).timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final remoteBuild = int.tryParse('${data['build_number'] ?? 0}') ?? 0;
        final remoteVer = '${data['version'] ?? '1.0.0'}';
        if (mounted) {
          setState(() {
            if (remoteBuild > kCurrentAppBuildNumber) {
              _updateStatusText = 'يتوفر تحديث جديد: V$remoteVer (بناء $remoteBuild) — متاح للتحميل من موقع إتقان للتقنية:\n$kItqanWebsiteUrl';
            } else {
              _updateStatusText = 'لديك أحدث إصدار من تطبيق مصحف العابد ($kCurrentAppVersionLabel) ✓';
            }
          });
        }
      } else if (mounted) {
        setState(() => _updateStatusText = 'تعذّر التحقق حالياً، تأكد من اتصال الإنترنت.');
      }
    } catch (_) {
      if (mounted) setState(() => _updateStatusText = 'تعذّر التحقق حالياً، تأكد من اتصال الإنترنت.');
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalBytes = _pagesBytes + _recitationBytes + _adhanBytes + _extrasBytes;
    return ValueListenableBuilder<String>(
      valueListenable: AppLocaleService.instance.langNotifier,
      builder: (_, langCode, __) {
        final isEn = langCode == 'en';
        String tr(String ar, String en) => isEn ? en : ar;
        return Directionality(
          textDirection: isEn ? TextDirection.ltr : TextDirection.rtl,
          child: Scaffold(
            backgroundColor: _bg,
            appBar: AppBar(
              backgroundColor: const Color(0xFF0B3B2E),
              foregroundColor: Colors.white,
              title: Text(tr('الإعدادات وحول التطبيق', 'Settings & About')),
            ),
            body: SafeArea(
              top: false,
              bottom: true,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                children: [
                  // بطاقة اختيار لغة التطبيق (العربية / الإنجليزية)
                  Card(
                    color: _card,
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Color(0x55D4AF37)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.language, color: Color(0xFFD4AF37), size: 22),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  isEn ? 'App Language / لغة التطبيق' : 'لغة التطبيق / App Language',
                                  style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 14.5),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tr(
                              'تبقى صفحات المصحف بخط اليد العربي الأصلي، وتتغير القوائم واتجاه الواجهة تلقائياً.',
                              'Handwritten Mushaf pages stay in original Arabic script; app menus & layout switch immediately.',
                            ),
                            style: TextStyle(color: _subTxt, fontSize: 11.5),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('العربية (الافتراضية)'),
                                selected: !isEn,
                                selectedColor: const Color(0xFFD4AF37),
                                onSelected: (_) => AppLocaleService.instance.setLanguage('ar'),
                              ),
                              ChoiceChip(
                                label: const Text('English'),
                                selected: isEn,
                                selectedColor: const Color(0xFFD4AF37),
                                onSelected: (_) => AppLocaleService.instance.setLanguage('en'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  // 1. Storage Manager (mobile only)
                  if (!kIsWeb) ...[
                    Card(
                      color: _card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: Color(0x44D4AF37)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.storage_outlined, color: Color(0xFFD4AF37), size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(tr('إدارة مساحة التخزين', 'Storage Manager'), style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 14.5)),
                                ),
                                Text(
                                  _scanningStorage ? tr('جاري الحساب…', 'Calculating…') : tr('الإجمالي: ${_fmtBytes(totalBytes)}', 'Total: ${_fmtBytes(totalBytes)}'),
                                  style: TextStyle(color: _subTxt, fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                            const Divider(height: 16),
                            _storageRow(tr('صفحات المصحف المحفوظة', 'Cached Mushaf Pages'), _pagesBytes, () => _clearCategory('pages'), tr('مسح', 'Clear')),
                            _storageRow(tr('التلاوات الصوتية المحفوظة', 'Downloaded Recitations'), _recitationBytes, () => _clearCategory('audio'), tr('مسح', 'Clear')),
                            _storageRow(tr('أصوات المؤذنين وأسماء الله الحسنى', 'Adhan & Asma Al-Husna Audio'), _adhanBytes, () => _clearCategory('adhan'), tr('مسح', 'Clear')),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  // 2. Updates Check
                  Card(
                    color: _card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Color(0x33D4AF37)),
                    ),
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.system_update_outlined, color: Color(0xFFD4AF37)),
                          title: Text(tr('التحقق من وجود تحديث جديد', 'Check for Updates'), style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 14)),
                          subtitle: Text(tr('الإصدار المثبّت: $kCurrentAppVersionLabel', 'Installed Version: $kCurrentAppVersionLabel'), style: TextStyle(color: _subTxt, fontSize: 11.5)),
                          trailing: _checkingUpdate
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0B3B2E)))
                              : const Icon(Icons.refresh, color: Color(0xFFD4AF37)),
                          onTap: _checkingUpdate ? null : _checkForUpdates,
                        ),
                        if (_updateStatusText.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _isDark ? const Color(0xFF14382B) : const Color(0xFFEAF4EE),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: SelectableText(_updateStatusText, style: TextStyle(color: _txt, fontSize: 12, height: 1.5)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 3. Backup, Reset & Help
                  Card(
                    color: _card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Color(0x33D4AF37)),
                    ),
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.backup_outlined, color: Color(0xFFD4AF37)),
                          title: Text(tr('النسخ الاحتياطي والاستعادة', 'Backup & Restore'), style: TextStyle(color: _txt, fontSize: 14)),
                          subtitle: Text(tr('حفظ واسترجاع العلامات المرجعية والختمة والملاحظات', 'Save and restore bookmarks, khatma, and notes'), style: TextStyle(color: _subTxt, fontSize: 11.5)),
                          onTap: () {
                            Navigator.pop(context);
                            widget.onOpenBackupRestore();
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.restart_alt, color: Color(0xFFD4AF37)),
                          title: Text(tr('إعادة الإعدادات للوضع الافتراضي', 'Reset Display Settings'), style: TextStyle(color: _txt, fontSize: 14)),
                          subtitle: Text(tr('دون مسح العلامات المرجعية أو الملاحظات', 'Without deleting bookmarks or notes'), style: TextStyle(color: _subTxt, fontSize: 11.5)),
                          onTap: () async {
                            await widget.onResetDisplayDefaults();
                            if (mounted) Navigator.pop(context);
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.tips_and_updates_outlined, color: Color(0xFFD4AF37)),
                          title: Text(tr('إعادة تفعيل شروحات الأزرار الذكية', 'Re-enable Smart Tooltips'), style: TextStyle(color: _txt, fontSize: 14)),
                          onTap: () async {
                            await widget.onResetHints();
                            if (mounted) Navigator.pop(context);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 4. Share, Guide & About Itqan Tech
                  Card(
                    color: _card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Color(0x33D4AF37)),
                    ),
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.volunteer_activism_outlined, color: Color(0xFFD4AF37)),
                          title: Text(tr('شارك التطبيق كصدقة جارية', 'Share App (Sadaqah Jariyah)'), style: TextStyle(color: _txt, fontSize: 14)),
                          onTap: () {
                            Share.share(
                              'تطبيق «مصحف العابد» — المصحف الشريف مخطوطاً 100% بخط اليد بالرسم العثماني، مع التلاوة والتفسير والزاد اليومي مجاناً وبدون إعلانات:\n$kItqanWebsiteUrl',
                            );
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.help_outline, color: Color(0xFFD4AF37)),
                          title: Text(tr('تعليمات الاستخدام والمساعدة', 'Usage Guide & Help'), style: TextStyle(color: _txt, fontSize: 14)),
                          onTap: () {
                            Navigator.pop(context);
                            widget.onOpenUsageGuide();
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.verified_outlined, color: Color(0xFFD4AF37)),
                          title: Text('إتقان للتقنية — ITQAN TECH', style: TextStyle(color: _txt, fontWeight: FontWeight.bold, fontSize: 13.5)),
                          subtitle: Text(tr('تطوير ونشر تطبيق مصحف العابد المخطوط • $kCurrentAppVersionLabel', 'Developed & Published by ITQAN TECH • $kCurrentAppVersionLabel'), style: TextStyle(color: _subTxt, fontSize: 11)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _storageRow(String label, int bytes, VoidCallback onClear, String clearLabel) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(color: _txt, fontSize: 13))),
          Text(_fmtBytes(bytes), style: TextStyle(color: _subTxt, fontSize: 12, fontWeight: FontWeight.bold)),
          const SizedBox(width: 8),
          if (bytes > 2048)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Colors.redAccent,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: onClear,
              child: Text(clearLabel, style: const TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}
