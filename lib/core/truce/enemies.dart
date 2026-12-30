import 'dart:math';

import 'truce.dart';

/// Who may sit on the other side in a game for one. The player learns which
/// one it was when the match is over.
enum Enemy {
  mirror('The Mirror', 'Shares first, then copies your last move.'),
  widow('The Widow', 'Shares until you betray her once. Then never again.'),
  snake(
    'The Snake',
    'Shares until you share three times in a row. Then bites.',
  ),
  gambler('The Gambler', 'Leaves every card to chance.'),
  general('The Old General', 'Has studied your past matches and expects you.');

  const Enemy(this.label, this.rule);
  final String label;
  final String rule;

  /// The enemy's card for the next round, out of the rounds before it:
  /// [yours] are the player's cards and [own] the enemy's.
  TruceChoice decide({
    required List<TruceChoice> yours,
    required List<TruceChoice> own,
    required Random random,
    required PlayerReads reads,
  }) => switch (this) {
    mirror => yours.lastOrNull ?? TruceChoice.share,
    widow => _betrayIf(yours.contains(TruceChoice.betray)),
    snake => _betrayIf(_sharedThrice(yours)),
    gambler => _betrayIf(random.nextBool()),
    general => reads.answer(yours, own),
  };

  static TruceChoice _betrayIf(bool condition) =>
      condition ? TruceChoice.betray : TruceChoice.share;

  static bool _sharedThrice(List<TruceChoice> yours) {
    var streak = 0;
    for (final c in yours) {
      streak = c == TruceChoice.share ? streak + 1 : 0;
      if (streak == 3) return true;
    }
    return false;
  }

  /// Things any of them may say. Which one is speaking, and what they are
  /// about to do, has no influence on it.
  static const lines = [
    'I will share. You have my word.',
    'We both share. We both live.',
    'Trust me this time.',
    'I will betray you. Just so you know.',
    'Your hand is shaking.',
    'The last one to sit there trusted me too.',
    'No tricks. I will share.',
    'Three chips each. Nobody gets hurt.',
    'I know what you are going to do.',
    'Peace. Just this once.',
    'Do you hear them up there?',
    'I have nothing left to lose.',
  ];
}

/// What the player did in past matches, by what had happened just before.
class PlayerReads {
  PlayerReads();

  /// Damaged entries are left out.
  factory PlayerReads.fromJson(Map<String, Object?> j) {
    final reads = PlayerReads();
    for (final MapEntry(:key, :value) in j.entries) {
      if (!_situation.hasMatch(key) || value is! List || value.length != 2) {
        continue;
      }
      final [shares, betrayals] = value;
      if (shares is int && betrayals is int && shares >= 0 && betrayals >= 0) {
        reads._seen[key] = [min(shares, _memory), min(betrayals, _memory)];
      }
    }
    return reads;
  }

  Map<String, Object?> toJson() => {..._seen};

  static final _situation = RegExp(r'^([SB]{2}){0,2}$');

  /// Older habits fade once a situation came up this often.
  static const _memory = 60;

  /// Situation to how often the player shared and betrayed in it. A situation
  /// is the last one or two rounds, the player's card first: `SB`.
  final Map<String, List<int>> _seen = {};

  static String _letter(TruceChoice c) => c == TruceChoice.share ? 'S' : 'B';

  static String _last(int rounds, List<TruceChoice> you, List<TruceChoice> me) {
    final from = max(0, you.length - rounds);
    return [
      for (var i = from; i < you.length; i++) _letter(you[i]) + _letter(me[i]),
    ].join();
  }

  /// Learns that the player chose [now] after the rounds [you] and [me].
  void learn(List<TruceChoice> you, List<TruceChoice> me, TruceChoice now) {
    for (final key in {_last(1, you, me), _last(2, you, me)}) {
      final counts = _seen.putIfAbsent(key, () => [0, 0]);
      if (++counts[now.index] > _memory) {
        counts[0] ~/= 2;
        counts[1] ~/= 2;
      }
    }
  }

  /// The chance, from 0 to 1, that the player shares after these rounds.
  double shareChance(List<TruceChoice> you, List<TruceChoice> me) {
    // What people tend to do, until this one is known better.
    final usual = switch (_last(1, you, me)) {
      '' => 0.6,
      'SS' => 0.75,
      'SB' => 0.3,
      'BS' => 0.4,
      _ => 0.35,
    };
    double blend(String key, double before, int weight) {
      final counts = _seen[key];
      if (counts == null) return before;
      final [shares, betrayals] = counts;
      return (shares + weight * before) / (shares + betrayals + weight);
    }

    final near = blend(_last(1, you, me), usual, 2);
    return you.length < 2 ? near : blend(_last(2, you, me), near, 3);
  }

  /// The better card against the player these reads describe: what it brings
  /// now, and what the player will probably do in return.
  TruceChoice answer(List<TruceChoice> you, List<TruceChoice> me) {
    final share = shareChance(you, me);
    double worth(TruceChoice card) {
      var sum = 0.0;
      for (final (chance, yours) in [
        (share, TruceChoice.share),
        (1 - share, TruceChoice.betray),
      ]) {
        final after = shareChance([...you, yours], [...me, card]);
        // The rounds to come count for more than this one alone.
        sum += chance * (payoff(card, yours) + 2 * (1 + 4 * after));
      }
      return sum;
    }

    return worth(TruceChoice.betray) > worth(TruceChoice.share)
        ? TruceChoice.betray
        : TruceChoice.share;
  }
}
