import 'package:flutter/foundation.dart';

import '../core/blackjack/blackjack.dart';
import 'store.dart';

/// The blackjack table, kept on the device with its chips, rules and cards.
///
/// It is written after every move, so closing the app is no way out of a bad
/// hand.
class BlackjackStore {
  BlackjackStore(this._store);

  static const _key = 'blackjack';

  /// Raise this when the format or the meaning of a saved table changes.
  static const _version = 1;

  final Store _store;

  /// The table as it was left, or a new one.
  Blackjack load() {
    final j = _store.read(_key);
    if (j.integer('version') == _version) {
      try {
        return Blackjack.fromJson(j.child('table').map);
      } on Object catch (e) {
        debugPrint('Ignoring a damaged blackjack table: $e');
      }
    }
    return Blackjack();
  }

  void save(Blackjack table) =>
      _store.write(_key, {'version': _version, 'table': table.toJson()});
}
