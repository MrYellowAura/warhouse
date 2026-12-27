import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

/// Connection to the broker that introduces two devices to each other. Speaks
/// the PeerJS server protocol, so it works with the public PeerJS broker, a
/// self-hosted `peerjs-server`, and `tool/signaling_server` in this repository.
///
/// It only carries connection offers. Once the devices are connected, the game
/// runs directly between them.
class SignalingClient {
  SignalingClient._(this._channel) {
    // Failures also arrive through the stream, which is where they are handled.
    _channel.ready.ignore();
    _channel.sink.done.ignore();
    _subscription = _channel.stream.listen(
      _receive,
      onError: (_) => _end(),
      onDone: _end,
    );
  }

  static const _openTimeout = Duration(seconds: 10);
  static const _heartbeatInterval = Duration(seconds: 5);

  /// Registers as [id]. [token] proves ownership of the id when reconnecting.
  /// Throws [SignalingException].
  static Future<SignalingClient> connect({
    required String url,
    required String id,
    required String token,
  }) async {
    final base = Uri.tryParse(url);
    if (base == null || !(base.isScheme('ws') || base.isScheme('wss'))) {
      throw const SignalingException(SignalingError.unreachable);
    }
    final channel = WebSocketChannel.connect(
      base.replace(
        queryParameters: {
          'key': 'peerjs',
          'id': id,
          'token': token,
          'version': '1.5.4',
        },
      ),
    );
    final client = SignalingClient._(channel);
    try {
      await client._opened.future.timeout(_openTimeout);
    } on TimeoutException {
      client.close();
      throw const SignalingException(SignalingError.unreachable);
    } on SignalingException {
      client.close();
      rethrow;
    }
    return client;
  }

  final WebSocketChannel _channel;
  late final StreamSubscription<Object?> _subscription;
  final _opened = Completer<void>();
  final _done = Completer<void>();
  final _messages = StreamController<SignalingMessage>();
  Timer? _heartbeat;

  /// Listen once. Messages are kept until then.
  Stream<SignalingMessage> get messages => _messages.stream;

  /// Completes when the broker connection ends for any reason.
  Future<void> get done => _done.future;

  void _receive(Object? data) {
    final Map<String, Object?> json;
    try {
      json = jsonDecode(data! as String) as Map<String, Object?>;
    } catch (_) {
      return;
    }
    switch (json['type']) {
      case 'OPEN':
        if (_opened.isCompleted) return;
        _opened.complete();
        _heartbeat = Timer.periodic(
          _heartbeatInterval,
          (_) => _add({'type': 'HEARTBEAT'}),
        );
      case 'ID-TAKEN':
        _fail(SignalingError.idTaken);
      case 'ERROR' || 'INVALID-KEY':
        _fail(SignalingError.unreachable);
      case final String type:
        _messages.add(
          SignalingMessage(
            type: type,
            from: json['src'] as String? ?? '',
            payload: switch (json['payload']) {
              final Map<String, Object?> p => p,
              _ => const {},
            },
          ),
        );
    }
  }

  void _fail(SignalingError error) {
    if (!_opened.isCompleted) {
      _opened.completeError(SignalingException(error));
    } else {
      close();
    }
  }

  void send(String type, String to, Map<String, Object?> payload) =>
      _add({'type': type, 'dst': to, 'payload': payload});

  void _add(Map<String, Object?> message) {
    if (!_done.isCompleted) _channel.sink.add(jsonEncode(message));
  }

  void _end() {
    if (_done.isCompleted) return;
    _done.complete();
    _heartbeat?.cancel();
    _messages.close();
    if (!_opened.isCompleted) {
      _opened.completeError(
        const SignalingException(SignalingError.unreachable),
      );
    }
  }

  void close() {
    _subscription.cancel();
    _channel.sink.close();
    _end();
  }
}

class SignalingMessage {
  const SignalingMessage({
    required this.type,
    required this.from,
    required this.payload,
  });

  final String type;
  final String from;
  final Map<String, Object?> payload;
}

enum SignalingError { unreachable, idTaken }

class SignalingException implements Exception {
  const SignalingException(this.error);
  final SignalingError error;
}
