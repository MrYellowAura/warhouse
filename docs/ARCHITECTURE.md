# War House: architecture

Texas Hold'em, blackjack and The Truce for Android, iOS, the web, Linux and Windows. Poker is played against
bots or peer to peer (same Wi-Fi or over the internet, host + join), blackjack against the house.
Play chips only: no accounts, no purchases, no real money.

## 1. Layers

```
ui/  ->  game/TableSession (abstract)  <-  LocalSession (single player and the host's own seat)
                                       <-  RemoteSession (net/, a guest)
game/TableHost (authoritative loop: pacing, clocks, bots, seats)  ->  core/PokerTable (pure rules)
net/HostedRoom wires PeerLinks to a TableHost. PeerLink comes from LAN sockets, WebRTC or memory (tests)
```

* `lib/core` and `lib/game` are pure Dart (no Flutter imports), so they run in plain unit tests.
* The host device is authoritative. A guest only ever receives a `TableView` redacted for its own
  seat, so hole cards never leave the host except to their owner or at showdown.
* The UI is identical for every mode: it renders `TableSession.view` and reacts to `TableSession.events`.
* A single player game is written to the device after every change (`services/saved_game.dart`), deck included, and
  goes on from there. Multiplayer games are never written. Changing what `TableHost.toJson` or `PokerTable.toJson`
  hold means raising `SavedGame._version`, which drops games saved by older versions.

## 2. Brand and visual direction

Name: **War House**. Tagline: "Poker & Blackjack". Mark: a gold spade with a castle tower for a stem. Mood: a
private card room in an old castle at night. Lamplight on burgundy felt, warm gold, ivory card stock.

`lib/app/palette.dart` makes a `Palette` out of a `ThemeColour` (burgundy, green, red, grey, black, navy) and a
brightness. `lib/app/theme.dart` has two sets of names for colours:

* `Brand.*`: the interface. Getters over the current palette, so they may not be used in `const` widgets.
  `WarHouseApp` rebuilds everything when the theme changes.
* `Felt.*`: whatever lies on the table (cards, chips, name plates, the winner's banner). Constant, because the felt
  is dark in every theme.

The table can follow the theme (`TableTheme.auto`, the default) or have a colour of its own.
Type: Roboto Condensed Bold for headings and numbers, Roboto for body. Both bundled (Apache 2.0).

### Speed

The app has to run well on slow devices. What takes care of that:

* Pictures are decoded at the size they are shown (`cardPixels`, `Avatar`), not at the size of the file.
* What moves is painted apart from what does not (`RepaintBoundary` around the felt, the board, seats and turn rings).
* The turn ring wakes up only when it has moved by about a pixel.
* The home screen's castle is drawn once by a painter instead of being stored as pictures.
* *Light graphics* in the settings (`Brand.lite`) leaves out textures and blurred shadows.

## 3. Asset manifest (exact paths; UI code may rely on them)

* `assets/cards/standard/{code}.webp`: 52 faces, 360x504, transparent rounded corners. `code` is rank then suit
  in lower case: `as`, `td`, `9h`, `2c`.
* `assets/cards/four_color/{code}.webp`: only diamonds (blue) and clubs (green), 26 files.
* `assets/cards/backs/{river,garnet,midnight,brass}.webp`: 360x504.
* `assets/avatars/{id}.webp`: 320x320, full-bleed square (UI clips to a circle, keep the face inside the centre 80%).
  Bots: `finn` goldfish, `tilly` tortoise, `biscuit` rabbit, `rocco` raccoon, `bruno` bear, `olive` owl,
  `vera` fox, `magnus` wolf, `silas` cat, `duchess` shark.
  Players: `panda`, `tiger`, `frog`, `koala`, `lion`, `penguin`, `octopus`, `dog`.
* `assets/chips/{1,5,25,100,500,1000,5000,25000}.webp`: 160x160 top view.
  `assets/chips/tilt_{same}.webp`: 160x112 three-quarter view with a visible edge, designed to be stacked by
  drawing copies offset upward by 14 px at native size.
* `assets/table/felt.webp` 512x512 seamless neutral grey felt grain (used as an overlay on any felt colour),
  `assets/table/rail.webp` 512x512 seamless dark leather, `assets/table/emblem.webp` 800x400 transparent
  single-colour ivory watermark for the table centre, `assets/table/dealer.webp` 128x128 dealer button.
* `assets/brand/mark.webp` 384x384 (transparent logo mark), `assets/brand/wordmark.webp` and `wordmark_light.webp`
  1120x336 transparent, for dark and light themes.
* `assets/ui/mode_{single,multi,blackjack}.webp` 640x480 illustrations, `assets/ui/trophy.webp` 384x384,
  `assets/ui/empty_lan.webp` 384x384 (no games found).
* `assets/truce/{share,betray,back}.webp` 240x336 cards, `glove_{you,other}.webp` 300x420, `lamp.webp` 260x170,
  `candle.webp` 120x170 (the app draws the flame), `{stranger,mirror,widow,snake,gambler,general}.webp` 240x240.
  `assets/ui/game_truce.webp` 640x480.
* `assets/audio/{deal,flip,check,bet,collect,fold,turn,tick,win,lose,tap,allin,join,leave,emote,heart,share,betray}.mp3` short one-shots,
  `assets/audio/lounge.mp3` a loopable quiet ambient bed of 40 to 60 s.

Total assets budget: 6 MB.

## 4. Key APIs

* `lib/core/poker_table.dart` `PokerTable`: rules. `startHand`, `act`, `advance`, `legalActions`, `pots`.
* `lib/core/table_view.dart` `TableView`: what the UI draws. `lib/core/table_event.dart`: what just happened.
* `lib/game/table_session.dart` `TableSession`: the only thing the table screen talks to.
* `lib/game/table_host.dart` (authoritative loop):
  ```dart
  TableHost(GameConfig config, {Random? random, Pacing? pacing, int Function()? clock});   // Pacing.instant for tests
  int addPlayer(PlayerInfo info, {int? seat});  // seat index, or -1 when full
  int addBot(BotProfile bot);
  void removePlayer(String id);  void setConnected(String id, bool value);
  void start();  bool act(String id, PlayerAction action, {int? seq});  // seq = TableView.seq the player was looking at; stale input is ignored
  void rebuy(String id);  void setSittingOut(String id, bool value);
  void emote(String id, String emote);  void setPaused(bool value);
  TableView viewFor(String? id);  Stream<List<TableEvent>> get changes;  void dispose();
  Map<String, Object?> toJson(String playerId);  TableHost.fromJson(json, {required PlayerInfo me});  // one person and bots
  ```
* `lib/game/local_session.dart`: `LocalSession(TableHost host, String playerId)`, a `TableSession`. Single player is:
  ```dart
  final host = TableHost(config)..addPlayer(me)..addBot(bot1)..addBot(bot2);
  final session = LocalSession(host, me.id);   // subscribe, then:
  host.start();
  ```
* `lib/core/bots/bot_brain.dart`: `BotBrain(profile, random).decide(TableView view)` returns a `PlayerAction`. The bot gets
  the same redacted view a human in that seat would.
* `lib/net/multiplayer.dart` `Multiplayer`: host, join, discover. `lib/net/room.dart`: the lobby types.

### Blackjack

`lib/core/blackjack/blackjack.dart` holds the rules, the shoe and the player's chips. `BlackjackController` adds
pacing and sound: the rules move on at once and the screen follows, with the controls hidden while `busy`.
`BlackjackStore` writes the table after every move, so closing the app does not undo a bet.

### The Truce

`lib/core/truce` is pure: `truce.dart` pays rounds and pairs players, `seal.dart` locks and opens cards and decides random
endings, `enemies.dart` and `verdict.dart` hold the enemies, lies and titles. `TruceHost` only passes locks and openings
around. `TrucePlayer` (in `lib/game/truce_session.dart`) runs on every device: it keeps the secrets, opens the card once
all locks are known, and checks each round. What it finds ends the match (`foulPlay`). `TruceView` carries no chips, pairs
or winner: every device works them out from the rounds. An enemy is a `TruceBot` in an ordinary seat.

## 5. Desktop

Linux and Windows use no native plugins. `native/` is one small C++ library with sound (miniaudio) and WebRTC data
channels (libdatachannel, Mbed TLS), reached through `dart:ffi` in `lib/services/native_library.dart`. The choice
between it and the plugins is made in `effects_native.dart` and `rtc_native.dart`; `RtcConnection` in
`lib/net/rtc.dart` is what `online.dart` sees either way.

`tool/desktop/build.sh` builds and packs both on a Linux machine with Docker. Windows is cross-compiled: MinGW for
the runner and the library, and Flutter's own `gen_snapshot.exe` under Wine for the Dart code. On Windows,
`flutter build windows` works too, but needs `build/desktop-cache/native/windows/warhouse_native.dll` from that script.
