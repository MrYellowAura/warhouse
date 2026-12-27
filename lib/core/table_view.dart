import 'actions.dart';
import 'cards.dart';
import 'game_config.dart';
import 'poker_table.dart';

/// Who is sitting in a seat.
class PlayerInfo {
  const PlayerInfo({
    required this.id,
    required this.name,
    required this.avatar,
    this.isBot = false,
  });

  final String id;
  final String name;

  /// Avatar asset id, such as `panda`.
  final String avatar;
  final bool isBot;
}

/// One seat as seen by one viewer.
class SeatView {
  const SeatView({
    required this.index,
    required this.player,
    required this.stack,
    this.bet = 0,
    this.inHand = false,
    this.folded = false,
    this.allIn = false,
    this.sittingOut = false,
    this.connected = true,
    this.cards,
    this.lastAction,
    this.lastActionAmount = 0,
    this.lastActionWasBet = false,
    this.handLabel = '',
    this.won = 0,
  });

  final int index;
  final PlayerInfo player;
  final int stack;

  /// Chips in front of the player that are not in the pot yet.
  final int bet;

  /// Dealt into the current hand (stays true after folding).
  final bool inHand;
  final bool folded;
  final bool allIn;
  final bool sittingOut;

  /// False while a remote player is reconnecting.
  final bool connected;

  /// Hole cards if this viewer may see them, otherwise null. Draw card backs
  /// when null and [holdsCards].
  final List<PlayingCard>? cards;

  /// Last action on this street, kept on screen by the seat.
  final ActionType? lastAction;
  final int lastActionAmount;

  /// Label the last [ActionType.raise] "Bet" instead of "Raise".
  final bool lastActionWasBet;

  /// Made hand in words, at showdown only.
  final String handLabel;

  /// Chips won in the hand that just finished.
  final int won;

  bool get holdsCards => inHand && !folded;

  /// Out of chips, with no hand left to win any back. True as soon as the last
  /// hand is paid out.
  bool get busted => stack == 0 && !allIn;

  Map<String, Object?> toJson() => {
    'i': index,
    'id': player.id,
    'n': player.name,
    'av': player.avatar,
    if (player.isBot) 'bot': true,
    'st': stack,
    if (bet > 0) 'b': bet,
    if (inHand) 'in': true,
    if (folded) 'f': true,
    if (allIn) 'ai': true,
    if (sittingOut) 'so': true,
    if (!connected) 'dc': true,
    if (cards != null) 'c': [for (final c in cards!) c.id],
    if (lastAction != null) 'la': lastAction!.name,
    if (lastActionAmount > 0) 'lm': lastActionAmount,
    if (lastActionWasBet) 'lb': true,
    if (handLabel.isNotEmpty) 'h': handLabel,
    if (won > 0) 'w': won,
  };

  factory SeatView.fromJson(Map<String, Object?> j) => SeatView(
    index: j['i']! as int,
    player: PlayerInfo(
      id: j['id']! as String,
      name: j['n']! as String,
      avatar: j['av']! as String,
      isBot: j['bot'] == true,
    ),
    stack: j['st']! as int,
    bet: j['b'] as int? ?? 0,
    inHand: j['in'] == true,
    folded: j['f'] == true,
    allIn: j['ai'] == true,
    sittingOut: j['so'] == true,
    connected: j['dc'] != true,
    cards: j['c'] == null
        ? null
        : [for (final id in j['c']! as List) PlayingCard.fromId(id as int)],
    lastAction: ActionType.values.asNameMap()[j['la']],
    lastActionAmount: j['lm'] as int? ?? 0,
    lastActionWasBet: j['lb'] == true,
    handLabel: j['h'] as String? ?? '',
    won: j['w'] as int? ?? 0,
  );
}

/// A finished player and the place they took. First place is the winner.
class Standing {
  const Standing(this.place, this.player);
  final int place;
  final PlayerInfo player;
}

/// Complete, immutable picture of the table for one viewer. Other players'
/// hidden cards are simply not in here.
class TableView {
  const TableView({
    required this.config,
    required this.seats,
    this.seq = 0,
    this.handNumber = 0,
    this.phase = HandPhase.idle,
    this.street = Street.preflop,
    this.board = const [],
    this.pots = const [],
    this.potTotal = 0,
    this.button = -1,
    this.smallBlindSeat = -1,
    this.bigBlindSeat = -1,
    this.toAct = -1,
    this.turnMillisLeft = 0,
    this.turnMillisTotal = 0,
    this.legal,
    this.smallBlind = 0,
    this.bigBlind = 0,
    this.ante = 0,
    this.level = 0,
    this.handsToNextLevel = 0,
    this.heroSeat = -1,
    this.heroHand = '',
    this.results = const [],
    this.paused = false,
    this.gameOver = false,
    this.standings = const [],
  });

  final GameConfig config;

  /// One entry per seat, null when empty. Length is `config.maxSeats`.
  final List<SeatView?> seats;

  /// Increases with every change.
  final int seq;
  final int handNumber;
  final HandPhase phase;
  final Street street;
  final List<PlayingCard> board;

  /// Collected chips, main pot first. Excludes [SeatView.bet] of this street.
  final List<int> pots;

  /// Everything in play, including uncollected bets.
  final int potTotal;

  final int button;
  final int smallBlindSeat;
  final int bigBlindSeat;

  /// Seat whose turn it is, or -1.
  final int toAct;

  /// Clock of the player to act when this view was made. The total is zero
  /// when there is no clock.
  final int turnMillisLeft;
  final int turnMillisTotal;

  /// Set only when it is this viewer's turn.
  final LegalActions? legal;

  final int smallBlind;
  final int bigBlind;
  final int ante;
  final int level;

  /// Hands left before the blinds rise, counting this one. Zero if they do not.
  final int handsToNextLevel;

  /// The viewer's own seat, or -1 for a spectator.
  final int heroSeat;

  /// The viewer's best hand so far, in words.
  final String heroHand;

  /// Who won what, once [phase] is [HandPhase.complete].
  final List<PotResult> results;

  final bool paused;
  final bool gameOver;

  /// Finishing order, best first. Filled in as tournament players bust, and
  /// complete when [gameOver].
  final List<Standing> standings;

  SeatView? get hero => heroSeat < 0 ? null : seats[heroSeat];
  bool get isHeroTurn => legal != null;

  /// The viewer still has something to play for.
  bool get heroCanGoOn {
    final hero = this.hero;
    return hero != null && !gameOver && (!hero.busted || config.rebuysEnabled);
  }

  Map<String, Object?> toJson() => {
    'cfg': config.toJson(),
    'seats': [for (final s in seats) s?.toJson()],
    'q': seq,
    'hn': handNumber,
    'ph': phase.name,
    'str': street.name,
    'bd': [for (final c in board) c.id],
    'pots': pots,
    'pt': potTotal,
    'btn': button,
    'sbs': smallBlindSeat,
    'bbs': bigBlindSeat,
    'act': toAct,
    'tl': turnMillisLeft,
    'tt': turnMillisTotal,
    if (legal != null) 'lg': legal!.toJson(),
    'sb': smallBlind,
    'bb': bigBlind,
    'an': ante,
    'lv': level,
    'nl': handsToNextLevel,
    'me': heroSeat,
    'mh': heroHand,
    'res': [for (final r in results) r.toJson()],
    'pa': paused,
    'go': gameOver,
    'std': [
      for (final s in standings)
        [s.place, s.player.id, s.player.name, s.player.avatar, s.player.isBot],
    ],
  };

  /// Throws if [j] is malformed. Network code must catch that.
  factory TableView.fromJson(Map<String, Object?> j) => TableView(
    config: GameConfig.fromJson((j['cfg']! as Map).cast()),
    seats: [
      for (final s in j['seats']! as List)
        s == null ? null : SeatView.fromJson((s as Map).cast()),
    ],
    seq: j['q']! as int,
    handNumber: j['hn']! as int,
    phase: HandPhase.values.byName(j['ph']! as String),
    street: Street.values.byName(j['str']! as String),
    board: [for (final id in j['bd']! as List) PlayingCard.fromId(id as int)],
    pots: (j['pots']! as List).cast<int>(),
    potTotal: j['pt']! as int,
    button: j['btn']! as int,
    smallBlindSeat: j['sbs']! as int,
    bigBlindSeat: j['bbs']! as int,
    toAct: j['act']! as int,
    turnMillisLeft: j['tl']! as int,
    turnMillisTotal: j['tt']! as int,
    legal: j['lg'] == null
        ? null
        : LegalActions.fromJson((j['lg']! as Map).cast()),
    smallBlind: j['sb']! as int,
    bigBlind: j['bb']! as int,
    ante: j['an']! as int,
    level: j['lv']! as int,
    handsToNextLevel: j['nl']! as int,
    heroSeat: j['me']! as int,
    heroHand: j['mh']! as String,
    results: [
      for (final r in j['res']! as List) PotResult.fromJson((r as Map).cast()),
    ],
    paused: j['pa']! as bool,
    gameOver: j['go']! as bool,
    standings: [
      for (final s in (j['std']! as List).cast<List>())
        Standing(
          s[0] as int,
          PlayerInfo(
            id: s[1] as String,
            name: s[2] as String,
            avatar: s[3] as String,
            isBot: s[4] as bool,
          ),
        ),
    ],
  );
}
