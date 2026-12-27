import 'package:flutter/foundation.dart';

import '../core/table_view.dart';
import '../game/table_host.dart';
import 'profile.dart';
import 'store.dart';

/// The single player game that was not played to its end, if there is one.
///
/// It is written after every move, because phones close apps in the background
/// without a warning. It goes on from the very same cards, so leaving is no way
/// out of a bad hand.
class SavedGame extends ChangeNotifier {
  SavedGame(this._store, this._profile) {
    final host = restore();
    _view = host?.viewFor(_profile.id);
    host?.dispose();
  }

  static const _key = 'game';

  /// Raise this when an update changes the format or the meaning of a saved
  /// game. Games saved by other versions are dropped.
  static const _version = 1;

  final Store _store;
  final Profile _profile;

  TableView? _view;

  /// The table as the player left it, or null when there is nothing to go on
  /// with.
  TableView? get view => _view;

  /// The game itself, ready to start, or null when there is none.
  TableHost? restore() {
    final j = _store.read(_key);
    if (j.integer('version') != _version) return null;
    try {
      final host = TableHost.fromJson(j.child('game').map, me: _profile.info);
      if (host.viewFor(_profile.id).heroCanGoOn) return host;
      host.dispose();
    } on Object catch (e) {
      debugPrint('Ignoring a damaged game: $e');
    }
    return null;
  }

  /// Remembers [host] as it is now, or forgets it once it is over for the
  /// player.
  void keep(TableHost host) {
    final view = host.viewFor(_profile.id);
    // Nothing has been dealt yet, so there is nothing to lose.
    if (view.handNumber == 0) return;
    final goesOn = view.heroCanGoOn;
    if (!goesOn && _view == null) return;
    _view = goesOn ? view : null;
    _store.write(_key, {
      if (goesOn) ...{'version': _version, 'game': host.toJson(_profile.id)},
    });
    notifyListeners();
  }
}
