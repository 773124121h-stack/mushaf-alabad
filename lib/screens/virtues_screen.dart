import 'package:flutter/material.dart';

class VirtuesScreen extends StatelessWidget {
  final String readingTheme;
  const VirtuesScreen({super.key, required this.readingTheme});

  static const List<Map<String, String>> _items = [
    {
      'title': 'القرآن شفيع لأصحابه يوم القيامة',
      'body': 'قال رسول الله ﷺ: «اقْرَءُوا القُرْآنَ فإنَّه يَأْتي يَومَ القِيامَةِ شَفِيعًا لأَصْحابِهِ». (رواه مسلم)',
    },
    {
      'title': 'خيركم من تعلّم القرآن وعلّمه',
      'body': 'قال رسول الله ﷺ: «خَيْرُكُمْ مَن تَعَلَّمَ القُرْآنَ وعَلَّمَهُ». (رواه البخاري)',
    },
    {
      'title': 'بكل حرف حسنة والحسنة بعشر أمثالها',
      'body': 'قال رسول الله ﷺ: «مَن قَرَأَ حَرْفًا مِن كِتابِ اللهِ فَلَهُ به حَسَنَةٌ، والحَسَنَةُ بعَشْرِ أمْثالِها، لا أقولُ الم حَرْفٌ، ولَكِنْ ألِفٌ حَرْفٌ ولامٌ حَرْفٌ ومِيمٌ حَرْفٌ». (رواه الترمذي)',
    },
    {
      'title': 'الماهر بالقرآن مع السفرة الكرام البررة',
      'body': 'قال رسول الله ﷺ: «الماهـرُ بالقرآنِ مع السَّفَرةِ الكرامِ البَرَرةِ، والذي يقرأُ القرآنَ ويتتعتعُ فيه وهو عليه شاقٌّ له أجرانِ». (متفق عليه)',
    },
    {
      'title': 'اقرأ وارتقِ ورتّل',
      'body': 'قال رسول الله ﷺ: «يُقالُ لصاحِبِ القُرآنِ: اقرَأْ وارْتَقِ ورَتِّلْ كما كُنتَ تُرَتِّلُ في الدُّنيا، فإنَّ مَنزِلَتَكَ عندَ آخِرِ آيةٍ تَقرَؤُها». (رواه أبو داود والترمذي)',
    },
    {
      'title': 'السكينة والرحمة لحلقات القرآن',
      'body': 'قال رسول الله ﷺ: «ما اجْتَمع قَوْمٌ في بَيْتٍ مِن بُيُوتِ اللهِ يَتْلُونَ كِتابَ اللهِ ويَتَدارَسُونَهُ بيْنَهُمْ، إلَّا نَزَلَتْ عليهمُ السَّكِينَةُ، وغَشِيَتْهُمُ الرَّحْمَةُ، وحَفَّتْهُمُ المَلائِكَةُ، وذَكَرَهُمُ اللَّهُ فِيمَن عِنْدَهُ». (رواه مسلم)',
    },
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = readingTheme == 'night';
    final bg = isDark ? const Color(0xFF121413) : const Color(0xFFFAF8F2);
    final cardBg = isDark ? const Color(0xFF1B201D) : Colors.white;
    final fg = isDark ? const Color(0xFFECE8DC) : const Color(0xFF1C2621);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          title: const Text('فضل قراءة القرآن الكريم'),
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
        ),
        body: ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: _items.length,
          itemBuilder: (_, i) {
            final item = _items[i];
            return Card(
              color: cardBg,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Color(0x55D4AF37)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['title']!,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0B3B2E),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item['body']!,
                      style: TextStyle(fontSize: 16, height: 1.8, color: fg),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
