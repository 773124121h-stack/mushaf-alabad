import 'package:flutter/material.dart';
import '../services/quran_data_service.dart';

class TafsirLibraryScreen extends StatefulWidget {
  final String currentEditionId;
  final String readingTheme;
  final int initialTab; // 0=tafsir, 1=irab, 2=gharib, 3=translation

  const TafsirLibraryScreen({
    super.key,
    required this.currentEditionId,
    required this.readingTheme,
    this.initialTab = 0,
  });

  @override
  State<TafsirLibraryScreen> createState() => _TafsirLibraryScreenState();
}

class _TafsirLibraryScreenState extends State<TafsirLibraryScreen> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  final TextEditingController _searchCtrl = TextEditingController();
  List<LibraryBook> _allBooks = [];
  final Set<String> _downloadedIds = {};
  bool _loading = true;
  bool _arabicOnly = true;
  bool _downloadedOnly = false;
  late String _selectedId;

  String? _downloadingId;
  int _dlDone = 0;
  int _dlTotal = 114;
  bool _cancelDl = false;

  static const _tabs = [
    ('tafsir', 'التفاسير'),
    ('irab', 'إعراب القرآن'),
    ('gharib', 'معاني الكلمات'),
    ('translation', 'الترجمات'),
  ];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: _tabs.length, vsync: this, initialIndex: widget.initialTab.clamp(0, 3));
    _selectedId = widget.currentEditionId;
    _loadCatalog();
  }

  @override
  void dispose() {
    _cancelDl = true;
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog({bool forceRefresh = false}) async {
    setState(() => _loading = true);
    final books = await QuranDataService.instance.loadLibraryCatalog(forceRefresh: forceRefresh);
    final dlSet = <String>{};
    for (final b in books) {
      if (await QuranDataService.instance.isFullTafsirDownloaded(b.id)) {
        dlSet.add(b.id);
      }
    }
    if (!mounted) return;
    setState(() {
      _allBooks = books;
      _downloadedIds
        ..clear()
        ..addAll(dlSet);
      _loading = false;
    });
  }

  Future<void> _downloadBook(LibraryBook b) async {
    if (_downloadingId != null) return;
    setState(() {
      _downloadingId = b.id;
      _dlDone = 0;
      _dlTotal = b.source == 'mosahaf' ? 114 : 2;
      _cancelDl = false;
    });
    try {
      await QuranDataService.instance.downloadFullTafsir(
        b.id,
        isCancelled: () => _cancelDl,
        onProgress: (done, total) {
          if (mounted) {
            setState(() {
              _dlDone = done;
              _dlTotal = total;
            });
          }
        },
      );
      if (!mounted) return;
      if (!_cancelDl) {
        setState(() => _downloadedIds.add(b.id));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم تنزيل «${b.name}» بالكامل للعمل دون إنترنت ✓')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _downloadingId = null);
    }
  }

  Future<void> _deleteBook(LibraryBook b) async {
    await QuranDataService.instance.deleteFullTafsir(b.id);
    if (!mounted) return;
    setState(() => _downloadedIds.remove(b.id));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حذف ملفات «${b.name}»')));
  }

  List<LibraryBook> _filteredForCategory(String cat) {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _allBooks.where((b) {
      if (b.category != cat) return false;
      if (_arabicOnly && cat != 'translation' && !b.isArabic) return false;
      if (_downloadedOnly && !_downloadedIds.contains(b.id)) return false;
      if (q.isNotEmpty) {
        final hay = '${b.name} ${b.author} ${b.language} ${b.slug}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.readingTheme == 'night';
    final bg = isDark ? const Color(0xFF121413) : const Color(0xFFF6F4EE);
    final cardBg = isDark ? const Color(0xFF1B211E) : Colors.white;
    final txtColor = isDark ? Colors.white : Colors.black87;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
          title: const Text('مكتبة التفاسير والإعراب والمعاني', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              tooltip: 'تحديث قائمة المكتبة من الإنترنت',
              icon: const Icon(Icons.refresh),
              onPressed: _loading ? null : () => _loadCatalog(forceRefresh: true),
            ),
          ],
          bottom: TabBar(
            controller: _tabCtrl,
            isScrollable: true,
            indicatorColor: const Color(0xFFE5C158),
            labelColor: const Color(0xFFE5C158),
            unselectedLabelColor: Colors.white70,
            tabs: _tabs.map((t) {
              final cnt = _allBooks.where((b) => b.category == t.$1).length;
              return Tab(text: cnt > 0 ? '${t.$2} ($cnt)' : t.$2);
            }).toList(),
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Column(
                children: [
                  TextField(
                    controller: _searchCtrl,
                    style: TextStyle(color: txtColor),
                    decoration: InputDecoration(
                      hintText: 'ابحث عن تفسير أو كتاب إعراب أو معاني كلمات...',
                      hintStyle: TextStyle(color: txtColor.withOpacity(0.55), fontSize: 13),
                      prefixIcon: const Icon(Icons.search, color: Color(0xFFD4AF37)),
                      filled: true,
                      fillColor: cardBg,
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      FilterChip(
                        label: const Text('العربية فقط', style: TextStyle(fontSize: 12)),
                        selected: _arabicOnly,
                        onSelected: (v) => setState(() => _arabicOnly = v),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: Text('المنزّلة فقط (${_downloadedIds.length})', style: const TextStyle(fontSize: 12)),
                        selected: _downloadedOnly,
                        onSelected: (v) => setState(() => _downloadedOnly = v),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_downloadingId != null)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B3B2E),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'جاري التنزيل للعمل دون إنترنت: $_dlDone / $_dlTotal',
                            style: const TextStyle(color: Color(0xFFE5C158), fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _cancelDl = true),
                          child: const Text('إلغاء', style: TextStyle(color: Colors.redAccent)),
                        ),
                      ],
                    ),
                    LinearProgressIndicator(
                      value: _dlTotal > 0 ? (_dlDone / _dlTotal).clamp(0.0, 1.0) : null,
                      color: const Color(0xFFE5C158),
                      backgroundColor: Colors.white24,
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E)))
                  : TabBarView(
                      controller: _tabCtrl,
                      children: _tabs.map((t) {
                        final list = _filteredForCategory(t.$1);
                        if (list.isEmpty) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.menu_book_outlined, size: 48, color: Color(0xFFD4AF37)),
                                  const SizedBox(height: 10),
                                  Text(
                                    'لا توجد نتائج — تأكد من الاتصال بالإنترنت واضغط زر التحديث بالأعلى لجلب المكتبة الكاملة (+270 كتاباً).',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: txtColor.withOpacity(0.75)),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        return ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                          itemCount: list.length,
                          itemBuilder: (_, idx) {
                            final b = list[idx];
                            final isSelected = _selectedId == b.id;
                            final isDl = _downloadedIds.contains(b.id);
                            final isBusy = _downloadingId == b.id;

                            return Card(
                              color: isSelected ? const Color(0x22D4AF37) : cardBg,
                              margin: const EdgeInsets.only(bottom: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: isSelected ? const Color(0xFFD4AF37) : const Color(0x33D4AF37),
                                  width: isSelected ? 1.5 : 1.0,
                                ),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                leading: CircleAvatar(
                                  backgroundColor: isSelected ? const Color(0xFF0B3B2E) : const Color(0x220B3B2E),
                                  child: Icon(
                                    isSelected ? Icons.check : Icons.auto_stories,
                                    color: isSelected ? const Color(0xFFE5C158) : const Color(0xFF0B3B2E),
                                    size: 20,
                                  ),
                                ),
                                title: Text(b.name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: txtColor)),
                                subtitle: Text(
                                  [
                                    if (b.author.isNotEmpty) b.author,
                                    b.language.toUpperCase(),
                                    if (isDl) 'منزّل دون نت ✓',
                                  ].join(' • '),
                                  style: TextStyle(fontSize: 11.5, color: txtColor.withOpacity(0.7)),
                                ),
                                trailing: b.source == 'builtin'
                                    ? const Chip(
                                        label: Text('مدمج', style: TextStyle(fontSize: 11, color: Colors.white)),
                                        backgroundColor: Color(0xFF0B3B2E),
                                      )
                                    : Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (isDl)
                                            IconButton(
                                              tooltip: 'حذف الملفات المحفوظة',
                                              icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                              onPressed: () => _deleteBook(b),
                                            )
                                          else
                                            IconButton(
                                              tooltip: 'تنزيل الكتاب كاملاً دون إنترنت',
                                              icon: isBusy
                                                  ? const SizedBox(
                                                      width: 18,
                                                      height: 18,
                                                      child: CircularProgressIndicator(strokeWidth: 2),
                                                    )
                                                  : const Icon(Icons.download, color: Color(0xFFD4AF37)),
                                              onPressed: _downloadingId != null ? null : () => _downloadBook(b),
                                            ),
                                        ],
                                      ),
                                onTap: () {
                                  setState(() => _selectedId = b.id);
                                  Navigator.pop(context, b.id);
                                },
                              ),
                            );
                          },
                        );
                      }).toList(),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
