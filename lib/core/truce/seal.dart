import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'truce.dart';
import 'truce_config.dart';

/// Locks that make cheating visible.
///
/// Everybody first publishes a [TruceLock], which says nothing about the card
/// behind it. Once all locks are known they publish the [TruceOpening], and
/// anybody can check that it fits. Nobody can change a card after seeing
/// another one.

final _random = Random.secure();

String randomHex(int bytes) => [
  for (var i = 0; i < bytes; i++)
    _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();

String _sha(String text) => sha256.convert(utf8.encode(text)).toString();

/// SHA-256 of match, round, player, [value] and random [salt].
String sealOf(
  String match,
  int round,
  String player,
  String value,
  String salt,
) => _sha('$match|$round|$player|$value|$salt');

final _hash = RegExp(r'^[0-9a-f]{64}$');
final _secret = RegExp(r'^[0-9a-f]{32}$');

String _checked(Object? value, RegExp shape) =>
    value is String && shape.hasMatch(value)
    ? value
    : throw const FormatException();

/// What everybody may see before the cards are turned.
class TruceLock {
  const TruceLock(this.card, this.roll);

  final String card;

  /// Lock on the number that helps to decide whether the match ends. Only when
  /// its length is random.
  final String? roll;

  List<Object?> toJson() => [card, roll];

  factory TruceLock.fromJson(Object? j) {
    final [card, roll] = j! as List;
    return TruceLock(
      _checked(card, _hash),
      roll == null ? null : _checked(roll, _hash),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TruceLock && other.card == card && other.roll == roll;

  @override
  int get hashCode => Object.hash(card, roll);
}

/// The secrets behind a [TruceLock].
class TruceOpening {
  const TruceOpening(this.choice, this.salt, this.roll, this.rollSalt);

  /// Fresh secrets for [choice], which is null for somebody who rests.
  factory TruceOpening.fresh(TruceChoice? choice, {required bool random}) =>
      TruceOpening(
        choice,
        randomHex(16),
        random ? randomHex(16) : null,
        random ? randomHex(16) : null,
      );

  final TruceChoice? choice;
  final String salt;
  final String? roll;
  final String? rollSalt;

  TruceLock lockFor(String match, int round, String player) => TruceLock(
    sealOf(match, round, player, choice?.name ?? 'rest', salt),
    roll == null ? null : sealOf(match, round, player, roll!, rollSalt!),
  );

  List<Object?> toJson() => [choice?.index, salt, roll, rollSalt];

  factory TruceOpening.fromJson(Object? j) {
    final [choice, salt, roll, rollSalt] = j! as List;
    if ((roll == null) != (rollSalt == null)) throw const FormatException();
    return TruceOpening(
      choice == null ? null : TruceChoice.values[choice as int],
      _checked(salt, _secret),
      roll == null ? null : _checked(roll, _secret),
      rollSalt == null ? null : _checked(rollSalt, _secret),
    );
  }
}

/// Whether a match of random length ends after [round], out of the numbers
/// that all players had locked. A single honest player makes it fair, and it
/// cannot be known before the last number is on the table.
bool endsByChance(String match, int round, Iterable<String> rolls) {
  if (round < TruceConfig.minRandomRounds) return false;
  final hash = _sha('$match|$round|${rolls.join('|')}');
  // One in five.
  return int.parse(hash.substring(0, 8), radix: 16) < 0x100000000 / 5;
}

/// A short code for everything that was played. When all players have the same
/// one, nobody was shown a different match.
String fingerprint(String match, Iterable<TruceRound> rounds) {
  final hash = _sha(
    [
      match,
      for (final r in rounds)
        [for (final c in r.choices) c?.name ?? '-'].join(','),
    ].join('|'),
  ).toUpperCase();
  return '${hash.substring(0, 4)}-${hash.substring(4, 8)}';
}
