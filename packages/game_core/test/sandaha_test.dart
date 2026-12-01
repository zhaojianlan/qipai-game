import 'package:test/test.dart';
import 'package:game_core/game_core.dart';

/// 构造指定花色的指定点数对。
List<Card> pairOf(Rank rank, Suit suit) =>
    [Card(rank, suit), Card(rank, suit, copy: 1)];

void main() {
  group('三打哈牌力顺序', () {
    test('王 > 2 > A > K', () {
      const trump = TrumpContext();
      final bigJoker = trump.strengthOf(const Card(Rank.jokerBig, Suit.spade));
      final smallJoker = trump.strengthOf(const Card(Rank.jokerSmall, Suit.spade));
      final two = trump.strengthOf(const Card(Rank.r2, Suit.spade));
      final ace = trump.strengthOf(const Card(Rank.rA, Suit.spade));
      final king = trump.strengthOf(const Card(Rank.rK, Suit.spade));

      expect(bigJoker, greaterThan(smallJoker));
      expect(smallJoker, greaterThan(two));
      expect(two, greaterThan(ace));
      expect(ace, greaterThan(king));
    });

    test('亮主后主7 > 副7', () {
      const withTrump = TrumpContext(trumpSuit: Suit.heart);
      // 主7 = 亮主花色的 7（红桃），副7 = 其他花色的 7（黑桃）
      final main7 = withTrump.strengthOf(const Card(Rank.r7, Suit.heart));
      final side7 = withTrump.strengthOf(const Card(Rank.r7, Suit.spade));
      expect(main7, greaterThan(side7));
    });

    test('不亮主时主副 7 同级（都是常主）', () {
      const noTrump = TrumpContext();
      final a = noTrump.strengthOf(const Card(Rank.r7, Suit.heart));
      final b = noTrump.strengthOf(const Card(Rank.r7, Suit.spade));
      expect(a, equals(b));
    });
  });

  group('三打哈拖拉机判定（关键陷阱）', () {
    test('标准拖拉机成立：6688', () {
      const trump = TrumpContext(trumpSuit: Suit.heart);
      const parser = SanDaHaComboParser(trump);
      final c = parser.parse([
        ...pairOf(Rank.r6, Suit.spade),
        ...pairOf(Rank.r8, Suit.spade),
      ]);
      expect(c, isNotNull);
      expect(c!.isTractor, isTrue);
      expect(c.chainLength, 2);
    });

    test('JJQQ 成立', () {
      const trump = TrumpContext(trumpSuit: Suit.heart);
      const parser = SanDaHaComboParser(trump);
      final c = parser.parse([
        ...pairOf(Rank.rJ, Suit.club),
        ...pairOf(Rank.rQ, Suit.club),
      ]);
      expect(c!.isTractor, isTrue);
    });

    test('打有主时 6677（主6 + 主7 同花色）不算拖拉机', () {
      const trump = TrumpContext(trumpSuit: Suit.heart);
      const parser = SanDaHaComboParser(trump);
      // 同花色（红桃 = 亮主花色）：主6 与 主7 槽位不相邻 → 不构成拖拉机
      final c = parser.parse([
        ...pairOf(Rank.r6, Suit.heart),
        ...pairOf(Rank.r7, Suit.heart),
      ]);
      expect(c, isNull, reason: '有主时 6677 不构成拖拉机');
    });

    test('打有主时 7788 不算拖拉机', () {
      const trump = TrumpContext(trumpSuit: Suit.heart);
      const parser = SanDaHaComboParser(trump);
      // 黑桃7（副7）+ 黑桃8（副8）：槽位 3 vs 21，不相邻
      final c = parser.parse([
        ...pairOf(Rank.r7, Suit.spade),
        ...pairOf(Rank.r8, Suit.spade),
      ]);
      expect(c, isNull);
    });

    test('不亮主时 7777 不算拖拉机', () {
      const trump = TrumpContext(); // 不亮主
      const parser = SanDaHaComboParser(trump);
      final c = parser.parse([
        ...pairOf(Rank.r7, Suit.spade),
        ...pairOf(Rank.r7, Suit.heart),
      ]);
      expect(c, isNull);
    });

    test('副7主7 是拖拉机（槽位相邻）', () {
      const trump = TrumpContext(trumpSuit: Suit.heart);
      const parser = SanDaHaComboParser(trump);
      // 黑桃7（副7，槽位3）+ 红桃7（主7，槽位2）→ 相邻
      final c = parser.parse([
        ...pairOf(Rank.r7, Suit.spade),
        ...pairOf(Rank.r7, Suit.heart),
      ]);
      expect(c, isNotNull);
      expect(c!.isTractor, isTrue);
    });

    test('不同花色不成拖拉机', () {
      const trump = TrumpContext(trumpSuit: Suit.heart);
      const parser = SanDaHaComboParser(trump);
      final c = parser.parse([
        ...pairOf(Rank.r6, Suit.spade),
        ...pairOf(Rank.r8, Suit.heart),
      ]);
      expect(c, isNull);
    });

    test('单个对子不是拖拉机', () {
      const trump = TrumpContext(trumpSuit: Suit.heart);
      const parser = SanDaHaComboParser(trump);
      final c = parser.parse(pairOf(Rank.r6, Suit.spade));
      expect(c!.isPair, isTrue);
      expect(c.isTractor, isFalse);
    });
  });

  group('三打哈副牌不能连出', () {
    test('AAK 非法', () {
      const trump = TrumpContext(trumpSuit: Suit.heart);
      const parser = SanDaHaComboParser(trump);
      final c = parser.parse([
        ...pairOf(Rank.rA, Suit.spade),
        const Card(Rank.rK, Suit.spade),
      ]);
      expect(c, isNull);
    });

    test('AKK 非法', () {
      const trump = TrumpContext(trumpSuit: Suit.heart);
      const parser = SanDaHaComboParser(trump);
      final c = parser.parse([
        const Card(Rank.rA, Suit.spade),
        ...pairOf(Rank.rK, Suit.spade),
      ]);
      expect(c, isNull);
    });

    test('三张同点非法（无三张牌型）', () {
      const trump = TrumpContext(trumpSuit: Suit.heart);
      const parser = SanDaHaComboParser(trump);
      final c = parser.parse([
        const Card(Rank.rA, Suit.spade),
        const Card(Rank.rA, Suit.spade, copy: 1),
        const Card(Rank.rA, Suit.heart),
      ]);
      expect(c, isNull);
    });
  });

  group('三打哈跟牌约束', () {
    const trump = TrumpContext(trumpSuit: Suit.heart);
    const parser = SanDaHaComboParser(trump);
    const checker = SanDaHaFollowChecker(trump);

    test('有该花色必须跟该花色', () {
      final lead = parser.parse([
        const Card(Rank.r9, Suit.heart),
      ])!;
      final hand = [
        const Card(Rank.rK, Suit.heart),
        const Card(Rank.r3, Suit.spade),
      ];
      final play = parser.parse([
        const Card(Rank.r3, Suit.spade),
      ])!;
      final res = checker.check(lead: lead, hand: hand, play: play);
      expect(res.ok, isFalse);
      // 红桃是亮主花色 → 红桃9 是主牌；黑桃3 是普通副牌，压不过主牌
      expect(res.reason, contains('大于上家'));
    });

    test('副牌领出时，其他花色的副牌必须跟同花色', () {
      // 用不亮主的上下文，让红桃9 是普通副牌
      const noTrump = TrumpContext();
      const np = SanDaHaComboParser(noTrump);
      const nc = SanDaHaFollowChecker(noTrump);
      final lead = np.parse([
        const Card(Rank.r9, Suit.heart),
      ])!;
      final hand = [
        const Card(Rank.rK, Suit.heart),
        const Card(Rank.r3, Suit.spade),
      ];
      final play = np.parse([
        const Card(Rank.r3, Suit.spade),
      ])!;
      final res = nc.check(lead: lead, hand: hand, play: play);
      expect(res.ok, isFalse);
      expect(res.reason, contains('同花色'));
    });

    test('主牌可以毙副牌', () {
      final lead = parser.parse([
        const Card(Rank.r9, Suit.heart),
      ])!;
      final hand = [
        const Card(Rank.jokerBig, Suit.spade),
      ];
      final play = parser.parse([
        const Card(Rank.jokerBig, Suit.spade),
      ])!;
      final res = checker.check(lead: lead, hand: hand, play: play);
      expect(res.ok, isTrue);
    });

    test('首家出对，有对必须出对', () {
      final lead = parser.parse(pairOf(Rank.r9, Suit.heart))!;
      final hand = [
        ...pairOf(Rank.rK, Suit.heart),
        const Card(Rank.r3, Suit.spade),
      ];
      // 只出单张 → 非法
      final badPlay = parser.parse([const Card(Rank.r3, Suit.spade)])!;
      final bad = checker.check(lead: lead, hand: hand, play: badPlay);
      expect(bad.ok, isFalse);

      // 出同花色对 → 合法
      final goodPlay = parser.parse(pairOf(Rank.rK, Suit.heart))!;
      final good = checker.check(lead: lead, hand: hand, play: goodPlay);
      expect(good.ok, isTrue);
    });

    test('主牌毙对子必须也是对子', () {
      final lead = parser.parse(pairOf(Rank.r9, Suit.heart))!;
      final hand = [
        const Card(Rank.jokerBig, Suit.spade),
        const Card(Rank.jokerSmall, Suit.spade),
      ];
      // 用大小王（两张不同点数的单牌）去毙对子 → 非法
      final badPlay = parser.parse([
        const Card(Rank.jokerBig, Suit.spade),
        const Card(Rank.jokerSmall, Suit.spade),
      ]);
      // 这两张本身不构成合法牌型（不是对子），先确认解析
      expect(badPlay, isNull);

      // 再确认"必须也是对子"：单张主牌（大王）压对子 → 张数不符，非法
      final singleTrump = parser.parse([const Card(Rank.jokerBig, Suit.spade)])!;
      final res = checker.check(lead: lead, hand: hand, play: singleTrump);
      expect(res.ok, isFalse);
    });

    test('首家出拖拉机，跟牌必须同花色且更大', () {
      final lead = parser.parse([
        ...pairOf(Rank.r5, Suit.spade),
        ...pairOf(Rank.r6, Suit.spade),
      ])!;
      final hand = [
        ...pairOf(Rank.r9, Suit.spade),
        ...pairOf(Rank.r8, Suit.spade),
      ];
      final play = parser.parse([
        ...pairOf(Rank.r8, Suit.spade),
        ...pairOf(Rank.r9, Suit.spade),
      ])!;
      final res = checker.check(lead: lead, hand: hand, play: play);
      expect(res.ok, isTrue);
    });
  });

  group('分牌计分', () {
    test('5/10/K 计分', () {
      expect(const Card(Rank.r5, Suit.heart).scoreValue, 5);
      expect(const Card(Rank.r10, Suit.heart).scoreValue, 10);
      expect(const Card(Rank.rK, Suit.heart).scoreValue, 10);
      expect(const Card(Rank.r9, Suit.heart).scoreValue, 0);
      expect(const Card(Rank.rA, Suit.heart).scoreValue, 0);
    });

    test('两副牌总分 200', () {
      var total = 0;
      for (final c in Deck.sanDaHa()) {
        total += c.scoreValue;
      }
      // 5/10/K 各 8 张(2副×4花色)：8*(5+10+10)=200
      expect(total, 200);
    });
  });
}
