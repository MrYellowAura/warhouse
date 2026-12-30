# Game log

## The Truce (2.2.0, 30 December 2026)

A mind game: share or betray, in secret, over and over. It is the third game of War House and runs wherever the app
does. This folder already had a Flutter project, so the game is part of it and not a separate HTML page. The website on
GitHub Pages is built from the same code.

### What was built

- **Rules.** 3 each for sharing, 5 and 0 for a betrayal, 1 each for two. One message of up to 80 characters before the
  card, which may be a lie.
- **Length.** 5, 10 or 15 rounds with a counter, or random: at least 3 rounds, then a 20% chance after every round, the
  third included. The screen always shows that rule and never anything else about the end.
- **Alone.** Mirror, Widow, Snake, Gambler and Old General. The enemy sits in an ordinary seat, locks its card when the
  round begins and is named only on the last page. What it says is random and no hint.
- **Duel.** One against one, through the PeerJS rooms the app already had. On phones and desktops also over Wi-Fi.
- **War Council.** 4 to 8 players. Everybody meets everybody before anybody meets again. Everyone's past is public. With
  an odd number one player rests for 2 chips.
- **Result.** Every choice and message, the biggest lie, a title for each player and a match code.
- **Look and sound.** Cards, gloves, lamp, candle, enemies and poster come from `art/build_truce.py`, three new sounds
  from `art/build_audio.py`. About 130 KB together.
- Chips are points in one match. They cannot be bought, traded or cashed out, and are not even kept.

### Fairness

1. Every device makes its own salt and sends only `SHA-256(match|round|player|choice|salt)`.
2. In random mode it also locks a secret random number the same way.
3. When all locks are known, the devices send what is behind them. The host and every other player check each one.
4. All numbers are hashed together. That decides whether the match ends, so nobody can know before the reveal, the host
   included. One honest player is enough to make it fair.
5. Chips, pairs and the winner are not sent at all. Every device works them out.

Messages from others are checked for shape, cut to 80 characters and cleaned. Too much nonsense ends the connection.

### Decisions where the brief was open

- The Snake keeps betraying once it has bitten. The Widow never forgives either.
- When the clock runs out, the app plays Share.
- After 60 seconds without connection a duel is lost. A council deals the round again without that player, and ends when
  fewer than three are left. If the host is gone, the match is over for everybody.
- Council messages are only for the opponent, and are shown to all at the end.
- The biggest lie is found by simple English word rules (share, trust, promise, betray, not ...). Questions, conditions
  and other languages count as no promise.
- A game for one is not kept when the app is closed.

### Limits

- In a council, messages between two guests pass through the host. A host with a modified app could show two guests
  different cards. The match code at the end gives that away if players compare it with each other.
- A player can still refuse to open a card, which counts as leaving.

### Tested

- 10,000 simulated random matches: 6.97 and 6.998 rounds on average in two runs (7 expected), never fewer than 3.
- 2,000 whole random matches through the real host with every lock checked.
- All five enemies, both length modes, councils of 4 to 8, players who leave, lose the connection or cheat, and a host
  that lies.
- Every new screen in five sizes from 360x640 to 1440x900, with normal and large text.
- In Chrome with the real web build and real WebRTC: a match alone, a random duel between two separate windows with a
  rematch, a reload in the middle of a round and a guest who never comes back, and a War Council of eight windows.
- On the published website: a duel of five rounds between two browsers, through the public PeerJS broker.

### Not tested

- Real phones and tablets, iOS, Safari and Firefox.
- Two different networks, or a mobile carrier. All windows were on one computer.
- The Android, Linux and Windows builds were built, but The Truce was not played on them.
- How the sounds are perceived: they were measured, not listened to.
- Screen readers beyond the labels that the tests read.
