import 'dart:async';
import 'dart:convert';

import 'package:velvet_river/core/table_view.dart';
import 'package:velvet_river/net/peer_link.dart';
import 'package:velvet_river/net/protocol.dart';
import 'package:velvet_river/net/room_server.dart';

/// Time for messages over in-memory links to arrive and be answered.
Future<void> settle([int milliseconds = 20]) =>
    Future.delayed(Duration(milliseconds: milliseconds));

/// A guest key made from [name], long enough to be accepted.
String keyOf(String name) => name.padRight(32, '-');

/// A guest that speaks the protocol by hand, so that it can also misbehave.
class RawGuest {
  RawGuest(this.link, this.name) {
    link.messages.listen((text) {
      raw.add(text);
      received.add(jsonDecode(text) as Map<String, Object?>);
    });
    link.done.then((_) => closed = true);
  }

  /// Connects to [server] in memory without saying anything.
  factory RawGuest.connect(RoomServer server, [String name = 'Nobody']) {
    final (guest, host) = MemoryLink.pair();
    server.admit(host);
    return RawGuest(guest, name);
  }

  /// Connects and introduces itself.
  static Future<RawGuest> join(RoomServer server, String name) async {
    final guest = RawGuest.connect(server, name)..hello(name);
    await settle();
    return guest;
  }

  final PeerLink link;
  final String name;
  final List<String> raw = [];
  final List<Map<String, Object?>> received = [];
  bool closed = false;

  void send(Map<String, Object?> message) => link.send(jsonEncode(message));

  void hello(String name, {String? key, Object? version = Protocol.version}) =>
      send({
        'k': 'hello',
        'v': version,
        'key': key ?? keyOf(name),
        'name': name,
        'avatar': 'frog',
      });

  Iterable<Map<String, Object?>> of(String kind) =>
      received.where((m) => m['k'] == kind);

  bool get welcomed => of('welcome').isNotEmpty;
  String get id => of('welcome').last['id']! as String;

  /// Why the host refused or closed this link, or null.
  String? get rejection {
    for (final m in received) {
      if (m['k'] == 'refuse' || m['k'] == 'closed') {
        return m['reason']! as String;
      }
    }
    return null;
  }

  TableView get view =>
      TableView.fromJson(of('table').last['view']! as Map<String, Object?>);
}
