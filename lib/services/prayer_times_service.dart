import 'dart:math' as math;

class CityLocation {
  final String id;
  final String name;
  final String country;
  final double lat;
  final double lng;
  final double tzOffset;
  const CityLocation({
    required this.id,
    required this.name,
    required this.country,
    required this.lat,
    required this.lng,
    required this.tzOffset,
  });
}

/// قائمة شاملة لمحافظات اليمن + أبرز المدن العربية والإسلامية (تعمل 100% دون إنترنت)
const List<CityLocation> kPresetCities = [
  // اليمن (جميع المحافظات)
  CityLocation(id: 'sanaa', name: 'صنعاء', country: 'اليمن', lat: 15.3694, lng: 44.1910, tzOffset: 3.0),
  CityLocation(id: 'aden', name: 'عدن', country: 'اليمن', lat: 12.7855, lng: 45.0187, tzOffset: 3.0),
  CityLocation(id: 'taiz', name: 'تعز', country: 'اليمن', lat: 13.5795, lng: 44.0209, tzOffset: 3.0),
  CityLocation(id: 'ibb', name: 'إب', country: 'اليمن', lat: 13.9667, lng: 44.1667, tzOffset: 3.0),
  CityLocation(id: 'hodeidah', name: 'الحديدة', country: 'اليمن', lat: 14.7978, lng: 42.9545, tzOffset: 3.0),
  CityLocation(id: 'dhamar', name: 'ذمار', country: 'اليمن', lat: 14.5426, lng: 44.4051, tzOffset: 3.0),
  CityLocation(id: 'mukalla', name: 'المكلا (حضرموت)', country: 'اليمن', lat: 14.5425, lng: 49.1242, tzOffset: 3.0),
  CityLocation(id: 'seiyun', name: 'سيئون (حضرموت)', country: 'اليمن', lat: 15.9432, lng: 48.7873, tzOffset: 3.0),
  CityLocation(id: 'marib', name: 'مأرب', country: 'اليمن', lat: 15.4620, lng: 45.3258, tzOffset: 3.0),
  CityLocation(id: 'saada', name: 'صعدة', country: 'اليمن', lat: 16.9402, lng: 43.7639, tzOffset: 3.0),
  CityLocation(id: 'hajjah', name: 'حجة', country: 'اليمن', lat: 15.6943, lng: 43.6058, tzOffset: 3.0),
  CityLocation(id: 'amran', name: 'عمران', country: 'اليمن', lat: 15.6594, lng: 43.9439, tzOffset: 3.0),
  CityLocation(id: 'bayda', name: 'البيضاء', country: 'اليمن', lat: 13.9852, lng: 45.5727, tzOffset: 3.0),
  CityLocation(id: 'shabwah', name: 'عتق (شبوة)', country: 'اليمن', lat: 14.5377, lng: 46.8319, tzOffset: 3.0),
  CityLocation(id: 'mahrah', name: 'الغيضة (المهرة)', country: 'اليمن', lat: 16.2079, lng: 52.1760, tzOffset: 3.0),
  CityLocation(id: 'dhale', name: 'الضالع', country: 'اليمن', lat: 13.6957, lng: 44.7314, tzOffset: 3.0),
  CityLocation(id: 'lahij', name: 'لحج', country: 'اليمن', lat: 13.0567, lng: 44.8819, tzOffset: 3.0),
  CityLocation(id: 'abyan', name: 'زنجبار (أبين)', country: 'اليمن', lat: 13.1287, lng: 45.3807, tzOffset: 3.0),
  CityLocation(id: 'mahwit', name: 'المحويت', country: 'اليمن', lat: 15.4701, lng: 43.5448, tzOffset: 3.0),
  CityLocation(id: 'raymah', name: 'ريمة', country: 'اليمن', lat: 14.6800, lng: 43.7100, tzOffset: 3.0),
  CityLocation(id: 'jawf', name: 'الحزم (الجوف)', country: 'اليمن', lat: 16.1641, lng: 44.7769, tzOffset: 3.0),
  CityLocation(id: 'socotra', name: 'حديبو (سقطرى)', country: 'اليمن', lat: 12.6488, lng: 54.0189, tzOffset: 3.0),
  // السعودية
  CityLocation(id: 'makkah', name: 'مكة المكرمة', country: 'السعودية', lat: 21.4225, lng: 39.8262, tzOffset: 3.0),
  CityLocation(id: 'madinah', name: 'المدينة المنورة', country: 'السعودية', lat: 24.4672, lng: 39.6112, tzOffset: 3.0),
  CityLocation(id: 'riyadh', name: 'الرياض', country: 'السعودية', lat: 24.7136, lng: 46.6753, tzOffset: 3.0),
  CityLocation(id: 'jeddah', name: 'جدة', country: 'السعودية', lat: 21.4858, lng: 39.1925, tzOffset: 3.0),
  CityLocation(id: 'dammam', name: 'الدمام', country: 'السعودية', lat: 26.4207, lng: 50.0888, tzOffset: 3.0),
  CityLocation(id: 'abha', name: 'أبها (عسير)', country: 'السعودية', lat: 18.2164, lng: 42.5053, tzOffset: 3.0),
  CityLocation(id: 'tabuk', name: 'تبوك', country: 'السعودية', lat: 28.3838, lng: 36.5550, tzOffset: 3.0),
  CityLocation(id: 'qassim', name: 'بريدة (القصيم)', country: 'السعودية', lat: 26.3260, lng: 43.9750, tzOffset: 3.0),
  CityLocation(id: 'jazan', name: 'جازان', country: 'السعودية', lat: 16.8892, lng: 42.5511, tzOffset: 3.0),
  CityLocation(id: 'najran', name: 'نجران', country: 'السعودية', lat: 17.4933, lng: 44.1277, tzOffset: 3.0),
  // الإمارات
  CityLocation(id: 'abudhabi', name: 'أبوظبي', country: 'الإمارات', lat: 24.4539, lng: 54.3773, tzOffset: 4.0),
  CityLocation(id: 'dubai', name: 'دبي', country: 'الإمارات', lat: 25.2048, lng: 55.2708, tzOffset: 4.0),
  CityLocation(id: 'sharjah', name: 'الشارقة', country: 'الإمارات', lat: 25.3463, lng: 55.4209, tzOffset: 4.0),
  CityLocation(id: 'alain', name: 'العين', country: 'الإمارات', lat: 24.2075, lng: 55.7447, tzOffset: 4.0),
  // عُمان
  CityLocation(id: 'muscat', name: 'مسقط', country: 'عُمان', lat: 23.5880, lng: 58.3829, tzOffset: 4.0),
  CityLocation(id: 'salalah', name: 'صلالة (ظفار)', country: 'عُمان', lat: 17.0151, lng: 54.0924, tzOffset: 4.0),
  CityLocation(id: 'sohar', name: 'صحار', country: 'عُمان', lat: 24.3643, lng: 56.7468, tzOffset: 4.0),
  // قطر والبحرين والكويت
  CityLocation(id: 'doha', name: 'الدوحة', country: 'قطر', lat: 25.2854, lng: 51.5310, tzOffset: 3.0),
  CityLocation(id: 'alwakrah', name: 'الوكرة', country: 'قطر', lat: 25.1715, lng: 51.6034, tzOffset: 3.0),
  CityLocation(id: 'kuwait', name: 'مدينة الكويت', country: 'الكويت', lat: 29.3759, lng: 47.9774, tzOffset: 3.0),
  CityLocation(id: 'jahra', name: 'الجهراء', country: 'الكويت', lat: 29.3375, lng: 47.6581, tzOffset: 3.0),
  CityLocation(id: 'manama', name: 'المنامة', country: 'البحرين', lat: 26.2285, lng: 50.5860, tzOffset: 3.0),
  CityLocation(id: 'muharraq', name: 'المحرق', country: 'البحرين', lat: 26.2572, lng: 50.6119, tzOffset: 3.0),
  // مصر
  CityLocation(id: 'cairo', name: 'القاهرة', country: 'مصر', lat: 30.0444, lng: 31.2357, tzOffset: 2.0),
  CityLocation(id: 'alexandria', name: 'الإسكندرية', country: 'مصر', lat: 31.2001, lng: 29.9187, tzOffset: 2.0),
  CityLocation(id: 'giza', name: 'الجيزة', country: 'مصر', lat: 30.0131, lng: 31.2089, tzOffset: 2.0),
  CityLocation(id: 'mansoura', name: 'المنصورة', country: 'مصر', lat: 31.0409, lng: 31.3785, tzOffset: 2.0),
  CityLocation(id: 'aswan', name: 'أسوان', country: 'مصر', lat: 24.0889, lng: 32.8998, tzOffset: 2.0),
  // الأردن وفلسطين
  CityLocation(id: 'amman', name: 'عمّان', country: 'الأردن', lat: 31.9454, lng: 35.9284, tzOffset: 3.0),
  CityLocation(id: 'irbid', name: 'إربد', country: 'الأردن', lat: 32.5568, lng: 35.8469, tzOffset: 3.0),
  CityLocation(id: 'aqaba', name: 'العقبة', country: 'الأردن', lat: 29.5321, lng: 35.0063, tzOffset: 3.0),
  CityLocation(id: 'jerusalem', name: 'القدس', country: 'فلسطين', lat: 31.7683, lng: 35.2137, tzOffset: 2.0),
  CityLocation(id: 'gaza', name: 'غزة', country: 'فلسطين', lat: 31.5017, lng: 34.4668, tzOffset: 2.0),
  CityLocation(id: 'hebron', name: 'الخليل', country: 'فلسطين', lat: 31.5326, lng: 35.0998, tzOffset: 2.0),
  CityLocation(id: 'nablus', name: 'نابلس', country: 'فلسطين', lat: 32.2211, lng: 35.2544, tzOffset: 2.0),
  // سوريا ولبنان والعراق
  CityLocation(id: 'damascus', name: 'دمشق', country: 'سوريا', lat: 33.5138, lng: 36.2765, tzOffset: 3.0),
  CityLocation(id: 'aleppo', name: 'حلب', country: 'سوريا', lat: 36.2021, lng: 37.1343, tzOffset: 3.0),
  CityLocation(id: 'homs', name: 'حمص', country: 'سوريا', lat: 34.7324, lng: 36.7137, tzOffset: 3.0),
  CityLocation(id: 'beirut', name: 'بيروت', country: 'لبنان', lat: 33.8938, lng: 35.5018, tzOffset: 2.0),
  CityLocation(id: 'tripoli_lb', name: 'طرابلس', country: 'لبنان', lat: 34.4367, lng: 35.8497, tzOffset: 2.0),
  CityLocation(id: 'baghdad', name: 'بغداد', country: 'العراق', lat: 33.3152, lng: 44.3661, tzOffset: 3.0),
  CityLocation(id: 'basra', name: 'البصرة', country: 'العراق', lat: 30.5085, lng: 47.7804, tzOffset: 3.0),
  CityLocation(id: 'mosul', name: 'الموصل', country: 'العراق', lat: 36.3489, lng: 43.1577, tzOffset: 3.0),
  CityLocation(id: 'erbil', name: 'أربيل', country: 'العراق', lat: 36.1911, lng: 44.0092, tzOffset: 3.0),
  // السودان وليبيا وتونس والجزائر والمغرب وموريتانيا والصومال وجيبوتي وجزر القمر
  CityLocation(id: 'khartoum', name: 'الخرطوم', country: 'السودان', lat: 15.5007, lng: 32.5599, tzOffset: 2.0),
  CityLocation(id: 'portsudan', name: 'بورتسودان', country: 'السودان', lat: 19.6158, lng: 37.2164, tzOffset: 2.0),
  CityLocation(id: 'tripoli_ly', name: 'طرابلس', country: 'ليبيا', lat: 32.8872, lng: 13.1913, tzOffset: 2.0),
  CityLocation(id: 'benghazi', name: 'بنغازي', country: 'ليبيا', lat: 32.1194, lng: 20.0868, tzOffset: 2.0),
  CityLocation(id: 'tunis', name: 'تونس العاصمة', country: 'تونس', lat: 36.8065, lng: 10.1815, tzOffset: 1.0),
  CityLocation(id: 'sfax', name: 'صفاقس', country: 'تونس', lat: 34.7406, lng: 10.7603, tzOffset: 1.0),
  CityLocation(id: 'algiers', name: 'الجزائر العاصمة', country: 'الجزائر', lat: 36.7538, lng: 3.0588, tzOffset: 1.0),
  CityLocation(id: 'oran', name: 'وهران', country: 'الجزائر', lat: 35.6969, lng: -0.6331, tzOffset: 1.0),
  CityLocation(id: 'constantine', name: 'قسنطينة', country: 'الجزائر', lat: 36.3650, lng: 6.6147, tzOffset: 1.0),
  CityLocation(id: 'rabat', name: 'الرباط', country: 'المغرب', lat: 34.0209, lng: -6.8416, tzOffset: 1.0),
  CityLocation(id: 'casablanca', name: 'الدار البيضاء', country: 'المغرب', lat: 33.5731, lng: -7.5898, tzOffset: 1.0),
  CityLocation(id: 'fes', name: 'فاس', country: 'المغرب', lat: 34.0181, lng: -5.0078, tzOffset: 1.0),
  CityLocation(id: 'marrakesh', name: 'مراكش', country: 'المغرب', lat: 31.6295, lng: -7.9811, tzOffset: 1.0),
  CityLocation(id: 'nouakchott', name: 'نواكشوط', country: 'موريتانيا', lat: 18.0735, lng: -15.9582, tzOffset: 0.0),
  CityLocation(id: 'mogadishu', name: 'مقديشو', country: 'الصومال', lat: 2.0469, lng: 45.3182, tzOffset: 3.0),
  CityLocation(id: 'djibouti', name: 'جيبوتي', country: 'جيبوتي', lat: 11.5721, lng: 43.1456, tzOffset: 3.0),
  CityLocation(id: 'moroni', name: 'موروني', country: 'جزر القمر', lat: -11.7172, lng: 43.2473, tzOffset: 3.0),
  // دول إسلامية وعالمية كبرى
  CityLocation(id: 'istanbul', name: 'إسطنبول', country: 'تركيا', lat: 41.0082, lng: 28.9784, tzOffset: 3.0),
  CityLocation(id: 'ankara', name: 'أنقرة', country: 'تركيا', lat: 39.9334, lng: 32.8597, tzOffset: 3.0),
  CityLocation(id: 'jakarta', name: 'جاكرتا', country: 'إندونيسيا', lat: -6.2088, lng: 106.8456, tzOffset: 7.0),
  CityLocation(id: 'kualalumpur', name: 'كوالالمبور', country: 'ماليزيا', lat: 3.1390, lng: 101.6869, tzOffset: 8.0),
  CityLocation(id: 'islamabad', name: 'إسلام آباد', country: 'باكستان', lat: 33.6844, lng: 73.0479, tzOffset: 5.0),
  CityLocation(id: 'karachi', name: 'كراتشي', country: 'باكستان', lat: 24.8607, lng: 67.0011, tzOffset: 5.0),
  CityLocation(id: 'delhi', name: 'نيودلهي', country: 'الهند', lat: 28.6139, lng: 77.2090, tzOffset: 5.5),
  CityLocation(id: 'london', name: 'لندن', country: 'بريطانيا', lat: 51.5074, lng: -0.1278, tzOffset: 0.0),
  CityLocation(id: 'paris', name: 'باريس', country: 'فرنسا', lat: 48.8566, lng: 2.3522, tzOffset: 1.0),
  CityLocation(id: 'berlin', name: 'برلين', country: 'ألمانيا', lat: 52.5200, lng: 13.4050, tzOffset: 1.0),
  CityLocation(id: 'newyork', name: 'نيويورك', country: 'الولايات المتحدة', lat: 40.7128, lng: -74.0060, tzOffset: -5.0),
  CityLocation(id: 'dearborn', name: 'ديربورن (ميشيغان)', country: 'الولايات المتحدة', lat: 42.3223, lng: -83.1763, tzOffset: -5.0),
  CityLocation(id: 'toronto', name: 'تورونتو', country: 'كندا', lat: 43.6532, lng: -79.3832, tzOffset: -5.0),
  CityLocation(id: 'sydney', name: 'سيدني', country: 'أستراليا', lat: -33.8688, lng: 151.2093, tzOffset: 10.0),
];

class PrayerDayTimes {
  final DateTime fajr;
  final DateTime sunrise;
  final DateTime dhuhr;
  final DateTime asr;
  final DateTime maghrib;
  final DateTime isha;

  const PrayerDayTimes({
    required this.fajr,
    required this.sunrise,
    required this.dhuhr,
    required this.asr,
    required this.maghrib,
    required this.isha,
  });

  List<(String, DateTime)> get orderedList => [
        ('الفجر', fajr),
        ('الشروق', sunrise),
        ('الظهر', dhuhr),
        ('العصر', asr),
        ('المغرب', maghrib),
        ('العشاء', isha),
      ];

  /// إرجاع الصلاة القادمة والمدة المتبقية لها
  (String name, DateTime time, Duration remaining) nextPrayer(DateTime now) {
    final obligatory = [
      ('الفجر', fajr),
      ('الظهر', dhuhr),
      ('العصر', asr),
      ('المغرب', maghrib),
      ('العشاء', isha),
    ];
    for (final item in obligatory) {
      if (item.$2.isAfter(now)) {
        return (item.$1, item.$2, item.$2.difference(now));
      }
    }
    final nextFajr = fajr.add(const Duration(days: 1));
    return ('الفجر', nextFajr, nextFajr.difference(now));
  }
}

class PrayerTimesService {
  static const Map<String, String> methodLabels = {
    'umm_al_qura': 'أم القرى (اليمن والسعودية)',
    'mwl': 'رابطة العالم الإسلامي',
    'egypt': 'الهيئة المصرية العامة',
    'karachi': 'جامعة كراتشي',
    'isna': 'أمريكا الشمالية (ISNA)',
  };


  static List<String> allCountries() {
    final seen = <String>{};
    final out = <String>[];
    for (final c in kPresetCities) {
      if (seen.add(c.country)) out.add(c.country);
    }
    return out;
  }

  static List<CityLocation> citiesForCountry(String country) =>
      kPresetCities.where((c) => c.country == country).toList();

  static String defaultMethodForCountry(String country) {
    switch (country) {
      case 'اليمن':
      case 'السعودية':
      case 'الإمارات':
      case 'عُمان':
      case 'قطر':
      case 'الكويت':
      case 'البحرين':
        return 'umm_al_qura';
      case 'مصر':
      case 'السودان':
      case 'ليبيا':
        return 'egypt';
      case 'باكستان':
      case 'الهند':
        return 'karachi';
      case 'الولايات المتحدة':
      case 'كندا':
        return 'isna';
      default:
        return 'mwl';
    }
  }

  static CityLocation findCity(String id) {
    for (final c in kPresetCities) {
      if (c.id == id) return c;
    }
    return kPresetCities.first; // صنعاء افتراضياً
  }

  /// حساب زاوية القبلة بالدرجات من الشمال الحقيقي (0° - 360°)
  static double calculateQiblaBearing(double latDeg, double lngDeg) {
    const double kaabaLat = 21.422487;
    const double kaabaLng = 39.826206;
    final phi1 = _degToRad(latDeg);
    final phi2 = _degToRad(kaabaLat);
    final dLambda = _degToRad(kaabaLng - lngDeg);
    final y = math.sin(dLambda);
    final x = math.cos(phi1) * math.tan(phi2) - math.sin(phi1) * math.cos(dLambda);
    final brng = _radToDeg(math.atan2(y, x));
    return (brng + 360.0) % 360.0;
  }

  /// حساب مواقيت الصلاة فلكياً 100% دون إنترنت
  static PrayerDayTimes calculate({
    required DateTime date,
    required double lat,
    required double lng,
    double? tzOffsetHours,
    String method = 'umm_al_qura',
    Map<String, int>? minuteOffsets,
  }) {
    final tz = tzOffsetHours ?? (date.timeZoneOffset.inMinutes / 60.0);
    final jd = _julianDate(date.year, date.month, date.day) - lng / (15.0 * 24.0);

    // زوايا الفجر والعشاء حسب طريقة الحساب
    double fajrAngle = 18.5;
    double ishaAngle = 0.0;
    double ishaIntervalMins = 90.0; // أم القرى: 90 دقيقة بعد المغرب
    switch (method) {
      case 'mwl':
        fajrAngle = 18.0;
        ishaAngle = 17.0;
        ishaIntervalMins = 0.0;
        break;
      case 'egypt':
        fajrAngle = 19.5;
        ishaAngle = 17.5;
        ishaIntervalMins = 0.0;
        break;
      case 'karachi':
        fajrAngle = 18.0;
        ishaAngle = 18.0;
        ishaIntervalMins = 0.0;
        break;
      case 'isna':
        fajrAngle = 15.0;
        ishaAngle = 15.0;
        ishaIntervalMins = 0.0;
        break;
      case 'umm_al_qura':
      default:
        fajrAngle = 18.5;
        ishaAngle = 0.0;
        ishaIntervalMins = 90.0;
        break;
    }

    final dhuhrH = _midDay(jd + 0.5);
    final sunriseH = _sunAngleTime(jd + 0.25, lat, 0.833, ccw: true);
    final maghribH = _sunAngleTime(jd + 0.75, lat, 0.833, ccw: false);
    final fajrH = _sunAngleTime(jd + 0.2, lat, fajrAngle, ccw: true);
    final asrH = _asrTime(jd + 0.65, lat, 1.0); // مذهب الجمهور (الشافعي/المالكي/الحنبلي)
    final ishaH = ishaIntervalMins > 0
        ? maghribH + (ishaIntervalMins / 60.0)
        : _sunAngleTime(jd + 0.8, lat, ishaAngle, ccw: false);

    final shift = tz - (lng / 15.0);
    DateTime toDt(double h) {
      double adj = (h + shift) % 24.0;
      if (adj < 0) adj += 24.0;
      final totalMins = (adj * 60.0).round();
      final hh = (totalMins ~/ 60) % 24;
      final mm = totalMins % 60;
      return DateTime(date.year, date.month, date.day, hh, mm);
    }

    DateTime applyOff(DateTime dt, String key) {
      final off = (minuteOffsets?[key] ?? 0).clamp(-15, 15);
      return off == 0 ? dt : dt.add(Duration(minutes: off));
    }

    return PrayerDayTimes(
      fajr: applyOff(toDt(fajrH), 'fajr'),
      sunrise: toDt(sunriseH),
      dhuhr: applyOff(toDt(dhuhrH + (2.0 / 60.0)), 'dhuhr'), // احتياط دقيقتين للزوال
      asr: applyOff(toDt(asrH), 'asr'),
      maghrib: applyOff(toDt(maghribH), 'maghrib'),
      isha: applyOff(toDt(ishaH), 'isha'),
    );
  }

  static String formatTime12(DateTime dt) {
    final isPm = dt.hour >= 12;
    int h = dt.hour % 12;
    if (h == 0) h = 12;
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m ${isPm ? "م" : "ص"}';
  }

  static String formatCountdown(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    if (h > 0) return '$h س و $m د';
    return '$m دقيقة';
  }

  // ── دوال فلكية داخلية ──
  static double _degToRad(double d) => d * math.pi / 180.0;
  static double _radToDeg(double r) => r * 180.0 / math.pi;

  static double _fixAngle(double a) {
    a = a - 360.0 * (a / 360.0).floor();
    return a < 0 ? a + 360.0 : a;
  }

  static double _fixHour(double a) {
    a = a - 24.0 * (a / 24.0).floor();
    return a < 0 ? a + 24.0 : a;
  }

  static double _julianDate(int year, int month, int day) {
    if (month <= 2) {
      year -= 1;
      month += 12;
    }
    final a = (year / 100.0).floor();
    final b = 2 - a + (a / 4.0).floor();
    return (365.25 * (year + 4716)).floor() +
        (30.6001 * (month + 1)).floor() +
        day +
        b -
        1524.5;
  }

  static (double decl, double eqt) _sunPosition(double jd) {
    final d = jd - 2451545.0;
    final g = _fixAngle(357.529 + 0.98560028 * d);
    final q = _fixAngle(280.459 + 0.98564736 * d);
    final l = _fixAngle(q + 1.915 * math.sin(_degToRad(g)) + 0.020 * math.sin(_degToRad(2 * g)));
    final e = 23.439 - 0.00000036 * d;
    final ra = _radToDeg(math.atan2(math.cos(_degToRad(e)) * math.sin(_degToRad(l)), math.cos(_degToRad(l)))) / 15.0;
    final eqt = q / 15.0 - _fixHour(ra);
    final decl = _radToDeg(math.asin(math.sin(_degToRad(e)) * math.sin(_degToRad(l))));
    return (decl, eqt);
  }

  static double _midDay(double jd) {
    final (_, eqt) = _sunPosition(jd);
    return _fixHour(12.0 - eqt);
  }

  static double _sunAngleTime(double jd, double lat, double angle, {required bool ccw}) {
    final (decl, _) = _sunPosition(jd);
    final noon = _midDay(jd);
    final numVal = -math.sin(_degToRad(angle)) - math.sin(_degToRad(decl)) * math.sin(_degToRad(lat));
    final denVal = math.cos(_degToRad(decl)) * math.cos(_degToRad(lat));
    final cosVal = (numVal / denVal).clamp(-1.0, 1.0);
    final t = _radToDeg(math.acos(cosVal)) / 15.0;
    return noon + (ccw ? -t : t);
  }

  static double _asrTime(double jd, double lat, double factor) {
    final (decl, _) = _sunPosition(jd);
    final angle = -_radToDeg(math.atan(1.0 / (factor + math.tan(_degToRad((lat - decl).abs())))));
    return _sunAngleTime(jd, lat, angle, ccw: false);
  }
}

const String kAdhanCdnBase = 'https://cdn.jsdelivr.net/gh/itqan-tech-app/mushaf-alabad@main/assets/cdn_audio/adhan';
const String kAdhanRawBase = 'https://raw.githubusercontent.com/itqan-tech-app/mushaf-alabad/main/assets/cdn_audio/adhan';

const List<Map<String, String>> kAdhanMuezzins = [
  {'id': 'default', 'name': 'تكبير خفيف مدمج (دون تحميل)', 'url': '', 'cdn': ''},
  {'id': 'makkah', 'name': 'أذان المسجد الحرام — مكة المكرمة', 'cdn': '$kAdhanCdnBase/makkah.mp3', 'url': 'https://cdn.aladhan.com/audio/adhans/a1.mp3'},
  {'id': 'madinah', 'name': 'أذان المسجد النبوي — المدينة المنورة', 'cdn': '$kAdhanCdnBase/madinah.mp3', 'url': 'https://cdn.aladhan.com/audio/adhans/a2.mp3'},
  {'id': 'aqsa', 'name': 'أذان المسجد الأقصى المبارك', 'cdn': '$kAdhanCdnBase/aqsa.mp3', 'url': 'https://cdn.aladhan.com/audio/adhans/a3.mp3'},
  {'id': 'mishary', 'name': 'الشيخ مشاري راشد العفاسي', 'cdn': '$kAdhanCdnBase/mishary.mp3', 'url': 'https://cdn.aladhan.com/audio/adhans/a4.mp3'},
  {'id': 'egypt_refaat', 'name': 'الشيخ محمد رفعت — أذان مصر', 'cdn': '$kAdhanCdnBase/egypt_refaat.mp3', 'url': 'https://cdn.aladhan.com/audio/adhans/a5.mp3'},
  {'id': 'qatami', 'name': 'الشيخ ناصر القطامي', 'cdn': '$kAdhanCdnBase/qatami.mp3', 'url': 'https://cdn.aladhan.com/audio/adhans/a6.mp3'},
  {'id': 'abdulbasit', 'name': 'الشيخ عبد الباسط عبد الصمد', 'cdn': '$kAdhanCdnBase/abdulbasit.mp3', 'url': 'https://cdn.aladhan.com/audio/adhans/a7.mp3'},
  {'id': 'husary', 'name': 'الشيخ محمود خليل الحصري', 'cdn': '$kAdhanCdnBase/husary.mp3', 'url': 'https://cdn.aladhan.com/audio/adhans/a8.mp3'},
  {'id': 'mansour', 'name': 'الشيخ منصور الزهراني', 'cdn': '$kAdhanCdnBase/mansour.mp3', 'url': 'https://cdn.aladhan.com/audio/adhans/a9.mp3'},
  {'id': 'ali_mulla', 'name': 'الشيخ علي أحمد ملا — الحرم المكي', 'cdn': '$kAdhanCdnBase/ali_mulla.mp3', 'url': 'https://cdn.aladhan.com/audio/adhans/a10.mp3'},
  {'id': 'makkah_fajr', 'name': 'أذان الفجر — مكة المكرمة', 'cdn': '$kAdhanCdnBase/makkah_fajr.mp3', 'url': 'https://www.islamcan.com/audio/adhan/azan1.mp3'},
  {'id': 'madinah_classic', 'name': 'أذان المدينة المنورة الكلاسيكي', 'cdn': '$kAdhanCdnBase/madinah_classic.mp3', 'url': 'https://www.islamcan.com/audio/adhan/azan2.mp3'},
  {'id': 'hijazi', 'name': 'الأذان الحجازي التراثي', 'cdn': '$kAdhanCdnBase/hijazi.mp3', 'url': 'https://www.islamcan.com/audio/adhan/azan3.mp3'},
  {'id': 'shami', 'name': 'الأذان الشامي الهادئ', 'cdn': '$kAdhanCdnBase/shami.mp3', 'url': 'https://www.islamcan.com/audio/adhan/azan4.mp3'},
  {'id': 'turkish', 'name': 'الأذان التركي العثماني', 'cdn': '$kAdhanCdnBase/turkish.mp3', 'url': 'https://www.islamcan.com/audio/adhan/azan5.mp3'},
  {'id': 'bosnian', 'name': 'أذان خاشع هادئ (تراثي)', 'cdn': '$kAdhanCdnBase/bosnian.mp3', 'url': 'https://www.islamcan.com/audio/adhan/azan7.mp3'},
];
