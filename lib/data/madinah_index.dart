class SurahInfo {
  final int number;
  final String name;
  final int ayahs;
  final String type;
  final int startPage;

  const SurahInfo(this.number, this.name, this.ayahs, this.type, this.startPage);
}

const List<SurahInfo> kSurahs = [
  SurahInfo(1, 'الفاتحة', 7, 'مكية', 1),
  SurahInfo(2, 'البقرة', 286, 'مدنية', 2),
  SurahInfo(3, 'آل عمران', 200, 'مدنية', 50),
  SurahInfo(4, 'النساء', 176, 'مدنية', 77),
  SurahInfo(5, 'المائدة', 120, 'مدنية', 106),
  SurahInfo(6, 'الأنعام', 165, 'مكية', 128),
  SurahInfo(7, 'الأعراف', 206, 'مكية', 151),
  SurahInfo(8, 'الأنفال', 75, 'مدنية', 177),
  SurahInfo(9, 'التوبة', 129, 'مدنية', 187),
  SurahInfo(10, 'يونس', 109, 'مكية', 208),
  SurahInfo(11, 'هود', 123, 'مكية', 221),
  SurahInfo(12, 'يوسف', 111, 'مكية', 235),
  SurahInfo(13, 'الرعد', 43, 'مدنية', 249),
  SurahInfo(14, 'إبراهيم', 52, 'مكية', 255),
  SurahInfo(15, 'الحجر', 99, 'مكية', 262),
  SurahInfo(16, 'النحل', 128, 'مكية', 267),
  SurahInfo(17, 'الإسراء', 111, 'مكية', 282),
  SurahInfo(18, 'الكهف', 110, 'مكية', 293),
  SurahInfo(19, 'مريم', 98, 'مكية', 305),
  SurahInfo(20, 'طه', 135, 'مكية', 312),
  SurahInfo(21, 'الأنبياء', 112, 'مكية', 322),
  SurahInfo(22, 'الحج', 78, 'مدنية', 332),
  SurahInfo(23, 'المؤمنون', 118, 'مكية', 342),
  SurahInfo(24, 'النور', 64, 'مدنية', 350),
  SurahInfo(25, 'الفرقان', 77, 'مكية', 359),
  SurahInfo(26, 'الشعراء', 227, 'مكية', 367),
  SurahInfo(27, 'النمل', 93, 'مكية', 377),
  SurahInfo(28, 'القصص', 88, 'مكية', 385),
  SurahInfo(29, 'العنكبوت', 69, 'مكية', 396),
  SurahInfo(30, 'الروم', 60, 'مكية', 404),
  SurahInfo(31, 'لقمان', 34, 'مكية', 411),
  SurahInfo(32, 'السجدة', 30, 'مكية', 415),
  SurahInfo(33, 'الأحزاب', 73, 'مدنية', 418),
  SurahInfo(34, 'سبأ', 54, 'مكية', 428),
  SurahInfo(35, 'فاطر', 45, 'مكية', 434),
  SurahInfo(36, 'يس', 83, 'مكية', 440),
  SurahInfo(37, 'الصافات', 182, 'مكية', 446),
  SurahInfo(38, 'ص', 88, 'مكية', 453),
  SurahInfo(39, 'الزمر', 75, 'مكية', 458),
  SurahInfo(40, 'غافر', 85, 'مكية', 467),
  SurahInfo(41, 'فصلت', 54, 'مكية', 477),
  SurahInfo(42, 'الشورى', 53, 'مكية', 483),
  SurahInfo(43, 'الزخرف', 89, 'مكية', 489),
  SurahInfo(44, 'الدخان', 59, 'مكية', 496),
  SurahInfo(45, 'الجاثية', 37, 'مكية', 499),
  SurahInfo(46, 'الأحقاف', 35, 'مكية', 502),
  SurahInfo(47, 'محمد', 38, 'مدنية', 507),
  SurahInfo(48, 'الفتح', 29, 'مدنية', 511),
  SurahInfo(49, 'الحجرات', 18, 'مدنية', 515),
  SurahInfo(50, 'ق', 45, 'مكية', 518),
  SurahInfo(51, 'الذاريات', 60, 'مكية', 520),
  SurahInfo(52, 'الطور', 49, 'مكية', 523),
  SurahInfo(53, 'النجم', 62, 'مكية', 526),
  SurahInfo(54, 'القمر', 55, 'مكية', 528),
  SurahInfo(55, 'الرحمن', 78, 'مدنية', 531),
  SurahInfo(56, 'الواقعة', 96, 'مكية', 534),
  SurahInfo(57, 'الحديد', 29, 'مدنية', 537),
  SurahInfo(58, 'المجادلة', 22, 'مدنية', 542),
  SurahInfo(59, 'الحشر', 24, 'مدنية', 545),
  SurahInfo(60, 'الممتحنة', 13, 'مدنية', 549),
  SurahInfo(61, 'الصف', 14, 'مدنية', 551),
  SurahInfo(62, 'الجمعة', 11, 'مدنية', 553),
  SurahInfo(63, 'المنافقون', 11, 'مدنية', 554),
  SurahInfo(64, 'التغابن', 18, 'مدنية', 556),
  SurahInfo(65, 'الطلاق', 12, 'مدنية', 558),
  SurahInfo(66, 'التحريم', 12, 'مدنية', 560),
  SurahInfo(67, 'الملك', 30, 'مكية', 562),
  SurahInfo(68, 'القلم', 52, 'مكية', 564),
  SurahInfo(69, 'الحاقة', 52, 'مكية', 566),
  SurahInfo(70, 'المعارج', 44, 'مكية', 568),
  SurahInfo(71, 'نوح', 28, 'مكية', 570),
  SurahInfo(72, 'الجن', 28, 'مكية', 572),
  SurahInfo(73, 'المزمل', 20, 'مكية', 574),
  SurahInfo(74, 'المدثر', 56, 'مكية', 575),
  SurahInfo(75, 'القيامة', 40, 'مكية', 577),
  SurahInfo(76, 'الإنسان', 31, 'مدنية', 578),
  SurahInfo(77, 'المرسلات', 50, 'مكية', 580),
  SurahInfo(78, 'النبأ', 40, 'مكية', 582),
  SurahInfo(79, 'النازعات', 46, 'مكية', 583),
  SurahInfo(80, 'عبس', 42, 'مكية', 585),
  SurahInfo(81, 'التكوير', 29, 'مكية', 586),
  SurahInfo(82, 'الانفطار', 19, 'مكية', 587),
  SurahInfo(83, 'المطففين', 36, 'مكية', 587),
  SurahInfo(84, 'الانشقاق', 25, 'مكية', 589),
  SurahInfo(85, 'البروج', 22, 'مكية', 590),
  SurahInfo(86, 'الطارق', 17, 'مكية', 591),
  SurahInfo(87, 'الأعلى', 19, 'مكية', 591),
  SurahInfo(88, 'الغاشية', 26, 'مكية', 592),
  SurahInfo(89, 'الفجر', 30, 'مكية', 593),
  SurahInfo(90, 'البلد', 20, 'مكية', 594),
  SurahInfo(91, 'الشمس', 15, 'مكية', 595),
  SurahInfo(92, 'الليل', 21, 'مكية', 595),
  SurahInfo(93, 'الضحى', 11, 'مكية', 596),
  SurahInfo(94, 'الشرح', 8, 'مكية', 596),
  SurahInfo(95, 'التين', 8, 'مكية', 597),
  SurahInfo(96, 'العلق', 19, 'مكية', 597),
  SurahInfo(97, 'القدر', 5, 'مكية', 598),
  SurahInfo(98, 'البينة', 8, 'مدنية', 598),
  SurahInfo(99, 'الزلزلة', 8, 'مدنية', 599),
  SurahInfo(100, 'العاديات', 11, 'مكية', 599),
  SurahInfo(101, 'القارعة', 11, 'مكية', 600),
  SurahInfo(102, 'التكاثر', 8, 'مكية', 600),
  SurahInfo(103, 'العصر', 3, 'مكية', 601),
  SurahInfo(104, 'الهمزة', 9, 'مكية', 601),
  SurahInfo(105, 'الفيل', 5, 'مكية', 601),
  SurahInfo(106, 'قريش', 4, 'مكية', 602),
  SurahInfo(107, 'الماعون', 7, 'مكية', 602),
  SurahInfo(108, 'الكوثر', 3, 'مكية', 602),
  SurahInfo(109, 'الكافرون', 6, 'مكية', 603),
  SurahInfo(110, 'النصر', 3, 'مدنية', 603),
  SurahInfo(111, 'المسد', 5, 'مكية', 603),
  SurahInfo(112, 'الإخلاص', 4, 'مكية', 604),
  SurahInfo(113, 'الفلق', 5, 'مكية', 604),
  SurahInfo(114, 'الناس', 6, 'مكية', 604),
];

const List<int> kJuzStartPages = [
  1, 22, 42, 62, 82, 102, 121, 142, 162, 182,
  201, 222, 242, 262, 282, 302, 322, 342, 362, 382,
  402, 422, 442, 462, 482, 502, 522, 542, 562, 582,
];

SurahInfo surahForPage(int page) {
  SurahInfo current = kSurahs.first;
  for (final s in kSurahs) {
    if (s.startPage <= page) {
      current = s;
    } else {
      break;
    }
  }
  return current;
}

int juzForPage(int page) {
  int juz = 1;
  for (int i = 0; i < kJuzStartPages.length; i++) {
    if (kJuzStartPages[i] <= page) {
      juz = i + 1;
    } else {
      break;
    }
  }
  return juz;
}

String surahNameByNumber(int num) {
  if (num < 1 || num > 114) return '';
  return kSurahs[num - 1].name;
}

const List<int> kHizbStartPages = [
  1, 11, 22, 32, 42, 51, 62, 72, 82, 92,
  102, 111, 121, 132, 142, 151, 162, 173, 182, 192,
  201, 212, 222, 232, 242, 252, 262, 272, 282, 292,
  302, 312, 322, 332, 342, 352, 362, 371, 382, 392,
  402, 413, 422, 431, 442, 451, 462, 472, 482, 491,
  502, 513, 522, 531, 542, 553, 562, 572, 582, 591,
];

int hizbForPage(int page) {
  int hizb = 1;
  for (int i = 0; i < kHizbStartPages.length; i++) {
    if (kHizbStartPages[i] <= page) {
      hizb = i + 1;
    } else {
      break;
    }
  }
  return hizb;
}
