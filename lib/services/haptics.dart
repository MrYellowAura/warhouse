import 'package:flutter/services.dart';

import 'settings.dart';

/// Short vibrations, when the player wants them.
class Haptics {
  const Haptics(this._settings);
  final Settings _settings;

  void light() => _run(HapticFeedback.selectionClick);
  void action() => _run(HapticFeedback.lightImpact);
  void yourTurn() => _run(HapticFeedback.mediumImpact);
  void win() => _run(HapticFeedback.heavyImpact);

  void _run(Future<void> Function() feedback) {
    if (_settings.haptics) feedback().ignore();
  }
}
