import 'package:flutter/material.dart';
import 'screens/ai_screen.dart';
import 'screens/challenge_screen.dart';
import 'screens/grow_screen.dart';
import 'screens/home_screen.dart';
import 'screens/prayer_moment_screen.dart';
import 'screens/read_screen.dart';
import 'services/api_service.dart';
import 'services/prayer_notification_service.dart';
import 'theme/app_theme.dart';
import 'widgets/verityra_loading.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiService();
  try {
    await api.init();
  } catch (_) {}
  runApp(VerityraBibleApp(api: api));
}

class VerityraBibleApp extends StatefulWidget {
  final ApiService api;
  final bool showSplash;

  const VerityraBibleApp({super.key, required this.api, this.showSplash = true});

  @override
  State<VerityraBibleApp> createState() => _VerityraBibleAppState();
}

class _VerityraBibleAppState extends State<VerityraBibleApp> {
  ThemeMode _themeMode = ThemeMode.light;
  late bool _showingSplash = widget.showSplash;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Verityra Bible',
      debugShowCheckedModeBanner: false,
      theme: VerityraTheme.lightTheme,
      darkTheme: VerityraTheme.darkTheme,
      themeMode: _themeMode,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        child: _showingSplash
            ? VerityraSplashScreen(
                onFinished: () {
                  if (mounted) setState(() => _showingSplash = false);
                },
              )
            : MainShell(
                api: widget.api,
                isDark: _themeMode == ThemeMode.dark,
                onToggleTheme: () {
                  setState(() {
                    _themeMode = _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
                  });
                },
              ),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  final ApiService api;
  final bool isDark;
  final VoidCallback onToggleTheme;

  const MainShell({
    super.key,
    required this.api,
    required this.isDark,
    required this.onToggleTheme,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tabIndex = 0;
  String _activeVersion = 'kjvpce';
  int _bookNumber = 43; // John
  int _chapter = 3;

  @override
  void initState() {
    super.initState();
    PrayerNotificationService.instance.onPrayerNotificationTap = _openPrayerMoment;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (widget.api.isAuthenticated) {
        await widget.api.refreshMe();
        if (mounted) setState(() {});
      }
      await PrayerNotificationService.instance.init();
      final pending = PrayerNotificationService.instance.pendingSlot;
      if (pending != null) {
        PrayerNotificationService.instance.pendingSlot = null;
        _openPrayerMoment(pending);
      }
    });
  }

  void _openPrayerMoment(String slot) {
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PrayerMomentScreen(
          api: widget.api,
          slot: slot,
          activeVersion: _activeVersion,
          onOpenChapter: _openChapter,
          onCompleted: () => setState(() {}),
        ),
      ),
    );
  }

  void _openChapter(int bookNumber, int chapter) {
    setState(() {
      _bookNumber = bookNumber;
      _chapter = chapter;
      _tabIndex = 1;
    });
  }

  Future<void> _onTabSelected(int index) async {
    setState(() => _tabIndex = index);
    if (index == 0 && widget.api.isAuthenticated) {
      await widget.api.refreshMe();
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(
        api: widget.api,
        activeVersion: _activeVersion,
        onNavigateTab: (i) => setState(() => _tabIndex = i),
        onOpenChapter: _openChapter,
      ),
      ReadScreen(
        api: widget.api,
        activeVersion: _activeVersion,
        bookNumber: _bookNumber,
        chapter: _chapter,
        onVersionChanged: (v) => setState(() => _activeVersion = v),
        onLocationChanged: (b, c) => setState(() {
          _bookNumber = b;
          _chapter = c;
        }),
      ),
      AiScreen(
        api: widget.api,
        activeVersion: _activeVersion,
        onOpenChapter: _openChapter,
      ),
      ChallengeScreen(
        api: widget.api,
        onPointsEarned: () => setState(() {}),
      ),
      GrowScreen(
        api: widget.api,
        onAuthChanged: () => setState(() {}),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset('assets/images/verityra_logo.png', width: 32, height: 32),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('VERITYRA BIBLE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, letterSpacing: 1)),
                Text('Read. Discover. Understand. Grow.', style: TextStyle(fontSize: 11, color: VerityraTheme.gold)),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              PrayerNotificationService.instance.enabled
                  ? Icons.notifications_active_outlined
                  : Icons.notifications_off_outlined,
            ),
            tooltip: PrayerNotificationService.instance.enabled
                ? 'Notifications ON (tap to turn off)'
                : 'Notifications OFF (tap to turn on)',
            onPressed: () async {
              final next = !PrayerNotificationService.instance.enabled;
              await PrayerNotificationService.instance.setEnabled(next);
              if (!context.mounted) return;
              setState(() {});
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    next
                        ? 'App notifications turned ON (7:00 AM, 12:00 PM, 8:00 PM)'
                        : 'App notifications turned OFF',
                  ),
                ),
              );
            },
          ),
          IconButton(
            icon: Icon(widget.isDark ? Icons.light_mode : Icons.dark_mode),
            onPressed: widget.onToggleTheme,
            tooltip: 'Toggle theme',
          ),
        ],
      ),
      body: screens[_tabIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: _onTabSelected,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Read'),
          NavigationDestination(icon: Icon(Icons.psychology_outlined), selectedIcon: Icon(Icons.psychology), label: 'Ask AI'),
          NavigationDestination(icon: Icon(Icons.emoji_events_outlined), selectedIcon: Icon(Icons.emoji_events), label: 'Challenge'),
          NavigationDestination(icon: Icon(Icons.favorite_outline), selectedIcon: Icon(Icons.favorite), label: 'Grow'),
        ],
      ),
    );
  }
}
