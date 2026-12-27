import 'dart:async';
import 'dart:math';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'peer_link.dart';
import 'room.dart';
import 'room_server.dart';
import 'signaling_client.dart';

/// Internet play: devices are introduced through a [SignalingClient] and then
/// talk directly over an encrypted WebRTC data channel.

/// STUN servers tell a device its public address, which is enough for most
/// home networks. Some mobile and company networks need a TURN relay as well,
/// which has to be your own: set TURN_URL, TURN_USER and TURN_PASSWORD with
/// `--dart-define`.
const _turnUrl = String.fromEnvironment('TURN_URL');
const _rtcConfiguration = <String, dynamic>{
  'iceServers': [
    {
      'urls': ['stun:stun.l.google.com:19302', 'stun:stun.cloudflare.com:3478'],
    },
    if (_turnUrl != '')
      {
        'urls': _turnUrl,
        'username': String.fromEnvironment('TURN_USER'),
        'credential': String.fromEnvironment('TURN_PASSWORD'),
      },
  ],
};

/// Room codes leave out characters that are easy to confuse: 0 O 1 I L.
const _codeLetters = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
const roomCodeLength = 6;

final _random = Random.secure();

String _randomText(int length) => String.fromCharCodes([
  for (var i = 0; i < length; i++)
    _codeLetters.codeUnitAt(_random.nextInt(_codeLetters.length)),
]);

/// Upper case without spaces and dashes, or null if it cannot be a room code.
String? normaliseRoomCode(String text) {
  final code = text.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  final valid =
      code.length == roomCodeLength &&
      code.split('').every(_codeLetters.contains);
  return valid ? code : null;
}

String _hostId(String code) => 'velvet-river-${code.toLowerCase()}';

/// One WebRTC connection with its data channel, on either side.
///
/// What it sends through the broker has exactly the shape of PeerJS data
/// connections, because the public broker discards everything else.
class _RtcLink extends BasePeerLink {
  _RtcLink._(this._connection, this._signal, this._id);

  /// [signal] passes messages for the other side to the broker. [id] is the
  /// same on both sides.
  static Future<_RtcLink> create(
    void Function(String type, Map<String, Object?> payload) signal, {
    required String id,
  }) async {
    final connection = await createPeerConnection(_rtcConfiguration);
    final link = _RtcLink._(connection, signal, id);
    connection
      ..onIceCandidate = (c) {
        final text = c.candidate;
        if (text == null || text.isEmpty) return;
        link._send('CANDIDATE', {
          'candidate': {
            'candidate': text,
            'sdpMid': c.sdpMid,
            'sdpMLineIndex': c.sdpMLineIndex,
          },
        });
      }
      ..onConnectionState = (state) {
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          link.close();
        }
      }
      ..onDataChannel = link._useChannel;
    return link;
  }

  final RTCPeerConnection _connection;
  final void Function(String type, Map<String, Object?> payload) _signal;
  final String _id;
  final _opened = Completer<void>();
  final List<RTCIceCandidate> _early = [];
  RTCDataChannel? _channel;
  bool _described = false;

  /// Completes when messages can flow. Never completes if the link fails, see
  /// [done].
  Future<void> get opened => _opened.future;

  void _send(String type, Map<String, Object?> payload) =>
      _signal(type, {...payload, 'type': 'data', 'connectionId': _id});

  void _useChannel(RTCDataChannel channel) {
    if (_channel != null) return;
    _channel = channel
      ..onMessage = (m) {
        if (!m.isBinary) receive(m.text);
      }
      ..onDataChannelState = _channelState;
    _channelState(channel.state);
  }

  void _channelState(RTCDataChannelState? state) {
    if (state == RTCDataChannelState.RTCDataChannelOpen) {
      if (!_opened.isCompleted) _opened.complete();
    } else if (state == RTCDataChannelState.RTCDataChannelClosed) {
      close();
    }
  }

  Future<void> sendOffer() async {
    _useChannel(
      await _connection.createDataChannel('table', RTCDataChannelInit()),
    );
    final offer = await _connection.createOffer();
    await _connection.setLocalDescription(offer);
    _send('OFFER', {
      'sdp': {'type': 'offer', 'sdp': offer.sdp},
      'label': _id,
      'reliable': true,
      'serialization': 'raw',
    });
  }

  /// Accepts the payload of an `OFFER` and answers it.
  Future<void> acceptOffer(Map<String, Object?> payload) async {
    await _accept(_description(payload, 'offer'));
    final answer = await _connection.createAnswer();
    await _connection.setLocalDescription(answer);
    _send('ANSWER', {
      'sdp': {'type': 'answer', 'sdp': answer.sdp},
    });
  }

  /// Accepts the payload of an `ANSWER`.
  Future<void> acceptAnswer(Map<String, Object?> payload) =>
      _accept(_description(payload, 'answer'));

  static RTCSessionDescription _description(
    Map<String, Object?> payload,
    String type,
  ) => RTCSessionDescription(
    (payload['sdp']! as Map<String, Object?>)['sdp']! as String,
    type,
  );

  Future<void> _accept(RTCSessionDescription description) async {
    await _connection.setRemoteDescription(description);
    _described = true;
    for (final c in _early) {
      await _connection.addCandidate(c);
    }
    _early.clear();
  }

  Future<void> addCandidate(Map<String, Object?> payload) async {
    final json = payload['candidate']! as Map<String, Object?>;
    final candidate = RTCIceCandidate(
      json['candidate'] as String?,
      json['sdpMid'] as String?,
      json['sdpMLineIndex'] as int?,
    );
    // Candidates can overtake the description they belong to.
    if (!_described) {
      if (_early.length < 64) _early.add(candidate);
    } else {
      await _connection.addCandidate(candidate);
    }
  }

  @override
  void send(String message) {
    final channel = _channel;
    if (isClosed || channel?.state != RTCDataChannelState.RTCDataChannelOpen) {
      return;
    }
    channel!.send(RTCDataChannelMessage(message)).catchError((_) => close());
  }

  @override
  Future<void> close() async {
    if (isClosed) return;
    markClosed();
    try {
      await _channel?.close();
      await _connection.close();
      await _connection.dispose();
    } catch (_) {
      // Already gone.
    }
  }
}

/// Lets guests with the room code into a [RoomServer].
class OnlineEntrance implements RoomEntrance {
  OnlineEntrance._(this._server, this._url);

  /// Starts right away and keeps trying in the background. Progress is
  /// reported to [server].
  factory OnlineEntrance.open(RoomServer server, String signalingUrl) {
    final entrance = OnlineEntrance._(server, signalingUrl);
    server
      ..setRoomCode(entrance._code)
      ..setOnline(OnlineState.connecting);
    unawaited(entrance._stayRegistered());
    return entrance;
  }

  static const _maxPending = 12;
  static const _connectTimeout = Duration(seconds: 25);

  final RoomServer _server;
  final String _url;
  final String _token = _randomText(16);
  String _code = _randomText(roomCodeLength);

  /// Connections being set up, by the guest's broker id.
  final Map<String, Future<_RtcLink>> _pending = {};
  SignalingClient? _signaling;
  Completer<void>? _wake;
  bool _closed = false;

  /// The game goes on without the broker, but nobody new can join and lost
  /// guests cannot return, so the registration is renewed whenever it drops.
  Future<void> _stayRegistered() async {
    var failures = 0;
    var wasReady = false;
    while (!_closed) {
      try {
        final signaling = await SignalingClient.connect(
          url: _url,
          id: _hostId(_code),
          token: _token,
        );
        if (_closed) {
          signaling.close();
          return;
        }
        _signaling = signaling;
        failures = 0;
        wasReady = true;
        _server.setOnline(OnlineState.ready);
        signaling.messages.listen((m) => _receive(signaling, m));
        await signaling.done;
        if (_closed) return;
        _server.setOnline(OnlineState.connecting);
      } on SignalingException catch (e) {
        if (_closed) return;
        if (e.error == SignalingError.idTaken && !wasReady) {
          _code = _randomText(roomCodeLength);
          _server.setRoomCode(_code);
        } else {
          _server.setOnline(
            OnlineState.failed,
            'The matchmaking server cannot be reached. Check the internet '
            'connection.',
          );
        }
      }
      failures++;
      final wake = _wake = Completer<void>();
      await Future.any([
        Future<void>.delayed(Duration(seconds: min(1 << failures, 20))),
        wake.future,
      ]);
    }
  }

  Future<void> _receive(SignalingClient signaling, SignalingMessage m) async {
    try {
      switch (m.type) {
        case 'OFFER':
          if (_pending.containsKey(m.from) || _pending.length >= _maxPending) {
            return;
          }
          await _answer(signaling, m.from, m.payload);
        case 'CANDIDATE':
          await (await _pending[m.from])?.addCandidate(m.payload);
      }
    } catch (_) {
      // A broken offer only affects whoever sent it.
      _abandon(m.from);
    }
  }

  Future<void> _answer(
    SignalingClient signaling,
    String guest,
    Map<String, Object?> offer,
  ) async {
    // Stored before it completes, as candidates may already be on their way.
    final link = await (_pending[guest] = _RtcLink.create(
      (type, payload) => signaling.send(type, guest, payload),
      id: offer['connectionId']! as String,
    ));
    await link.acceptOffer(offer);
    unawaited(
      Future.any([
        link.opened.then((_) => true),
        link.done.then((_) => false),
        Future.delayed(_connectTimeout, () => false),
      ]).then((opened) {
        _pending.remove(guest);
        opened && !_closed ? _server.admit(link) : link.close();
      }),
    );
  }

  @override
  Future<void> close() async {
    _closed = true;
    _wake?.complete();
    _wake = null;
    _signaling?.close();
    _pending.keys.toList().forEach(_abandon);
  }

  void _abandon(String guest) =>
      _pending.remove(guest)?.then((link) => link.close()).ignore();
}

/// Connects to the host of the room [code], which must be normalised.
Future<PeerLink> dialOnline(String code, String signalingUrl) async {
  final SignalingClient signaling;
  try {
    signaling = await SignalingClient.connect(
      url: signalingUrl,
      id: 'velvet-river-guest-${_randomText(16).toLowerCase()}',
      token: _randomText(16),
    );
  } on SignalingException {
    throw const RoomException(
      'The matchmaking server cannot be reached. Check your internet '
      'connection and try again.',
    );
  }

  final host = _hostId(code);
  _RtcLink? link;
  final noRoom = Completer<Never>();
  noRoom.future.ignore();
  try {
    final rtc = link = await _RtcLink.create(
      (type, payload) => signaling.send(type, host, payload),
      id: 'dc_${_randomText(12).toLowerCase()}',
    );
    signaling.messages.listen((m) async {
      if (m.from != host) return;
      try {
        switch (m.type) {
          case 'ANSWER':
            await rtc.acceptAnswer(m.payload);
          case 'CANDIDATE':
            await rtc.addCandidate(m.payload);
          case 'EXPIRE' when !noRoom.isCompleted:
            noRoom.completeError(
              const RoomException(
                'There is no open room with that code. Check it with the host.',
              ),
            );
        }
      } catch (_) {
        await rtc.close();
      }
    });
    await rtc.sendOffer();
    await Future.any<void>([
      rtc.opened,
      noRoom.future,
      rtc.done.then((_) => throw _unreachableHost),
      Future.delayed(const Duration(seconds: 25), () => throw _unreachableHost),
    ]);
    return rtc;
  } catch (e) {
    await link?.close();
    throw e is RoomException ? e : _unreachableHost;
  } finally {
    signaling.close();
  }
}

const _unreachableHost = RoomException(
  'The room exists but a direct connection to the host could not be made. One '
  'of the networks may be blocking it. Try another network, or join the same '
  'Wi-Fi.',
);
