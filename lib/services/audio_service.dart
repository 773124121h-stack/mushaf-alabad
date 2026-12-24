import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'quran_data_service.dart';

class ReciterInfo {
  final String id;
  final String name;
  final String folder;
  const ReciterInfo(this.id, this.name, this.folder);
}

const List<ReciterInfo> kReciters = [
  ReciterInfo('husary', 'محمود خليل الحصري', 'Husary_64kbps'),
  ReciterInfo('minshawy', 'محمد صديق المنشاوي', 'Minshawy_Murattal_128kbps'),
  ReciterInfo('alafasy', 'مشاري راشد العفاسي', 'Alafasy_64kbps'),
  ReciterInfo('maher', 'ماهر المعيقلي', 'Maher_AlMuaiqly_64kbps'),
  ReciterInfo('sudais', 'عبدالرحمن السديس', 'Abdurrahmaan_As-Sudais_64kbps'),
  ReciterInfo('abdulbasit', 'عبدالباسط عبدالصمد', 'Abdul_Basit_Murattal_64kbps'),
];

class MushafAudioService {
  final AudioPlayer player = AudioPlayer();
  ReciterInfo currentReciter = kReciters.first;
  int repeatCount = 1; // 1, 3, 5, 999 (infinite)
  double playbackRate = 1.0;

  String ayahUrl(ReciterInfo reciter, int surah, int ayah) {
    final s = surah.toString().padLeft(3, '0');
    final a = ayah.toString().padLeft(3, '0');
    return 'https://everyayah.com/data/${reciter.folder}/$s$a.mp3';
  }

  Future<File> _localFile(ReciterInfo reciter, int surah, int ayah) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/audio/${reciter.id}');
    if (!await folder.exists()) await folder.create(recursive: true);
    final s = surah.toString().padLeft(3, '0');
    final a = ayah.toString().padLeft(3, '0');
    return File('${folder.path}/$s$a.mp3');
  }

  Future<void> playAyah(AyahItem item) async {
    final file = await _localFile(currentReciter, item.surah, item.ayah);
    await player.stop();
    await player.setPlaybackRate(playbackRate);
    if (await file.exists()) {
      await player.play(DeviceFileSource(file.path));
    } else {
      final url = ayahUrl(currentReciter, item.surah, item.ayah);
      // Download & cache in background while streaming or download first
      try {
        final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
        if (resp.statusCode == 200) {
          await file.writeAsBytes(resp.bodyBytes);
          await player.play(DeviceFileSource(file.path));
          return;
        }
      } catch (_) {}
      await player.play(UrlSource(url));
    }
  }

  Future<void> stop() => player.stop();
  Future<void> pause() => player.pause();
  Future<void> resume() => player.resume();
  void dispose() => player.dispose();
}
