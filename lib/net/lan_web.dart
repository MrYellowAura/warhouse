import 'peer_link.dart';
import 'room.dart';
import 'room_server.dart';

/// Browsers cannot listen for connections or search the network.
const bool lanSupported = false;

const _unavailable = RoomException(
  'Browsers cannot connect directly over Wi-Fi. Use the room code instead, it '
  'also works when you are on the same network.',
);

abstract final class LanEntrance {
  static Future<RoomEntrance> open(RoomServer server) => throw _unavailable;
}

Future<PeerLink> dialLan(String address) => throw _unavailable;

Stream<List<LanGame>> discoverLan() => throw _unavailable;
