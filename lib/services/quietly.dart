import 'package:flutter/foundation.dart';

/// Runs [action] and swallows every failure on purpose: a missing file, a
/// blocked browser or a device without audio must never disturb a game.
Future<void> quietly(Future<void> Function() action) async {
  try {
    await action();
  } on Object catch (e) {
    debugPrint('Audio: $e');
  }
}
