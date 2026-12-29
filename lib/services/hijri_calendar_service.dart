/// التقويم الهجري والميلادي (100% دون إنترنت مع إزاحة الهلال ±2 يوم والأيام البيض والمناسبات)

class HijriDate {
  final int year;
  final int month; // 1..12
  final int day; // 1..30

  const HijriDate({required this.year, required this.month, required this.day});

  String get monthName => HijriCalendarService.hijriMonths[(month - 1).clamp(0, 11)];
  String get formatted => '$day $monthName $year هـ';
  bool get isWhiteDay => day == 13 || day == 14 || day == 15;
}

class IslamicOccasion {
  final int month;
  final int day;
  final String title;
  const IslamicOccasion(this.month, this.day, this.title);
}

class HijriCalendarService {
  static const List<String> hijriMonths = [
    'محرم',
    'صفر',
    'ربيع الأول',
    'ربيع الآخر',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];

  static const List<String> gregorianMonths = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static const List<String> weekDaysAr = [
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static const List<IslamicOccasion> occasions = [
    IslamicOccasion(1, 1, 'رأس السنة الهجرية'),
    IslamicOccasion(1, 10, 'يوم عاشوراء (صيامه يكفّر سنة ماضية)'),
    IslamicOccasion(3, 12, 'ذكرى المولد النبوي الشريف'),
    IslamicOccasion(7, 27, 'الإسراء والمعراج'),
    IslamicOccasion(8, 15, 'ليلة النصف من شعبان'),
    IslamicOccasion(9, 1, 'غرة شهر رمضان المبارك'),
    IslamicOccasion(9, 27, 'ليلة السابع والعشرين من رمضان'),
    IslamicOccasion(10, 1, 'عيد الفطر المبارك'),
    IslamicOccasion(12, 9, 'يوم عرفة (صيامه يكفّر سنتين)'),
    IslamicOccasion(12, 10, 'عيد الأضحى المبارك'),
  ];

  static String weekdayName(DateTime dt) => weekDaysAr[(dt.weekday - 1).clamp(0, 6)];

  static String formatGregorian(DateTime dt) {
    final mName = gregorianMonths[(dt.month - 1).clamp(0, 11)];
    return '${weekdayName(dt)}، ${dt.day} $mName ${dt.year} م';
  }

  /// تحويل ميلادي إلى هجري بخوارزمية الكويت القياسية مع دعم إزاحة الرؤية (±2 يوم)
  static HijriDate fromGregorian(DateTime date, {int dayOffset = 0}) {
    final shifted = DateTime(date.year, date.month, date.day).add(Duration(days: dayOffset));
    final jd = _gregorianToJulianDay(shifted.year, shifted.month, shifted.day);
    return _julianDayToHijri(jd);
  }

  static String? occasionFor(HijriDate h) {
    for (final o in occasions) {
      if (o.month == h.month && o.day == h.day) return o.title;
    }
    return null;
  }

  static int _gregorianToJulianDay(int y, int m, int d) {
    final a = ((14 - m) ~/ 12);
    final yy = y + 4800 - a;
    final mm = m + 12 * a - 3;
    return d +
        ((153 * mm + 2) ~/ 5) +
        365 * yy +
        (yy ~/ 4) -
        (yy ~/ 100) +
        (yy ~/ 400) -
        32045;
  }

  static HijriDate _julianDayToHijri(int jd) {
    int l = jd - 1948440 + 10632;
    final int n = ((l - 1) ~/ 10631);
    l = l - 10631 * n + 354;
    final int j = (((10985 - l) ~/ 5316) * ((50 * l) ~/ 17719)) +
        ((l ~/ 5670) * ((43 * l) ~/ 15238));
    l = l -
        (((30 - j) ~/ 15) * ((17719 * j) ~/ 50)) -
        ((j ~/ 16) * ((15238 * j) ~/ 43)) +
        29;
    final int month = ((24 * l) ~/ 709);
    final int day = l - ((709 * month) ~/ 24);
    final int year = 30 * n + j - 30;
    return HijriDate(year: year, month: month.clamp(1, 12), day: day.clamp(1, 30));
  }
}
