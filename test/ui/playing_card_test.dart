import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_river/core/cards.dart';
import 'package:velvet_river/ui/widgets/playing_card.dart';

import '../support/app_harness.dart';

void main() {
  testWidgets('a card can be read before its picture has loaded', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final card = PlayingCard.fromId(47);
    await pumpApp(tester, screen: Center(child: CardFace(card, width: 80)));
    // Pictures never finish loading on the virtual clock.
    expect(find.text(card.rankLabel), findsOneWidget);
    expect(find.byType(SuitIcon), findsOneWidget);
    // Screen readers hear the name of the card once, and nothing else.
    expect(find.bySemanticsLabel(card.spokenName), findsOneWidget);
    expect(find.bySemanticsLabel(card.rankLabel), findsNothing);

    // Once the picture is there, it takes over.
    await tester.runAsync(
      () => precacheImage(
        AssetImage(cardAsset(card, fourColour: false)),
        tester.element(find.byType(CardFace)),
      ),
    );
    await tester.pump();
    expect(find.text(card.rankLabel), findsNothing);
    await closeApp(tester);
    semantics.dispose();
  });
}
