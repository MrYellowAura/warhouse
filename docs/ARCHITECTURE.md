# Velvet River: architecture

Texas Hold'em for Android, iOS and the web. Single player against bots, plus
peer-to-peer multiplayer (same Wi-Fi or over the internet, host + join).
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

Name: **Velvet River**. Tagline: "Texas Hold'em". Mood: a quiet private card room at night. Lamplight
on felt, warm brass, ivory card stock. Rich and calm. Not neon, not casino clip-art, no purple gradients.

| Token | Hex | Use |
|-------|-----|-----|
| night | `#0B1418` | app background |
| slate | `#16242A` | panels, sheets |
| slateHi | `#21343C` | raised controls, borders |
| felt / feltHi | `#0F4A45` / `#1B6A61` | table |
| brass / brassHi | `#D9A441` / `#F2CD7E` | primary accent, active turn, wins |
| ivory | `#F6EFDF` | card stock, high-emphasis text |
| garnet | `#B3324A` | fold, danger, hearts |
| mist | `#8FA3A5` | secondary text |

Table themes: `river` (teal, default), `garnet`, `midnight` (navy), `classic` (green).
Type: Roboto Condensed Bold for headings and numbers, Roboto for body. Both bundled (Apache 2.0).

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
* `assets/brand/mark.webp` 512x512 (transparent logo mark), `assets/brand/wordmark.webp` 1400x420 transparent.
* `assets/ui/home_portrait.webp` 1080x1920 and `assets/ui/home_landscape.webp` 1920x1080 backgrounds (dark, calm
  centre so text stays readable), `assets/ui/mode_single.webp`, `assets/ui/mode_multi.webp` 800x600 illustrations,
  `assets/ui/trophy.webp` 512x512, `assets/ui/empty_lan.webp` 512x512 (no games found).
* `assets/audio/{deal,flip,check,bet,collect,fold,turn,tick,win,lose,tap,allin,join,leave,emote}.mp3` short one-shots,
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
