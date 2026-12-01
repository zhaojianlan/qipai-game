import 'dart:math';

import 'package:game_core/game_core.dart';

void main() {
  final rng = Random(42);
  final deck = Deck.shuffled(Deck.douDiZhu(), random: rng);
  final players = [
    DouDiZhuPlayerState(
        playerId: 'p0', name: 'P0', hand: deck.sublist(0, 17)),
    DouDiZhuPlayerState(
        playerId: 'p1', name: 'P1', hand: deck.sublist(17, 34)),
    DouDiZhuPlayerState(
        playerId: 'p2', name: 'P2', hand: deck.sublist(34, 51)),
  ];
  players[0].role = DouDiZhuRole.landlord;
  players[0].addCards(deck.sublist(51, 54));
  final engine = DouDiZhuEngine(
    players: players,
    landlordId: 'p0',
    bottomCards: deck.sublist(51, 54),
  );
  final ai = DouDiZhuAi(difficulty: AiDifficulty.easy);

  var guard = 0;
  while (engine.phase == DouDiZhuPhase.playing && guard++ < 200) {
    final seat = engine.currentSeat;
    final d = ai.decide(
      hand: engine.currentPlayer.hand,
      lead: engine.lastCombo,
      cardsLeftInPlay: engine.currentPlayer.handSize,
    );
    if (d.isPass) {
      final ok = engine.pass(seat);
      if (!ok) {
        print('PASS REJECTED at step $guard');
        print('  seat=$seat currentSeat=${engine.currentSeat} '
            'lastCombo=${engine.lastCombo} '
            'lastComboSeat=${engine.lastComboSeat} '
            'handSize=${engine.currentPlayer.handSize}');
        break;
      }
      continue;
    }
    final r = engine.play(seat, d.cards);
    if (r == null) {
      print('PLAY REJECTED at step $guard: ${d.cards}');
      print('  lastCombo=${engine.lastCombo}');
      break;
    }
  }
  print('final phase=${engine.phase} steps=$guard');
  print('p0=${players[0].handSize} p1=${players[1].handSize} p2=${players[2].handSize}');
}
