import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:audioplayers/audioplayers.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../data/madinah_index.dart';
import 'quran_data_service.dart';

class ReciterInfo {
  final String id;
  final String name;
  final String style;
  final String folder;
  const ReciterInfo(this.id, this.name, this.style, this.folder);
}

const List<ReciterInfo> kReciters = [
  ReciterInfo('husary', 'محمود خليل الحصري', 'مرتل', 'Husary_64kbps'),
  ReciterInfo('husary_mujawwad', 'محمود خليل الحصري', 'مجود', 'Husary_Mujawwad_64kbps'),
  ReciterInfo('minshawy', 'محمد صديق المنشاوي', 'مرتل', 'Minshawy_Murattal_128kbps'),
  ReciterInfo('minshawy_mujawwad', 'محمد صديق المنشاوي', 'مجود', 'Minshawy_Mujawwad_64kbps'),
  ReciterInfo('alafasy', 'مشاري راشد العفاسي', 'مرتل', 'Alafasy_64kbps'),
  ReciterInfo('maher', 'ماهر المعيقلي', 'مرتل', 'Maher_AlMuaiqly_64kbps'),
  ReciterInfo('abdulbasit', 'عبدالباسط عبدالصمد', 'مرتل', 'Abdul_Basit_Murattal_64kbps'),
  ReciterInfo('abdulbasit_mujawwad', 'عبدالباسط عبدالصمد', 'مجود', 'Abdul_Basit_Mujawwad_128kbps'),
  ReciterInfo('sudais', 'عبدالرحمن السديس', 'مرتل', 'Abdurrahmaan_As-Sudais_64kbps'),
  ReciterInfo('shuraym', 'سعود الشريم', 'مرتل', 'Saood_ash-Shuraym_64kbps'),
  ReciterInfo('ghamadi', 'سعد الغامدي', 'مرتل', 'Ghamadi_40kbps'),
  ReciterInfo('dussary', 'ياسر الدوسري', 'مرتل', 'Yasser_Ad-Dussary_128kbps'),
  ReciterInfo('qatami', 'ناصر القطامي', 'مرتل', 'Nasser_Alqatami_128kbps'),
  ReciterInfo('ajamy', 'أحمد بن علي العجمي', 'مرتل', 'Ahmed_ibn_Ali_al-Ajamy_64kbps_QuranExplorer.Com'),
  ReciterInfo('shatri', 'أبو بكر الشاطري', 'مرتل', 'Abu_Bakr_Ash-Shaatree_64kbps'),
  ReciterInfo('hudhaify', 'علي بن عبدالرحمن الحذيفي', 'مرتل', 'Hudhaify_64kbps'),
  ReciterInfo('ayyub', 'محمد أيوب', 'مرتل', 'Muhammad_Ayyoub_64kbps'),
  ReciterInfo('basfar', 'عبد الله بصفر', 'مرتل', 'Abdullah_Basfar_64kbps'),
  ReciterInfo('rifai', 'هاني الرفاعي', 'مرتل', 'Hani_Rifai_64kbps'),
  ReciterInfo('fares', 'فارس عباد', 'مرتل', 'Fares_Abbad_64kbps'),
];

class MushafAudioService {
  final AudioPlayer player = AudioPlayer();
  ReciterInfo currentReciter = kReciters.first;
  int repeatCount = 1;
  double playbackRate = 1.0;
  bool streamOnlineMode = true; // true = stream online (and cache), false = offline only

  // تكرار مقطع محدد للحفظ (من آية إلى آية)
  bool rangeRepeatEnabled = false;
  int rangeSurah = 1;
  int rangeStartAyah = 1;
  int rangeEndAyah = 7;
  int rangeRepeatCount = 3; // 2, 3, 5, 999 (∞)
  int rangeRepeatDone = 0;

  void setRangeRepeat({
    required int surah,
    required int startAyah,
    required int endAyah,
    required int repeatTimes,
  }) {
    final maxA = kSurahs[(surah - 1).clamp(0, 113)].ayahs;
    final s = startAyah.clamp(1, maxA);
    final e = endAyah.clamp(s, maxA);
    rangeRepeatEnabled = true;
    rangeSurah = surah;
    rangeStartAyah = s;
    rangeEndAyah = e;
    rangeRepeatCount = repeatTimes;
    rangeRepeatDone = 0;
  }

  void clearRangeRepeat() {
    rangeRepeatEnabled = false;
    rangeRepeatDone = 0;
  }

  bool isAtRangeEnd(int surah, int ayah) =>
      rangeRepeatEnabled && surah == rangeSurah && ayah >= rangeEndAyah;

  String ayahUrl(ReciterInfo reciter, int surah, int ayah) {
    final s = surah.toString().padLeft(3, '0');
    final a = ayah.toString().padLeft(3, '0');
    return 'https://everyayah.com/data/${reciter.folder}/$s$a.mp3';
  }

  Future<File> localFile(ReciterInfo reciter, int surah, int ayah) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/audio/${reciter.id}');
    if (!await folder.exists()) await folder.create(recursive: true);
    final s = surah.toString().padLeft(3, '0');
    final a = ayah.toString().padLeft(3, '0');
    return File('${folder.path}/$s$a.mp3');
  }

  Future<int> countDownloadedInSurah(ReciterInfo reciter, int surahNum) async {
    if (kIsWeb) return 0;
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/audio/${reciter.id}');
    if (!await folder.exists()) return 0;
    final prefix = surahNum.toString().padLeft(3, '0');
    int count = 0;
    for (final f in folder.listSync()) {
      final name = f.uri.pathSegments.last;
      if (name.startsWith(prefix) && name.endsWith('.mp3')) count++;
    }
    return count;
  }

  Future<void> downloadSurah(
    ReciterInfo reciter,
    SurahInfo surah, {
    required void Function(int done, int total) onProgress,
  }) async {
    final total = surah.ayahs;
    for (int a = 1; a <= total; a++) {
      final file = await localFile(reciter, surah.number, a);
      if (!await file.exists()) {
        final resp = await http
            .get(Uri.parse(ayahUrl(reciter, surah.number, a)))
            .timeout(const Duration(seconds: 25));
        if (resp.statusCode == 200) {
          await file.writeAsBytes(resp.bodyBytes);
        }
      }
      onProgress(a, total);
    }
  }

  Future<void> downloadRange(
    ReciterInfo reciter,
    int startSurah,
    int startAyah,
    int endSurah,
    int endAyah, {
    required bool Function() isCancelled,
    required void Function(int done, int total, String label) onProgress,
  }) async {
    final queue = <(int, int)>[];
    for (int s = startSurah; s <= endSurah; s++) {
      final info = kSurahs[s - 1];
      final aStart = (s == startSurah) ? startAyah : 1;
      final aEnd = (s == endSurah) ? endAyah.clamp(1, info.ayahs) : info.ayahs;
      for (int a = aStart; a <= aEnd; a++) {
        queue.add((s, a));
      }
    }
    final total = queue.length;
    if (total == 0) return;
    int done = 0;
    for (final (s, a) in queue) {
      if (isCancelled()) break;
      final file = await localFile(reciter, s, a);
      if (!await file.exists()) {
        try {
          final resp = await http
              .get(Uri.parse(ayahUrl(reciter, s, a)))
              .timeout(const Duration(seconds: 25));
          if (resp.statusCode == 200) {
            await file.writeAsBytes(resp.bodyBytes);
          }
        } catch (_) {}
      }
      done++;
      onProgress(done, total, 'سورة ${surahNameByNumber(s)} : آية $a');
    }
  }

  Future<void> deleteReciterDownloads(ReciterInfo reciter) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/audio/${reciter.id}');
    if (await folder.exists()) {
      await folder.delete(recursive: true);
    }
  }

  Future<String?> playAyah(AyahItem item) async {
    if (kIsWeb) {
      await player.stop();
      await player.setPlaybackRate(playbackRate);
      await player.play(UrlSource(ayahUrl(currentReciter, item.surah, item.ayah)));
      return null;
    }
    final file = await localFile(currentReciter, item.surah, item.ayah);
    await player.stop();
    await player.setPlaybackRate(playbackRate);
    if (await file.exists()) {
      await player.play(DeviceFileSource(file.path));
      return null;
    }
    if (!streamOnlineMode) {
      return 'هذه الآية غير منزّلة لهذا القارئ؛ فعّل القراءة بالنت أو نزّل السورة.';
    }
    final url = ayahUrl(currentReciter, item.surah, item.ayah);
    try {
      final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
      if (resp.statusCode == 200) {
        await file.writeAsBytes(resp.bodyBytes);
        await player.play(DeviceFileSource(file.path));
        return null;
      }
    } catch (_) {}
    await player.play(UrlSource(url));
    return null;
  }

  Future<void> stop() => player.stop();
  void dispose() => player.dispose();
}
