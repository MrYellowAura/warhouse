enum ActionType { fold, check, call, raise }

/// What a player wants to do. A bet is a [ActionType.raise] when nothing has
/// been bet yet, and going all-in is a call or raise for the whole stack.
class PlayerAction {
  const PlayerAction._(this.type, [this.raiseTo = 0]);

  static const fold = PlayerAction._(ActionType.fold);
  static const check = PlayerAction._(ActionType.check);
  static const call = PlayerAction._(ActionType.call);

  /// Raise so that this player's total bet for the street becomes [raiseTo].
  const PlayerAction.raise(int raiseTo) : this._(ActionType.raise, raiseTo);

  final ActionType type;
  final int raiseTo;

  Map<String, Object?> toJson() => {
    't': type.name,
    if (type == ActionType.raise) 'to': raiseTo,
  };

  /// Returns null for malformed input.
  static PlayerAction? tryParse(Object? json) {
    if (json is! Map) return null;
    final to = json['to'];
    return switch (json['t']) {
      'fold' => fold,
      'check' => check,
      'call' => call,
      'raise' when to is int && to > 0 => PlayerAction.raise(to),
      _ => null,
    };
  }

  @override
  bool operator ==(Object other) =>
      other is PlayerAction && other.type == type && other.raiseTo == raiseTo;

  @override
  int get hashCode => Object.hash(type, raiseTo);

  @override
  String toString() =>
      type == ActionType.raise ? 'raise to $raiseTo' : type.name;
}

/// The choices open to the player whose turn it is.
class LegalActions {
  const LegalActions({
    required this.canCheck,
    required this.callAmount,
    required this.canRaise,
    required this.minRaiseTo,
    required this.maxRaiseTo,
    required this.isBet,
    required this.allInTo,
    required this.potAfterCall,
    required this.currentBet,
  });

  /// True when there is nothing to call. Folding is always allowed.
  final bool canCheck;

  /// Chips needed to call, already capped at the player's stack.
  final int callAmount;

  bool get canCall => callAmount > 0;

  /// When false, [minRaiseTo] and [maxRaiseTo] are zero.
  final bool canRaise;
  final int minRaiseTo;
  final int maxRaiseTo;

  /// The raise would be the first bet of the street, so label it "Bet".
  final bool isBet;

  /// The street total that commits the whole stack. A raise to this amount,
  /// when allowed, is an all-in.
  final int allInTo;

  /// Size of the pot after this player calls, the base for pot-sized raises.
  final int potAfterCall;

  /// The bet to match on this street.
  final int currentBet;

  /// The legal raise nearest to [fraction] of the pot, for bet-size shortcuts.
  int raiseToForPot(double fraction) => canRaise
      ? (currentBet + (potAfterCall * fraction).round()).clamp(
          minRaiseTo,
          maxRaiseTo,
        )
      : 0;

  Map<String, Object?> toJson() => {
    'check': canCheck,
    'call': callAmount,
    'raise': canRaise,
    'min': minRaiseTo,
    'max': maxRaiseTo,
    'bet': isBet,
    'allIn': allInTo,
    'pac': potAfterCall,
    'cur': currentBet,
  };

  factory LegalActions.fromJson(Map<String, Object?> j) => LegalActions(
    canCheck: j['check']! as bool,
    callAmount: j['call']! as int,
    canRaise: j['raise']! as bool,
    minRaiseTo: j['min']! as int,
    maxRaiseTo: j['max']! as int,
    isBet: j['bet']! as bool,
    allInTo: j['allIn']! as int,
    potAfterCall: j['pac']! as int,
    currentBet: j['cur']! as int,
  );
}

class IllegalActionException implements Exception {
  const IllegalActionException(this.message);
  final String message;

  @override
  String toString() => 'IllegalActionException: $message';
}
