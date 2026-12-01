import 'package:test/test.dart';
import 'package:game_core/game_core.dart';

/// 构造指定点数的牌。
List<Card> cardsOf(Rank rank, [int count = 1, Suit? suit]) {
  if (suit != null) {
    return List.generate(count, (_) => Card(rank, suit));
  }
  return List.generate(
      count, (i) => Card(rank, Suit.fromIndex(i % 4)));
}

void main() {
  group('斗地主牌型识别', () {
    const parser = DouDiZhuComboParser();

    test('单张', () {
      final c = parser.parse(cardsOf(Rank.rA, 1, Suit.heart));
      expect(c, isNotNull);
      expect(c!.type, ComboType.single);
      expect(c.length, 1);
      expect(c.mainRank, Rank.rA.index);
    });

    test('对子', () {
      final c = parser.parse(cardsOf(Rank.rK, 2));
      expect(c!.type, ComboType.pair);
      expect(c.mainRank, Rank.rK.index);
    });

    test('三张', () {
      final c = parser.parse(cardsOf(Rank.r7, 3));
      expect(c!.type, ComboType.triple);
    });

    test('炸弹', () {
      final c = parser.parse(cardsOf(Rank.r3, 4));
      expect(c!.type, ComboType.bomb);
      expect(c.isUnbeatable, isTrue);
    });

    test('王炸', () {
      final c = parser.parse([
        const Card(Rank.jokerSmall, Suit.spade),
        const Card(Rank.jokerBig, Suit.spade),
      ]);
      expect(c!.type, ComboType.rocket);
      expect(c.isUnbeatable, isTrue);
    });

    test('三带一', () {
      final c = parser.parse([
        ...cardsOf(Rank.r9, 3),
        ...cardsOf(Rank.r5, 1),
      ]);
      expect(c!.type, ComboType.tripleOne);
      expect(c.mainRank, Rank.r9.index);
    });

    test('三带二', () {
      final c = parser.parse([
        ...cardsOf(Rank.r9, 3),
        ...cardsOf(Rank.r5, 2),
      ]);
      expect(c!.type, ComboType.tripleTwo);
    });

    test('顺子 5 张起', () {
      final ok = parser.parse([
        const Card(Rank.r3, Suit.spade),
        const Card(Rank.r4, Suit.heart),
        const Card(Rank.r5, Suit.club),
        const Card(Rank.r6, Suit.diamond),
        const Card(Rank.r7, Suit.spade),
      ]);
      expect(ok!.type, ComboType.straight);
      expect(ok.chainLength, 5);
      expect(ok.mainRank, Rank.r3.index);

      // 4 张不成顺
      final short = parser.parse([
        const Card(Rank.r3, Suit.spade),
        const Card(Rank.r4, Suit.heart),
        const Card(Rank.r5, Suit.club),
        const Card(Rank.r6, Suit.diamond),
      ]);
      expect(short, isNull);
    });

    test('顺子不能含 2 和王', () {
      final c = parser.parse([
        const Card(Rank.r10, Suit.spade),
        const Card(Rank.rJ, Suit.heart),
        const Card(Rank.rQ, Suit.club),
        const Card(Rank.rK, Suit.diamond),
        const Card(Rank.rA, Suit.spade),
        const Card(Rank.r2, Suit.heart),
      ]);
      expect(c, isNull);
    });

    test('连对 3 对起', () {
      final c = parser.parse([
        ...cardsOf(Rank.r5, 2),
        ...cardsOf(Rank.r6, 2),
        ...cardsOf(Rank.r7, 2),
      ]);
      expect(c!.type, ComboType.pairStraight);
      expect(c.chainLength, 3);
    });

    test('飞机（纯）', () {
      final c = parser.parse([
        ...cardsOf(Rank.r3, 3),
        ...cardsOf(Rank.r4, 3),
        ...cardsOf(Rank.r5, 3),
      ]);
      expect(c!.type, ComboType.airplane);
      expect(c.chainLength, 3);
    });

    test('飞机带单翅膀', () {
      // 3 组三张（3/4/5）+ 3 张单翅膀 = 12 张
      final c = parser.parse([
        ...cardsOf(Rank.r3, 3),
        ...cardsOf(Rank.r4, 3),
        ...cardsOf(Rank.r5, 3),
        const Card(Rank.r9, Suit.spade),
        const Card(Rank.rJ, Suit.heart),
        const Card(Rank.rQ, Suit.club),
      ]);
      expect(c, isNotNull);
      expect(c!.type, ComboType.airplaneOne);
      expect(c.chainLength, 3);
    });

    test('四带二', () {
      final c = parser.parse([
        ...cardsOf(Rank.r8, 4),
        const Card(Rank.r3, Suit.spade),
        const Card(Rank.rJ, Suit.heart),
      ]);
      expect(c!.type, ComboType.fourTwo);
    });

    test('四带两对', () {
      final c = parser.parse([
        ...cardsOf(Rank.r8, 4),
        ...cardsOf(Rank.r3, 2),
        ...cardsOf(Rank.rJ, 2),
      ]);
      expect(c!.type, ComboType.fourTwoPairs);
    });

    test('5 张同点不是合法牌型', () {
      final c = parser.parse(cardsOf(Rank.r6, 5));
      expect(c, isNull);
    });
  });

  group('斗地主压牌规则', () {
    const parser = DouDiZhuComboParser();

    test('同类型比大小', () {
      final small = parser.parse(cardsOf(Rank.r5, 1))!;
      final big = parser.parse(cardsOf(Rank.r6, 1))!;
      expect(parser.canBeat(big, small), isTrue);
      expect(parser.canBeat(small, big), isFalse);
    });

    test('对子不能压单张', () {
      final single = parser.parse(cardsOf(Rank.r5, 1))!;
      final pair = parser.parse(cardsOf(Rank.rA, 2))!;
      expect(parser.canBeat(pair, single), isFalse);
    });

    test('炸弹压一切非炸弹', () {
      final bomb = parser.parse(cardsOf(Rank.r3, 4))!;
      final straight = parser.parse([
        const Card(Rank.r3, Suit.spade),
        const Card(Rank.r4, Suit.heart),
        const Card(Rank.r5, Suit.club),
        const Card(Rank.r6, Suit.diamond),
        const Card(Rank.r7, Suit.spade),
      ])!;
      expect(parser.canBeat(bomb, straight), isTrue);
      expect(parser.canBeat(straight, bomb), isFalse);
    });

    test('王炸最大', () {
      final rocket = parser.parse([
        const Card(Rank.jokerSmall, Suit.spade),
        const Card(Rank.jokerBig, Suit.spade),
      ])!;
      final bomb = parser.parse(cardsOf(Rank.r2, 4))!;
      expect(parser.canBeat(rocket, bomb), isTrue);
      expect(parser.canBeat(bomb, rocket), isFalse);
    });

    test('炸弹之间比点数', () {
      final b3 = parser.parse(cardsOf(Rank.r3, 4))!;
      final bA = parser.parse(cardsOf(Rank.rA, 4))!;
      expect(parser.canBeat(bA, b3), isTrue);
      expect(parser.canBeat(b3, bA), isFalse);
    });
  });

  group('牌组构建', () {
    test('斗地主 54 张', () {
      expect(Deck.douDiZhu().length, 54);
    });

    test('三打哈 92 张（两副去 3、4）', () {
      final d = Deck.sanDaHa();
      expect(d.length, 92);
      expect(d.where((c) => c.rank == Rank.r3).length, 0);
      expect(d.where((c) => c.rank == Rank.r4).length, 0);
      // 每个点数花色组合恰好 2 张
      expect(d.where((c) => c.rank == Rank.r5 && c.suit == Suit.heart).length, 2);
    });
  });
}
