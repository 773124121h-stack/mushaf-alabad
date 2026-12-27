import 'package:flutter/material.dart';
import '../data/madinah_index.dart';
import '../services/storage_service.dart';

class KhatmahScreen extends StatefulWidget {
  final int currentPage;
  final String readingTheme;

  const KhatmahScreen({
    super.key,
    required this.currentPage,
    required this.readingTheme,
  });

  @override
  State<KhatmahScreen> createState() => _KhatmahScreenState();
}

class _KhatmahScreenState extends State<KhatmahScreen> {
  final StorageService _storage = StorageService();
  List<KhatmahPlan> _plans = [];
  int _readingStreak = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadPlans();
  }

  Future<void> _loadPlans() async {
    final items = await _storage.getKhatmahPlans();
    final streak = await _storage.getReadingStreak();
    if (!mounted) return;
    setState(() {
      _plans = items;
      _readingStreak = streak;
      _loading = false;
    });
  }

  String _expectedFinishDate(KhatmahPlan plan) {
    if (plan.isCompleted) return 'مكتملة بحمد الله ✓';
    final daysLeft = (plan.remainingPages / plan.pagesPerDay).ceil();
    final dt = DateTime.now().add(Duration(days: daysLeft));
    return '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')} (بعد $daysLeft يوم)';
  }

  Future<void> _savePlans() async {
    await _storage.saveKhatmahPlans(_plans);
  }

  void _openCreateDialog() {
    final titleCtrl = TextEditingController(text: 'ختمة القرآن الكريم');
    int selectedDays = 30;
    int startPage = 1;
    final customDaysCtrl = TextEditingController(text: '30');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final totalP = (604 - startPage + 1).clamp(1, 604);
          final perDay = (totalP / selectedDays.clamp(1, 365)).ceil();
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('إنشاء خطة ختمة جديدة', style: TextStyle(fontWeight: FontWeight.bold)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم الختمة',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text('المدة المستهدفة (بالأيام):', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final d in [7, 15, 30, 60, 90])
                          ChoiceChip(
                            label: Text('$d يوم'),
                            selected: selectedDays == d,
                            selectedColor: const Color(0xFFE5C158),
                            onSelected: (_) {
                              setD(() {
                                selectedDays = d;
                                customDaysCtrl.text = '$d';
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: customDaysCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'أو أدخل عدد أيام مخصص (1 - 365)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (v) {
                        final n = int.tryParse(v.trim());
                        if (n != null && n >= 1 && n <= 365) {
                          setD(() => selectedDays = n);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Text('البداية من:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('صفحة 1'),
                          selected: startPage == 1,
                          onSelected: (_) => setD(() => startPage = 1),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: Text('الصفحة الحالية (${widget.currentPage})'),
                          selected: startPage == widget.currentPage,
                          onSelected: (_) => setD(() => startPage = widget.currentPage),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0x180B3B2E),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0x66D4AF37)),
                      ),
                      child: Text(
                        'الورد اليومي المقترح: $perDay صفحة يومياً (حوالي ${(perDay / 20.0).toStringAsFixed(1)} جزء/يوم)',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0B3B2E)),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0B3B2E),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final plan = KhatmahPlan(
                      id: DateTime.now().millisecondsSinceEpoch.toString(),
                      title: titleCtrl.text.trim().isEmpty ? 'ختمة القرآن الكريم' : titleCtrl.text.trim(),
                      targetDays: selectedDays.clamp(1, 365),
                      startPage: startPage.clamp(1, 604),
                      currentPage: startPage.clamp(1, 604),
                      completedDays: 0,
                      createdAt: DateTime.now().millisecondsSinceEpoch,
                    );
                    setState(() => _plans.insert(0, plan));
                    _savePlans();
                    Navigator.pop(ctx);
                  },
                  child: const Text('إنشاء الختمة'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _completeTodayWird(int index) {
    final plan = _plans[index];
    if (plan.isCompleted) return;
    final nextStart = (plan.currentPage + plan.pagesPerDay).clamp(1, 605);
    setState(() {
      _plans[index] = plan.copyWith(
        currentPage: nextStart,
        completedDays: plan.completedDays + 1,
      );
    });
    _savePlans();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextStart > 604
              ? 'مبارك! أتممت الختمة كاملة تقبّل الله منك'
              : 'أحسنت! تم تحديث الورد، وردك القادم يبدأ من صفحة $nextStart',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.readingTheme == 'night';
    final bg = isDark ? const Color(0xFF121413) : const Color(0xFFF6F4EE);
    final cardBg = isDark ? const Color(0xFF1C211E) : Colors.white;
    final txtColor = isDark ? Colors.white : Colors.black87;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
          title: const Text('خطط الختمة والورد اليومي', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: const Color(0xFF0B3B2E),
          foregroundColor: const Color(0xFFE5C158),
          icon: const Icon(Icons.add),
          label: const Text('ختمة جديدة'),
          onPressed: _openCreateDialog,
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF0B3B2E)))
            : _plans.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.auto_stories, size: 64, color: Color(0xFFD4AF37)),
                          const SizedBox(height: 12),
                          Text(
                            'لا توجد خطة ختمة حالياً',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: txtColor),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'أنشئ خطة ختمة (30 يوماً أو حسب وقتك) وسنحسب لك الورد اليومي ونتابع تقدمك تلقائياً.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 14, color: txtColor.withOpacity(0.75)),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0B3B2E),
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.add_task),
                            label: const Text('ابدأ أول ختمة الآن'),
                            onPressed: _openCreateDialog,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 84),
                    itemCount: _plans.length + 1,
                    itemBuilder: (_, idx) {
                      if (idx == 0) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0B3B2E),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFD4AF37), width: 1.2),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.local_fire_department, color: Color(0xFFE5C158), size: 26),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _readingStreak > 0
                                          ? 'سلسلة القراءة المتتالية: $_readingStreak ${_readingStreak == 1 ? "يوم" : "أيام"}'
                                          : 'ابدأ سلسلة قراءتك اليومية اليوم',
                                      style: const TextStyle(color: Color(0xFFE5C158), fontWeight: FontWeight.bold, fontSize: 14),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text(
                                      'أحبّ الأعمال إلى الله أدومها وإن قلّ',
                                      style: TextStyle(color: Colors.white70, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      final i = idx - 1;
                      final p = _plans[i];
                      final curSafe = p.currentPage.clamp(1, 604);
                      final endSafe = p.nextWirdEndPage;
                      final startSurah = surahForPage(curSafe).name;
                      final endSurah = surahForPage(endSafe).name;
                      final pct = (p.progress * 100).round();

                      return Card(
                        color: cardBg,
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: Color(0x55D4AF37)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.bookmark_added, color: Color(0xFFD4AF37)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      p.title,
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: txtColor),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: p.isCompleted ? Colors.green : const Color(0xFF0B3B2E),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      p.isCompleted ? 'مكتملة ✓' : '$pct%',
                                      style: const TextStyle(color: Color(0xFFE5C158), fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                    onPressed: () {
                                      setState(() => _plans.removeAt(i));
                                      _savePlans();
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: p.progress,
                                  minHeight: 8,
                                  backgroundColor: isDark ? Colors.white12 : Colors.black12,
                                  valueColor: const AlwaysStoppedAnimation(Color(0xFFD4AF37)),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'أُنجز ${p.pagesRead} من ${p.totalPages} صفحة • الورد اليومي: ${p.pagesPerDay} صفحة (${p.targetDays} يوماً)',
                                style: TextStyle(fontSize: 12.5, color: txtColor.withOpacity(0.8)),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'التاريخ المتوقع للختم: ${_expectedFinishDate(p)}',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? const Color(0xFFE5C158) : const Color(0xFF0B3B2E)),
                              ),
                              if (!p.isCompleted) ...[
                                const SizedBox(height: 8),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: isDark ? const Color(0xFF143128) : const Color(0x140B3B2E),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    'ورد اليوم: من صفحة $curSafe ($startSurah) إلى صفحة $endSafe ($endSurah)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? const Color(0xFFE5C158) : const Color(0xFF0B3B2E),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF0B3B2E),
                                          foregroundColor: Colors.white,
                                        ),
                                        icon: const Icon(Icons.menu_book, size: 18),
                                        label: const Text('فتح ورد اليوم'),
                                        onPressed: () => Navigator.pop(context, curSafe),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: const Color(0xFF0B3B2E),
                                          side: const BorderSide(color: Color(0xFFD4AF37)),
                                        ),
                                        icon: const Icon(Icons.check_circle_outline, size: 18),
                                        label: Text(
                                          'أتممت الورد',
                                          style: TextStyle(color: isDark ? const Color(0xFFE5C158) : const Color(0xFF0B3B2E)),
                                        ),
                                        onPressed: () => _completeTodayWird(i),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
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
