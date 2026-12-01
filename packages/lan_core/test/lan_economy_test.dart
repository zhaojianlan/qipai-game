import 'dart:math';

import 'package:game_core/game_core.dart';
import 'package:lan_core/src/lan_game_server.dart';
import 'package:lan_core/src/lan_room.dart';
import 'package:test/test.dart';

void main() {
  group('局域网跨端局注转移', () {
    test('1 真人 + 2 电脑：真人赢 → 收走电脑输掉的局注（系统池垫付）', () {
      final server = LanGameServer(
        room: _oneHumanTwoBotRoom(),
        random: Random(2026),
      );
      server.reportWallet('u1', 500);
      server.start();

      final results = _playToEnd(server, humanSeat: 0);
      expect(server.isFinished, isTrue);

      final settlement = server.settlement!;
      final economy = (settlement['economy'] as Map).cast<String, dynamic>();
      expect(economy, hasLength(3));
      expect(economy.containsKey('u1'), isTrue);

      final mine = (economy['u1']! as Map).cast<String, dynamic>();
      expect(mine['stake'], 30, reason: '斗地主局注 30');
      expect(mine['stakeCollected'], isA<int>());

      if (results['u1'] == true) {
        // 真人赢：两个电脑各输一份，系统池垫付 → 收 60
        expect(mine['stakePaid'], 0);
        expect(mine['stakeCollected'], 60);
      } else {
        // 真人输：付一份局注；没有真人赢家 → 彩池进系统池
        expect(mine['stakePaid'], 30);
        expect(mine['stakeCollected'], 0);
      }
    });

    test('余额不足时只扣到 0，赢家按实收金额计算', () {
      final server = LanGameServer(
        room: _oneHumanTwoBotRoom(),
        random: Random(2026),
      );
      server.reportWallet('u1', 7);
      server.start();

      final results = _playToEnd(server, humanSeat: 0);
      expect(server.isFinished, isTrue);

      final economy = (server.settlement!['economy'] as Map).cast<String, dynamic>();
      final mine = (economy['u1']! as Map).cast<String, dynamic>();
      if (results['u1'] == true) {
        expect(mine['stakeCollected'], 60);
      } else {
        expect(mine['stakePaid'], 7, reason: '余额 7，只扣 7，不欠账');
      }
    });

    test('结算只算一次：重复取 settlement 不会重复扣款', () {
      final server = LanGameServer(
        room: _oneHumanTwoBotRoom(),
        random: Random(2026),
      );
      server.reportWallet('u1', 500);
      server.start();
      _playToEnd(server, humanSeat: 0);

      final first = (server.settlement!['economy'] as Map)['u1']! as Map;
      final second = (server.settlement!['economy'] as Map)['u1']! as Map;
      expect(second['stakePaid'], first['stakePaid']);
      expect(second['stakeCollected'], first['stakeCollected']);
    });

    test('没上报余额的玩家按 0 算，不会凭空扣成负数', () {
      final server = LanGameServer(
        room: _oneHumanTwoBotRoom(),
        random: Random(2026),
      );
      // 故意不上报
      server.start();
      _playToEnd(server, humanSeat: 0);

      final economy = (server.settlement!['economy'] as Map).cast<String, dynamic>();
      final mine = (economy['u1']! as Map).cast<String, dynamic>();
      expect(mine['stakePaid'], 0);
      expect(mine['stakeCollected'], isNonNegative);
    });

    test('reportWallet 负数余额按 0 处理', () {
      final server = LanGameServer(room: _oneHumanTwoBotRoom(), random: Random(1));
      server.reportWallet('u1', -100);
      expect(server.balanceOf('u1'), 0);
    });
  });
}

// ---------------- 测试辅助 ----------------

/// 1 个真人（座位 0）+ 2 个电脑的斗地主房间。
LanRoom _oneHumanTwoBotRoom() {
  final seats = <LanSeat>[
    LanSeat(seatIndex: 0)
      ..userId = 'u1'
      ..name = '甲'
      ..online = true
      ..ready = true
      ..isHost = true,
    LanSeat(seatIndex: 1)
      ..isBot = true
      ..name = '电脑1'
      ..online = true
      ..ready = true,
    LanSeat(seatIndex: 2)
      ..isBot = true
      ..name = '电脑2'
      ..online = true
      ..ready = true,
  ];
  return LanRoom(
    roomId: 'econ_room',
    kind: 'douDiZhu',
    roomName: '经济测试房',
    hostId: 'u1',
    seats: seats,
    phase: 'waiting',
  );
}

/// 把一局打到结束；真人座位用 AI 代打。返回每个人的胜负。
Map<String, bool> _playToEnd(LanGameServer server, {required int humanSeat}) {
  final ai = DouDiZhuAi();
  var guard = 0;
  while (!server.isFinished && guard++ < 5000) {
    server.stepBots();
    if (server.isFinished) break;

    // 叫地主阶段：真人座位直接叫地主
    if (server.phase == 'bidding') {
      if (server.currentSeat == humanSeat) {
        server.callLandlordBid(humanSeat, 3);
      }
      continue;
    }
    if (server.phase != 'playing') break;

    if (server.currentSeat != humanSeat) continue;

    final hand = (server.stateFor('u1')['myHand'] as List)
        .map((e) => _cardFromJson((e as Map).cast<String, dynamic>()))
        .toList();
    final decision = ai.decide(
      hand: hand,
      lead: server.lastCombo,
      cardsLeftInPlay: hand.length,
    );
    if (decision.cards.isEmpty) {
      server.pass(humanSeat);
    } else {
      server.play(humanSeat, decision.cards);
    }
  }

  final results = <String, bool>{};
  final raw = server.settlement?['results'] as Map?;
  if (raw != null) {
    for (final e in raw.entries) {
      results[e.key.toString()] = e.value == true;
    }
  }
  return results;
}

/// 从协议 JSON 还原一张牌。
Card _cardFromJson(Map<String, dynamic> json) => Card(
      Rank.fromIndex(json['r'] as int),
      Suit.fromIndex(json['s'] as int),
      copy: json['c'] as int,
    );
