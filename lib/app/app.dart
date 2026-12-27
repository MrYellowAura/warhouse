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

class VelvetRiverApp extends StatelessWidget {
  const VelvetRiverApp({super.key, required this.services, this.joinCode});

  final AppServices services;

  /// Room code from the link that opened the app.
  final String? joinCode;

  /// The largest text enlargement the layouts are designed for.
  static const maxTextScale = 1.3;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<Settings>.value(value: services.settings),
        ChangeNotifierProvider<Profile>.value(value: services.profile),
        ChangeNotifierProvider<Stats>.value(value: services.stats),
        ChangeNotifierProvider<SavedGame>.value(value: services.savedGame),
        Provider.value(value: services.setups),
        Provider.value(value: services.audio),
        Provider.value(value: services.haptics),
      ],
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerUp: (_) => services.audio.userInteracted(),
        child: MaterialApp(
          title: 'Velvet River',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          builder: (context, child) => AnnotatedRegion(
            value: SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Brand.night,
            ),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: maxTextScale,
              child: child!,
            ),
          ),
          onGenerateInitialRoutes: (_) => [
            MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
            if (joinCode case final code?)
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
