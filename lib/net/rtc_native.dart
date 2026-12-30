import 'dart:async';

import '../services/native_library.dart';
import 'rtc.dart';
import 'rtc_plugin.dart' as plugin;

Future<RtcConnection> createRtc(RtcServers servers) async =>
    usesNativeRtc ? _NativeRtc(servers) : await plugin.createRtc(servers);

/// Android, Linux and Windows, through the library in `native`.
class _NativeRtc extends RtcConnection {
  _NativeRtc(RtcServers servers) {
    final native = _native;
    if (native == null) throw StateError('The native library is missing');
    if (!_listening) {
      _listening = true;
      native.rtcListen(_dispatch);
    }
    _id = native.rtcCreate([
      ...servers.stun,
      if (servers.turn.isNotEmpty) _withLogin(servers),
    ]);
    if (_id < 0) throw StateError('No connection could be created');
    _open[_id] = this;
  }

  // The numbers of WhEvent.
  static const _description = 1;
  static const _candidate = 2;
  static const _opened = 3;
  static const _closed = 4;
  static const _message = 5;

  static final NativeLibrary? _native = NativeLibrary.instance;
  static final Map<int, _NativeRtc> _open = {};
  static bool _listening = false;

  late final int _id;
  final _local = Completer<String>();

  /// `turn:host:port` with the user and password in it.
  static String _withLogin(RtcServers s) {
    final [scheme, rest] = s.turn.split(RegExp('(?<=^turns?):'));
    final login =
        '${Uri.encodeComponent(s.turnUser)}:'
        '${Uri.encodeComponent(s.turnPassword)}';
    return '$scheme:$login@$rest';
  }

  static void _dispatch(int id, int event, String a, String b) {
    final c = _open[id];
    if (c == null) return;
    switch (event) {
      case _description:
        if (!c._local.isCompleted) c._local.complete(a);
      case _candidate:
        c.onCandidate?.call((candidate: a, mid: b, line: 0));
      case _opened:
        c.onOpen?.call();
      case _closed:
        c.onClosed?.call();
      case _message:
        c.onMessage?.call(a);
    }
  }

  static void _check(int result) {
    if (result < 0) throw StateError('The connection refused');
  }

  Future<String> get _described =>
      _local.future.timeout(const Duration(seconds: 10));

  @override
  Future<String> offer(String label) async {
    _check(_native!.rtcOffer(_id, label));
    return await _described;
  }

  @override
  Future<String> answer(String offer) async {
    _check(_native!.rtcAccept(_id, offer, 'offer'));
    return await _described;
  }

  @override
  Future<void> acceptAnswer(String answer) async =>
      _check(_native!.rtcAccept(_id, answer, 'answer'));

  @override
  Future<void> addCandidate(RtcCandidate c) async {
    // One that makes no sense here, such as an unknown protocol, is no reason
    // to give up on the others.
    _native!.rtcAddCandidate(_id, c.candidate, c.mid);
  }

  @override
  Future<void> send(String text) async => _check(_native!.rtcSend(_id, text));

  @override
  Future<void> close() async {
    if (_open.remove(_id) != null) _native!.rtcClose(_id);
  }
}
