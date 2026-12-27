import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/cards.dart';
import '../../core/table_event.dart';
import '../format.dart';
import '../widgets/playing_card.dart';

enum LogKind { hand, street, action, win, note }

class LogEntry {
  const LogEntry(this.kind, this.text, {this.cards = const []});
  final LogKind kind;
  final String text;
  final List<PlayingCard> cards;
}

/// What happened at the table in words, newest last.
class HandLog {
  static const _limit = 400;

  final List<LogEntry> entries = [];

  void clear() => entries.clear();

  /// [name] is the player in the event's seat, [isHero] whether that is the
  /// viewer. [boardCards] is how many cards are on the board after it.
  void add(
    TableEvent e, {
    required String name,
    required bool isHero,
    required int boardCards,
  }) {
    final entry = _describe(e, isHero ? 'You' : name, isHero, boardCards);
    if (entry == null) return;
    entries.add(entry);
    if (entries.length > _limit) entries.removeRange(0, _limit ~/ 4);
  }

  static LogEntry? _describe(
    TableEvent e,
    String who,
    bool you,
    int boardCards,
  ) {
    String verb(String base, [String? third]) =>
        you ? base : third ?? '${base}s';
    LogEntry action(String text) => LogEntry(LogKind.action, '$who $text');
    LogEntry note(String text) => LogEntry(LogKind.note, text);
    final amount = Chips.full(e.amount);
    final allIn = e.allIn ? ', all-in' : '';
    return switch (e.type) {
      TableEventType.handStarted => LogEntry(LogKind.hand, 'Hand $amount'),
      TableEventType.blindsUp => note('The big blind is now $amount'),
      TableEventType.antePosted => action('${verb('post')} an ante of $amount'),
      TableEventType.blindPosted => action(
        '${verb('post')} a blind of $amount',
      ),
      TableEventType.holeDealt || TableEventType.handEnded => null,
      TableEventType.fold => action(verb('fold')),
      TableEventType.check => action(verb('check')),
      TableEventType.call => action('${verb('call')} $amount$allIn'),
      TableEventType.bet => action('${verb('bet')} $amount$allIn'),
      TableEventType.raise => action('${verb('raise')} to $amount$allIn'),
      TableEventType.uncalledReturned => action('${verb('take')} back $amount'),
      TableEventType.streetDealt => LogEntry(
        LogKind.street,
        switch (boardCards) {
          4 => 'Turn',
          5 => 'River',
          _ => 'Flop',
        },
        cards: e.cards,
      ),
      TableEventType.cardsRevealed => LogEntry(
        LogKind.action,
        '$who ${verb('show')}',
        cards: e.cards,
      ),
      TableEventType.potAwarded => LogEntry(
        LogKind.win,
        e.text.isEmpty
            ? '$who ${verb('win')} $amount'
            : '$who ${verb('win')} $amount with ${_lowerFirst(e.text)}',
      ),
      TableEventType.playerJoined => note(
        '${you ? 'You' : e.text} joined the table',
      ),
      TableEventType.playerLeft => note(
        '${you ? 'You' : e.text} left the table',
      ),
      TableEventType.playerBusted => note(
        e.amount > 0
            ? '$who ${verb('finish', 'finishes')} ${ordinal(e.amount)}'
            : '$who ${you ? 'are' : 'is'} out of chips',
      ),
      TableEventType.playerRebought => note(
        '$who ${verb('buy')} in again for $amount',
      ),
      TableEventType.emote => null,
      TableEventType.gameOver => note('The game is over'),
    };
  }

  static String _lowerFirst(String s) => s[0].toLowerCase() + s.substring(1);
}

class HandLogView extends StatelessWidget {
  const HandLogView(this.log, {super.key});
  final HandLog log;

  @override
  Widget build(BuildContext context) {
    final entries = log.entries;
    if (entries.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(Gap.xl),
        child: Text('Nothing has happened yet.', textAlign: TextAlign.center),
      );
    }
    return ListView.builder(
      reverse: true,
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      itemCount: entries.length,
      itemBuilder: (context, i) => _Line(entries[entries.length - 1 - i]),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.entry);
  final LogEntry entry;

  @override
  Widget build(BuildContext context) {
    final body = Theme.of(context).textTheme.bodyMedium!;
    final style = switch (entry.kind) {
      LogKind.hand => Type.overline.copyWith(fontSize: 14),
      LogKind.street => body.copyWith(fontWeight: FontWeight.w500),
      LogKind.action => body,
      LogKind.win => body.copyWith(
        color: Brand.brassHi,
        fontWeight: FontWeight.w500,
      ),
      LogKind.note => body.copyWith(color: Brand.mist),
    };
    return Padding(
      padding: EdgeInsets.only(top: entry.kind == LogKind.hand ? 16 : 3),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 7,
        children: [
          Text(entry.text, style: style),
          for (final card in entry.cards) InlineCard(card),
        ],
      ),
    );
  }
}
