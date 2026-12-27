import '../table_event.dart';

/// Habits of one opponent, learned from what everybody at the table can see.
/// Each rate starts at a typical value and moves as evidence comes in.
class OpponentRead {
  int _hands = 0;
  int _entered = 0;
  int _aggressive = 0;
  int _passive = 0;
  int _facedBets = 0;
  int _foldedToBets = 0;

  static const typicalLooseness = 0.35;
  static const typicalAggression = 0.45;
  static const typicalFolding = 0.45;

  static double _rate(int hits, int total, double typical) =>
      (hits + typical * 8) / (total + 8);

  /// How often they put chips in before the flop by choice.
  double get looseness => _rate(_entered, _hands, typicalLooseness);

  /// How often they bet or raise rather than check or call.
  double get aggression =>
      _rate(_aggressive, _aggressive + _passive, typicalAggression);

  /// How often they fold to a bet after the flop.
  double get folding => _rate(_foldedToBets, _facedBets, typicalFolding);
}

/// Collects an [OpponentRead] per player from public table events.
class OpponentReads {
  final Map<String, OpponentRead> _reads = {};
  final Set<String> _enteredThisHand = {};
  bool _preflop = true;

  OpponentRead operator [](String playerId) =>
      _reads.putIfAbsent(playerId, OpponentRead.new);

  /// [playerAt] maps a seat to the id of the player in it, if any.
  void observe(TableEvent event, String? Function(int seat) playerAt) {
    switch (event.type) {
      case TableEventType.handStarted:
        _preflop = true;
        _enteredThisHand.clear();
        return;
      case TableEventType.streetDealt:
        _preflop = false;
        return;
      default:
    }
    final id = event.seat < 0 ? null : playerAt(event.seat);
    if (id == null) return;
    final read = this[id];
    switch (event.type) {
      case TableEventType.blindPosted || TableEventType.antePosted:
        break;
      case TableEventType.holeDealt:
        // Sent once per card, so count each hand on its first one.
        if (_enteredThisHand.add('dealt:$id')) read._hands++;
      case TableEventType.fold:
        if (!_preflop) {
          read._facedBets++;
          read._foldedToBets++;
        }
      case TableEventType.check:
        if (!_preflop) read._passive++;
      case TableEventType.call:
        _enter(id, read);
        read._passive++;
        if (!_preflop) read._facedBets++;
      case TableEventType.bet || TableEventType.raise:
        _enter(id, read);
        read._aggressive++;
        if (!_preflop && event.type == TableEventType.raise) read._facedBets++;
      default:
        break;
    }
  }

  void _enter(String id, OpponentRead read) {
    if (_preflop && _enteredThisHand.add(id)) read._entered++;
  }
}
