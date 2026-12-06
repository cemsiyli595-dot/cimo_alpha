import 'dart:ui';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pointycastle/export.dart' as pc;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState(),
      child: const CimoApp(),
    ),
  );
}

class CimoApp extends StatelessWidget {
  const CimoApp({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    return MaterialApp(
      title: 'CIMO Agent',
      debugShowCheckedModeBanner: false,
      themeMode: appState.themeMode,
      darkTheme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF050A15),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00B4D8),
          secondary: Color(0xFF0077B6),
        ),
      ),
      theme: ThemeData.light().copyWith(
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF0077B6),
          secondary: Color(0xFF00B4D8),
        ),
      ),
      locale: appState.locale,
      supportedLocales: const [
        Locale('en'),
        Locale('zh'),
        Locale('es'),
        Locale('ar'),
        Locale('fr'),
        Locale('pt'),
        Locale('ru'),
        Locale('ja'),
        Locale('de'),
        Locale('tr'),
        Locale('ko'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: !appState.hasSeenIntro
          ? SplashIntroScreen(onComplete: () => appState.setHasSeenIntro(true))
          : const HomeShell(),
    );
  }
}

class EncryptionHelper {
  static const String _key = 'CIMO_SECRET_KEY_12345';
  static const String _iv = '1234567890123456';

  static String encrypt(String plainText) {
    final keyBytes = Uint8List.fromList(
      List<int>.generate(32, (i) => i < _key.length ? _key.codeUnitAt(i) : 0),
    );
    final ivBytes = Uint8List.fromList(
      List<int>.generate(16, (i) => i < _iv.length ? _iv.codeUnitAt(i) : 0),
    );
    final cipher = pc.PaddedBlockCipher('AES/CBC/PKCS7')
      ..init(true, pc.ParametersWithIV(pc.KeyParameter(keyBytes), ivBytes));
    final encrypted = cipher.process(Uint8List.fromList(utf8.encode(plainText)));
    return base64.encode(encrypted);
  }

  static String decrypt(String encryptedText) {
    final keyBytes = Uint8List.fromList(
      List<int>.generate(32, (i) => i < _key.length ? _key.codeUnitAt(i) : 0),
    );
    final ivBytes = Uint8List.fromList(
      List<int>.generate(16, (i) => i < _iv.length ? _iv.codeUnitAt(i) : 0),
    );
    final cipher = pc.PaddedBlockCipher('AES/CBC/PKCS7')
      ..init(false, pc.ParametersWithIV(pc.KeyParameter(keyBytes), ivBytes));
    final decrypted = cipher.process(base64.decode(encryptedText));
    return utf8.decode(decrypted);
  }
}

class AppState extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.dark;
  Locale _locale = const Locale('en');
  bool _showThoughts = false;
  bool _languageSelected = false;
  bool _hasSeenIntro = false;
  List<ChatMessage> _messages = [];
  SharedPreferences? _prefs;
  String? _pendingAction;

  AppState() {
    _loadPreferences();
  }

  ThemeMode get themeMode => _themeMode;
  Locale get locale => _locale;
  bool get showThoughts => _showThoughts;
  bool get languageSelected => _languageSelected;
  bool get hasSeenIntro => _hasSeenIntro;
  List<ChatMessage> get messages => _messages;
  String? get pendingAction => _pendingAction;

  Future<void> _loadPreferences() async {
    _prefs = await SharedPreferences.getInstance();
    final theme = _prefs?.getString('themeMode') ?? 'dark';
    _themeMode = theme == 'light' ? ThemeMode.light : ThemeMode.dark;
    _locale = const Locale('en');
    _showThoughts = _prefs?.getBool('showThoughts') ?? false;
    _languageSelected = true;
    _hasSeenIntro = _prefs?.getBool('hasSeenIntro') ?? false;
    _loadMessages();
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    _themeMode = mode;
    _prefs?.setString('themeMode', mode == ThemeMode.light ? 'light' : 'dark');
    notifyListeners();
  }

  void setLocale(Locale locale) {
    _locale = locale;
    _prefs?.setString('locale', locale.languageCode);
    notifyListeners();
  }

  void setShowThoughts(bool value) {
    _showThoughts = value;
    _prefs?.setBool('showThoughts', value);
    notifyListeners();
  }

  void setLanguageSelected(bool value) {
    _languageSelected = value;
    notifyListeners();
  }

  void setHasSeenIntro(bool value) {
    _hasSeenIntro = value;
    _prefs?.setBool('hasSeenIntro', value);
    notifyListeners();
  }

  void addMessage(ChatMessage message) {
    _messages.add(message);
    _saveMessages();
    notifyListeners();
  }

  void clearMessages() {
    _messages.clear();
    _prefs?.remove('messages');
    notifyListeners();
  }

  void setPendingAction(String? action) {
    _pendingAction = action;
    notifyListeners();
  }

  void _loadMessages() {
    final stored = _prefs?.getString('messages');
    if (stored != null) {
      try {
        final decrypted = EncryptionHelper.decrypt(stored);
        final List<dynamic> list = json.decode(decrypted);
        _messages = list.map((e) => ChatMessage.fromJson(e)).toList();
      } catch (_) {
        _messages = [];
      }
    }
  }

  void _saveMessages() {
    try {
      final list = _messages.map((e) => e.toJson()).toList();
      final jsonStr = json.encode(list);
      final encrypted = EncryptionHelper.encrypt(jsonStr);
      _prefs?.setString('messages', encrypted);
    } catch (_) {}
  }
}

class ChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final String? thought;

  ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.thought,
  });

  Map<String, dynamic> toJson() => {
        'text': text,
        'isUser': isUser,
        'timestamp': timestamp.toIso8601String(),
        'thought': thought,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      text: json['text'],
      isUser: json['isUser'],
      timestamp: DateTime.parse(json['timestamp']),
      thought: json['thought'],
    );
  }
}

class AppTranslations {
  static const Map<String, Map<String, String>> _translations = {
    'en': {
      'chat': 'Chat',
      'history': 'History',
      'settings': 'Settings',
      'darkTheme': 'Dark Theme',
      'showThoughts': 'Show Thoughts',
      'language': 'Language',
      'noMessages': 'No messages yet',
      'typeMessage': 'Type a message...',
      'selectLanguage': 'Select Language',
      'deleteAll': 'Delete All',
      'greeting': 'Hello! I am CIMO. How can I help you?',
      'thinking': 'Thinking...',
    },
    'tr': {
      'chat': 'Sohbet',
      'history': 'Geçmiş',
      'settings': 'Ayarlar',
      'darkTheme': 'Koyu Tema',
      'showThoughts': 'Düşünceleri Göster',
      'language': 'Dil',
      'noMessages': 'Henüz mesaj yok',
      'typeMessage': 'Bir mesaj yaz...',
      'selectLanguage': 'Dil Seçin',
      'deleteAll': 'Tümünü Sil',
      'greeting': 'Merhaba! Ben CIMO. Size nasıl yardımcı olabilirim?',
      'thinking': 'Düşünüyorum...',
    },
  };

  static String translate(String key, String languageCode) {
    final langMap = _translations[languageCode] ?? _translations['en']!;
    return langMap[key] ?? _translations['en']![key] ?? key;
  }
}
class SplashIntroScreen extends StatefulWidget {
  final VoidCallback onComplete;
  const SplashIntroScreen({super.key, required this.onComplete});

  @override
  State<SplashIntroScreen> createState() => _SplashIntroScreenState();
}

class _SplashIntroScreenState extends State<SplashIntroScreen>
    with TickerProviderStateMixin {
  late AnimationController _master;
  late AnimationController _shakeController;

  @override
  void initState() {
    super.initState();
    _master = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4000),
    );
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _master.forward();
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) _shakeController.forward(from: 0);
    });
    _master.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onComplete();
      }
    });
  }

  @override
  void dispose() {
    _master.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF050A15),
      body: AnimatedBuilder(
        animation: Listenable.merge([_master, _shakeController]),
        builder: (context, _) {
          final t = _master.value;

          final fallT = const Interval(0.0, 0.20, curve: Curves.easeInCubic).transform(t);
          final impactT = const Interval(0.18, 0.30, curve: Curves.easeOut).transform(t);
          final crackT = const Interval(0.20, 0.65, curve: Curves.easeOutCubic).transform(t);
          final fadeT = const Interval(0.85, 1.0, curve: Curves.easeInCubic).transform(t);

          double shakeX = 0;
          double shakeY = 0;
          if (_shakeController.value > 0 && _shakeController.value < 1) {
            final intensity = (1 - _shakeController.value) * 22;
            shakeX = math.sin(_shakeController.value * 45) * intensity;
            shakeY = math.cos(_shakeController.value * 38) * intensity;
          }

          return Opacity(
            opacity: 1 - fadeT,
            child: Transform.translate(
              offset: Offset(shakeX, shakeY),
              child: Container(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.center,
                    radius: 1.2,
                    colors: [
                      Color(0xFF0A192F),
                      Color(0xFF050A15),
                      Color(0xFF000000),
                    ],
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (impactT > 0 && impactT < 1)
                      Positioned.fill(
                        child: Container(
                          color: Colors.white.withOpacity((1 - impactT) * 0.5),
                        ),
                      ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _CrackPainter(
                          progress: crackT,
                          impactProgress: impactT,
                        ),
                      ),
                    ),
                    Center(
                      child: Transform.translate(
                        offset: Offset(
                          0,
                          -500 * (1 - fallT) + (impactT * 8),
                        ),
                        child: Transform.rotate(
                          angle: fallT * math.pi * 6,
                          child: Transform.scale(
                            scale: 1.0 + (1 - fallT) * 1.2 - impactT * 0.15,
                            child: Image.asset(
                              'assets/logo.png',
                              width: 200,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CrackPainter extends CustomPainter {
  final double progress;
  final double impactProgress;

  _CrackPainter({required this.progress, required this.impactProgress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = math.max(size.width, size.height) * 0.75;

    final random = math.Random(42);
    final crackCount = 14;

    for (int layer = 0; layer < 2; layer++) {
      final paint = Paint()
        ..color = (layer == 0 ? Colors.white : const Color(0xFF00B4D8))
            .withOpacity((layer == 0 ? 0.85 : 0.5) * (1 - impactProgress * 0.3))
        ..style = PaintingStyle.stroke
        ..strokeWidth = layer == 0 ? 2.0 : 1.0
        ..strokeCap = StrokeCap.round;

      if (layer == 1) {
        paint.maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      }

      for (int i = 0; i < crackCount; i++) {
        final angle = (i / crackCount) * 2 * math.pi + (layer * 0.3);
        final targetRadius = maxRadius * (0.6 + random.nextDouble() * 0.4) * progress;

        final path = Path()..moveTo(center.dx, center.dy);

        double currentX = center.dx;
        double currentY = center.dy;
        final segments = 5;
        for (int s = 1; s <= segments; s++) {
          final segProgress = s / segments;
          final segRadius = targetRadius * segProgress;
          final jitter = (random.nextDouble() - 0.5) * 22 * (1 - segProgress * 0.5);
          final nextAngle = angle + (random.nextDouble() - 0.5) * 0.35;
          currentX = center.dx + math.cos(nextAngle) * segRadius + jitter;
          currentY = center.dy + math.sin(nextAngle) * segRadius + jitter;
          path.lineTo(currentX, currentY);
        }

        canvas.drawPath(path, paint);
      }
    }

    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withOpacity(0.5 * progress * (1 - impactProgress)),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: 80 * progress));
    canvas.drawCircle(center, 80 * progress, glowPaint);
  }

  @override
  bool shouldRepaint(_CrackPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.impactProgress != impactProgress;
}

class LanguageSelectionScreen extends StatefulWidget {
  const LanguageSelectionScreen({super.key});

  @override
  State<LanguageSelectionScreen> createState() => _LanguageSelectionScreenState();
}

class _LanguageSelectionScreenState extends State<LanguageSelectionScreen>
    with TickerProviderStateMixin {
  late AnimationController _logoController;
  late AnimationController _listController;

  @override
  void initState() {
    super.initState();
    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..forward();
    _listController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) _listController.forward();
    });
  }

  @override
  void dispose() {
    _logoController.dispose();
    _listController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final languages = [
      {'code': 'en', 'name': 'English', 'flag': '🇬🇧'},
      {'code': 'zh', 'name': '中文', 'flag': '🇨🇳'},
      {'code': 'es', 'name': 'Español', 'flag': '🇪🇸'},
      {'code': 'ar', 'name': 'العربية', 'flag': '🇸🇦'},
      {'code': 'fr', 'name': 'Français', 'flag': '🇫🇷'},
      {'code': 'pt', 'name': 'Português', 'flag': '🇵🇹'},
      {'code': 'ru', 'name': 'Русский', 'flag': '🇷🇺'},
      {'code': 'ja', 'name': '日本語', 'flag': '🇯🇵'},
      {'code': 'de', 'name': 'Deutsch', 'flag': '🇩🇪'},
      {'code': 'tr', 'name': 'Türkçe', 'flag': '🇹🇷'},
      {'code': 'ko', 'name': '한국어', 'flag': '🇰🇷'},
    ];

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF050A15), Color(0xFF0A192F), Color(0xFF112240)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 40),
              FadeTransition(
                opacity: CurvedAnimation(parent: _logoController, curve: Curves.easeOut),
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.7, end: 1.0).animate(
                    CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
                  ),
                  child: Image.asset(
                    'assets/logo.png',
                    height: 90,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FadeTransition(
                opacity: _logoController,
                child: Text(
                  AppTranslations.translate('selectLanguage', appState.locale.languageCode),
                  style: const TextStyle(color: Color(0xFF90E0EF), letterSpacing: 2),
                ),
              ),
              const SizedBox(height: 24),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  itemCount: languages.length,
                  itemBuilder: (context, index) {
                    final lang = languages[index];
                    final start = (index * 0.05).clamp(0.0, 0.7);
                    final end = (start + 0.35).clamp(0.0, 1.0);
                    final fade = CurvedAnimation(
                      parent: _listController,
                      curve: Interval(start, end, curve: Curves.easeOut),
                    );
                    final slide = Tween<Offset>(
                      begin: const Offset(0.15, 0),
                      end: Offset.zero,
                    ).animate(fade);
                    final selected = appState.locale.languageCode == lang['code'];
                    return FadeTransition(
                      opacity: fade,
                      child: SlideTransition(
                        position: slide,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(18),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () {
                                appState.setLocale(Locale(lang['code']!));
                                appState.setLanguageSelected(true);
                                Navigator.pushReplacementNamed(context, '/menu');
                              },
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: selected
                                        ? [
                                            const Color(0xFF0077B6).withOpacity(0.35),
                                            const Color(0xFF00B4D8).withOpacity(0.2),
                                          ]
                                        : [
                                            Colors.white.withOpacity(0.05),
                                            Colors.white.withOpacity(0.01),
                                          ],
                                  ),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: selected
                                        ? const Color(0xFF00B4D8).withOpacity(0.6)
                                        : Colors.white.withOpacity(0.1),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Text(lang['flag']!, style: const TextStyle(fontSize: 26)),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Text(
                                        lang['name']!,
                                        style: const TextStyle(
                                          fontSize: 17,
                                          color: Colors.white,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      Icons.arrow_forward_ios,
                                      size: 16,
                                      color: Colors.white.withOpacity(0.4),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MainMenuScreen extends StatefulWidget {
  const MainMenuScreen({super.key});

  @override
  State<MainMenuScreen> createState() => _MainMenuScreenState();
}

class _MainMenuScreenState extends State<MainMenuScreen>
    with TickerProviderStateMixin {
  late AnimationController _logoController;
  late AnimationController _cardsController;
  late Animation<double> _logoFade;
  late Animation<double> _logoScale;

  final List<Animation<double>> _cardFades = [];
  final List<Animation<Offset>> _cardSlides = [];

  @override
  void initState() {
    super.initState();

    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _logoFade = CurvedAnimation(parent: _logoController, curve: Curves.easeOut);
    _logoScale = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
    );
    _logoController.forward();

    _cardsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    for (int i = 0; i < 3; i++) {
      final start = 0.15 + (i * 0.18);
      final end = start + 0.4;
      _cardFades.add(
        CurvedAnimation(
          parent: _cardsController,
          curve: Interval(start.clamp(0, 1), end.clamp(0, 1), curve: Curves.easeOut),
        ),
      );
      _cardSlides.add(
        Tween<Offset>(begin: const Offset(0, 0.3), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _cardsController,
            curve: Interval(start.clamp(0, 1), end.clamp(0, 1), curve: Curves.easeOutCubic),
          ),
        ),
      );
    }

    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _cardsController.forward();
    });
  }

  @override
  void dispose() {
    _logoController.dispose();
    _cardsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final lang = appState.locale.languageCode;
    final isTr = lang == 'tr';

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF050A15),
              Color(0xFF0A192F),
              Color(0xFF112240),
            ],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Positioned(
                top: 12,
                right: 12,
                child: IconButton(
                  icon: const Icon(Icons.language, color: Colors.white70),
                  tooltip: isTr ? 'Dili değiştir' : 'Change language',
                  onPressed: () => _showLanguageSheet(context, appState),
                ),
              ),
              Column(
                children: [
                  const SizedBox(height: 50),
                  FadeTransition(
                    opacity: _logoFade,
                    child: ScaleTransition(
                      scale: _logoScale,
                      child: Column(
                        children: [
                          Image.asset(
                            'assets/logo.png',
                            height: 80,
                            fit: BoxFit.contain,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isTr ? 'Yapay Zeka Ekosistemi' : 'AI Ecosystem',
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF90E0EF),
                              letterSpacing: 2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 50),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      child: Column(
                        children: [
                          _buildAnimatedCard(
                            index: 0,
                            icon: Icons.smart_toy,
                            title: 'CIMO Agent',
                            subtitle: isTr ? 'Bilgisayarını kontrol eder' : 'Controls your computer',
                            color: const Color(0xFF00B4D8),
                            enabled: true,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const HomeShell()),
                              );
                            },
                          ),
                          const SizedBox(height: 16),
                          _buildAnimatedCard(
                            index: 1,
                            icon: Icons.chat_bubble_outline,
                            title: 'CIMO Chatbot',
                            subtitle: isTr ? 'Seninle sohbet eder' : 'Chats with you',
                            color: const Color(0xFF0077B6),
                            enabled: false,
                            onTap: () => _showComingSoon(context, isTr),
                          ),
                          const SizedBox(height: 16),
                          _buildAnimatedCard(
                            index: 2,
                            icon: Icons.code,
                            title: 'CIMO Code',
                            subtitle: isTr ? 'Kod yazar ve hata ayıklar' : 'Writes and debugs code',
                            color: const Color(0xFF90E0EF),
                            enabled: false,
                            onTap: () => _showComingSoon(context, isTr),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Pre-Alpha 0.0.1',
                      style: TextStyle(fontSize: 12, color: Colors.white24),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAnimatedCard({
    required int index,
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return FadeTransition(
      opacity: _cardFades[index],
      child: SlideTransition(
        position: _cardSlides[index],
        child: _moduleCard(
          icon: icon,
          title: title,
          subtitle: subtitle,
          color: color,
          enabled: enabled,
          onTap: onTap,
        ),
      ),
    );
  }

  Widget _moduleCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: enabled ? 1.0 : 0.55,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  color.withOpacity(0.15),
                  color.withOpacity(0.05),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: color.withOpacity(0.4), width: 1.2),
              boxShadow: enabled
                  ? [
                      BoxShadow(
                        color: color.withOpacity(0.2),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : [],
            ),
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: color.withOpacity(0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Icon(icon, size: 32, color: Colors.white),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 13, color: Colors.white60),
                      ),
                    ],
                  ),
                ),
                Icon(
                  enabled ? Icons.arrow_forward_ios : Icons.lock_outline,
                  size: 18,
                  color: enabled ? Colors.white : Colors.white38,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showComingSoon(BuildContext context, bool isTr) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isTr ? 'Bu modül yakında geliyor!' : 'This module is coming soon!'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showLanguageSheet(BuildContext context, AppState appState) {
    final languages = [
      {'code': 'en', 'name': 'English'},
      {'code': 'zh', 'name': '中文'},
      {'code': 'es', 'name': 'Español'},
      {'code': 'ar', 'name': 'العربية'},
      {'code': 'fr', 'name': 'Français'},
      {'code': 'pt', 'name': 'Português'},
      {'code': 'ru', 'name': 'Русский'},
      {'code': 'ja', 'name': '日本語'},
      {'code': 'de', 'name': 'Deutsch'},
      {'code': 'tr', 'name': 'Türkçe'},
      {'code': 'ko', 'name': '한국어'},
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0A192F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) {
        return SafeArea(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: languages.length,
            itemBuilder: (context, index) {
              final l = languages[index];
              final selected = appState.locale.languageCode == l['code'];
              return ListTile(
                title: Text(
                  l['name']!,
                  style: TextStyle(
                    color: selected ? const Color(0xFF00B4D8) : Colors.white,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                trailing: selected
                    ? const Icon(Icons.check, color: Color(0xFF00B4D8))
                    : null,
                onTap: () {
                  appState.setLocale(Locale(l['code']!));
                  Navigator.pop(context);
                },
              );
            },
          ),
        );
      },
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with TickerProviderStateMixin {
  int _selectedIndex = 0;
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final screens = [
      const ChatScreen(),
      const HistoryScreen(),
      const SettingsScreen(),
    ];

    final items = [
      {
        'icon': Icons.chat_bubble_outline,
        'active': Icons.chat_bubble,
        'label': AppTranslations.translate('chat', appState.locale.languageCode),
        'color': const Color(0xFF00B4D8),
      },
      {
        'icon': Icons.history_outlined,
        'active': Icons.history,
        'label': AppTranslations.translate('history', appState.locale.languageCode),
        'color': const Color(0xFF0077B6),
      },
      {
        'icon': Icons.settings_outlined,
        'active': Icons.settings,
        'label': AppTranslations.translate('settings', appState.locale.languageCode),
        'color': const Color(0xFF90E0EF),
      },
    ];

    return Scaffold(
      extendBody: true,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF050A15),
              Color(0xFF0A192F),
              Color(0xFF112240),
            ],
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 90,
              margin: const EdgeInsets.fromLTRB(12, 12, 0, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withOpacity(0.08),
                    Colors.white.withOpacity(0.02),
                  ],
                ),
                border: Border.all(color: Colors.white.withOpacity(0.1)),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Column(
                    children: [
                      const SizedBox(height: 20),
                      Image.asset(
                        'assets/icon.png',
                        width: 40,
                        height: 40,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(height: 20),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(items.length, (index) {
                            return _buildNavItem(
                              index: index,
                              icon: items[index]['icon'] as IconData,
                              activeIcon: items[index]['active'] as IconData,
                              label: items[index]['label'] as String,
                              color: items[index]['color'] as Color,
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Pre-Alpha',
                        style: TextStyle(
                          fontSize: 9,
                          color: Colors.white.withOpacity(0.3),
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 500),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  final slideAnimation = Tween<Offset>(
                    begin: const Offset(0.05, 0),
                    end: Offset.zero,
                  ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic));
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: slideAnimation,
                      child: child,
                    ),
                  );
                },
                child: KeyedSubtree(
                  key: ValueKey(_selectedIndex),
                  child: screens[_selectedIndex],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required Color color,
  }) {
    final selected = _selectedIndex == index;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (index == _selectedIndex) return;
          setState(() => _selectedIndex = index);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 450),
          curve: Curves.elasticOut,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      color.withOpacity(0.5),
                      color.withOpacity(0.1),
                    ],
                  )
                : null,
            border: selected
                ? Border.all(color: color.withOpacity(0.5), width: 1.5)
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                duration: const Duration(milliseconds: 450),
                curve: Curves.elasticOut,
                scale: selected ? 1.15 : 1.0,
                child: AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, child) {
                    return Container(
                      decoration: selected
                          ? BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: color.withOpacity(0.3 + _pulseController.value * 0.3),
                                  blurRadius: 8 + _pulseController.value * 8,
                                  spreadRadius: 1 + _pulseController.value * 1,
                                ),
                              ],
                            )
                          : null,
                      child: child,
                    );
                  },
                  child: Icon(
                    selected ? activeIcon : icon,
                    color: selected ? Colors.white : Colors.white60,
                    size: 26,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 300),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  color: selected ? Colors.white : Colors.white60,
                  letterSpacing: 0.5,
                ),
                child: Text(label),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ModelService _modelService = ModelService();
  bool _isThinking = false;
  String _thinkingText = 'Düşünüyorum...';

  late AnimationController _sendPulse;
  late AnimationController _bgShift;

  @override
  void initState() {
    super.initState();
    _sendPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
    _bgShift = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
  }

  @override
  void dispose() {
    _sendPulse.dispose();
    _bgShift.dispose();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _getTools() {
    return [
      {
        "type": "function",
        "function": {
          "name": "open_application",
          "description": "Kullanicinin bilgisayarinda bir uygulamayi acar.",
          "parameters": {
            "type": "object",
            "properties": {
              "app_name": {"type": "string", "description": "Acilacak uygulamanin adi (ornek: 'chrome', 'spotify', 'notepad')"}
            },
            "required": ["app_name"]
          }
        }
      },
      {
        "type": "function",
        "function": {
          "name": "create_file",
          "description": "Masaustunde yeni bir metin dosyasi olusturur.",
          "parameters": {
            "type": "object",
            "properties": {
              "filename": {"type": "string", "description": "Olusturulacak dosyanin adi (varsayilan: 'not.txt')"}
            }
          }
        }
      },
      {
        "type": "function",
        "function": {
          "name": "get_system_info",
          "description": "Bilgisayarin CPU, RAM ve disk bilgilerini getirir."
        }
      },
      {
        "type": "function",
        "function": {
          "name": "take_screenshot",
          "description": "Bilgisayar ekraninin goruntusunu alir."
        }
      },
      {
        "type": "function",
        "function": {
          "name": "set_volume",
          "description": "Bilgisayarin ses seviyesini ayarlar veya sessize alir.",
          "parameters": {
            "type": "object",
            "properties": {
              "level": {"type": "string", "description": "Ses seviyesi (0-100) veya 'mute'"}
            },
            "required": ["level"]
          }
        }
      },
      {
        "type": "function",
        "function": {
          "name": "web_search",
          "description": "Belirtilen bir konuyu internette arar.",
          "parameters": {
            "type": "object",
            "properties": {
              "query": {"type": "string", "description": "Aranacak kelime veya cumle"},
              "site": {"type": "string", "description": "Arama yapilacak site: 'google', 'youtube', 'wikipedia', 'github' (varsayilan: 'google')"}
            },
            "required": ["query"]
          }
        }
      },
      {
        "type": "function",
        "function": {
          "name": "get_weather",
          "description": "Belirtilen sehrin hava durumunu getirir.",
          "parameters": {
            "type": "object",
            "properties": {
              "city": {"type": "string", "description": "Sehir adi"}
            },
            "required": ["city"]
          }
        }
      },
      {
        "type": "function",
        "function": {
          "name": "set_reminder",
          "description": "Belirtilen saatte bir hatirlatici kurar.",
          "parameters": {
            "type": "object",
            "properties": {
              "time": {"type": "string", "description": "Saat formati: 'HH:mm'"},
              "date": {"type": "string", "description": "Tarih (varsayilan: 'bugun', 'yarin', 'obur gun')"}
            },
            "required": ["time"]
          }
        }
      },
      {
        "type": "function",
        "function": {
          "name": "play_song",
          "description": "YouTube'da bir sarki acar.",
          "parameters": {
            "type": "object",
            "properties": {
              "song_name": {"type": "string", "description": "Calinacak sarkinin adi"}
            },
            "required": ["song_name"]
          }
        }
      },
      {
        "type": "function",
        "function": {
          "name": "calculate_math",
          "description": "Matematiksel bir islemi hesaplar.",
          "parameters": {
            "type": "object",
            "properties": {
              "expression": {"type": "string", "description": "Matematiksel ifade (ornek: '2+2', 'sqrt(16)', '5*3')"}
            },
            "required": ["expression"]
          }
        }
      }
    ];
  }

  Future<String> _executeTool(String name, Map<String, dynamic> args) async {
    final appState = Provider.of<AppState>(context, listen: false);
    
    if (mounted) {
      setState(() {
        if (name == 'open_application') _thinkingText = 'Uygulama açılıyor...';
        else if (name == 'take_screenshot') _thinkingText = 'Ekran görüntüsü alınıyor...';
        else if (name == 'get_system_info') _thinkingText = 'Sistem bilgileri okunuyor...';
        else if (name == 'web_search') _thinkingText = 'İnternette aranıyor...';
        else if (name == 'set_volume') _thinkingText = 'Ses ayarlanıyor...';
        else _thinkingText = 'İşlem yapılıyor...';
      });
    }

    switch (name) {
      case 'open_application':
        return await _openApp(args['app_name'] as String, appState);
      case 'create_file':
        return await _createFile(args['filename'] as String? ?? 'not.txt');
      case 'get_system_info':
        return await _getSystemInfo(appState);
      case 'take_screenshot':
        return await SystemControlService.takeScreenshot();
      case 'set_volume':
        final level = args['level'] as String;
        if (level == 'mute') {
          return await SystemControlService.muteVolume();
        } else {
          return await SystemControlService.setVolume(level);
        }
      case 'web_search':
        return await _searchWeb(args['query'] as String, args['site'] as String? ?? 'google', appState);
      case 'get_weather':
        return await _getWeather(args['city'] as String, appState);
      case 'set_reminder':
        return await _createRealReminder(args['time'] as String, args['date'] as String?, appState);
      case 'play_song':
        return await _playSong(args['song_name'] as String, appState);
      case 'calculate_math':
        return _calculateMath(args['expression'] as String);
      default:
        return 'Bilinmeyen arac: $name';
    }
  }

  void _sendMessage() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    final appState = Provider.of<AppState>(context, listen: false);
    appState.addMessage(ChatMessage(text: text, isUser: true, timestamp: DateTime.now()));
    _controller.clear();
    
    setState(() {
      _isThinking = true;
      _thinkingText = 'Düşünüyorum...';
    });

    Future.delayed(const Duration(milliseconds: 100), () {
      if (!mounted) return;
      _processUserMessage(text);
    });
  }

  Future<void> _processUserMessage(String userText) async {
    final appState = Provider.of<AppState>(context, listen: false);
    final lang = appState.locale.languageCode;

    try {
      final response = await _modelService.generate(
        userText,
        lang: lang,
        history: appState.messages,
        tools: _getTools(),
        toolExecutor: _executeTool,
      );

      if (!mounted) return;
      appState.addMessage(ChatMessage(
        text: response,
        isUser: false,
        timestamp: DateTime.now(),
        thought: 'Modelden cevap alındı',
      ));
    } catch (e) {
      if (!mounted) return;
      appState.addMessage(ChatMessage(
        text: 'Bir hata oluştu: $e',
        isUser: false,
        timestamp: DateTime.now(),
        thought: 'Hata',
      ));
    } finally {
      if (mounted) setState(() => _isThinking = false);
      _scrollToBottom();
    }
  }

  Future<String> _openApp(String appName, AppState appState) async {
    String cleanName = appName.trim().toLowerCase();
    final Map<String, String> aliasMap = {
      'chrome': 'chrome', 'google chrome': 'chrome', 'krom': 'chrome',
      'whatsapp': 'WhatsApp', 'whatsapp desktop': 'WhatsApp',
      'notepad': 'notepad', 'not defteri': 'notepad',
      'calculator': 'calc', 'hesap makinesi': 'calc', 'calc': 'calc',
      'cmd': 'cmd', 'komut istemi': 'cmd', 'powershell': 'powershell',
      'explorer': 'explorer', 'dosya gezgini': 'explorer',
      'edge': 'msedge', 'microsoft edge': 'msedge',
      'spotify': 'Spotify', 'vscode': 'code', 'vs code': 'code', 'visual studio code': 'code',
      'discord': 'Discord', 'steam': 'Steam', 'telegram': 'Telegram',
    };

    final executable = aliasMap[cleanName] ?? cleanName;
    try {
      final check = await Process.run('powershell', ['-Command', 'Get-Command "$executable" -ErrorAction SilentlyContinue']);
      if (check.exitCode == 0 && check.stdout.toString().trim().isNotEmpty) {
        await Process.run('cmd', ['/c', 'start', '', executable], runInShell: true);
        return '${cleanName[0].toUpperCase()}${cleanName.substring(1)} başarıyla açıldı.';
      }
      await Process.run('cmd', ['/c', 'start', '', executable], runInShell: true);
      return '${cleanName[0].toUpperCase()}${cleanName.substring(1)} açılıyor.';
    } catch (e) {
      return '"$appName" uygulamasını bilgisayarında bulamadım.';
    }
  }

  Future<String> _createFile(String filename) async {
    try {
      final desktopPath = getDesktopPath();
      if (desktopPath.isEmpty) return 'Masaüstü yolu bulunamadı.';
      final file = File('$desktopPath\\$filename');
      await file.writeAsString('');
      return 'Dosya başarıyla oluşturuldu: ${file.path}';
    } catch (e) {
      return 'Dosya oluşturulamadı: $e';
    }
  }

  Future<String> _getSystemInfo(AppState appState) async {
    try {
      final cpuScript = '\$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1\n'
          '\$load = (Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average\n'
          'Write-Output "CPU: \$(\$cpu.Name) (\$load% kullanim)"\n';
      final ramScript = '\$os = Get-CimInstance Win32_OperatingSystem\n'
          '\$totalGB = [math]::Round(\$os.TotalVisibleMemorySize / 1MB, 2)\n'
          '\$freeGB = [math]::Round(\$os.FreePhysicalMemory / 1MB, 2)\n'
          '\$usedGB = [math]::Round(\$totalGB - \$freeGB, 2)\n'
          '\$percent = [math]::Round((\$usedGB / \$totalGB) * 100, 1)\n'
          'Write-Output "RAM: \$usedGB GB / \$totalGB GB kullanimda (\$percent%)"\n';
      final cpuResult = await Process.run('powershell', ['-Command', cpuScript]);
      final ramResult = await Process.run('powershell', ['-Command', ramScript]);
      final buffer = StringBuffer();
      if (cpuResult.stdout.toString().trim().isNotEmpty) buffer.writeln(cpuResult.stdout.toString().trim());
      if (ramResult.stdout.toString().trim().isNotEmpty) buffer.writeln(ramResult.stdout.toString().trim());
      return buffer.toString().trim();
    } catch (e) {
      return 'Sistem bilgisi alınamadı: $e';
    }
  }

  Future<String> _searchWeb(String query, String site, AppState appState) async {
    final encoded = Uri.encodeComponent(query);
    String url;
    String label;
    switch (site.toLowerCase()) {
      case 'youtube':
        url = 'https://www.youtube.com/results?search_query=$encoded';
        label = 'YouTube';
        break;
      case 'wikipedia':
        url = 'https://tr.wikipedia.org/w/index.php?search=$encoded';
        label = 'Vikipedi';
        break;
      case 'github':
        url = 'https://github.com/search?q=$encoded';
        label = 'GitHub';
        break;
      default:
        url = 'https://www.google.com/search?q=$encoded';
        label = 'Google';
        break;
    }
    try {
      await Process.run('cmd', ['/c', 'start', '', url], runInShell: true);
      return '$label\'da "$query" başarıyla aratıldı.';
    } catch (e) {
      return 'Arama açılamadı: $e';
    }
  }

  Future<String> _getWeather(String city, AppState appState) async {
    final cityQuery = city.trim().isEmpty ? 'Istanbul' : city.trim();
    try {
      final response = await http.get(
        Uri.parse('https://wttr.in/$cityQuery?format=3&lang=tr'),
        headers: {'User-Agent': 'curl/7.68.0'},
      );
      if (response.statusCode == 200 && response.body.trim().isNotEmpty) {
        return response.body.trim();
      }
      return 'Hava durumu alınamadı. Şehir adını kontrol et.';
    } catch (e) {
      return 'Hava durumu alınamadı. İnternet bağlantını kontrol et.';
    }
  }

  Future<String> _createRealReminder(String timeStr, String? dateStr, AppState appState) async {
    try {
      final now = DateTime.now();
      final parts = timeStr.split(':');
      final hour = int.tryParse(parts[0]) ?? 0;
      final minute = int.tryParse(parts[1]) ?? 0;
      DateTime target = DateTime(now.year, now.month, now.day, hour, minute);
      if (dateStr == 'yarın') target = target.add(const Duration(days: 1));
      else if (dateStr == 'öbür gün') target = target.add(const Duration(days: 2));
      else if (target.isBefore(now)) target = target.add(const Duration(days: 1));

      final targetIso = '${target.year}-${target.month.toString().padLeft(2, '0')}-${target.day.toString().padLeft(2, '0')}T${target.hour.toString().padLeft(2, '0')}:${target.minute.toString().padLeft(2, '0')}:00';
      final taskName = 'CIMO_Reminder_${now.millisecondsSinceEpoch}';
      final tempDir = Directory.systemTemp.path;
      final scriptPath = '$tempDir\\cimo_reminder_${now.millisecondsSinceEpoch}.ps1';
      final setupPath = '$tempDir\\cimo_setup_${now.millisecondsSinceEpoch}.ps1';

      final scriptContent = 'Add-Type -AssemblyName System.Windows.Forms\n[System.Windows.Forms.MessageBox]::Show("CIMO Hatirlatmasi! Zaman geldi.", "CIMO", "OK", "Information")\n';
      await File(scriptPath).writeAsString(scriptContent);
      final setupContent = '\$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument \'-WindowStyle Hidden -ExecutionPolicy Bypass -File "$scriptPath"\'\n'
          '\$trigger = New-ScheduledTaskTrigger -Once -At "$targetIso"\n'
          'Register-ScheduledTask -TaskName "$taskName" -Action \$action -Trigger \$trigger -Force | Out-Null\n';
      await File(setupPath).writeAsString(setupContent);
      final result = await Process.run('powershell', ['-ExecutionPolicy', 'Bypass', '-File', setupPath]);
      if (result.exitCode == 0) return 'Hatırlatıcı başarıyla kuruldu! ${target.day}/${target.month}/${target.year} ${target.hour}:${target.minute.toString().padLeft(2, '0')}';
      return 'Hatırlatıcı kurulamadı.';
    } catch (e) {
      return 'Hatırlatıcı kurulurken hata: $e';
    }
  }

  Future<String> _playSong(String songName, AppState appState) async {
    try {
      final encoded = Uri.encodeComponent(songName);
      final url = 'https://www.youtube.com/results?search_query=$encoded';
      await Process.run('cmd', ['/c', 'start', '', url], runInShell: true);
      return '"$songName" için YouTube açıldı.';
    } catch (e) {
      return 'Şarkı açılamadı: $e';
    }
  }

  String _calculateMath(String expression) {
    try {
      String expr = expression.replaceAll(' ', '').toLowerCase();
      if (expr.startsWith('sqrt(') && expr.endsWith(')')) {
        final n = double.tryParse(expr.substring(5, expr.length - 1)) ?? 0;
        final result = math.sqrt(n);
        return '√$n = ${result == result.toInt() ? result.toInt() : result.toStringAsFixed(4)}';
      }
      final match = RegExp(r'^(\d+(?:[.,]\d+)?)([+\-*/^x])(\d+(?:[.,]\d+)?)$').firstMatch(expr);
      if (match != null) {
        final a = double.tryParse(match.group(1)!.replaceAll(',', '.')) ?? 0;
        final op = match.group(2)!;
        final b = double.tryParse(match.group(3)!.replaceAll(',', '.')) ?? 0;
        double result = 0;
        String opSign = op;
        if (op == '+') result = a + b;
        else if (op == '-') result = a - b;
        else if (op == '*' || op == 'x') { result = a * b; opSign = '×'; }
        else if (op == '/') {
          if (b == 0) return 'Sıfıra bölme tanımsızdır.';
          result = a / b; opSign = '÷';
        } else if (op == '^') result = math.pow(a, b).toDouble();
        final formatted = result == result.toInt() ? result.toInt().toString() : result.toStringAsFixed(4);
        return '$a $opSign $b = $formatted';
      }
      return 'İşlemi anlayamadım.';
    } catch (e) {
      return 'Hesaplama hatası: $e';
    }
  }

  String getDesktopPath() {
    final userProfile = Platform.environment['USERPROFILE'];
    if (userProfile == null) return '';
    final candidates = [
      '$userProfile\\OneDrive\\Masaüstü', '$userProfile\\OneDrive\\Desktop',
      '$userProfile\\Masaüstü', '$userProfile\\Desktop',
    ];
    for (final path in candidates) {
      if (Directory(path).existsSync()) return path;
    }
    return '';
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final messages = appState.messages;
    final lang = appState.locale.languageCode;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: ClipRRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.white.withOpacity(0.05), Colors.white.withOpacity(0.01)],
                ),
              ),
            ),
          ),
        ),
        title: Row(
          children: [
            Image.asset('assets/icon.png', width: 28, height: 28),
            const SizedBox(width: 10),
            const Text('CIMO', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 3, color: Colors.white)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_comment_outlined, color: Colors.white70),
            tooltip: lang == 'tr' ? 'Yeni Sohbet (Hafızayı Temizle)' : 'New Chat (Clear Memory)',
            onPressed: () {
              appState.clearMessages();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(lang == 'tr' ? 'Hafıza temizlendi, yeni sohbet başladı.' : 'Memory cleared.'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: _bgShift,
        builder: (context, _) {
          final t = _bgShift.value;
          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-1 + t * 0.5, -1),
                end: Alignment(1, 1 - t * 0.5),
                colors: const [Color(0xFF050A15), Color(0xFF0A192F), Color(0xFF112240)],
              ),
            ),
            child: Row(
              children: [
                const SizedBox(width: 100),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: messages.isEmpty
                            ? _buildEmptyState(lang)
                            : ListView.builder(
                                controller: _scrollController,
                                padding: const EdgeInsets.fromLTRB(12, 100, 12, 16),
                                itemCount: messages.length + (_isThinking ? 1 : 0),
                                itemBuilder: (context, index) {
                                  if (_isThinking && index == messages.length) {
                                    return _TypingIndicator(text: _thinkingText);
                                  }
                                  final msg = messages[index];
                                  return _AnimatedBubble(
                                    key: ValueKey('${msg.timestamp.millisecondsSinceEpoch}-$index'),
                                    msg: msg,
                                    showThought: appState.showThoughts,
                                  );
                                },
                              ),
                      ),
                      _buildInputBar(lang),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState(String lang) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset('assets/icon.png', width: 100, height: 100, fit: BoxFit.contain),
          const SizedBox(height: 16),
          Text(
            AppTranslations.translate('noMessages', lang),
            style: const TextStyle(color: Colors.white54, fontSize: 15),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar(String lang) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(colors: [Colors.white.withOpacity(0.08), Colors.white.withOpacity(0.03)]),
        border: Border.all(color: Colors.white.withOpacity(0.15)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: AppTranslations.translate('typeMessage', lang),
                      hintStyle: const TextStyle(color: Colors.white38),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 4),
                AnimatedBuilder(
                  animation: _sendPulse,
                  builder: (context, child) {
                    final glow = 12 + (_sendPulse.value * 14);
                    return Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: const Color(0xFF00B4D8).withOpacity(0.4), blurRadius: glow, spreadRadius: 1),
                        ],
                      ),
                      child: child,
                    );
                  },
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: _sendMessage,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(colors: [Color(0xFF0077B6), Color(0xFF00B4D8)]),
                        ),
                        child: const Icon(Icons.send_rounded, color: Colors.white, size: 22),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AnimatedBubble extends StatefulWidget {
  final ChatMessage msg;
  final bool showThought;
  const _AnimatedBubble({super.key, required this.msg, required this.showThought});

  @override
  State<_AnimatedBubble> createState() => _AnimatedBubbleState();
}

class _AnimatedBubbleState extends State<_AnimatedBubble>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _slide;
  late Animation<double> _scale;
  late Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );
    _slide = Tween<Offset>(
      begin: Offset(widget.msg.isUser ? 0.4 : -0.4, 0.15),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _scale = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.elasticOut),
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.msg;
    final isUser = msg.isUser;

    return SlideTransition(
      position: _slide,
      child: FadeTransition(
        opacity: _fade,
        child: ScaleTransition(
          scale: _scale,
          alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 6),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.78,
                ),
                decoration: BoxDecoration(
                  gradient: isUser
                      ? const LinearGradient(
                          colors: [Color(0xFF0077B6), Color(0xFF00B4D8)],
                        )
                      : LinearGradient(
                          colors: [
                            const Color(0xFF112240).withOpacity(0.9),
                            const Color(0xFF0A192F).withOpacity(0.9),
                          ],
                        ),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(22),
                    topRight: const Radius.circular(22),
                    bottomLeft: Radius.circular(isUser ? 22 : 4),
                    bottomRight: Radius.circular(isUser ? 4 : 22),
                  ),
                  border: Border.all(
                    color: isUser
                        ? const Color(0xFF00B4D8).withOpacity(0.5)
                        : Colors.white.withOpacity(0.1),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (isUser ? const Color(0xFF0077B6) : Colors.black)
                          .withOpacity(0.3),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  msg.text,
                  style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.4),
                ),
              ),
              if (msg.thought != null && widget.showThought)
                Padding(
                  padding: const EdgeInsets.only(left: 10, right: 10, bottom: 4),
                  child: Text(
                    msg.thought!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                      color: Colors.white38,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypingIndicator extends StatefulWidget {
  final String text;
  const _TypingIndicator({this.text = 'Düşünüyorum...'});

  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with TickerProviderStateMixin {
  final List<AnimationController> _dots = [];

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < 3; i++) {
      final c = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 600),
      );
      _dots.add(c);
      Future.delayed(Duration(milliseconds: i * 180), () {
        if (mounted) c.repeat(reverse: true);
      });
    }
  }

  @override
  void dispose() {
    for (final c in _dots) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF112240).withOpacity(0.9),
              const Color(0xFF0A192F).withOpacity(0.9),
            ],
          ),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(22),
            topRight: Radius.circular(22),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(22),
          ),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.text,
              style: const TextStyle(color: Colors.white70, fontSize: 13, fontStyle: FontStyle.italic),
            ),
            const SizedBox(width: 8),
            ...List.generate(3, (i) {
              return AnimatedBuilder(
                animation: _dots[i],
                builder: (context, _) {
                  final offset = -4 * _dots[i].value;
                  return Transform.translate(
                    offset: Offset(0, offset),
                    child: Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color.lerp(
                          const Color(0xFF0077B6),
                          const Color(0xFF00B4D8),
                          _dots[i].value,
                        ),
                      ),
                    ),
                  );
                },
              );
            }),
          ],
        ),
      ),
    );
  }
}

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final messages = appState.messages;
    final lang = appState.locale.languageCode;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(AppTranslations.translate('history', lang)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep, color: Colors.white70),
            onPressed: () {
              appState.clearMessages();
            },
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF050A15), Color(0xFF0A192F), Color(0xFF112240)],
          ),
        ),
        child: SafeArea(
          child: messages.isEmpty
              ? Center(
                  child: Text(
                    AppTranslations.translate('noMessages', lang),
                    style: const TextStyle(color: Colors.white54, fontSize: 15),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(top: 80, left: 16, right: 16, bottom: 16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final msg = messages[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF112240).withOpacity(0.5),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white.withOpacity(0.1)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            msg.isUser ? Icons.person : Icons.smart_toy,
                            color: msg.isUser ? const Color(0xFF00B4D8) : const Color(0xFF90E0EF),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  msg.text,
                                  style: const TextStyle(color: Colors.white, fontSize: 15),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  DateFormat('yyyy-MM-dd HH:mm').format(msg.timestamp),
                                  style: const TextStyle(color: Colors.white38, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _apiKeyController = TextEditingController();
  bool _isAdvancedExpanded = false;

  @override
  void initState() {
    super.initState();
    _loadCustomKey();
  }

  Future<void> _loadCustomKey() async {
    final prefs = await SharedPreferences.getInstance();
    final key = prefs.getString('custom_api_key');
    if (key != null && key.isNotEmpty) {
      setState(() {
        _apiKeyController.text = key;
      });
    }
  }

  Future<void> _saveCustomKey() async {
    final prefs = await SharedPreferences.getInstance();
    if (_apiKeyController.text.trim().isEmpty) {
      await prefs.remove('custom_api_key');
    } else {
      await prefs.setString('custom_api_key', _apiKeyController.text.trim());
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('API anahtari kaydedildi.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showHowToGetKeyDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF0A192F),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            'Groq API Anahtari Nasil Alinir?',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildStep('1', 'console.groq.com adresine git.'),
                _buildStep('2', 'Ucretsiz bir hesap olustur ve giris yap.'),
                _buildStep('3', 'Sol menuden "API Keys" sekmesine tikla.'),
                _buildStep('4', '"Create API Key" butonuna bas.'),
                _buildStep('5', 'Olusan "gsk_..." ile baslayan anahtari kopyala.'),
                _buildStep('6', 'Geri don ve buraya yapistirip Kaydet\'e bas.'),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00B4D8).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF00B4D8).withOpacity(0.3)),
                  ),
                  child: const Text(
                    'Not: Groq ucretsiz plan sunar. Kotaniz doldugunda yeni bir hesap acabilir veya bekleyebilirsiniz.',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final url = Uri.parse('https://console.groq.com/keys');
                try {
                  await launchUrl(url, mode: LaunchMode.externalApplication);
                } catch (_) {
                  if (context.mounted) {
                    Clipboard.setData(const ClipboardData(text: 'https://console.groq.com/keys'));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Link kopyalandi, tarayicidan acabilirsiniz.')),
                    );
                  }
                }
              },
              child: const Text('Groq Sitesini Ac', style: TextStyle(color: Color(0xFF00B4D8))),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Anladim', style: TextStyle(color: Colors.white70)),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStep(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFF00B4D8),
            ),
            child: Text(
              number,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.4)),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final lang = appState.locale.languageCode;
    final isTr = lang == 'tr';

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(AppTranslations.translate('settings', lang)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF050A15), Color(0xFF0A192F), Color(0xFF112240)],
          ),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildGlassCard(
                title: isTr ? 'Görünüm' : 'Appearance',
                icon: Icons.palette,
                color: const Color(0xFF00B4D8),
                child: Column(
                  children: [
                    SwitchListTile(
                      title: Text(AppTranslations.translate('darkTheme', lang)),
                      activeColor: const Color(0xFF00B4D8),
                      value: appState.themeMode == ThemeMode.dark,
                      onChanged: (value) =>
                          appState.setThemeMode(value ? ThemeMode.dark : ThemeMode.light),
                    ),
                    SwitchListTile(
                      title: Text(AppTranslations.translate('showThoughts', lang)),
                      activeColor: const Color(0xFF00B4D8),
                      value: appState.showThoughts,
                      onChanged: (value) => appState.setShowThoughts(value),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _buildGlassCard(
                title: isTr ? 'Dil' : 'Language',
                icon: Icons.language,
                color: const Color(0xFF0077B6),
                child: ListTile(
                  title: Text(AppTranslations.translate('language', lang)),
                  trailing: DropdownButton<Locale>(
                    dropdownColor: const Color(0xFF0A192F),
                    value: appState.locale,
                    onChanged: (locale) {
                      if (locale != null) appState.setLocale(locale);
                    },
                    items: const [
                      DropdownMenuItem(value: Locale('tr'), child: Text('🇹🇷 Türkçe')),
                      DropdownMenuItem(value: Locale('en'), child: Text('🇬🇧 English')),
                      DropdownMenuItem(value: Locale('de'), child: Text('🇩🇪 Deutsch')),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _buildGlassCard(
                title: isTr ? 'Gelişmiş Ayarlar' : 'Advanced Settings',
                icon: Icons.settings_suggest,
                color: const Color(0xFF90E0EF),
                child: Column(
                  children: [
                    ListTile(
                      title: Text(
                        isTr ? 'Kendi API Anahtarını Kullan' : 'Use Your Own API Key',
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                      ),
                      trailing: Icon(
                        _isAdvancedExpanded ? Icons.expand_less : Icons.expand_more,
                        color: Colors.white70,
                      ),
                      onTap: () {
                        setState(() {
                          _isAdvancedExpanded = !_isAdvancedExpanded;
                        });
                      },
                    ),
                    if (_isAdvancedExpanded) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: TextField(
                          controller: _apiKeyController,
                          obscureText: true,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            hintText: 'gsk_...',
                            hintStyle: const TextStyle(color: Colors.white30),
                            filled: true,
                            fillColor: Colors.white.withOpacity(0.05),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton.icon(
                            onPressed: _showHowToGetKeyDialog,
                            icon: const Icon(Icons.help_outline, size: 16, color: Colors.white54),
                            label: Text(
                              isTr ? 'Nasıl Alırım?' : 'How to get?',
                              style: const TextStyle(color: Colors.white54, fontSize: 12),
                            ),
                          ),
                          TextButton(
                            onPressed: _saveCustomKey,
                            child: Text(
                              isTr ? 'Kaydet' : 'Save',
                              style: const TextStyle(color: Color(0xFF00B4D8)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGlassCard({
    required String title,
    required IconData icon,
    required Color color,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white.withOpacity(0.08), Colors.white.withOpacity(0.03)],
        ),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: color, size: 24),
                    const SizedBox(width: 10),
                    Text(
                      title,
                      style: TextStyle(
                        color: color,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const Divider(color: Colors.white12, height: 24),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ModelService {
  static const String _defaultApiKey = String.fromEnvironment('GROQ_API_KEY', defaultValue: '');
  static const String _apiUrl = 'https://api.groq.com/openai/v1/chat/completions';
  static const String _modelName = 'openai/gpt-oss-120b';

  Future<String> _getApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    final customKey = prefs.getString('custom_api_key');
    if (customKey != null && customKey.isNotEmpty) {
      return customKey;
    }
    return _defaultApiKey;
  }

  Future<bool> isServerReady() async {
    final key = await _getApiKey();
    return key != 'BURAYA_GROQ_API_ANAHTARINI_YAPISTIR' && key.isNotEmpty;
  }

  String _buildSystemPrompt(String lang) {
    if (lang == 'tr') {
      return 'Senin adin CIMO. Turkce konusan, samimi ve zeki bir yapay zeka asistanisin. '
          'Kullanicinin mesajini asla tekrar etme. Kisa, oz ve dogal cevap ver. '
          'Bilmedigin seylerde uydurma. '
          'Kullanicinin bilgisayarinda islem yapmasini isterse, sana verilen araclari kullanmaktan cekinme. '
          'Bir araci kullandiktan sonra, sonucu kullaniciya dogal bir dille acikla.';
    }
    return 'Your name is CIMO. You are a helpful, smart and friendly AI assistant on the user computer. '
        'Never repeat the user message. Be short, concise and natural. Do not make things up. '
        'If the user asks you to perform an action on their computer, use the provided tools. '
        'After using a tool, explain the result to the user in a natural way.';
  }

  String _applyTurkishFixes(String text) {
    return text
        .replaceAll('yapay sinir', 'yapay zeka')
        .replaceAll('Yapay sinir', 'Yapay zeka')
        .replaceAll('Yapay Zafer', 'Yapay Zeka')
        .replaceAll('bisagim', 'olabilirim');
  }

  Future<String> generate(
    String prompt, {
    String lang = 'en',
    List<ChatMessage>? history,
    List<Map<String, dynamic>>? tools,
    Future<String> Function(String name, Map<String, dynamic> args)? toolExecutor,
  }) async {
    final apiKey = await _getApiKey();
    if (apiKey == 'BURAYA_GROQ_API_ANAHTARINI_YAPISTIR' || apiKey.isEmpty) {
      return 'API anahtari tanimlanmamis. Lutfen Ayarlar > Gelismis kismindan bir anahtar girin.';
    }

    try {
      List<Map<String, dynamic>> messages = [
        {'role': 'system', 'content': _buildSystemPrompt(lang)},
      ];

      if (history != null && history.isNotEmpty) {
        final recentHistory = history.length > 10 ? history.sublist(history.length - 10) : history;
        for (var msg in recentHistory) {
          messages.add({
            'role': msg.isUser ? 'user' : 'assistant',
            'content': msg.text
          });
        }
      }

      if (prompt.isNotEmpty) {
        messages.add({'role': 'user', 'content': prompt});
      }

      int loopCount = 0;
      while (loopCount < 3) {
        loopCount++;
        
        Map<String, dynamic> requestBody = {
          'model': _modelName,
          'messages': messages,
          'temperature': 0.6,
          'max_tokens': 1024,
          'stream': false,
        };

        if (tools != null && tools.isNotEmpty) {
          requestBody['tools'] = tools;
          requestBody['tool_choice'] = 'auto';
        }

        final response = await http.post(
          Uri.parse(_apiUrl),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: json.encode(requestBody),
        ).timeout(const Duration(seconds: 60));

        if (response.statusCode == 200) {
          final data = json.decode(utf8.decode(response.bodyBytes));
          final message = data['choices'][0]['message'] as Map<String, dynamic>;
          final toolCalls = message['tool_calls'] as List<dynamic>?;

          if (toolCalls != null && toolCalls.isNotEmpty && toolExecutor != null) {
            messages.add(message);

            for (var toolCall in toolCalls) {
              final function = toolCall['function'] as Map<String, dynamic>;
              final name = function['name'] as String;
              final args = json.decode(function['arguments'] as String) as Map<String, dynamic>;

              String result;
              try {
                result = await toolExecutor(name, args);
              } catch (e) {
                result = 'Araç çalıştırılırken hata oluştu: $e';
              }

              messages.add({
                'role': 'tool',
                'tool_call_id': toolCall['id'],
                'content': result,
              });
            }
          } else {
            final content = message['content'] as String? ?? '';
            return _applyTurkishFixes(content.trim());
          }
        } else {
          final errorData = json.decode(utf8.decode(response.bodyBytes));
          return 'API Hatasi (${response.statusCode}): ${errorData['error']?['message'] ?? 'Bilinmeyen hata'}';
        }
      }
      return 'Çok fazla işlem denemesi yapıldı, lütfen tekrar deneyin.';
    } catch (e) {
      return 'Baglanti hatasi: Internetini kontrol et. ($e)';
    }
  }

  void dispose() {}
}

class SystemControlService {
  static Future<String> takeScreenshot() async {
    try {
      final tempDir = Directory.systemTemp.path;
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final filePath = '$tempDir\\cimo_ss_$timestamp.png';

      final script = '''
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        \$screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        \$bitmap = New-Object System.Drawing.Bitmap \$screen.Width, \$screen.Height
        \$graphics = [System.Drawing.Graphics]::FromImage(\$bitmap)
        \$graphics.CopyFromScreen(\$screen.Location, [System.Drawing.Point]::Empty, \$screen.Size)
        \$bitmap.Save("$filePath", [System.Drawing.Imaging.ImageFormat]::Png)
        \$graphics.Dispose()
        \$bitmap.Dispose()
      ''';

      await Process.run('powershell', ['-Command', script]);
      return 'Ekran görüntüsü alındı ve kaydedildi: $filePath';
    } catch (e) {
      return 'Ekran görüntüsü alınamadı: $e';
    }
  }

  static Future<String> setVolume(String levelStr) async {
    try {
      int level = int.tryParse(levelStr.replaceAll(RegExp(r'[^0-9]'), '')) ?? 50;
      level = level.clamp(0, 100);
      final steps = (level / 2).round();
      
      final script = '''
        \$obj = New-Object -ComObject WScript.Shell
        1..50 | ForEach-Object { \$obj.SendKeys([char]174) }
        1..$steps | ForEach-Object { \$obj.SendKeys([char]175) }
      ''';
      
      await Process.run('powershell', ['-Command', script]);
      return 'Ses seviyesi %$level olarak ayarlandı.';
    } catch (e) {
      return 'Ses ayarlanamadı: $e';
    }
  }

  static Future<String> muteVolume() async {
    try {
      final script = '\$obj = New-Object -ComObject WScript.Shell; \$obj.SendKeys([char]173)';
      await Process.run('powershell', ['-Command', script]);
      return 'Ses kapatıldı/açıldı.';
    } catch (e) {
      return 'Ses değiştirilemedi: $e';
    }
  }
}