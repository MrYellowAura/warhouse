import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'rtc.dart';

/// iPhones and iPads.
Future<RtcConnection> createRtc(RtcServers servers) async => PluginRtc._(
  await createPeerConnection({
    'iceServers': [
      {'urls': servers.stun},
      if (servers.turn.isNotEmpty)
        {
          'urls': servers.turn,
          'username': servers.turnUser,
          'credential': servers.turnPassword,
        },
    ],
  }),
);

class PluginRtc extends RtcConnection {
  PluginRtc._(this._connection) {
    _connection
      ..onIceCandidate = (c) {
        final text = c.candidate;
        if (text == null || text.isEmpty) return;
        onCandidate?.call((
          candidate: text,
          mid: c.sdpMid ?? '0',
          line: c.sdpMLineIndex ?? 0,
        ));
      }
      ..onConnectionState = (state) {
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          onClosed?.call();
        }
      }
      ..onDataChannel = _useChannel;
  }

  final RTCPeerConnection _connection;
  RTCDataChannel? _channel;

  void _useChannel(RTCDataChannel channel) {
    if (_channel != null) return;
    _channel = channel
      ..onMessage = (m) {
        if (!m.isBinary) onMessage?.call(m.text);
      }
      ..onDataChannelState = _channelState;
    _channelState(channel.state);
  }

  void _channelState(RTCDataChannelState? state) {
    if (state == RTCDataChannelState.RTCDataChannelOpen) {
      onOpen?.call();
    } else if (state == RTCDataChannelState.RTCDataChannelClosed) {
      onClosed?.call();
    }
  }

  @override
  Future<String> offer(String label) async {
    _useChannel(
      await _connection.createDataChannel(label, RTCDataChannelInit()),
    );
    final offer = await _connection.createOffer();
    await _connection.setLocalDescription(offer);
    return offer.sdp!;
  }

  @override
  Future<String> answer(String offer) async {
    await _connection.setRemoteDescription(
      RTCSessionDescription(offer, 'offer'),
    );
    final answer = await _connection.createAnswer();
    await _connection.setLocalDescription(answer);
    return answer.sdp!;
  }

  @override
  Future<void> acceptAnswer(String answer) =>
      _connection.setRemoteDescription(RTCSessionDescription(answer, 'answer'));

  @override
  Future<void> addCandidate(RtcCandidate c) =>
      _connection.addCandidate(RTCIceCandidate(c.candidate, c.mid, c.line));

  @override
  Future<void> send(String text) async {
    final channel = _channel;
    if (channel?.state != RTCDataChannelState.RTCDataChannelOpen) return;
    await channel!.send(RTCDataChannelMessage(text));
  }

  @override
  Future<void> close() async {
    await _channel?.close();
    await _connection.close();
    await _connection.dispose();
  }
}
