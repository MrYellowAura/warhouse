import 'dart:convert';

import '../core/room_rules.dart';
import '../core/table_view.dart';
import 'room.dart';

/// The messages exchanged between host and guests: JSON objects whose `k` says
/// what they are.
///
/// Guest to host: `hello`, `emote`, `ping`, `bye`, and the moves of the game:
/// `act`, `rebuy`, `away` in poker, `bet`, `move` in blackjack, `say`, `lock`,
/// `open` in The Truce.
/// Host to guest: `welcome`, `refuse`, `lobby`, `table`, `pong`, `closed`.
abstract final class Protocol {
  /// Raise when messages change in a way older versions cannot handle.
  static const version = 2;

  /// Longest message a host accepts from a guest.
  static const maxGuestMessage = 4096;

  /// Guests ping this often. A side that hears nothing for [silenceLimit]
  /// treats the link as dead.
  static const pingInterval = Duration(seconds: 4);
  static const silenceLimit = Duration(seconds: 15);

  static String encode(String kind, [Map<String, Object?> body = const {}]) =>
      jsonEncode({'k': kind, ...body});

  /// Returns null unless [text] is a JSON object.
  static Map<String, Object?>? decode(String text) {
    try {
      final json = jsonDecode(text);
      return json is Map<String, Object?> ? json : null;
    } on FormatException {
      return null;
    }
  }

  static const maxNameLength = 14;
  static const maxRoomNameLength = 28;

  static final _unprintable = RegExp(
    r'[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u2028-\u202E\u2060-\u206F\uFEFF]',
  );
  static final _avatar = RegExp(r'^[a-z]{1,16}$');

  /// Makes text typed by somebody else safe to lay out.
  static String cleanText(Object? value, int maxLength, String fallback) {
    if (value is! String) return fallback;
    final text = value
        .replaceAll(_unprintable, '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.isEmpty) return fallback;
    return String.fromCharCodes(text.runes.take(maxLength)).trim();
  }

  static String cleanAvatar(Object? value) =>
      value is String && _avatar.hasMatch(value) ? value : 'panda';

  static Map<String, Object?> lobbyToJson(LobbyState s) => {
    'name': s.roomName,
    'code': s.roomCode,
    'game': s.game.name,
    'cfg': s.config.toJson(),
    'started': s.started,
    'players': [
      for (final p in s.players)
        {
          'id': p.info.id,
          'n': p.info.name,
          'av': p.info.avatar,
          if (p.info.isBot) 'bot': true,
          if (p.isHost) 'host': true,
          if (!p.connected) 'dc': true,
        },
    ],
  };

  /// Throws if [j] is malformed.
  static LobbyState lobbyFromJson(Map<String, Object?> j) => LobbyState(
    roomName: cleanText(j['name'], maxRoomNameLength, 'Game night'),
    roomCode: j['code']! as String,
    config: RoomRules.fromJson(j['game'], (j['cfg']! as Map).cast()),
    started: j['started']! as bool,
    players: [
      for (final p in (j['players']! as List).cast<Map>())
        LobbyPlayer(
          info: PlayerInfo(
            id: p['id'] as String,
            name: cleanText(p['n'], maxNameLength, 'Player'),
            avatar: cleanAvatar(p['av']),
            isBot: p['bot'] == true,
          ),
          isHost: p['host'] == true,
          connected: p['dc'] != true,
        ),
    ],
  );
}
