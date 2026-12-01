import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/config/app_config.dart';
import 'core/router/app_router.dart';
import 'core/i18n/lang.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'providers/auth_provider.dart';
import 'services/app_lock.dart';
import 'services/live_notifications.dart';
import 'widgets/lock_screen.dart';
import 'widgets/motion.dart';

/// The root widget. It owns the router and the theme.
class HealthcareApp extends StatefulWidget {
  const HealthcareApp({super.key, required this.auth});

  final AuthProvider auth;

  @override
  State<HealthcareApp> createState() => _HealthcareAppState();
}

class _HealthcareAppState extends State<HealthcareApp> with WidgetsBindingObserver {
  late final GoRouter _router = createRouter(widget.auth);

  @override
  void initState() {
    super.initState();
    // Tapping a phone notification opens the right screen (e.g. the consultation chat).
    LiveNotifications.instance.onOpen = (link) => _router.push(link);
    WidgetsBinding.instance.addObserver(this);
    ThemeController.instance.addListener(_themeChanged);
    Lang.instance.addListener(_langChanged);
    AppColors.dark = ThemeController.instance.isDark(WidgetsBinding.instance.platformDispatcher.platformBrightness);
  }

  @override
  void didChangePlatformBrightness() => _themeChanged();

  /// Light / dark: switch the palette and repaint every screen.
  void _themeChanged() {
    final dark = ThemeController.instance.isDark(WidgetsBinding.instance.platformDispatcher.platformBrightness);
    if (dark == AppColors.dark) return;
    ThemeController.apply(dark, _built ? context : null);
    if (_built && mounted) setState(() {});
  }

  bool _built = false;

  /// English / Urdu: repaint every screen in the new language.
  void _langChanged() {
    if (!_built || !mounted) return;
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
    setState(() => _langFlips++);
  }

  int _langFlips = 0;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) AppLock.instance.paused();
    if (state == AppLifecycleState.resumed) AppLock.instance.resumed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ThemeController.instance.removeListener(_themeChanged);
    Lang.instance.removeListener(_langChanged);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _built = true;
    return ChangeNotifierProvider<AuthProvider>.value(
      value: widget.auth,
      child: MaterialApp.router(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: Lang.instance.locale,
        supportedLocales: const [Locale('en'), Locale('ur')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        routerConfig: _router,
        // Fingerprint / face lock on top of every screen while locked (logged-in users only).
        builder: (context, child) => ListenableBuilder(
          listenable: Listenable.merge([AppLock.instance, widget.auth]),
          builder: (context, _) => Stack(children: [
            if (child != null) child,
            if (AppLock.instance.locked && widget.auth.status == AuthStatus.authenticated) const LockScreen(),
            if (_langFlips > 0)
              Positioned.fill(
                child: LanguageFlash(
                    key: ValueKey(_langFlips),
                    text: Lang.instance.urdu ? 'اردو' : 'English',
                    color: AppColors.header),
              ),
          ]),
        ),
      ),
    );
  }
}
