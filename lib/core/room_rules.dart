import 'blackjack/duel_config.dart';
import 'game_config.dart';
import 'truce/truce_config.dart';

/// Every game in the app. The names travel over the network.
enum GameKind {
  poker('Poker'),
  blackjack('Blackjack'),
  truce('The Truce');

  const GameKind(this.title);
  final String title;
}

/// The rules of a multiplayer game, chosen by the host. Each game has its own.
abstract interface class RoomRules {
  GameKind get game;

  /// Players it takes to begin.
  int get minPlayers;

  /// Seats in the room.
  int get maxSeats;

  /// Problem with these settings in plain words, or null when playable.
  String? get problem;

  Map<String, Object?> toJson();

  /// Throws when this version does not know the game called [name].
  static RoomRules fromJson(Object? name, Map<String, Object?> j) =>
      switch (GameKind.values.byName(name! as String)) {
        GameKind.poker => GameConfig.fromJson(j),
        GameKind.blackjack => DuelConfig.fromJson(j),
        GameKind.truce => TruceConfig.fromJson(j),
      };
}
