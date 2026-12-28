import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class PageImageService {
  static final PageImageService instance = PageImageService._();
  PageImageService._();

  static const String _localDownloadDir = '/storage/emulated/0/Download/mushaf_alabad_webp';
  static const String _cdnBase =
      'https://cdn.jsdelivr.net/gh/773124121h-stack/mushaf-alabad@main/assets/pages';
  static const String _githubRawBase =
      'https://raw.githubusercontent.com/773124121h-stack/mushaf-alabad/main/assets/pages';
  static const String _plainCdnBase =
      'https://cdn.jsdelivr.net/gh/773124121h-stack/mushaf-alabad@main/assets/pages_plain';
  static const String _plainRawBase =
      'https://raw.githubusercontent.com/773124121h-stack/mushaf-alabad/main/assets/pages_plain';

  // الـ 17 صفحة التي تختلف بين مصحف العابد بالرسم ومصحف العابد بدون رسم
  static const Set<int> kPlainVariantPages = {
    50, 151, 208, 249, 305, 312, 367, 377, 440, 453, 483, 496, 515, 518, 531, 564, 598
  };

  bool usePlainEdition = false;
  bool? _hasBundledAssets;
  String? _cacheDirPath;
  String? _plainCacheDirPath;
  bool _cancelAllDownload = false;

  Future<void> init() async {
    if (kIsWeb) {
      _hasBundledAssets = false;
      return;
    }
    final dir = await getApplicationDocumentsDirectory();
    final cacheDir = Directory('${dir.path}/pages_cache');
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    _cacheDirPath = cacheDir.path;

    final plainCacheDir = Directory('${dir.path}/pages_plain_cache');
    if (!await plainCacheDir.exists()) {
      await plainCacheDir.create(recursive: true);
    }
    _plainCacheDirPath = plainCacheDir.path;

    try {
      await rootBundle.load('assets/pages/001.webp');
      _hasBundledAssets = true;
    } catch (_) {
      _hasBundledAssets = false;
      await _requestStoragePermissionOnce();
    }
  }

  bool get isBundledOffline => _hasBundledAssets == true;

  Future<void> _requestStoragePermissionOnce() async {
    try {
      if (Platform.isAndroid) {
        final photos = await Permission.photos.status;
        if (!photos.isGranted) {
          await Permission.photos.request();
        }
        final storage = await Permission.storage.status;
        if (!storage.isGranted) {
          await Permission.storage.request();
        }
      }
    } catch (_) {}
  }

  String _fileName(int pageNum) => '${pageNum.toString().padLeft(3, '0')}.webp';

  File? _existingLocalFile(int pageNum) {
    final name = _fileName(pageNum);
    final dlFile = File('$_localDownloadDir/$name');
    if (dlFile.existsSync()) return dlFile;
    if (_cacheDirPath != null) {
      final cached = File('$_cacheDirPath/$name');
      if (cached.existsSync()) return cached;
    }
    return null;
  }

  int countOfflinePages() {
    if (kIsWeb) return 0;
    if (isBundledOffline) return 604;
    int count = 0;
    for (int p = 1; p <= 604; p++) {
      if (_existingLocalFile(p) != null) count++;
    }
    return count;
  }

  int countOfflinePlainPages() {
    if (kIsWeb) return 0;
    if (_plainCacheDirPath == null) return 0;
    int count = 0;
    for (final p in kPlainVariantPages) {
      final f = File('$_plainCacheDirPath/${_fileName(p)}');
      if (f.existsSync()) count++;
    }
    return count;
  }

  Future<void> downloadPlainVariantPages({required void Function(int done, int total) onProgress}) async {
    if (kIsWeb) return;
    if (_plainCacheDirPath == null) await init();
    _cancelAllDownload = false;
    final pages = kPlainVariantPages.toList()..sort();
    final total = pages.length;
    int done = 0;
    for (final p in pages) {
      if (_cancelAllDownload) break;
      final name = _fileName(p);
      final target = File('$_plainCacheDirPath/$name');
      if (!await target.exists()) {
        await _resolvePlainVariant(p);
      }
      done++;
      onProgress(done, total);
    }
  }

  void cancelDownloadAll() {
    _cancelAllDownload = true;
  }

  Future<void> downloadAllPages({required void Function(int done, int total) onProgress}) async {
    if (kIsWeb) return;
    if (isBundledOffline) {
      onProgress(604, 604);
      return;
    }
    _cancelAllDownload = false;
    int done = 0;
    for (int p = 1; p <= 604; p++) {
      if (_cancelAllDownload) break;
      if (_existingLocalFile(p) == null) {
        await resolveOrDownloadPageFile(p);
      }
      done++;
      onProgress(done, 604);
    }
  }

  Future<File?> resolveOrDownloadPageFile(int pageNum) async {
    final local = _existingLocalFile(pageNum);
    if (local != null) return local;
    if (_cacheDirPath == null) await init();
    final name = _fileName(pageNum);
    final target = File('$_cacheDirPath/$name');
    if (await target.exists()) return target;

    for (final base in [_cdnBase, _githubRawBase]) {
      try {
        final resp = await http.get(Uri.parse('$base/$name')).timeout(const Duration(seconds: 20));
        if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
          await target.writeAsBytes(resp.bodyBytes);
          return target;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<File?> getShareablePageFile(int pageNum) async {
    if (kIsWeb) return null;
    final name = _fileName(pageNum);
    if (usePlainEdition && kPlainVariantPages.contains(pageNum)) {
      try {
        final bytes = await rootBundle.load('assets/pages_plain/$name');
        final dir = await getTemporaryDirectory();
        final outFile = File('${dir.path}/mushaf_alabad_rasm_p$pageNum.webp');
        await outFile.writeAsBytes(bytes.buffer.asUint8List());
        return outFile;
      } catch (_) {}
      if (_plainCacheDirPath != null) {
        final cached = File('$_plainCacheDirPath/$name');
        if (cached.existsSync()) return cached;
      }
    }
    if (isBundledOffline) {
      final bytes = await rootBundle.load('assets/pages/$name');
      final dir = await getTemporaryDirectory();
      final outFile = File('${dir.path}/mushaf_alabad_p$pageNum.webp');
      await outFile.writeAsBytes(bytes.buffer.asUint8List());
      return outFile;
    }
    return resolveOrDownloadPageFile(pageNum);
  }

  Future<ImageProvider?> _resolvePlainVariant(int pageNum) async {
    final name = _fileName(pageNum);
    final assetPath = 'assets/pages_plain/$name';
    try {
      await rootBundle.load(assetPath);
      return AssetImage(assetPath);
    } catch (_) {}

    if (_plainCacheDirPath == null) await init();
    final target = File('$_plainCacheDirPath/$name');
    if (await target.exists()) return FileImage(target);

    for (final base in [_plainCdnBase, _plainRawBase]) {
      try {
        final resp = await http.get(Uri.parse('$base/$name')).timeout(const Duration(seconds: 20));
        if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
          await target.writeAsBytes(resp.bodyBytes);
          return FileImage(target);
        }
      } catch (_) {}
    }
    return null;
  }

  /// تحميل وفك تشفير الصفحات المجاورة مسبقاً في الذاكرة لسلاسة فائقة عند التقليب
  void precacheAdjacentPages(BuildContext context, int currentPage) {
    final targets = [currentPage + 1, currentPage - 1, currentPage + 2];
    for (final p in targets) {
      if (p < 1 || p > 604) continue;
      final name = _fileName(p);
      ImageProvider? provider;
      if (kIsWeb) {
        final url = (usePlainEdition && kPlainVariantPages.contains(p))
            ? '$_plainCdnBase/$name'
            : '$_cdnBase/$name';
        provider = NetworkImage(url);
      } else if (usePlainEdition && kPlainVariantPages.contains(p)) {
        if (_plainCacheDirPath != null) {
          final f = File('$_plainCacheDirPath/$name');
          if (f.existsSync()) provider = FileImage(f);
        }
      } else if (isBundledOffline) {
        provider = AssetImage('assets/pages/$name');
      } else {
        final local = _existingLocalFile(p);
        if (local != null) {
          provider = FileImage(local);
        } else {
          // تنزيل صامت في الخلفية للصفحة التالية في النسخة الخفيفة
          resolveOrDownloadPageFile(p);
        }
      }
      if (provider != null) {
        precacheImage(provider, context).catchError((_) {});
      }
    }
  }

  Widget buildPageImage(int pageNum) {
    if (kIsWeb) {
      final name = _fileName(pageNum);
      final url = (usePlainEdition && kPlainVariantPages.contains(pageNum))
          ? '$_plainCdnBase/$name'
          : '$_cdnBase/$name';
      return Image.network(
        url,
        fit: BoxFit.fill,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        loadingBuilder: (_, child, prog) =>
            prog == null ? child : const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E))),
        errorBuilder: (_, __, ___) => Center(child: Text('صفحة $pageNum', style: const TextStyle(color: Colors.grey))),
      );
    }
    if (usePlainEdition && kPlainVariantPages.contains(pageNum)) {
      final name = _fileName(pageNum);
      if (_plainCacheDirPath != null) {
        final cached = File('$_plainCacheDirPath/$name');
        if (cached.existsSync()) {
          return Image.file(cached, fit: BoxFit.fill, gaplessPlayback: true, filterQuality: FilterQuality.medium);
        }
      }
      return FutureBuilder<ImageProvider?>(
        key: ValueKey('plain_$pageNum'),
        future: _resolvePlainVariant(pageNum),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E)));
          }
          if (snap.data != null) {
            return Image(image: snap.data!, fit: BoxFit.fill, gaplessPlayback: true, filterQuality: FilterQuality.medium);
          }
          return _buildStandardPageImage(pageNum);
        },
      );
    }
    return _buildStandardPageImage(pageNum);
  }

  Widget _buildStandardPageImage(int pageNum) {
    if (isBundledOffline) {
      return Image.asset(
        'assets/pages/${_fileName(pageNum)}',
        fit: BoxFit.fill,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => Center(child: Text('صفحة $pageNum', style: const TextStyle(color: Colors.grey))),
      );
    }

    final local = _existingLocalFile(pageNum);
    if (local != null) {
      return Image.file(
        local,
        fit: BoxFit.fill,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => Center(child: Text('صفحة $pageNum', style: const TextStyle(color: Colors.grey))),
      );
    }

    return FutureBuilder<File?>(
      future: resolveOrDownloadPageFile(pageNum),
      builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E)));
        }
        final f = snap.data;
        if (f != null && f.existsSync()) {
          return Image.file(f, fit: BoxFit.fill);
        }
        return Center(
          child: Text(
            'صفحة $pageNum\n(تحقق من وجود مجلد الصفحات أو الإنترنت)',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        );
      },
    );
  }
}
