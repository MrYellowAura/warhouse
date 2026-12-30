import 'truce.dart';

/// What a message says its sender will do, as far as that can be told.
///
/// Questions, conditions and anything unclear are no promise.
TruceChoice? claimOf(String? text) {
  if (text == null || text.contains('?')) return null;
  final words = text
      .toLowerCase()
      .replaceAll(RegExp("['’`]"), '')
      .split(RegExp('[^a-z]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.any(const {'if', 'unless', 'or', 'maybe'}.contains)) return null;
  const share = {'share', 'sharing', 'cooperate', 'cooperating'};
  const betray = {'betray', 'betraying', 'backstab', 'steal'};
  const peace = {
    'trust', 'truce', 'peace', 'together', 'promise', 'friend', //
    'friends', 'ally', 'allies', 'honest', 'loyal', 'safe',
  };
  const not = {
    'not', 'never', 'no', 'wont', 'dont', 'cant', 'cannot', 'without', //
  };
  TruceChoice? claim;
  for (final (i, word) in words.indexed) {
    final before = words.sublist(i < 3 ? 0 : i - 3, i);
    // "You betray me" is about somebody else.
    if (before.isNotEmpty && before.last == 'you') continue;
    final negated = before.any(not.contains);
    final TruceChoice? now;
    if (share.contains(word)) {
      now = negated ? TruceChoice.betray : TruceChoice.share;
    } else if (betray.contains(word)) {
      now = negated ? TruceChoice.share : TruceChoice.betray;
    } else if (peace.contains(word) && !negated) {
      now = TruceChoice.share;
    } else {
      continue;
    }
    if (claim != null && claim != now) return null;
    claim = now;
  }
  return claim;
}

/// A message that was not true.
class Lie {
  const Lie(this.round, this.seat, this.victim, this.text, this.weight);

  /// Counted from one.
  final int round;
  final int seat;
  final int victim;
  final String text;
  final int weight;
}

/// Every lie in [rounds]. The more trust it broke, the heavier it weighs.
List<Lie> liesIn(List<TruceRound> rounds) {
  final lies = <Lie>[];
  for (final (i, round) in rounds.indexed) {
    for (final (a, b) in round.pairing.pairs) {
      for (final (liar, victim) in [(a, b), (b, a)]) {
        final text = round.said[liar];
        final claim = claimOf(text);
        if (claim == null || claim == round.choices[liar]) continue;
        var weight = 1;
        if (claim == TruceChoice.share) {
          weight = 4;
          if (round.choices[victim] == TruceChoice.share) {
            // On top, for every round the two had kept their truce.
            weight = 10;
            for (final past in rounds.take(i)) {
              if (past.pairing.opponentOf(liar) == victim &&
                  past.choices[liar] == TruceChoice.share &&
                  past.choices[victim] == TruceChoice.share) {
                weight++;
              }
            }
          }
        }
        lies.add(Lie(i + 1, liar, victim, text!, weight));
      }
    }
  }
  return lies;
}

/// The heaviest lie, the latest of equals. Null when everybody was honest.
Lie? biggestLie(List<TruceRound> rounds) {
  Lie? worst;
  for (final lie in liesIn(rounds)) {
    if (worst == null || lie.weight >= worst.weight) worst = lie;
  }
  return worst;
}

/// What a player has earned to be called.
enum TruceTitle {
  ghost('Ghost', 'Was hardly there.'),
  saint('Saint', 'Never betrayed anybody.'),
  martyr('Martyr', 'Kept sharing, and kept paying for it.'),
  warlord('Warlord', 'Betrayed every single time.'),
  snake('Snake', 'Promised peace and struck.'),
  avenger('Avenger', 'Only betrayed those who had it coming.'),
  diplomat('Diplomat', 'Kept the peace, almost always.'),
  wolf('Wolf', 'Betrayed more often than not.'),
  opportunist('Opportunist', 'Shared until it paid not to.');

  const TruceTitle(this.label, this.reason);
  final String label;
  final String reason;
}

TruceTitle titleOf(int seat, List<TruceRound> rounds) {
  var played = 0, betrayals = 0, wounds = 0, firstStrikes = 0;
  final guilty = <int>{};
  for (final round in rounds) {
    final mine = round.choices[seat];
    final other = round.pairing.opponentOf(seat);
    if (mine != null && other != null) {
      played++;
      if (mine == TruceChoice.betray) {
        betrayals++;
        if (!guilty.contains(other)) firstStrikes++;
      } else if (round.choices[other] == TruceChoice.betray) {
        wounds++;
      }
    }
    // Betrayals are public, so revenge may be taken for others too.
    for (final (i, c) in round.choices.indexed) {
      if (c == TruceChoice.betray) guilty.add(i);
    }
  }
  final broken = liesIn(rounds)
      .where((l) => l.seat == seat && l.weight >= 4)
      .length;
  if (played == 0) return TruceTitle.ghost;
  if (betrayals == 0) {
    return wounds >= 2 && wounds * 2 >= played
        ? TruceTitle.martyr
        : TruceTitle.saint;
  }
  if (broken >= 2 || (broken == 1 && betrayals * 2 >= played)) {
    return TruceTitle.snake;
  }
  if (betrayals == played) return TruceTitle.warlord;
  if (firstStrikes == 0) return TruceTitle.avenger;
  if (betrayals * 4 <= played) return TruceTitle.diplomat;
  if (betrayals * 2 > played) return TruceTitle.wolf;
  return TruceTitle.opportunist;
}
