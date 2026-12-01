import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

void main() {
  group('斗地主引擎', () {
    test('初始状态：三人工、17 张手牌、地主 20 张', () {
      final deck = Deck.shuffled(Deck.douDiZhu());
      final players = [
        DouDiZhuPlayerState(
            playerId: 'p0', name: 'P0', hand: deck.sublist(0, 17)),
        DouDiZhuPlayerState(
            playerId: 'p1', name: 'P1', hand: deck.sublist(17, 34)),
        DouDiZhuPlayerState(
            playerId: 'p2', name: 'P2', hand: deck.sublist(34, 51)),
      ];
      final bottom = deck.sublist(51, 54);
      players[0].role = DouDiZhuRole.landlord;
      players[0].addCards(bottom);

      final engine = DouDiZhuEngine(
        players: players,
        landlordId: 'p0',
        bottomCards: bottom,
      );
      expect(engine.players[0].handSize, 20);
      expect(engine.players[1].handSize, 17);
      expect(engine.players[2].handSize, 17);
      expect(engine.currentSeat, 0);
    });

    test('出牌后轮到下一家', () {
      final players = [
        DouDiZhuPlayerState(
            playerId: 'p0',
            name: 'P0',
            hand: [const Card(Rank.r3, Suit.spade)]),
        DouDiZhuPlayerState(
            playerId: 'p1',
            name: 'P1',
            hand: [const Card(Rank.r4, Suit.spade)]),
        DouDiZhuPlayerState(
            playerId: 'p2',
            name: 'P2',
            hand: [const Card(Rank.r5, Suit.spade)]),
      ];
      final engine = DouDiZhuEngine(
          players: players, landlordId: 'p0', bottomCards: const []);
      final r = engine.play(0, [const Card(Rank.r3, Suit.spade)]);
      expect(r, isNotNull);
      // p0 已出完 → 牌局结束，座位不再轮转
      expect(engine.phase, DouDiZhuPhase.finished);
    });

    test('未出完时轮到下一家', () {
      final players = [
        DouDiZhuPlayerState(
            playerId: 'p0',
            name: 'P0',
            hand: [
              const Card(Rank.r3, Suit.spade),
              const Card(Rank.r9, Suit.heart)
            ]),
        DouDiZhuPlayerState(
            playerId: 'p1',
            name: 'P1',
            hand: [const Card(Rank.r4, Suit.spade)]),
        DouDiZhuPlayerState(
            playerId: 'p2',
            name: 'P2',
            hand: [const Card(Rank.r5, Suit.spade)]),
      ];
      final engine = DouDiZhuEngine(
          players: players, landlordId: 'p0', bottomCards: const []);
      expect(engine.play(0, [const Card(Rank.r3, Suit.spade)]), isNotNull);
      expect(engine.currentSeat, 1);
      expect(engine.phase, DouDiZhuPhase.playing);
    });

    test('首家不能 pass', () {
      final players = [
        DouDiZhuPlayerState(
            playerId: 'p0',
            name: 'P0',
            hand: [const Card(Rank.r3, Suit.spade)]),
        DouDiZhuPlayerState(
            playerId: 'p1',
            name: 'P1',
            hand: [const Card(Rank.r4, Suit.spade)]),
        DouDiZhuPlayerState(
            playerId: 'p2',
            name: 'P2',
            hand: [const Card(Rank.r5, Suit.spade)]),
      ];
      final engine = DouDiZhuEngine(
          players: players, landlordId: 'p0', bottomCards: const []);
      expect(engine.pass(0), isFalse);
    });

    test('两家 pass 后由最后出牌者重新领出', () {
      final players = [
        DouDiZhuPlayerState(
            playerId: 'p0',
            name: 'P0',
            hand: [
              const Card(Rank.r3, Suit.spade),
              const Card(Rank.r9, Suit.heart)
            ]),
        DouDiZhuPlayerState(
            playerId: 'p1',
            name: 'P1',
            hand: [const Card(Rank.r4, Suit.spade)]),
        DouDiZhuPlayerState(
            playerId: 'p2',
            name: 'P2',
            hand: [const Card(Rank.r5, Suit.spade)]),
      ];
      final engine = DouDiZhuEngine(
          players: players, landlordId: 'p0', bottomCards: const []);
      expect(engine.play(0, [const Card(Rank.r3, Suit.spade)]), isNotNull);
      expect(engine.currentSeat, 1);
      expect(engine.pass(1), isTrue);
      expect(engine.currentSeat, 2);
      expect(engine.pass(2), isTrue);
      // 回到 p0，且该轮重置（lastCombo 为空）
      expect(engine.currentSeat, 0);
      expect(engine.lastCombo, isNull);
    });

    test('结算：地主赢则农民输', () {
      final players = [
        DouDiZhuPlayerState(
            playerId: 'p0',
            name: 'P0',
            hand: [const Card(Rank.r3, Suit.spade)]),
        DouDiZhuPlayerState(
            playerId: 'p1',
            name: 'P1',
            hand: [const Card(Rank.r4, Suit.spade)]),
        DouDiZhuPlayerState(
            playerId: 'p2',
            name: 'P2',
            hand: [const Card(Rank.r5, Suit.spade)]),
      ];
      players[0].role = DouDiZhuRole.landlord;
      final engine = DouDiZhuEngine(
          players: players, landlordId: 'p0', bottomCards: const []);
      engine.play(0, [const Card(Rank.r3, Suit.spade)]);
      final s = engine.settle();
      expect(s.landlordWon, isTrue);
      expect(s.landlordScore, 1);
      expect(s.results['p0'], isTrue);
      expect(s.results['p1'], isFalse);
    });
  });

  group('三打哈引擎', () {
    test('叫分阶段：四人轮流', () {
      final deck = Deck.shuffled(Deck.sanDaHa());
      final players = [
        for (var i = 0; i < 4; i++)
          SanDaHaPlayerState(
            playerId: 'p$i',
            name: 'P$i',
            hand: deck.sublist(i * 21, (i + 1) * 21),
          ),
      ];
      final engine = SanDaHaEngine(
        players: players,
        dealerSeat: 0,
        bottomCards: deck.sublist(84, 92),
      );
      expect(engine.phase, SanDaHaPhase.bidding);
      expect(engine.callBid(0, 80), isTrue);
      expect(engine.currentSeat, 1);
      expect(engine.callBid(1, 75), isTrue);
      expect(engine.callBid(2, 0), isTrue);
      expect(engine.callBid(3, 70), isTrue);
      // 四人叫完 → 进入亮主阶段
      expect(engine.phase, SanDaHaPhase.declaringTrump);
    });

    test('叫分必须低于当前最高分', () {
      final deck = Deck.shuffled(Deck.sanDaHa());
      final players = [
        for (var i = 0; i < 4; i++)
          SanDaHaPlayerState(
            playerId: 'p$i',
            name: 'P$i',
            hand: deck.sublist(i * 21, (i + 1) * 21),
          ),
      ];
      final engine = SanDaHaEngine(
          players: players, dealerSeat: 0, bottomCards: deck.sublist(84, 92));
      expect(engine.callBid(0, 80), isTrue);
      // 80 已是最高，不能再叫 80
      expect(engine.callBid(1, 80), isFalse);
      expect(engine.callBid(1, 75), isTrue);
    });

    test('叫分必须是 5 的倍数且不超 80', () {
      final deck = Deck.shuffled(Deck.sanDaHa());
      final players = [
        for (var i = 0; i < 4; i++)
          SanDaHaPlayerState(
            playerId: 'p$i',
            name: 'P$i',
            hand: deck.sublist(i * 21, (i + 1) * 21),
          ),
      ];
      final engine = SanDaHaEngine(
          players: players, dealerSeat: 0, bottomCards: deck.sublist(84, 92));
      expect(engine.callBid(0, 83), isFalse);
      expect(engine.callBid(0, 85), isFalse);
      expect(engine.callBid(0, 80), isTrue);
    });

    test('亮主后庄家先出牌', () {
      final deck = Deck.shuffled(Deck.sanDaHa());
      final players = [
        for (var i = 0; i < 4; i++)
          SanDaHaPlayerState(
            playerId: 'p$i',
            name: 'P$i',
            hand: deck.sublist(i * 21, (i + 1) * 21),
          ),
      ];
      final engine = SanDaHaEngine(
          players: players, dealerSeat: 2, bottomCards: deck.sublist(84, 92));
      // 先走完叫分阶段
      for (var i = 0; i < 4; i++) {
        engine.callBid(i, 0);
      }
      expect(engine.phase, SanDaHaPhase.declaringTrump);
      expect(engine.declareTrump(trumpSuit: Suit.heart), isTrue);
      expect(engine.phase, SanDaHaPhase.playing);
      expect(engine.currentSeat, 2);
      expect(engine.trump.trumpSuit, Suit.heart);
    });

    test('抠底：底牌加入庄家手牌', () {
      final deck = Deck.shuffled(Deck.sanDaHa());
      final bottom = deck.sublist(84, 92);
      final players = [
        for (var i = 0; i < 4; i++)
          SanDaHaPlayerState(
            playerId: 'p$i',
            name: 'P$i',
            hand: deck.sublist(i * 21, (i + 1) * 21),
          ),
      ];
      final engine = SanDaHaEngine(
          players: players, dealerSeat: 0, bottomCards: bottom);
      for (var i = 0; i < 4; i++) {
        engine.callBid(i, 0);
      }
      final before = engine.players[0].handSize;
      engine.declareTrump(trumpSuit: Suit.heart);
      expect(engine.players[0].handSize, before + 8);
    });

    test('计分档位：清光 / 保庄 / 大倒', () {
      // 闲家 0 分 → 清光（庄家赢）
      expect(_resultFor(0, 80), SanDaHaResult.clearLight);
      // 闲家 35 分 < 庄分 80 → 保庄
      expect(_resultFor(35, 80), SanDaHaResult.keepDealer);
      // 闲家 85 分 = 庄分 → 跨庄
      expect(_resultFor(85, 80), SanDaHaResult.crossDealer);
      // 闲家 125 分 ≥ 庄分+40 → 小倒
      expect(_resultFor(125, 80), SanDaHaResult.smallOver);
      // 闲家 155 分 ≥ 庄分+70 → 大倒
      expect(_resultFor(155, 80), SanDaHaResult.bigOver);
    });

    test('引擎拒绝不在手牌中的牌', () {
      final deck = Deck.shuffled(Deck.sanDaHa());
      final players = [
        for (var i = 0; i < 4; i++)
          SanDaHaPlayerState(
            playerId: 'p$i',
            name: 'P$i',
            hand: deck.sublist(i * 21, (i + 1) * 21),
          ),
      ];
      final engine = SanDaHaEngine(
          players: players, dealerSeat: 0, bottomCards: deck.sublist(84, 92));
      engine.declareTrump(trumpSuit: Suit.heart);
      // 构造一张不在庄家手里的牌
      const fake = Card(Rank.jokerBig, Suit.spade);
      expect(engine.play(0, [fake]), isNull);
    });
  });
}

/// 用给定闲家得分推算结算档位。
SanDaHaResult _resultFor(int score, int dealerScore) {
  final deck = Deck.shuffled(Deck.sanDaHa());
  final players = [
    for (var i = 0; i < 4; i++)
      SanDaHaPlayerState(
        playerId: 'p$i',
        name: 'P$i',
        hand: deck.sublist(i * 21, (i + 1) * 21),
      ),
  ];
  final engine = SanDaHaEngine(
    players: players,
    dealerSeat: 0,
    bottomCards: deck.sublist(84, 92),
    dealerScore: dealerScore,
  );
  // 直接把分数塞进闲家状态
  for (var i = 1; i < 4; i++) {
    players[i].capturedScore = score ~/ 3;
  }
  // 余额给第一家闲家，保证总分精确
  players[1].capturedScore += score - (score ~/ 3) * 3;
  return engine.settle().result;
}
