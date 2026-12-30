/// The rules of The Truce: what a round pays, and who meets whom.
library;

enum TruceChoice { share, betray }

/// Chips for whoever has nobody to play against this round.
const restPay = 2;

int payoff(TruceChoice mine, TruceChoice theirs) => switch ((mine, theirs)) {
  (TruceChoice.share, TruceChoice.share) => 3,
  (TruceChoice.betray, TruceChoice.share) => 5,
  (TruceChoice.share, TruceChoice.betray) => 0,
  (TruceChoice.betray, TruceChoice.betray) => 1,
};

/// Who meets whom, by seat, and who rests.
class Pairing {
  const Pairing(this.pairs, [this.rest]);

  final List<(int, int)> pairs;
  final int? rest;

  /// Null for whoever rests or does not take part.
  int? opponentOf(int seat) {
    for (final (a, b) in pairs) {
      if (a == seat) return b;
      if (b == seat) return a;
    }
    return null;
  }

  List<int> get seats => [
    for (final (a, b) in pairs) ...[a, b],
    ?rest,
  ]..sort();
}

/// Pairs [seats] for the round after [history].
///
/// Out of the rotations of a round robin it takes the one whose players have
/// met least, so everybody meets everybody before anybody meets again, also
/// after somebody left. It depends on nothing else, so every player can work
/// it out and no host can choose who meets whom.
Pairing pairUp(List<int> seats, List<TruceRound> history) {
  const nobody = -1;
  final ring = [...seats, if (seats.length.isOdd) nobody];
  final n = ring.length;
  int met(TruceRound r, int a, int b) => switch ((a, b)) {
    (nobody, _) => r.pairing.rest == b ? 1 : 0,
    (_, nobody) => r.pairing.rest == a ? 1 : 0,
    _ => r.pairing.opponentOf(a) == b ? 1 : 0,
  };

  List<(int, int)>? best;
  var bestCost = 0;
  for (var turn = 0; turn < n - 1; turn++) {
    int at(int i) => i == n - 1 ? ring[n - 1] : ring[(i + turn) % (n - 1)];
    final pairs = [for (var i = 0; i < n ~/ 2; i++) (at(i), at(n - 1 - i))];
    var cost = 0;
    for (final (a, b) in pairs) {
      final times = history.fold(0, (sum, r) => sum + met(r, a, b));
      cost += 10 * times * times;
      if (history.isNotEmpty) cost += 5 * met(history.last, a, b);
    }
    if (best == null || cost < bestCost) {
      best = pairs;
      bestCost = cost;
    }
  }
  int? rest;
  final pairs = <(int, int)>[];
  for (final (a, b) in best ?? const <(int, int)>[]) {
    if (a == nobody || b == nobody) {
      rest = a == nobody ? b : a;
    } else {
      pairs.add(a < b ? (a, b) : (b, a));
    }
  }
  return Pairing(pairs, rest);
}

/// A round that has been played. The lists go by seat.
class TruceRound {
  const TruceRound(this.pairing, this.choices, this.said);

  final Pairing pairing;

  /// Null for whoever rested or had left.
  final List<TruceChoice?> choices;

  /// Messages, as far as the viewer may read them.
  final List<String?> said;

  int pointsOf(int seat) {
    if (pairing.rest == seat) return restPay;
    final other = pairing.opponentOf(seat);
    if (other == null) return 0;
    return payoff(choices[seat]!, choices[other]!);
  }

  Map<String, Object?> toJson() => {
    'p': [
      for (final (a, b) in pairing.pairs) [a, b],
    ],
    'r': pairing.rest,
    'c': [for (final c in choices) c?.index],
    's': said,
  };

  /// Throws if [j] is malformed or does not fit [seats] players.
  factory TruceRound.fromJson(
    Map<String, Object?> j,
    int seats,
    String? Function(Object?) clean,
  ) {
    final pairs = [
      for (final p in (j['p']! as List).cast<List>())
        (p[0] as int, p[1] as int),
    ];
    final round = TruceRound(
      Pairing(pairs, j['r'] as int?),
      [
        for (final c in j['c']! as List)
          c == null ? null : TruceChoice.values[c as int],
      ],
      [for (final s in j['s']! as List) clean(s)],
    );
    final all = round.pairing.seats;
    if (round.choices.length != seats ||
        round.said.length != seats ||
        all.toSet().length != all.length ||
        all.any((s) => s < 0 || s >= seats) ||
        pairs.any(
          (p) => round.choices[p.$1] == null || round.choices[p.$2] == null,
        )) {
      throw const FormatException();
    }
    return round;
  }
}

int chipsOf(int seat, Iterable<TruceRound> rounds) =>
    rounds.fold(0, (sum, r) => sum + r.pointsOf(seat));
