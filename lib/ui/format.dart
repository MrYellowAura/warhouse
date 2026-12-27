/// Text for chip amounts.
abstract final class Chips {
  /// `12,500`
  static String full(int amount) {
    final digits = amount.abs().toString();
    final out = StringBuffer(amount < 0 ? '-' : '');
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return out.toString();
  }

  /// Exact below 100,000, then `125K`, `1.25M`, `3.4B`.
  static String short(int amount) => switch (amount.abs()) {
    < 100000 => full(amount),
    < 1000000 => '${_trim(amount / 1000, 1)}K',
    < 1000000000 => '${_trim(amount / 1000000, 2)}M',
    _ => '${_trim(amount / 1000000000, 2)}B',
  };

  /// Exact below 10,000. For bets and blinds, where space is tight.
  static String compact(int amount) => amount.abs() < 10000
      ? full(amount)
      : amount.abs() < 1000000
      ? '${_trim(amount / 1000, 1)}K'
      : short(amount);

  // Cut, not rounded, so nobody is shown chips they do not have.
  static String _trim(double value, int decimals) {
    final scale = decimals == 1 ? 10 : 100;
    final cut = (value * scale).truncate() / scale;
    final text = cut.toStringAsFixed(decimals);
    return text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;
  }
}

/// `1st`, `2nd`, `11th`.
String ordinal(int n) {
  final suffix = switch (n % 100) {
    11 || 12 || 13 => 'th',
    _ => switch (n % 10) {
      1 => 'st',
      2 => 'nd',
      3 => 'rd',
      _ => 'th',
    },
  };
  return '$n$suffix';
}

/// `1 hand`, `3 hands`.
String count(int n, String noun) =>
    '${Chips.full(n)} $noun${n == 1 ? '' : 's'}';
