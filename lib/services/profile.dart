import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/table_view.dart';
import 'store.dart';

/// The player's name and face, and the private id that lets a dropped player
/// take their own seat back.
class Profile extends ChangeNotifier {
  Profile(this._store) {
    final j = _store.read(_key);
    _name = cleanName(j.text('name'));
    _avatar = j.text('avatar');
    final known = j.text('id');
    final valid = RegExp(r'^p[a-z0-9]{23}$').hasMatch(known);
    id = valid ? known : _newId();

    final random = Random();
    var changed = !valid;
    if (!avatars.contains(_avatar)) {
      _avatar = avatars[random.nextInt(avatars.length)];
      changed = true;
    }
    if (_name.isEmpty) {
      _name = 'Guest ${100 + random.nextInt(900)}';
      changed = true;
    }
    if (changed) _save();
  }

  static const _key = 'profile';
  static const maxNameLength = 14;

  static const avatars = [
    'panda', 'tiger', 'frog', 'koala', //
    'lion', 'penguin', 'octopus', 'dog',
  ];

  final Store _store;

  late final String id;
  late String _name;
  late String _avatar;

  String get name => _name;
  String get avatar => _avatar;

  PlayerInfo get info => PlayerInfo(id: id, name: _name, avatar: _avatar);

  /// Keeps the old name when [value] has nothing printable in it.
  void rename(String value) {
    final clean = cleanName(value);
    if (clean.isEmpty || clean == _name) return;
    _name = clean;
    _changed();
  }

  void chooseAvatar(String value) {
    if (!avatars.contains(value) || value == _avatar) return;
    _avatar = value;
    _changed();
  }

  /// Trims, collapses white space and cuts to [maxNameLength] characters.
  static String cleanName(String value) {
    final clean = value
        .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return String.fromCharCodes(clean.runes.take(maxNameLength)).trim();
  }

  static String _newId() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return 'p${[for (var i = 0; i < 23; i++) chars[random.nextInt(36)]].join()}';
  }

  void _changed() {
    notifyListeners();
    _save();
  }

  void _save() =>
      _store.write(_key, {'id': id, 'name': _name, 'avatar': _avatar});
}
