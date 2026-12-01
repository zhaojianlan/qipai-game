import 'package:game_core/game_core.dart';

void main() {
  const t = TrumpContext(trumpSuit: Suit.heart);
  const p = SanDaHaComboParser(t);
  const six = Card(Rank.r6, Suit.spade);
  const eight = Card(Rank.r8, Suit.spade);
  print('six   slot=${t.slotOf(six)} side=${t.isSideCard(six)}');
  print('eight slot=${t.slotOf(eight)} side=${t.isSideCard(eight)}');
  print('adjacent=${t.isAdjacentPair(six, eight)}');

  final c = p.parse([
    six,
    const Card(Rank.r6, Suit.spade, copy: 1),
    eight,
    const Card(Rank.r8, Suit.spade, copy: 1),
  ]);
  print('combo=$c');

  // 对照：红桃 6 和红桃 8（主牌序）
  const h6 = Card(Rank.r6, Suit.heart);
  const h8 = Card(Rank.r8, Suit.heart);
  print('heart6 slot=${t.slotOf(h6)} heart8 slot=${t.slotOf(h8)}');
}
