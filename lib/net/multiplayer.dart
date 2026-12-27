import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../core/game_config.dart';
import '../core/table_view.dart';
import 'lan_io.dart' if (dart.library.js_interop) 'lan_web.dart' as lan_net;
import 'online.dart';
import 'room.dart';
import 'room_client.dart';
import 'room_server.dart';

export 'room.dart';

/// Entry points for multiplayer games.
abstract final class Multiplayer {
  /// Public broker used to introduce players to each other for internet games.
  /// Game traffic never passes through it. Override at build time with
  /// `--dart-define=SIGNALING_URL=wss://...` or in the settings screen.
  static const defaultSignalingUrl = String.fromEnvironment(
    'SIGNALING_URL',
    defaultValue: 'wss://0.peerjs.com/peerjs',
  );

  /// Whether this platform can host and find games directly on the Wi-Fi.
  /// Browsers cannot, they use room codes, which also work on one Wi-Fi.
  static bool get lanSupported => lan_net.lanSupported;

  /// Opens a room. Returns as soon as the room exists; internet play becomes
  /// ready later, see [HostedRoom.online]. Throws [RoomException].
  static Future<HostedRoom> host({
    required PlayerInfo me,
    required String roomName,
    required GameConfig config,
    bool lan = true,
    bool internet = true,
    String signalingUrl = defaultSignalingUrl,
  }) async {
    final useLan = lan && lanSupported;
    if (!useLan && !internet) {
      throw const RoomException('Choose at least one way for friends to join.');
    }
    final server = RoomServer(me: me, roomName: roomName, config: config);
    if (useLan) {
      try {
        server.addEntrance(await lan_net.LanEntrance.open(server));
      } on RoomException {
        if (!internet) {
          await server.close();
          rethrow;
        }
      }
    }
    if (internet) {
      server.addEntrance(OnlineEntrance.open(server, signalingUrl));
    }
    return server;
  }

  /// Joins with a room code. Case, spaces and dashes in [code] do not matter.
  /// Throws [RoomException].
  static Future<JoinedRoom> joinOnline({
    required PlayerInfo me,
    required String code,
    String signalingUrl = defaultSignalingUrl,
  }) async {
    final normal = normaliseRoomCode(code);
    if (normal == null) {
      throw const RoomException(
        'Room codes have $roomCodeLength letters and numbers.',
      );
    }
    return RoomClient.join(
      dial: () => dialOnline(normal, signalingUrl),
      me: me,
      key: _key(me, normal),
    );
  }

  /// Joins `ip` or `ip:port` on the local network. Throws [RoomException].
  static Future<JoinedRoom> joinLan({
    required PlayerInfo me,
    required String address,
  }) => RoomClient.join(
    dial: () => lan_net.dialLan(address),
    me: me,
    key: _key(me, address.trim()),
  );

  /// Games on this Wi-Fi, updated until the subscription is cancelled. Emits
  /// an empty list first. Only when [lanSupported].
  static Stream<List<LanGame>> discover() => lan_net.discoverLan();

  /// A secret that is the same each time this device joins this room, so a
  /// restarted app gets its seat back, but useless to a host elsewhere.
  static String _key(PlayerInfo me, String room) =>
      sha256.convert(utf8.encode('velvet-river|${me.id}|$room')).toString();
}
