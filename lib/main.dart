import 'dart:async';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/mushaf_screen.dart';
import 'services/app_locale_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppLocaleService.instance.load();
  runApp(const MushafAlAbadApp());
}


class _MushafScrollBehavior extends MaterialScrollBehavior {
  const _MushafScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.unknown,
      };
}

class MushafAlAbadApp extends StatelessWidget {
  const MushafAlAbadApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocaleService.instance.langNotifier,
      builder: (_, langCode, __) => MaterialApp(
      title: langCode == 'en' ? 'Mushaf Al-Abad' : 'مصحف العابد',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _MushafScrollBehavior(),
      locale: Locale(langCode),
      supportedLocales: const [Locale('ar'), Locale('en')],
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
    ),
    );
  }
}

class _MushafLaunchHost extends StatefulWidget {
  const _MushafLaunchHost();

  @override
  State<_MushafLaunchHost> createState() => _MushafLaunchHostState();
}

class _MushafLaunchHostState extends State<_MushafLaunchHost> {
  static const _kSplashToggleKey = 'mushaf_splash_cover_toggle';
  bool _fadingOut = false;
  bool _removed = false;
  String _coverAsset = 'assets/extras/pdf_003.webp';
  Timer? _hideTimer;
  Timer? _removeTimer;

  @override
  void initState() {
    super.initState();
    _pickAlternatingCover();
    _hideTimer = Timer(const Duration(seconds: 3), _dismissSplash);
  }

  Future<void> _pickAlternatingCover() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final idx = prefs.getInt(_kSplashToggleKey) ?? 0;
      await prefs.setInt(_kSplashToggleKey, (idx + 1) % 2);
      if (mounted) {
        setState(() {
          _coverAsset = idx == 0 ? 'assets/extras/pdf_003.webp' : 'assets/extras/pdf_004.webp';
        });
      }
    } catch (_) {}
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

  Widget _buildFallbackCard(double cardW) {
    return Container(
      color: const Color(0x6606231B),
      alignment: Alignment.center,
      child: Container(
        width: cardW,
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        decoration: BoxDecoration(
          color: const Color(0xF20B3B2E),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFD4AF37), width: 1.8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(17),
              child: Image.asset(
                'assets/icon.png',
                width: 136,
                height: 136,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.menu_book, color: Color(0xFFE5C158), size: 56),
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
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'بقلم عابد بن عبدالله الأشول',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final bool isWideDesktop = screenSize.width >= 850 && screenSize.height >= 520;
    final cardW = (screenSize.width * 0.76).clamp(240.0, 320.0);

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
                      color: isWideDesktop ? const Color(0xFF0B3B2E) : const Color(0xFFFAF6EB),
                      child: SafeArea(
                        child: isWideDesktop
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.45),
                                          blurRadius: 28,
                                          offset: const Offset(0, 10),
                                        ),
                                      ],
                                    ),
                                    child: Image.asset(
                                      _coverAsset,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => _buildFallbackCard(cardW),
                                    ),
                                  ),
                                ),
                              )
                            : Image.asset(
                                _coverAsset,
                                width: double.infinity,
                                height: double.infinity,
                                fit: BoxFit.fill,
                                errorBuilder: (_, __, ___) => _buildFallbackCard(cardW),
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
