import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'rtc.dart';

/// Browsers, which can do all of this by themselves.
Future<RtcConnection> createRtc(RtcServers servers) async => _WebRtc(servers);

class _WebRtc extends RtcConnection {
  _WebRtc(RtcServers servers)
    : _connection = web.RTCPeerConnection(
        web.RTCConfiguration(
          iceServers: [
            web.RTCIceServer(urls: [for (final s in servers.stun) s.toJS].toJS),
            if (servers.turn.isNotEmpty)
              web.RTCIceServer(
                urls: servers.turn.toJS,
                username: servers.turnUser,
                credential: servers.turnPassword,
              ),
          ].toJS,
        ),
      ) {
    _connection
      ..onicecandidate = (web.RTCPeerConnectionIceEvent e) {
        final c = e.candidate;
        if (c == null || c.candidate.isEmpty) return;
        onCandidate?.call((
          candidate: c.candidate,
          mid: c.sdpMid ?? '0',
          line: c.sdpMLineIndex ?? 0,
        ));
      }.toJS
      ..onconnectionstatechange = (web.Event _) {
        final state = _connection.connectionState;
        if (state == 'failed' || state == 'closed') onClosed?.call();
      }.toJS
      ..ondatachannel = (web.RTCDataChannelEvent e) {
        _useChannel(e.channel);
      }.toJS;
  }

  final web.RTCPeerConnection _connection;
  web.RTCDataChannel? _channel;

  void _useChannel(web.RTCDataChannel channel) {
    if (_channel != null) return;
    _channel = channel
      ..onmessage = (web.MessageEvent e) {
        final data = e.data;
        if (data.isA<JSString>()) onMessage?.call((data! as JSString).toDart);
      }.toJS
      ..onopen = (web.Event _) {
        onOpen?.call();
      }.toJS
      ..onclose = (web.Event _) {
        onClosed?.call();
      }.toJS;
    if (channel.readyState == 'open') onOpen?.call();
  }

  static web.RTCSessionDescriptionInit _description(String type, String sdp) =>
      web.RTCSessionDescriptionInit(type: type, sdp: sdp);

  @override
  Future<String> offer(String label) async {
    _useChannel(_connection.createDataChannel(label));
    final offer = (await _connection.createOffer().toDart)!;
    await _connection
        .setLocalDescription(
          web.RTCLocalSessionDescriptionInit(type: 'offer', sdp: offer.sdp),
        )
        .toDart;
    return offer.sdp;
  }

  @override
  Future<String> answer(String offer) async {
    await _connection.setRemoteDescription(_description('offer', offer)).toDart;
    final answer = (await _connection.createAnswer().toDart)!;
    await _connection
        .setLocalDescription(
          web.RTCLocalSessionDescriptionInit(type: 'answer', sdp: answer.sdp),
        )
        .toDart;
    return answer.sdp;
  }

  @override
  Future<void> acceptAnswer(String answer) =>
      _connection.setRemoteDescription(_description('answer', answer)).toDart;

  @override
  Future<void> addCandidate(RtcCandidate c) async {
    try {
      await _connection
          .addIceCandidate(
            web.RTCIceCandidateInit(
              candidate: c.candidate,
              sdpMid: c.mid,
              sdpMLineIndex: c.line,
            ),
          )
          .toDart;
    } on Object {
      // One that makes no sense here is no reason to give up on the others.
    }
  }

  @override
  Future<void> send(String text) async {
    final channel = _channel;
    if (channel?.readyState == 'open') channel!.send(text.toJS);
  }

  @override
  Future<void> close() async {
    _channel?.close();
    _connection.close();
  }
}
