import '../cards.dart';
import '../table_view.dart';
import 'blackjack.dart';
import 'duel.dart';
import 'duel_config.dart';

/// One of the two players as somebody at the table sees them.
class DuelSeat {
  const DuelSeat({
    required this.player,
    required this.chips,
    this.connected = true,
    this.bet,
    this.isReady = false,
    this.hands = const [],
    this.active = 0,
    this.isDeciding = false,
    this.turn = 0,
    this.leftMs = 0,
    this.totalMs = 0,
  });

  final PlayerInfo player;

  /// Chips apart from the bets on the table.
  final int chips;
  final bool connected;

  /// The bet for the coming deal, null while it is open or not for this viewer.
  final int? bet;

  /// Has placed a bet.
  final bool isReady;
  final List<PlayerHand> hands;

  /// Index of the hand being played.
  final int active;

  /// Has a bet to place or a hand to play.
  final bool isDeciding;

  /// Counts this player's decisions. Sent along with each, so that one that
  /// was made for them in the meantime is not made again.
  final int turn;

  /// Time to decide, both zero when there is no clock.
  final int leftMs;
  final int totalMs;

  int get net => hands.fold(0, (sum, h) => sum + h.paid - h.bet);

  /// Lets the viewer's own buttons follow the rules of the table.
  BlackjackBox get box => BlackjackBox(chips)
    ..hands.addAll(hands)
    ..active = active;

  Map<String, Object?> toJson() => {
    'id': player.id,
    'n': player.name,
    'av': player.avatar,
    'c': chips,
    if (!connected) 'dc': true,
    if (bet != null) 'b': bet,
    if (isReady) 'ok': true,
    'h': [for (final h in hands) h.toJson()],
    'a': active,
    if (isDeciding) 'd': true,
    't': turn,
    if (totalMs > 0) ...{'tl': leftMs, 'tt': totalMs},
  };

  factory DuelSeat.fromJson(Map<String, Object?> j) {
    final seat = DuelSeat(
      player: PlayerInfo(
        id: j['id']! as String,
        name: j['n']! as String,
        avatar: j['av']! as String,
      ),
      chips: j['c']! as int,
      connected: j['dc'] != true,
      bet: j['b'] as int?,
      isReady: j['ok'] == true,
      hands: [
        for (final h in j['h']! as List) PlayerHand.fromJson((h as Map).cast()),
      ],
      active: j['a']! as int,
      isDeciding: j['d'] == true,
      turn: j['t']! as int,
      leftMs: j['tl'] as int? ?? 0,
      totalMs: j['tt'] as int? ?? 0,
    );
    if (seat.hands.isNotEmpty &&
        (seat.active < 0 || seat.active >= seat.hands.length)) {
      throw const FormatException();
    }
    return seat;
  }
}

/// The table as one player may see it: no hidden card, no hidden bet.
class DuelView {
  const DuelView({
    required this.config,
    required this.phase,
    required this.round,
    required this.dealer,
    required this.seats,
    required this.hero,
    this.winner,
    this.isForfeit = false,
  });

  final DuelConfig config;
  final DuelPhase phase;
  final int round;

  /// Null for the card that lies face down.
  final List<PlayingCard?> dealer;

  /// The two players, always in the same order.
  final List<DuelSeat> seats;

  /// The viewer's index in [seats], or -1 for somebody who only watches.
  final int hero;

  /// Index of the winner once it is over, null for a draw.
  final int? winner;

  /// Decided by somebody leaving.
  final bool isForfeit;

  bool get isOver => phase == DuelPhase.over;
  DuelSeat? get me => hero < 0 ? null : seats[hero];

  /// The seat at the near and the far side of the table.
  DuelSeat get near => seats[hero < 0 ? 0 : hero];
  DuelSeat get far => seats[hero < 0 ? 1 : 1 - hero];

  Map<String, Object?> toJson() => {
    'cfg': config.toJson(),
    'ph': phase.name,
    'r': round,
    'dl': [for (final c in dealer) c?.id ?? -1],
    's': [for (final s in seats) s.toJson()],
    'me': hero,
    if (winner != null) 'w': winner,
    if (isForfeit) 'f': true,
  };

  /// Throws if [j] is malformed.
  factory DuelView.fromJson(Map<String, Object?> j) {
    final view = DuelView(
      config: DuelConfig.fromJson((j['cfg']! as Map).cast()),
      phase: DuelPhase.values.byName(j['ph']! as String),
      round: j['r']! as int,
      dealer: [
        for (final id in (j['dl']! as List).cast<int>())
          id < 0 ? null : PlayingCard.fromId(id),
      ],
      seats: [
        for (final s in j['s']! as List) DuelSeat.fromJson((s as Map).cast()),
      ],
      hero: j['me']! as int,
      winner: j['w'] as int?,
      isForfeit: j['f'] == true,
    );
    final winner = view.winner ?? 0;
    if (view.seats.length != BlackjackDuel.players ||
        view.hero < -1 ||
        view.hero > 1 ||
        winner < 0 ||
        winner > 1) {
      throw const FormatException();
    }
    return view;
  }
}
