import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the native half of the `flutter_webrtc` plugin, so that room
/// codes can be tested without a browser or a phone.
///
/// Two connections find each other through the session descriptions and
/// candidates that the app passes between them. If any of those gets lost or
/// mangled on the way, the data channel never opens, as in real life.
class FakeWebRtc {
  FakeWebRtc.install() {
    // The only platform that still uses the plugin.
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    _messenger
      ..setMockMethodCallHandler(_methods, _handle)
      ..setMockStreamHandler(
        const EventChannel('FlutterWebRTC.Event'),
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
  }

  static const _methods = MethodChannel('FlutterWebRTC.Method');

  static TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final Map<String, _Connection> _connections = {};

  /// Connections that were not closed.
  int get open => _connections.length;

  /// Breaks every data channel, like a phone changing networks.
  void cutAll() {
    for (final c in _connections.values.toList()) {
      c.channelState('closed');
    }
  }

  void uninstall() {
    debugDefaultTargetPlatformOverride = null;
    _messenger.setMockMethodCallHandler(_methods, null);
  }

  Future<Object?> _handle(MethodCall call) async {
    final arguments = call.arguments;
    final map = arguments is Map ? arguments : const <Object?, Object?>{};
    final c = _connections[map['peerConnectionId']];
    switch (call.method) {
      case 'createPeerConnection':
        final created = _Connection('pc${_nextId++}');
        _connections[created.id] = created;
        return {'peerConnectionId': created.id};
      case 'createDataChannel':
        c!.openChannel(map['label'] as String);
        return {'id': 1, 'label': map['label'], 'flutterId': 'channel'};
      case 'createOffer':
        return {'type': 'offer', 'sdp': 'offer of ${c!.id}'};
      case 'createAnswer':
        return {'type': 'answer', 'sdp': 'answer of ${c!.id}'};
      case 'setLocalDescription':
        final description = map['description'] as Map;
        if (!'${description['sdp']}'.endsWith(' of ${c!.id}')) {
          throw PlatformException(code: 'bad-description');
        }
        c.events?.success({
          'event': 'onCandidate',
          'candidate': {
            'candidate': 'candidate of ${c.id}',
            'sdpMid': '0',
            'sdpMLineIndex': 0,
          },
        });
      case 'setRemoteDescription':
        final description = map['description'] as Map;
        final [type, from] = '${description['sdp']}'.split(' of ');
        if (type != description['type'] || !_connections.containsKey(from)) {
          throw PlatformException(code: 'bad-description');
        }
        c!.remote = _connections[from];
        _connect(c);
      case 'addCandidate':
        final candidate = map['candidate'] as Map;
        if (candidate['sdpMid'] != '0' || candidate['sdpMLineIndex'] != 0) {
          throw PlatformException(code: 'bad-candidate');
        }
        c!.candidate = '${candidate['candidate']}'.split(' of ').last;
        _connect(c);
      case 'dataChannelSend':
        c?.remote?.channelEvent({
          'event': 'dataChannelReceiveMessage',
          'id': 1,
          'type': map['type'],
          'data': map['data'],
        });
      case 'dataChannelClose':
        c?.remote?.channelState('closed');
      case 'peerConnectionClose' || 'peerConnectionDispose':
        _connections.remove(map['peerConnectionId']);
    }
    return null;
  }

  static int _nextId = 1;

  /// Opens the channel once both sides know each other.
  void _connect(_Connection c) {
    final other = c.remote;
    if (other == null || !identical(other.remote, c)) return;
    if (c.candidate != other.id || other.candidate != c.id) return;
    for (final side in [c, other]) {
      if (side.label != null) {
        side.channelState('open');
      } else {
        side.openChannel(c.label ?? other.label!);
        side.events?.success({
          'event': 'didOpenDataChannel',
          'id': 1,
          'label': side.label,
          'flutterId': 'channel',
        });
      }
    }
  }
}

class _Connection {
  _Connection(this.id) {
    _serve('peerConnectionEvent$id', (sink) => events = sink);
  }

  final String id;
  MockStreamHandlerEventSink? events;
  MockStreamHandlerEventSink? _channel;
  String? label;
  _Connection? remote;

  /// Whose candidate has arrived.
  String? candidate;

  void openChannel(String name) {
    label = name;
    _serve('dataChannelEvent${id}channel', (sink) => _channel = sink);
  }

  /// Hands [use] the way to send events while somebody listens, and null after
  /// that. The mock closes its streams when the test ends, so by then there
  /// must be nothing left to send with.
  static void _serve(
    String name,
    void Function(MockStreamHandlerEventSink? sink) use,
  ) {
    FakeWebRtc._messenger.setMockStreamHandler(
      EventChannel('FlutterWebRTC/$name'),
      MockStreamHandler.inline(
        onListen: (_, sink) => use(sink),
        onCancel: (_) => use(null),
      ),
    );
    addTearDown(() => use(null));
  }

  /// Delivered late, as from another device and in order.
  void channelEvent(Map<String, Object?> event) =>
      Timer(const Duration(milliseconds: 1), () => _channel?.success(event));

  void channelState(String state) => channelEvent({
    'event': 'dataChannelStateChanged',
    'id': 1,
    'state': state,
  });
}
