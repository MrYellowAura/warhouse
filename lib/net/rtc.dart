import 'rtc_native.dart' if (dart.library.js_interop) 'rtc_web.dart' as impl;

/// How to find a way through home routers.
class RtcServers {
  const RtcServers({
    required this.stun,
    this.turn = '',
    this.turnUser = '',
    this.turnPassword = '',
  });

  final List<String> stun;

  /// A relay for networks that allow nothing else, or empty.
  final String turn;
  final String turnUser;
  final String turnPassword;
}

typedef RtcCandidate = ({String candidate, String mid, int line});

/// One WebRTC connection with one text channel, whatever provides it.
abstract class RtcConnection {
  static Future<RtcConnection> create(RtcServers servers) =>
      impl.createRtc(servers);

  /// A way to reach this device, for the other side.
  void Function(RtcCandidate candidate)? onCandidate;
  void Function()? onOpen;
  void Function()? onClosed;
  void Function(String text)? onMessage;

  /// Begins a connection and returns the session description to send.
  Future<String> offer(String label);

  /// Takes the other side's offer and returns the answer to it.
  Future<String> answer(String offer);
  Future<void> acceptAnswer(String answer);
  Future<void> addCandidate(RtcCandidate candidate);

  /// Throws when it cannot be sent.
  Future<void> send(String text);
  Future<void> close();
}
