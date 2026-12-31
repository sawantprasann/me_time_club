import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/api_service.dart';
import 'theme/tokens.dart';
import 'icons/app_icons.dart';
import 'models/user_profile.dart';
import 'widgets/app_logo.dart';
import 'widgets/beta_widgets.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/reset_password_screen.dart';
import 'screens/onboarding/onboarding_screen.dart';
import 'screens/tabs/home_tab.dart';
import 'screens/tabs/calendar_tab.dart';
import 'screens/tabs/memories_tab.dart';
import 'screens/tabs/journal_tab.dart';
import 'screens/tabs/circle_tab.dart';
import 'screens/tabs/me_tab.dart';

const _bundledFontLicenses = [
  'lato',
  'playfairdisplay',
  'cormorantgaramond',
  'dmserifdisplay',
];

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts ship inside the app (assets/google_fonts), so never download them.
  GoogleFonts.config.allowRuntimeFetching = false;
  LicenseRegistry.addLicense(() async* {
    for (final name in _bundledFontLicenses) {
      final license = await rootBundle.loadString(
        'assets/google_fonts/OFL-$name.txt',
      );
      yield LicenseEntryWithLineBreaks(['google_fonts'], license);
    }
  });
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  runApp(const MeTimeClubApp());
}

class MeTimeClubApp extends StatelessWidget {
  const MeTimeClubApp({super.key});

  static final _navigatorKey = GlobalKey<NavigatorState>();
  static final _rootKey = GlobalKey<_AppRootState>();

  static Route<void> _homeRoute() => MaterialPageRoute<void>(
    settings: const RouteSettings(name: '/'),
    builder: (_) => AppRoot(key: _rootKey),
  );

  /// Links from emails arrive here as route names.
  static Route<void>? _onGenerateRoute(RouteSettings settings) {
    if (settings.name == '/') return _homeRoute();
    final token = ResetPasswordScreen.tokenFrom(settings.name);
    if (token == null) return null;
    return MaterialPageRoute<void>(
      // The token is a secret, so keep it out of the route name.
      settings: const RouteSettings(name: ResetPasswordScreen.path),
      builder:
          (_) => ResetPasswordScreen(
            token: token,
            onClose: (changed) {
              _navigatorKey.currentState?.popUntil((route) => route.isFirst);
              if (changed) _rootKey.currentState?._showLoginIfSignedOut();
            },
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Me Time Club',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppTokens.day.bg,
      ),
      builder: (context, child) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: child!,
      ),
      navigatorKey: _navigatorKey,
      onGenerateRoute: _onGenerateRoute,
      onGenerateInitialRoutes: (name) {
        final linked =
            name == '/' ? null : _onGenerateRoute(RouteSettings(name: name));
        return [_homeRoute(), if (linked != null) linked];
      },
    );
  }
}

class AppRoot extends StatefulWidget {
  const AppRoot({super.key});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  UserProfile? _user;
  String _tab = 'home';
  int _calendarRefreshCount = 0;
  int _journalRefreshCount = 0;
  int _circleRefreshCount = 0;
  int _betaRequestCount = 0;
  bool _night = false;
  final Map<int, DailyPageContent> _dailyPages = {};
  bool _loadingSession = true;
  bool _showLogin = false;
  bool _showingTransitionLoader = false;
  bool _loggingOut = false;
  String? _authNotice;
  UserProfile? _pendingUser;
  bool _hasCheckedToday = false;
  late final StreamSubscription<String> _sessionExpiredSubscription;

  AppTokens get t => _night ? AppTokens.night : AppTokens.day;

  @override
  void initState() {
    super.initState();
    _sessionExpiredSubscription = ApiService.sessionExpired.listen(
      _onSessionExpired,
    );
    _loadSession();
  }

  @override
  void dispose() {
    _sessionExpiredSubscription.cancel();
    super.dispose();
  }

  void _onSessionExpired(String token) {
    if (!mounted || _loggingOut || _user?.token != token) return;
    _resetSession(showLogin: true);
    unawaited(_clearSession());
  }

  void _resetSession({required bool showLogin}) {
    setState(() {
      _user = null;
      _pendingUser = null;
      _showingTransitionLoader = false;
      _showLogin = showLogin;
      _authNotice =
          showLogin ? 'Your session expired. Please sign in again.' : null;
      _tab = 'home';
      _dailyPages.clear();
      _hasCheckedToday = false;
    });
  }

  static const _nightModeKey = 'is_night_mode';

  Future<void> _loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedNight = prefs.getBool(_nightModeKey);
      if (savedNight != null && mounted) {
        setState(() => _night = savedNight);
      }
      final userStr = prefs.getString('user_profile');
      if (userStr != null) {
        final decoded = jsonDecode(userStr);
        final profile = UserProfile.fromJson(decoded);
        if (profile.token == null || profile.token!.trim().isEmpty) {
          await prefs.remove('user_profile');
          if (mounted) setState(() => _showLogin = true);
        } else if (mounted) {
          setState(() => _user = profile);
        }
      }
    } catch (e) {
      debugPrint('Failed to load session: $e');
    } finally {
      if (mounted) setState(() => _loadingSession = false);
    }
  }

  Future<void> _saveSession(UserProfile user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_profile', jsonEncode(user.toJson()));
    } catch (e) {
      debugPrint('Failed to save session: $e');
    }
  }

  Future<void> _clearSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('user_profile');
    } catch (e) {
      debugPrint('Failed to clear session: $e');
    }
  }

  void _startTransitionLoader(UserProfile user) {
    ApiService.resetUnauthorizedLatch();
    setState(() {
      _showingTransitionLoader = true;
      _pendingUser = user;
      _authNotice = null;
    });
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted && identical(_pendingUser, user)) {
        setState(() {
          _user = _pendingUser;
          _showingTransitionLoader = false;
          _pendingUser = null;
        });
        if (_user != null) {
          _saveSession(_user!);
        }
      }
    });
  }

  void _onOnboardingComplete(UserProfile user) {
    _startTransitionLoader(user);
  }

  void _onUpdateUser(UserProfile updated) {
    setState(() => _user = updated);
    _saveSession(updated);
  }

  void _onLogout() async {
    _loggingOut = true;
    final token = _user?.token;
    if (token != null && token.isNotEmpty) {
      await ApiService.logout(token: token);
    }
    await _clearSession();
    if (mounted) _resetSession(showLogin: false);
    _loggingOut = false;
  }

  void _onSavePage(int dayNum, DailyPageContent? page) {
    setState(() {
      if (page == null) {
        _dailyPages.remove(dayNum);
      } else {
        _dailyPages[dayNum] = page;
      }
    });
  }

  void _toggleNight() async {
    final nextNight = !_night;
    setState(() => _night = nextNight);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_nightModeKey, nextNight);
    } catch (e) {
      debugPrint('Failed to save night mode preference: $e');
    }
  }

  void _showLoginIfSignedOut() {
    if (_user != null) return;
    setState(() {
      _pendingUser = null;
      _authNotice = null;
      _showLogin = true;
    });
  }

  void _openBetaCard() {
    setState(() {
      _betaRequestCount++;
      _tab = 'me';
    });
  }

  @override
  Widget build(BuildContext context) {
    // System UI overlay based on theme
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: _night ? Brightness.light : Brightness.dark,
      ),
    );

    if (_loadingSession) {
      return const Scaffold(
        backgroundColor: Color(0xFF1E1C1A),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppLogo(),
              SizedBox(height: 24),
              CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFB8706A)),
              ),
            ],
          ),
        ),
      );
    }

    if (_showingTransitionLoader) {
      return _buildTransitionLoader();
    }

    if (_user == null) {
      if (_showLogin) {
        return LoginScreen(
          initialMessage: _authNotice,
          onLoginSuccess: (profile) {
            _startTransitionLoader(profile as UserProfile);
          },
          onNeedsOnboarding: (profile) {
            setState(() {
              _pendingUser = profile;
              _showLogin = false;
            });
          },
          onNavigateToRegister: () {
            setState(() {
              _pendingUser = null;
              _showLogin = false;
            });
          },
        );
      } else {
        return OnboardingScreen(
          socialUser: _pendingUser,
          onComplete: _onOnboardingComplete,
          onNavigateToLogin: () {
            setState(() {
              _pendingUser = null;
              _showLogin = true;
            });
          },
        );
      }
    }

    return Scaffold(
      backgroundColor: t.bg,
      body: Column(
        children: [
          // Header
          _buildHeader(),
          // Tab content — IndexedStack keeps every tab's state alive across switches
          Expanded(child: _buildTabStack()),
        ],
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  // ─── Header ──────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      padding: EdgeInsets.fromLTRB(
        18,
        MediaQuery.of(context).padding.top + 8,
        18,
        13,
      ),
      decoration: BoxDecoration(
        color: t.header,
        border: Border(bottom: BorderSide(color: t.border)),
        boxShadow: t.headerShadow,
      ),
      child: Row(
        children: [
          // Logo mark
          const AppLogo(size: 30),
          const SizedBox(width: 10),
          // Brand + subtitle
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tab == 'home' ? 'Me Time Club' : _tabTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.playfair(
                    _tab == 'home' ? 17 : 16,
                    t.text,
                  ),
                ),
                if (_tab == 'home')
                  Text(
                    'Your daily sanctuary',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.cormorantItalic(11, t.accent),
                  ),
              ],
            ),
          ),
          if (_tab == 'home') ...[
            const SizedBox(width: 8),
            BetaBadge(onTap: _openBetaCard),
            const SizedBox(width: 8),
          ],
          // Day/Night toggle
          GestureDetector(
            onTap: _toggleNight,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color:
                    _night
                        ? const Color(0xFF302C28)
                        : const Color(0xFFE8DDD5).withValues(alpha: 0.18),
                border: Border.all(
                  color: _night ? t.border : t.gold.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _night
                      ? AppIcons.moon(c: t.accent, s: 15)
                      : AppIcons.sun2(c: t.gold, s: 15),
                  const SizedBox(width: 6),
                  Text(
                    _night ? 'Night' : 'Day',
                    style: AppTypography.lato700(
                      11,
                      _night ? t.accent : t.gold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String get _tabTitle {
    switch (_tab) {
      case 'calendar':
        return 'Calendar';
      case 'memories':
        return 'Memories';
      case 'journal':
        return 'Journal';
      case 'circle':
        return 'Circle';
      case 'me':
        return 'Me';
      default:
        return 'Me Time Club';
    }
  }

  // ─── Tab Stack (IndexedStack keeps all states alive) ─────────────────────
  static const _tabOrder = [
    'home',
    'calendar',
    'memories',
    'journal',
    'circle',
    'me',
  ];

  Widget _buildTabStack() {
    return IndexedStack(
      index: _tabOrder.indexOf(_tab).clamp(0, _tabOrder.length - 1),
      children: [
        HomeTab(
          key: const ValueKey('home'),
          user: _user!,
          t: t,
          onSavePage: _onSavePage,
          initialPage: _dailyPages[DateTime.now().day],
          hasCheckedToday: _hasCheckedToday,
          onCheckedToday: () => setState(() => _hasCheckedToday = true),
        ),
        CalendarTab(
          key: const ValueKey('calendar'),
          user: _user!,
          t: t,
          dailyPages: _dailyPages,
          isActive: _tab == 'calendar',
          refreshTrigger: _calendarRefreshCount,
        ),
        MemoriesTab(key: const ValueKey('memories'), user: _user!, t: t),
        JournalTab(
          key: const ValueKey('journal'),
          user: _user!,
          t: t,
          isActive: _tab == 'journal',
          refreshTrigger: _journalRefreshCount,
        ),
        CircleTab(
          key: const ValueKey('circle'),
          user: _user!,
          t: t,
          userName: _user!.name,
          isActive: _tab == 'circle',
          refreshTrigger: _circleRefreshCount,
        ),
        MeTab(
          key: const ValueKey('me'),
          user: _user!,
          t: t,
          onUpdateUser: _onUpdateUser,
          onLogout: _onLogout,
          betaRequest: _betaRequestCount,
        ),
      ],
    );
  }

  // ─── Bottom Navigation ───────────────────────────
  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: t.navBg,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: _night ? 0.4 : 0.06),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
        border: Border(top: BorderSide(color: t.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 70,
          child: Row(
            children: [
              _navItem('home', 'Home', (c, s) => AppIcons.home(c: c, s: s)),
              _navItem(
                'calendar',
                'Calendar',
                (c, s) => AppIcons.calendar(c: c, s: s),
              ),
              _navItem(
                'memories',
                'Memories',
                (c, s) => AppIcons.memories(c: c, s: s),
              ),
              _navItem(
                'journal',
                'Journal',
                (c, s) => AppIcons.journal(c: c, s: s),
              ),
              _navItem(
                'circle',
                'Circle',
                (c, s) => AppIcons.circle(c: c, s: s),
              ),
              _navItem('me', 'Me', (c, s) => AppIcons.me(c: c, s: s)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(
    String tab,
    String label,
    Widget Function(Color, double) iconBuilder,
  ) {
    final active = _tab == tab;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            if (tab == 'calendar') {
              _calendarRefreshCount++;
            } else if (tab == 'journal') {
              _journalRefreshCount++;
            } else if (tab == 'circle') {
              _circleRefreshCount++;
            }
            _tab = tab;
          });
        },
        behavior: HitTestBehavior.opaque,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: active ? t.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              iconBuilder(active ? t.accent : t.muted, 20),
              const SizedBox(height: 4),
              Text(
                label,
                style:
                    active
                        ? AppTypography.lato700(9, t.accent)
                        : AppTypography.lato400(9, t.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTransitionLoader() {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1C1A),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background Image
          Image.asset('assets/chamomile_background.png', fit: BoxFit.cover),
          // Cozy Dark Overlay
          Container(color: const Color(0xFF1E1C1A).withValues(alpha: 0.8)),
          // Center content
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const AppLogo(size: 120),
                const SizedBox(height: 32),
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Color(0xFFB8706A),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Preparing your daily sanctuary...',
                  style: AppTypography.cormorantItalic(
                    16,
                    const Color(0xFFC4945A),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
