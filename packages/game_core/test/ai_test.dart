import 'dart:math';

import 'package:test/test.dart';
import 'package:game_core/game_core.dart';

void main() {
  group('斗地主 AI', () {
    test('AI 在多局随机对局中永不打出非法牌', () {
      final rng = Random(20261201);
      const parser = DouDiZhuComboParser();

      for (var round = 0; round < 200; round++) {
        final deck = Deck.shuffled(Deck.douDiZhu(), random: rng);
        final hands = [
          List<Card>.of(deck.sublist(0, 17)),
          List<Card>.of(deck.sublist(17, 34)),
          List<Card>.of(deck.sublist(34, 51)),
        ];
        final bottom = deck.sublist(51, 54);

        final players = [
          DouDiZhuPlayerState(playerId: 'p0', name: 'P0', hand: hands[0]),
          DouDiZhuPlayerState(playerId: 'p1', name: 'P1', hand: hands[1]),
          DouDiZhuPlayerState(playerId: 'p2', name: 'P2', hand: hands[2]),
        ];
        // 地主固定为 p0
        players[0].role = DouDiZhuRole.landlord;
        players[0].addCards(bottom);

        final engine = DouDiZhuEngine(
          players: players,
          landlordId: 'p0',
          bottomCards: bottom,
        );

        final ai = DouDiZhuAi(difficulty: AiDifficulty.hard);
        var guard = 0;
        while (engine.phase == DouDiZhuPhase.playing && guard++ < 500) {
          final seat = engine.currentSeat;
          final hand = engine.currentPlayer.hand;
          if (hand.isEmpty) break;

          final decision = ai.decide(
            hand: hand,
            lead: engine.lastCombo,
            cardsLeftInPlay: hand.length,
          );

          // AI 可能选择过牌（无牌可压）
          if (decision.isPass) {
            expect(engine.pass(seat), isTrue,
                reason: 'AI 过牌时引擎必须接受');
            continue;
          }

          // AI 出牌必须是合法牌型
          final combo = parser.parse(decision.cards);
          expect(combo, isNotNull,
              reason: 'AI 打出了非法牌型：${decision.cards}');
          expect(decision.cards.length, lessThanOrEqualTo(hand.length));

          // 打的每张牌都必须在手里
          final handSet = hand.toSet();
          for (final c in decision.cards) {
            expect(handSet.contains(c), isTrue,
                reason: 'AI 打了手里没有的牌：$c');
          }

          // 能压过上家
          final lead = engine.lastCombo;
          if (lead != null) {
            expect(parser.canBeat(combo!, lead), isTrue,
                reason: 'AI 打出了压不过的牌：${decision.cards} vs $lead');
          }

          // 通过引擎校验（服务端权威校验路径）
          final accepted = engine.play(seat, decision.cards);
          expect(accepted, isNotNull,
              reason: '引擎拒绝了 AI 的合法出牌：${decision.cards}');
        }
        expect(guard, lessThan(500), reason: '牌局未在 500 步内结束');
      }
    });

    test('AI 三档难度都能完成一局', () {
      for (final diff in AiDifficulty.values) {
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
        final ai = DouDiZhuAi(difficulty: diff);
        var guard = 0;
        while (engine.phase == DouDiZhuPhase.playing && guard++ < 500) {
          final d = ai.decide(
            hand: engine.currentPlayer.hand,
            lead: engine.lastCombo,
            cardsLeftInPlay: engine.currentPlayer.handSize,
          );
          if (d.isPass) {
            expect(engine.pass(engine.currentSeat), isTrue);
            continue;
          }
          if (engine.play(engine.currentSeat, d.cards) == null) break;
        }
        expect(engine.phase, DouDiZhuPhase.finished,
            reason: '$diff 难度未能完成牌局');
      }
    });
  });

  group('三打哈 AI', () {
    test('AI 出牌始终合法', () {
      final rng = Random(777);
      const trump = TrumpContext(trumpSuit: Suit.heart);
      const parser = SanDaHaComboParser(trump);
      const checker = SanDaHaFollowChecker(trump);
      final ai = SanDaHaAi.withTrump(() => trump,
          difficulty: SanDaHaAiDifficulty.hard);

      for (var round = 0; round < 60; round++) {
        final deck = Deck.shuffled(Deck.sanDaHa(), random: rng);
        final hand = List<Card>.of(deck.sublist(0, 21));

        // 随机领出/跟牌场景
        for (var turn = 0; turn < 12; turn++) {
          if (hand.isEmpty) break;
          final lead = turn == 0 ? null : parser.parse([hand.first]);
          final decision = ai.decide(
            hand: hand,
            lead: lead,
            isDealer: false,
          );
          if (decision.cards.isEmpty) break; // 过牌，跳过本轮

          final combo = parser.parse(decision.cards);
          expect(combo, isNotNull,
              reason: 'AI 打出了非法牌型：${decision.cards}');

          final handSet = hand.toSet();
          for (final c in decision.cards) {
            expect(handSet.contains(c), isTrue);
          }

          if (lead != null) {
            final res = checker.check(lead: lead, hand: hand, play: combo!);
            expect(res.ok, isTrue,
                reason: 'AI 打出非法跟牌：${decision.cards}，原因 ${res.reason}');
          }
          hand.removeWhere((c) => decision.cards.contains(c));
        }
      }
    });
  });

  group('引擎防作弊', () {
    test('服务端拒绝不在手牌中的牌', () {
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
      // p0 想出手里没有的 K
      final result = engine.play(0, [const Card(Rank.rK, Suit.heart)]);
      expect(result, isNull, reason: '引擎必须拒绝伪造的牌');
      expect(engine.currentPlayer.handSize, 1, reason: '手牌不应被扣减');
    });

    test('非当前玩家不能出牌', () {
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
      // p1 不是当前玩家
      final result = engine.play(1, [const Card(Rank.r4, Suit.spade)]);
      expect(result, isNull);
    });
  });
}
