import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/profile.dart';
import '../services/saved_game.dart';
import '../services/settings.dart';
import '../services/stats.dart';
import '../ui/screens/home_screen.dart';
import '../ui/screens/multiplayer_screen.dart';
import 'services.dart';
import 'theme.dart';

class WarHouseApp extends StatefulWidget {
  const WarHouseApp({super.key, required this.services, this.joinCode});

  final AppServices services;

  /// Room code from the link that opened the app.
  final String? joinCode;

  /// The largest text enlargement the layouts are designed for.
  static const maxTextScale = 1.3;

  @override
  State<WarHouseApp> createState() => _WarHouseAppState();
}

class _WarHouseAppState extends State<WarHouseApp> with WidgetsBindingObserver {
  AppServices get services => widget.services;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    services.settings.addListener(_follow);
    Brand.lite = services.settings.lite;
    Brand.use(_wanted);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    services.settings.removeListener(_follow);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _follow();

  Palette get _wanted {
    final settings = services.settings;
    final device = WidgetsBinding.instance.platformDispatcher;
    return Palette.of(
      settings.colour,
      dark: switch (settings.shade) {
        ThemeShade.dark => true,
        ThemeShade.light => false,
        ThemeShade.system => device.platformBrightness == Brightness.dark,
      },
    );
  }

  /// Applies the chosen theme. Everything on every open screen is rebuilt, and
  /// keeps its state.
  void _follow() {
    final palette = _wanted;
    final lite = services.settings.lite;
    if (palette == Brand.palette && lite == Brand.lite) return;
    Brand.lite = lite;
    Brand.use(palette);
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    rebuild(context as Element);
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<Settings>.value(value: services.settings),
        ChangeNotifierProvider<Profile>.value(value: services.profile),
        ChangeNotifierProvider<Stats>.value(value: services.stats),
        ChangeNotifierProvider<SavedGame>.value(value: services.savedGame),
        Provider.value(value: services.setups),
        Provider.value(value: services.blackjack),
        Provider.value(value: services.truceMemory),
        Provider.value(value: services.audio),
        Provider.value(value: services.haptics),
      ],
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerUp: (_) => services.audio.userInteracted(),
        child: MaterialApp(
          title: 'War House',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          builder: (context, child) => AnnotatedRegion(
            value:
                (Brand.palette.isDark
                        ? SystemUiOverlayStyle.light
                        : SystemUiOverlayStyle.dark)
                    .copyWith(
                      statusBarColor: Colors.transparent,
                      systemNavigationBarColor: Brand.night,
                    ),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: WarHouseApp.maxTextScale,
              child: child!,
            ),
          ),
          onGenerateInitialRoutes: (_) => [
            MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
            if (widget.joinCode case final code?)
              MaterialPageRoute<void>(
                builder: (_) => MultiplayerScreen(joinCode: code),
              ),
          ],
          onGenerateRoute: (_) =>
              MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
        ),
      ),
    );
  }
}
