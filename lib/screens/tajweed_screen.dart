import 'package:flutter/material.dart';
import '../data/madinah_index.dart';
import '../services/quran_data_service.dart';
import '../services/tajweed_service.dart';

class TajweedScreen extends StatefulWidget {
  final int initialPage;
  final String readingTheme;
  final AyahItem? focusAyah;
  final int initialTab;

  const TajweedScreen({
    super.key,
    required this.initialPage,
    required this.readingTheme,
    this.focusAyah,
    this.initialTab = 1,
  });

  @override
  State<TajweedScreen> createState() => _TajweedScreenState();
}

class _TajweedScreenState extends State<TajweedScreen> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  late int _page;
  double _fontSize = 23.0;
  bool _loading = true;
  bool _downloading = false;
  bool _isDownloaded = false;
  Map<String, String> _tajweedMap = {};

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this, initialIndex: widget.initialTab.clamp(0, 1));
    _page = widget.initialPage.clamp(1, 604);
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final dl = await TajweedService.instance.isFullTajweedDownloaded();
    final map = await TajweedService.instance.loadPageTajweed(_page);
    if (!mounted) return;
    setState(() {
      _isDownloaded = dl;
      _tajweedMap = map;
      _loading = false;
    });
  }

  Future<void> _downloadAll() async {
    setState(() => _downloading = true);
    try {
      await TajweedService.instance.downloadFullTajweed();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تنزيل المصحف المجوّد بالكامل للعمل دون إنترنت ✓')),
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.readingTheme == 'night';
    final bg = isDark ? const Color(0xFF121413) : const Color(0xFFF6F4EE);
    final cardBg = isDark ? const Color(0xFF1B211E) : Colors.white;
    final txtColor = isDark ? Colors.white : Colors.black87;
    final surah = surahForPage(_page);
    final ayahs = widget.focusAyah != null && widget.focusAyah!.page == _page
        ? [widget.focusAyah!]
        : QuranDataService.instance.getPageAyahs(_page);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
          title: Text(
            widget.focusAyah != null
                ? 'تجويد الآية ${widget.focusAyah!.ayah} — ${surahNameByNumber(widget.focusAyah!.surah)}'
                : 'التجويد الملوّن • سورة ${surah.name}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          actions: [
            if (_downloading)
              const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFE5C158))),
              )
            else
              IconButton(
                tooltip: _isDownloaded ? 'المصحف المجوّد منزّل دون نت ✓' : 'تنزيل التجويد الموثّق كاملاً دون نت',
                icon: Icon(_isDownloaded ? Icons.download_done : Icons.download),
                onPressed: _isDownloaded ? null : _downloadAll,
              ),
          ],
          bottom: TabBar(
            controller: _tabCtrl,
            indicatorColor: const Color(0xFFE5C158),
            labelColor: const Color(0xFFE5C158),
            unselectedLabelColor: Colors.white70,
            tabs: const [
              Tab(icon: Icon(Icons.color_lens_outlined, size: 18), text: 'تجويد الآيات'),
              Tab(icon: Icon(Icons.menu_book_outlined, size: 18), text: 'دليل أحكام التجويد'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabCtrl,
          children: [
            // Tab 1: Color-coded Tajweed verses
            Column(
              children: [
                // Legend bar
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  color: isDark ? const Color(0xFF17221D) : const Color(0x160B3B2E),
                  child: Column(
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: TajweedService.kLegendRules.map((r) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: r.color.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: r.color.withOpacity(0.55)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircleAvatar(radius: 4.5, backgroundColor: r.color),
                                const SizedBox(width: 4),
                                Text(r.nameAr, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isDark ? Colors.white : r.color)),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                      Row(
                        children: [
                          Icon(Icons.format_size, size: 16, color: txtColor.withOpacity(0.7)),
                          Expanded(
                            child: Slider(
                              value: _fontSize,
                              min: 18,
                              max: 34,
                              activeColor: const Color(0xFF0B3B2E),
                              onChanged: (v) => setState(() => _fontSize = v),
                            ),
                          ),
                          Text(
                            _tajweedMap.isNotEmpty ? 'مجوّد موثّق ✓' : 'تحليل فوري دون نت',
                            style: TextStyle(fontSize: 11, color: txtColor.withOpacity(0.75)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E)))
                      : ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: ayahs.length + (widget.focusAyah == null ? 1 : 0),
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (_, idx) {
                            if (widget.focusAyah == null && idx == ayahs.length) {
                              return Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
                                    onPressed: _page > 1
                                        ? () {
                                            setState(() => _page--);
                                            _load();
                                          }
                                        : null,
                                    icon: const Icon(Icons.chevron_right),
                                    label: const Text('السابقة'),
                                  ),
                                  Text('صفحة $_page / 604', style: TextStyle(fontWeight: FontWeight.bold, color: txtColor)),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0B3B2E), foregroundColor: Colors.white),
                                    onPressed: _page < 604
                                        ? () {
                                            setState(() => _page++);
                                            _load();
                                          }
                                        : null,
                                    icon: const Icon(Icons.chevron_left),
                                    label: const Text('التالية'),
                                  ),
                                ],
                              );
                            }
                            final a = ayahs[idx];
                            final key = '${a.surah}:${a.ayah}';
                            final baseStyle = TextStyle(fontSize: _fontSize, height: 1.9, color: txtColor);
                            final official = _tajweedMap[key];
                            final parsed = official != null
                                ? TajweedService.instance.parseOfficialMarkup(official, baseStyle: baseStyle)
                                : TajweedService.instance.analyzeOfflineText(a.text, baseStyle: baseStyle);
                            final spans = parsed.$1;
                            final rules = parsed.$2;

                            return Card(
                              color: cardBg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: const BorderSide(color: Color(0x44D4AF37)),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF0B3B2E),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            '${surahNameByNumber(a.surah)} : ${a.ayah}',
                                            style: const TextStyle(color: Color(0xFFE5C158), fontSize: 12, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    RichText(
                                      textDirection: TextDirection.rtl,
                                      text: TextSpan(
                                        children: [
                                          ...spans,
                                          TextSpan(
                                            text: ' ﴿${a.ayah}﴾',
                                            style: baseStyle.copyWith(color: const Color(0xFFD4AF37), fontSize: _fontSize - 3),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (rules.isNotEmpty) ...[
                                      const Divider(height: 18),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: rules.map((r) {
                                          return Tooltip(
                                            message: r.descriptionAr,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: r.color.withOpacity(0.12),
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                '● ${r.nameAr}',
                                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: isDark ? Colors.white : r.color),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),

            // Tab 2: Offline Tajweed Rules Handbook
            ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: TajweedService.kGuideChapters.length,
              itemBuilder: (_, idx) {
                final ch = TajweedService.kGuideChapters[idx];
                return Card(
                  color: cardBg,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: Color(0x44D4AF37)),
                  ),
                  child: ExpansionTile(
                    initiallyExpanded: idx == 0,
                    iconColor: const Color(0xFFD4AF37),
                    collapsedIconColor: const Color(0xFFD4AF37),
                    title: Text(ch.title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: txtColor)),
                    subtitle: Text(ch.summary, style: TextStyle(fontSize: 12, color: txtColor.withOpacity(0.7))),
                    children: ch.items.map((item) {
                      return Container(
                        width: double.infinity,
                        margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: item.color.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: item.color.withOpacity(0.35)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(radius: 5, backgroundColor: item.color),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    item.rule,
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : item.color),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text('الحروف / المقدار: ${item.letters}',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: txtColor)),
                            const SizedBox(height: 4),
                            Text(item.detail, style: TextStyle(fontSize: 13, height: 1.55, color: txtColor.withOpacity(0.85))),
                            const SizedBox(height: 6),
                            Text('أمثلة: ${item.example}',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: isDark ? const Color(0xFFE5C158) : const Color(0xFF0B3B2E))),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
