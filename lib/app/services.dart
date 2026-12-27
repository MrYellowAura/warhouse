import '../services/audio.dart';
import '../services/game_setup.dart';
import '../services/haptics.dart';
import '../services/profile.dart';
import '../services/saved_game.dart';
import '../services/settings.dart';
import '../services/stats.dart';
import '../services/store.dart';

/// Everything that lives as long as the app.
class AppServices {
  AppServices(Store store)
    : settings = Settings(store),
      profile = Profile(store),
      stats = Stats(store),
      setups = SetupStore(store) {
    audio = AudioService(settings);
    haptics = Haptics(settings);
    savedGame = SavedGame(store, profile);
  }

  final Settings settings;
  final Profile profile;
  final Stats stats;
  final SetupStore setups;
  late final AudioService audio;
  late final Haptics haptics;
  late final SavedGame savedGame;
}
