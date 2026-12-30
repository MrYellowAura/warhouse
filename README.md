# War House

**[Play it in your browser](https://mryellowaura.github.io/warhouse/)**

Texas Hold'em, blackjack and The Truce for Android, iOS, the web, Linux and Windows, made with Flutter.

- **Single player**: pick 1 to 8 opponents from ten bots with their own styles, and set the format,
  betting limit, stacks, blinds, antes, blind increases, clock and speed. An unfinished game is kept on the
  device and goes on from the same cards, even if the system closed the app in the middle of a hand.
- **Multiplayer, peer to peer**: one player hosts, friends join. On the same Wi-Fi through a list of nearby
  games or an address, over the internet with a six-character room code.
- **Blackjack**: against the house, with splits, doubles and insurance, 1 to 8 decks, and a choice of dealer rules.
- **The Truce**: a mind game of trust and betrayal. Alone against one of five hidden enemies, as a duel, or as a War
  Council of 4 to 8. Cards are locked with SHA-256 before anybody shows one. See `GAME_LOG.md`.
- **Themes**: burgundy, green, red, grey, black and navy, each dark or light, plus table and card back colours.
  Every choice is kept on the device.
- Play chips only. No accounts, no ads, no purchases, no real money.

## Run it

```sh
flutter pub get
flutter run                 # a connected phone or this computer
flutter run -d chrome       # the website
flutter test
```

## How multiplayer works

The host's device runs the game and deals the cards. Every guest is sent only what they may see, so nobody
can read another player's cards from the network. The host's device does know the whole deck, so play with
a host you trust.

| | Same Wi-Fi | Different networks |
|---|---|---|
| Phones, tablets and computers | Direct socket, no internet needed | Room code |
| Website | Room code | Room code |

With a room code the two devices are introduced by a small matchmaking server and then connect directly
to each other over encrypted WebRTC. Game traffic does not pass through the server.

If a guest loses the connection the game keeps their seat for 90 seconds (60 in The Truce) and the app reconnects by itself.
If the host leaves, the game ends.

### Before you launch: use your own matchmaking server

By default the app uses the free public PeerJS broker. That is fine for trying things out, but it comes
with no guarantees. `tool/signaling_server` is a replacement that can also serve the website from the
same process:

```sh
flutter build web --release --no-web-resources-cdn \
  --dart-define=SIGNALING_URL=wss://play.example.com/peerjs
cd tool/signaling_server && dart pub get
dart run bin/server.dart --port 9000 --web ../../build/web
```

There is a `Dockerfile` next to it. Put it behind HTTPS (browsers only allow WebRTC on secure pages, apart
from localhost).

### Optional: a TURN relay

Direct connections work between most home networks. Some mobile carriers and company networks block them,
and only a relay helps there. Run one (for example coturn) or rent one, then build with:

```sh
--dart-define=TURN_URL=turn:turn.example.com:3478 --dart-define=TURN_USER=... --dart-define=TURN_PASSWORD=...
```

These values can be read out of the app by anyone, so give the relay account a quota.

## Release

**Android.** Create a keystore, then `android/key.properties` (already ignored by git):

```properties
storeFile=/absolute/path/to/upload-keystore.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

```sh
flutter build appbundle --release
```

Without that file, release builds are signed with the debug key, which the Play Store refuses. The
application id is `com.warhouse.app`; it can never change after the first upload, so change it now if
you want your own domain in it.

**iOS.** Needs a Mac with Xcode: set your team in `ios/Runner.xcworkspace`, then `flutter build ipa`.

**Web.** Upload `build/web` to any static host, or use the bundled server.

**Linux and Windows.** On a Linux machine with Docker:

```sh
tool/desktop/build.sh          # both, or name one: linux, windows
```

This puts a `.deb` for Ubuntu 22.04 and later, an `.rpm` for Fedora, and an installer and a portable zip for
Windows 10 and later into `releases/`. Nothing is signed, so Windows shows a warning the first time.

```sh
sudo apt install ./releases/WarHouse-*-ubuntu-amd64.deb       # Ubuntu
sudo dnf install ./releases/WarHouse-*-fedora-x86_64.rpm      # Fedora
```

Both stores treat simulated gambling as mature content. Answer the rating questionnaires accordingly.

## Project layout

| Path | What |
|---|---|
| `native` | Sound and connections for the desktop versions |
| `lib/core` | Rules, hand evaluation and bots. Pure Dart |
| `lib/game` | The game loop: pacing, clocks, seats |
| `lib/net` | Rooms, Wi-Fi sockets and discovery, WebRTC |
| `lib/ui`, `lib/app`, `lib/services` | Screens, theme, settings, sound |
| `art` | Sources and generators for every image and sound |
| `tool/signaling_server` | Matchmaking and web server |
| `tool/desktop` | Builds and packs the Linux and Windows versions |
| `tool/e2e` | Browser and network end-to-end tests |
| `docs/ARCHITECTURE.md` | How it fits together |

All art and sound was made for this project. The bundled Roboto fonts are licensed under Apache 2.0. The desktop versions
contain miniaudio, libdatachannel (MPL 2.0), libjuice (MPL 2.0), usrsctp, plog and Mbed TLS; their licences come
with the packages.
