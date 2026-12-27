/// A selectable computer opponent. The numbers are its playing style, from 0
/// to 1, and drive `BotBrain`.
class BotProfile {
  const BotProfile({
    required this.id,
    required this.name,
    required this.animal,
    required this.title,
    required this.bio,
    required this.stars,
    required this.tightness,
    required this.aggression,
    required this.bluff,
    required this.stickiness,
    required this.trickiness,
    required this.skill,
  });

  /// Also the avatar asset id.
  final String id;
  final String name;
  final String animal;

  /// Style in two or three words, for the picker.
  final String title;
  final String bio;

  /// Difficulty shown to the player, 1 to 5.
  final int stars;

  /// How few starting hands it plays.
  final double tightness;

  /// How often it bets or raises instead of calling.
  final double aggression;

  /// How often it bets with nothing.
  final double bluff;

  /// How reluctant it is to fold once it has put chips in.
  final double stickiness;

  /// How often it slow-plays and check-raises strong hands.
  final double trickiness;

  /// How accurately it reads its winning chances and the price it is getting.
  final double skill;

  static BotProfile? byId(String id) =>
      all.where((b) => b.id == id).firstOrNull;

  static const List<BotProfile> all = [
    BotProfile(
      id: 'finn',
      name: 'Finn',
      animal: 'Goldfish',
      title: 'Plays everything',
      bio: 'Never met a hand he did not like. Forgets the last one instantly.',
      stars: 1,
      tightness: 0.05,
      aggression: 0.15,
      bluff: 0.05,
      stickiness: 0.85,
      trickiness: 0.05,
      skill: 0.05,
    ),
    BotProfile(
      id: 'tilly',
      name: 'Tilly',
      animal: 'Tortoise',
      title: 'Slow and safe',
      bio: 'Waits for the good cards. If she bets big, believe her.',
      stars: 1,
      tightness: 0.97,
      aggression: 0.10,
      bluff: 0.0,
      stickiness: 0.05,
      trickiness: 0.05,
      skill: 0.10,
    ),
    BotProfile(
      id: 'biscuit',
      name: 'Biscuit',
      animal: 'Rabbit',
      title: 'Easily spooked',
      bio: 'Loves to see a flop, hates to see a raise.',
      stars: 2,
      tightness: 0.24,
      aggression: 0.35,
      bluff: 0.10,
      stickiness: 0.05,
      trickiness: 0.05,
      skill: 0.12,
    ),
    BotProfile(
      id: 'rocco',
      name: 'Rocco',
      animal: 'Raccoon',
      title: 'Compulsive bluffer',
      bio: 'Half of what he bets is trash. Good luck knowing which half.',
      stars: 2,
      tightness: 0.20,
      aggression: 0.80,
      bluff: 0.55,
      stickiness: 0.45,
      trickiness: 0.15,
      skill: 0.35,
    ),
    BotProfile(
      id: 'bruno',
      name: 'Bruno',
      animal: 'Bear',
      title: 'Will not fold',
      bio: 'Do not try to bluff him. He did not notice you were betting.',
      stars: 3,
      tightness: 0.56,
      aggression: 0.60,
      bluff: 0.12,
      stickiness: 0.50,
      trickiness: 0.20,
      skill: 0.66,
    ),
    BotProfile(
      id: 'vera',
      name: 'Vera',
      animal: 'Fox',
      title: 'Sets traps',
      bio: 'When she checks, ask yourself why.',
      stars: 3,
      tightness: 0.60,
      aggression: 0.68,
      bluff: 0.18,
      stickiness: 0.35,
      trickiness: 0.45,
      skill: 0.88,
    ),
    BotProfile(
      id: 'olive',
      name: 'Olive',
      animal: 'Owl',
      title: 'By the book',
      bio: 'Knows the odds to two decimal places and plays them every time.',
      stars: 4,
      tightness: 0.65,
      aggression: 0.55,
      bluff: 0.12,
      stickiness: 0.25,
      trickiness: 0.10,
      skill: 0.62,
    ),
    BotProfile(
      id: 'magnus',
      name: 'Magnus',
      animal: 'Wolf',
      title: 'Relentless pressure',
      bio: 'Raises first and lets you do the worrying.',
      stars: 4,
      tightness: 0.50,
      aggression: 0.90,
      bluff: 0.25,
      stickiness: 0.30,
      trickiness: 0.10,
      skill: 0.88,
    ),
    BotProfile(
      id: 'silas',
      name: 'Silas',
      animal: 'Cat',
      title: 'Gives nothing away',
      bio: 'Same face, same pace, every hand. You will learn nothing.',
      stars: 5,
      tightness: 0.64,
      aggression: 0.80,
      bluff: 0.14,
      stickiness: 0.35,
      trickiness: 0.15,
      skill: 1.00,
    ),
    BotProfile(
      id: 'duchess',
      name: 'Duchess',
      animal: 'Shark',
      title: 'Owns the table',
      bio: 'She has been circling since you sat down.',
      stars: 5,
      tightness: 0.66,
      aggression: 0.92,
      bluff: 0.20,
      stickiness: 0.20,
      trickiness: 0.12,
      skill: 1.00,
    ),
  ];
}
