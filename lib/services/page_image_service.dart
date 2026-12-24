import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class PageImageService {
  static final PageImageService instance = PageImageService._();
  PageImageService._();

  static const String _localDownloadDir = '/storage/emulated/0/Download/mushaf_alabad_webp';
  static const String _githubRawBase =
      'https://raw.githubusercontent.com/773124121h-stack/mushaf-alabad/main/assets/pages';

  bool? _hasBundledAssets;
  String? _cacheDirPath;

  Future<void> init() async {
    final dir = await getApplicationDocumentsDirectory();
    final cacheDir = Directory('${dir.path}/pages_cache');
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    _cacheDirPath = cacheDir.path;

    // Check if pages are bundled in APK (Full Offline build vs Lite Test build)
    try {
      await rootBundle.load('assets/pages/001.webp');
      _hasBundledAssets = true;
    } catch (_) {
      _hasBundledAssets = false;
      // Lite build: request photo/media permission once so we can read Download/mushaf_alabad_webp directly offline!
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

  Future<File?> resolveOrDownloadPageFile(int pageNum) async {
    final local = _existingLocalFile(pageNum);
    if (local != null) return local;
    if (_cacheDirPath == null) await init();
    final name = _fileName(pageNum);
    final target = File('$_cacheDirPath/$name');
    if (await target.exists()) return target;
    try {
      final resp = await http.get(Uri.parse('$_githubRawBase/$name')).timeout(const Duration(seconds: 25));
      if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
        await target.writeAsBytes(resp.bodyBytes);
        return target;
      }
    } catch (_) {}
    return null;
  }

  Future<File?> getShareablePageFile(int pageNum) async {
    if (isBundledOffline) {
      final bytes = await rootBundle.load('assets/pages/${_fileName(pageNum)}');
      final dir = await getTemporaryDirectory();
      final outFile = File('${dir.path}/mushaf_alabad_p$pageNum.webp');
      await outFile.writeAsBytes(bytes.buffer.asUint8List());
      return outFile;
    }
    return resolveOrDownloadPageFile(pageNum);
  }

  Widget buildPageImage(int pageNum) {
    if (isBundledOffline) {
      return Image.asset(
        'assets/pages/${_fileName(pageNum)}',
        fit: BoxFit.fill,
        errorBuilder: (_, __, ___) => Center(child: Text('صفحة $pageNum', style: const TextStyle(color: Colors.grey))),
      );
    }

    final local = _existingLocalFile(pageNum);
    if (local != null) {
      return Image.file(
        local,
        fit: BoxFit.fill,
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
          child: Text('صفحة $pageNum
(تحقق من وجود مجلد الصفحات أو الإنترنت)',
              textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
        );
      },
    );
  }
}
