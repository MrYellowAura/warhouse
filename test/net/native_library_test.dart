@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:war_house/net/rtc.dart';
import 'package:war_house/services/native_library.dart';
import 'package:war_house/services/sfx.dart';

/// The native library of the desktop versions, once it has been built.
void main() {
  final library = File('build/desktop-cache/native/linux/libwarhouse_native.so')
      .absolute
      .path;
  final Object skip = File(library).existsSync()
      ? false
      : 'tool/desktop/build.sh has not been run';

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    NativeLibrary.testPath = library;
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<(RtcConnection, RtcConnection)> connect() async {
    const servers = RtcServers(stun: []);
    final a = await RtcConnection.create(servers);
    final b = await RtcConnection.create(servers);
    final opened = [Completer<void>(), Completer<void>()];
    // As over the network, candidates may overtake the descriptions.
    final early = (<RtcCandidate>[], <RtcCandidate>[]);
    var described = false;
    a.onCandidate = (c) =>
        described ? unawaited(b.addCandidate(c)) : early.$1.add(c);
    b.onCandidate = (c) =>
        described ? unawaited(a.addCandidate(c)) : early.$2.add(c);
    a.onOpen = opened[0].complete;
    b.onOpen = opened[1].complete;
    await a.acceptAnswer(await b.answer(await a.offer('table')));
    described = true;
    for (final c in early.$1) {
      await b.addCandidate(c);
    }
    for (final c in early.$2) {
      await a.addCandidate(c);
    }
    await Future.wait(opened.map((c) => c.future))
        .timeout(const Duration(seconds: 10));
    return (a, b);
  }

  test(
    'two players connect, talk and part',
    () async {
      final (a, b) = await connect();
      final toA = <String>[];
      final toB = <String>[];
      final closed = Completer<void>();
      a.onMessage = toA.add;
      b
        ..onMessage = toB.add
        ..onClosed = () {
          if (!closed.isCompleted) closed.complete();
        };
      final long = 'x' * 60000;
      await a.send('Grüße ♠ 🂡');
      await a.send(long);
      for (var i = 0; i < 500; i++) {
        await b.send('$i');
      }
      while (toB.length < 2 || toA.length < 500) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(toB, ['Grüße ♠ 🂡', long]);
      expect(toA, [for (var i = 0; i < 500; i++) '$i']);

      await a.close();
      await closed.future.timeout(const Duration(seconds: 20));
      await expectLater(a.send('gone'), throwsStateError);
      await b.close();
      await b.close();
    },
    skip: skip,
    timeout: const Timeout(Duration(seconds: 40)),
  );

  test('nonsense from the other side does no harm', () async {
    final c = await RtcConnection.create(const RtcServers(stun: []));
    await expectLater(c.answer('not a session'), throwsStateError);
    await c.addCandidate((candidate: 'rubbish', mid: '0', line: 0));
    await c.close();
  }, skip: skip);

  test('every sound can be decoded', () {
    final native = NativeLibrary.instance!;
    if (native.audioOpen() != 0) {
      markTestSkipped('no sound card');
      return;
    }
    for (final sfx in Sfx.values) {
      final file = File('assets/${sfx.asset}').readAsBytesSync();
      // Volume zero: nobody has to hear the tests.
      final id = native.audioLoad(file, voices: sfx.voices, volume: 0);
      expect(id, isNonNegative, reason: sfx.name);
      native.audioPlay(id);
    }
    expect(native.audioLoad(Uint8List(10), voices: 1, volume: 0), -1);
    final music = File('assets/$musicAsset').readAsBytesSync();
    expect(native.audioLoadMusic(music, volume: 0), 0);
    native
      ..audioSetMusic(1)
      ..audioSetMusic(0)
      ..audioRest()
      ..audioPlay(0)
      ..audioClose()
      ..audioPlay(0);
  }, skip: skip);
}
