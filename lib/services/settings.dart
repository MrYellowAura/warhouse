import 'package:flutter/foundation.dart';

import '../app/palette.dart';
import '../net/multiplayer.dart';
import 'store.dart';

/// Whether the chosen colour is shown in its dark or light version.
enum ThemeShade {
  dark('Dark'),
  light('Light'),
  system('Like device');

  const ThemeShade(this.label);
  final String label;
}

/// The cloth on the tables.
enum TableTheme {
  auto('Like theme'),
  garnet('Burgundy'),
  classic('Green'),
  river('Teal'),
  midnight('Navy'),
  charcoal('Black');

  const TableTheme(this.label);
  final String label;
}

enum CardBack {
  garnet('Burgundy'),
  river('Teal'),
  midnight('Navy'),
  brass('Gold');

  const CardBack(this.label);
  final String label;

  String get asset => 'assets/cards/backs/$name.webp';
}

enum AnimationPace {
  normal('Normal', 1),
  quick('Quick', 0.6),
  off('Off', 0);

  const AnimationPace(this.label, this.factor);
  final String label;

  /// Multiplies every animation's length.
  final double factor;
}

/// What the player has chosen on the settings screen.
class Settings extends ChangeNotifier {
  Settings(this._store) {
    final j = _store.read(_key);
    _sound = j.flag('sound', fallback: true);
    _music = j.flag('music', fallback: false);
    _haptics = j.flag('haptics', fallback: true);
    _fourColour = j.flag('fourColour', fallback: false);
    _confirmAllIn = j.flag('confirmAllIn', fallback: true);
    _colour = j.option('theme', ThemeColour.values, ThemeColour.burgundy);
    _shade = j.option('shade', ThemeShade.values, ThemeShade.dark);
    _lite = j.flag('lite', fallback: false);
    _cardBack = j.option('cardBack', CardBack.values, CardBack.garnet);
    _tableTheme = j.option('tableTheme', TableTheme.values, TableTheme.auto);
    _pace = j.option('pace', AnimationPace.values, AnimationPace.normal);
    _signalingUrl = j.text('signalingUrl');
  }

  static const _key = 'settings';
  final Store _store;

  late bool _sound;
  late bool _music;
  late bool _haptics;
  late bool _fourColour;
  late bool _confirmAllIn;
  late ThemeColour _colour;
  late ThemeShade _shade;
  late bool _lite;
  late CardBack _cardBack;
  late TableTheme _tableTheme;
  late AnimationPace _pace;
  late String _signalingUrl;

  bool get sound => _sound;
  set sound(bool v) => _set(() => _sound = v);

  bool get music => _music;
  set music(bool v) => _set(() => _music = v);

  bool get haptics => _haptics;
  set haptics(bool v) => _set(() => _haptics = v);

  /// Blue diamonds and green clubs.
  bool get fourColour => _fourColour;
  set fourColour(bool v) => _set(() => _fourColour = v);

  /// Ask before putting the whole stack in.
  bool get confirmAllIn => _confirmAllIn;
  set confirmAllIn(bool v) => _set(() => _confirmAllIn = v);

  ThemeColour get colour => _colour;
  set colour(ThemeColour v) => _set(() => _colour = v);

  ThemeShade get shade => _shade;
  set shade(ThemeShade v) => _set(() => _shade = v);

  /// Leaves out shadows and textures, for slow devices.
  bool get lite => _lite;
  set lite(bool v) => _set(() => _lite = v);

  CardBack get cardBack => _cardBack;
  set cardBack(CardBack v) => _set(() => _cardBack = v);

  TableTheme get tableTheme => _tableTheme;
  set tableTheme(TableTheme v) => _set(() => _tableTheme = v);

  AnimationPace get pace => _pace;
  set pace(AnimationPace v) => _set(() => _pace = v);

  /// The player's own signaling server, or empty for the built-in one.
  String get customSignalingUrl => _signalingUrl;
  set customSignalingUrl(String v) => _set(() => _signalingUrl = v.trim());

  /// The signaling server to use.
  String get signalingUrl =>
      _signalingUrl.isEmpty ? Multiplayer.defaultSignalingUrl : _signalingUrl;

  /// Problem with [url] as a signaling server, or null when it can be used.
  static String? signalingUrlProblem(String url) {
    if (url.trim().isEmpty) return null;
    final uri = Uri.tryParse(url.trim());
    final ok =
        uri != null &&
        (uri.isScheme('ws') || uri.isScheme('wss')) &&
        uri.host.isNotEmpty;
    return ok ? null : 'Use an address that starts with wss:// or ws://';
  }

  void _set(void Function() change) {
    change();
    notifyListeners();
    _store.write(_key, {
      'sound': _sound,
      'music': _music,
      'haptics': _haptics,
      'fourColour': _fourColour,
      'confirmAllIn': _confirmAllIn,
      'theme': _colour.name,
      'shade': _shade.name,
      'lite': _lite,
      'cardBack': _cardBack.name,
      'tableTheme': _tableTheme.name,
      'pace': _pace.name,
      'signalingUrl': _signalingUrl,
    });
  }
}
