import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// خدمة النسخ الاحتياطي والاستعادة لبيانات المستخدم (العلامات، الملاحظات، الختمات، التسبيح، الإعدادات)
class BackupService {
  static const String _backupFormatVersion = 'mushaf_alabad_backup_v1';

  /// تصدير جميع بيانات المستخدم كنص JSON منظم
  static Future<String> exportJsonString() async {
    final prefs = await SharedPreferences.getInstance();
    final data = <String, dynamic>{};
    for (final key in prefs.getKeys()) {
      final val = prefs.get(key);
      if (val is String || val is int || val is double || val is bool) {
        data[key] = val;
      } else if (val is List<String>) {
        data[key] = val;
      }
    }
    final payload = {
      'format': _backupFormatVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'app': 'مصحف العابد • إتقان للتقنية',
      'data': data,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// مشاركة ملف النسخة الاحتياطية (JSON) لحفظه على الهاتف أو في Google Drive أو Telegram
  static Future<void> shareBackupFile() async {
    final jsonStr = await exportJsonString();
    if (kIsWeb) {
      await Share.share(jsonStr, subject: 'نسخة احتياطية — مصحف العابد');
      return;
    }
    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final file = File('${dir.path}/mushaf_alabad_backup_$stamp.json');
    await file.writeAsString(jsonStr, encoding: utf8);
    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'نسخة احتياطية لبيانات تطبيق مصحف العابد (العلامات والملاحظات والختمة والإعدادات)',
    );
  }

  /// استعادة البيانات من نص JSON مع التحقق من الصيغة
  /// يعيد عدد الإعدادات والسجلات المستعادة أو رسالة خطأ
  static Future<(bool ok, String message)> importFromJsonString(String rawJson) async {
    try {
      final decoded = jsonDecode(rawJson.trim());
      if (decoded is! Map<String, dynamic>) {
        return (false, 'صيغة النسخة الاحتياطية غير صالحة.');
      }
      if (decoded['format'] != _backupFormatVersion || decoded['data'] is! Map) {
        return (false, 'هذا النص ليس نسخة احتياطية صالحة من تطبيق مصحف العابد.');
      }
      final data = Map<String, dynamic>.from(decoded['data'] as Map);
      final prefs = await SharedPreferences.getInstance();
      int restored = 0;
      for (final entry in data.entries) {
        final k = entry.key;
        final v = entry.value;
        if (v is bool) {
          await prefs.setBool(k, v);
          restored++;
        } else if (v is int) {
          await prefs.setInt(k, v);
          restored++;
        } else if (v is double) {
          await prefs.setDouble(k, v);
          restored++;
        } else if (v is String) {
          await prefs.setString(k, v);
          restored++;
        } else if (v is List) {
          await prefs.setStringList(k, v.map((e) => '$e').toList());
          restored++;
        }
      }
      return (true, 'تمت استعادة $restored سجل وإعداد بنجاح ✓');
    } catch (_) {
      return (false, 'تعذر قراءة النص؛ تأكد من لصق كامل نص النسخة الاحتياطية بصيغة JSON.');
    }
  }
}
