import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/mushaf_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MushafAlAbadApp());
}

class MushafAlAbadApp extends StatelessWidget {
  const MushafAlAbadApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مصحف العابد',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B3B2E),
          secondary: const Color(0xFFD4AF37),
        ),
        useMaterial3: true,
      ),
      home: const _MushafLaunchHost(),
    );
  }
}

class _MushafLaunchHost extends StatefulWidget {
  const _MushafLaunchHost();

  @override
  State<_MushafLaunchHost> createState() => _MushafLaunchHostState();
}

class _MushafLaunchHostState extends State<_MushafLaunchHost> {
  bool _fadingOut = false;
  bool _removed = false;
  Timer? _hideTimer;
  Timer? _removeTimer;

  @override
  void initState() {
    super.initState();
    _hideTimer = Timer(const Duration(seconds: 2), _dismissSplash);
  }

  void _dismissSplash() {
    if (_fadingOut || _removed || !mounted) return;
    _hideTimer?.cancel();
    setState(() => _fadingOut = true);
    _removeTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _removed = true);
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _removeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final cardW = (screenW * 0.76).clamp(240.0, 320.0);

    return Stack(
      children: [
        const MushafScreen(),
        if (!_removed)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: _fadingOut,
              child: GestureDetector(
                onTap: _dismissSplash,
                child: AnimatedOpacity(
                  opacity: _fadingOut ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOut,
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: Container(
                      color: const Color(0x6606231B),
                      alignment: Alignment.center,
                      child: Container(
                        width: cardW,
                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                        decoration: BoxDecoration(
                          color: const Color(0xF20B3B2E),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: const Color(0xFFD4AF37), width: 1.8),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x88000000),
                              blurRadius: 24,
                              offset: Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xCCD4AF37), width: 1.5),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(17),
                                child: Image.asset(
                                  'assets/icon.png',
                                  width: 140,
                                  height: 140,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 140,
                                    height: 140,
                                    color: const Color(0xFF06231B),
                                    alignment: Alignment.center,
                                    child: const Icon(Icons.menu_book, color: Color(0xFFE5C158), size: 56),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'مصحف العابد',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Color(0xFFE5C158),
                                fontSize: 25,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.3,
                                decoration: TextDecoration.none,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              width: 76,
                              height: 1.4,
                              color: const Color(0x99D4AF37),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'بقلم عابد بن عبدالله الأشول',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
