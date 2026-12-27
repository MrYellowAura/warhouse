import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/cards.dart';
import 'package:velvet_river/core/hand_evaluator.dart';
import 'package:velvet_river/core/poker_table.dart';
import 'package:velvet_river/core/table_event.dart';
import 'package:velvet_river/core/table_view.dart';
import 'package:velvet_river/game/table_host.dart';

/// Watches a [TableHost] and fails the test the moment anything it would send
/// to one player tells them a card they may not know.
///
/// It looks at the serialised view, which is what goes over the network, for
/// every player, for a spectator and for somebody who is not at the table.
class PrivacyMonitor {
  PrivacyMonitor(this.host) {
    _subscription = host.changes.listen(_check);
  }

  final TableHost host;
  late final StreamSubscription<void> _subscription;

  /// Views checked so far.
  int checked = 0;

  /// Seats whose cards were shown to everybody in this hand.
  final Set<int> _shown = {};

  Future<void> cancel() => _subscription.cancel();

  static const _cardEvents = {
    TableEventType.streetDealt,
    TableEventType.cardsRevealed,
  };

  // Every field a view may have. A new one has to be looked at here before it
  // can be sent to other players.
  static const _viewFields = {
    'cfg', 'seats', 'q', 'hn', 'ph', 'str', 'bd', 'pots', 'pt', 'btn', //
    'sbs', 'bbs', 'act', 'tl', 'tt', 'lg', 'sb', 'bb', 'an', 'lv', 'nl', //
    'me', 'mh', 'res', 'pa', 'go', 'std',
  };
  static const _seatFields = {
    'i', 'id', 'n', 'av', 'bot', 'st', 'b', 'in', 'f', 'ai', 'so', 'dc', //
    'c', 'la', 'lm', 'lb', 'h', 'w',
  };

  void _check(List<TableEvent> events) {
    for (final e in events) {
      if (e.type == TableEventType.handStarted) _shown.clear();
      if (e.type == TableEventType.cardsRevealed) _shown.add(e.seat);
      if (e.cards.isNotEmpty) {
        expect(_cardEvents, contains(e.type), reason: '$e carries cards');
      }
      if (e.type == TableEventType.potAwarded && _shown.isEmpty) {
        expect(e.text, isEmpty, reason: 'names a hand that was not shown');
      }
    }

    // The truth, from each player's own view.
    final public = host.viewFor(null);
    final holeCards = {
      for (final seat in public.seats.nonNulls)
        seat.index: host.viewFor(seat.player.id).hero!.cards,
    };
    final viewers = [
      null,
      'nobody',
      for (final seat in public.seats.nonNulls) seat.player.id,
    ];
    for (final viewer in viewers) {
      _checkView(host.viewFor(viewer), viewer, holeCards);
      checked++;
    }
  }

  void _checkView(
    TableView view,
    String? viewer,
    Map<int, List<PlayingCard>?> holeCards,
  ) {
    final wire = jsonEncode(view.toJson());
    final json = jsonDecode(wire) as Map<String, Object?>;
    final board = (json['bd']! as List).cast<int>();
    final visible = {...board};
    var heroSeat = -1;

    expect(_viewFields, containsAll(json.keys));
    for (final seat in (json['seats']! as List).nonNulls) {
      final fields = (seat as Map).cast<String, Object?>();
      expect(_seatFields, containsAll(fields.keys));
      final index = fields['i']! as int;
      final isHero = viewer != null && fields['id'] == viewer;
      if (isHero) heroSeat = index;
      final cards = (fields['c'] as List?)?.cast<int>();
      if (isHero || _shown.contains(index)) {
        expect(cards, holeCards[index]?.map((c) => c.id));
        visible.addAll(cards ?? const []);
      } else {
        expect(cards, isNull, reason: '$viewer sees the cards of seat $index');
      }
      if (!_shown.contains(index)) {
        expect(fields['h'], isNull, reason: 'names the hand of seat $index');
      }
    }

    expect(json['me'], heroSeat);
    if (json['lg'] != null) expect(json['act'], heroSeat);
    final heroHand = json['mh']! as String;
    if (heroHand.isNotEmpty) {
      final cards = holeCards[heroSeat]!;
      expect(
        heroHand,
        HandEvaluator.evaluate([
          ...cards,
          for (final id in board) PlayingCard.fromId(id),
        ]).description,
      );
    }
    for (final result in json['res']! as List) {
      final fields = (result as Map).cast<String, Object?>();
      expect({'a', 'w', 'd', 'b'}, containsAll(fields.keys));
      expect(visible, containsAll((fields['b']! as List).cast<int>()));
      if (_shown.isEmpty) expect(fields['d'], isEmpty);
    }
    if (view.phase == HandPhase.idle) expect(visible, isEmpty);

    // What arrives is what was sent.
    expect(jsonEncode(TableView.fromJson(json).toJson()), wire);
  }
}
