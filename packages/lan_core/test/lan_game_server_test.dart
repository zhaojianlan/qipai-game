import 'dart:math';

import 'package:game_core/game_core.dart';
import 'package:lan_core/src/lan_game_server.dart';
import 'package:lan_core/src/lan_room.dart';
import 'package:test/test.dart';

void main() {
  group('斗地主服务端', () {
    test('发牌后每家 17 张、底牌 3 张', () {
      final server = LanGameServer(room: _ddzHumanRoom(), random: Random(42));
      server.start();

      expect(server.phase, 'bidding');

      final seats = server.stateFor('u1')['seats'] as List;
      expect(seats.length, 3);
      for (final s in seats) {
        expect((s as Map<String, dynamic>)['handSize'], 17);
      }

      // 三家手牌互不相同
      final hands = ['u1', 'u2', 'u3']
          .map((id) => _keysOf(server.stateFor(id)['myHand']))
          .toList();
      expect(hands[0].length, 17);
      expect(hands[1].length, 17);
      expect(hands[2].length, 17);
      expect(hands[0].intersection(hands[1]), isEmpty);
      expect(hands[1].intersection(hands[2]), isEmpty);
      expect(hands[0].intersection(hands[2]), isEmpty);

      // 底牌在定地主之前谁也看不到
      for (final id in ['u1', 'u2', 'u3']) {
        expect(server.stateFor(id)['bottomCards'], isEmpty);
      }
    });

    test('叫地主后地主拿到 3 张底牌，其余是农民', () {
      final server = LanGameServer(room: _ddzHumanRoom(), random: Random(42));
      server.start();

      // 非法调用：不是当前叫分的座位 / 叫分超出 0..3
      expect(server.callLandlordBid(1, 1), isFalse);
      expect(server.callLandlordBid(0, 4), isFalse);
      expect(server.callLandlordBid(0, -1), isFalse);

      // 正常按座位顺序叫分：1 / 2 / 0 → 2 号位（seat 1）是地主
      expect(server.callLandlordBid(0, 1), isTrue);
      expect(server.callLandlordBid(1, 2), isTrue);
      expect(server.callLandlordBid(2, 0), isTrue);

      expect(server.phase, 'playing');
      final state = server.stateFor('u1');
      final seats = state['seats'] as List;
      expect(state['landlordSeat'], 1);
      expect((seats[1] as Map<String, dynamic>)['handSize'], 20); // 17 + 3 张底牌
      expect((seats[0] as Map<String, dynamic>)['handSize'], 17);
      expect((seats[2] as Map<String, dynamic>)['handSize'], 17);
      expect((seats[1] as Map<String, dynamic>)['role'], '地主');
      expect((seats[0] as Map<String, dynamic>)['role'], '农民');
      expect((seats[2] as Map<String, dynamic>)['role'], '农民');
      expect(state['landlordId'], 'u2');

      // 底牌只有地主看得到
      expect(server.stateFor('u2')['bottomCards'], hasLength(3));
      expect(server.stateFor('u1')['bottomCards'], isEmpty);
      expect(server.stateFor('u3')['bottomCards'], isEmpty);
    });

    test('叫地主后不能重复叫、不能越序叫', () {
      final server = LanGameServer(room: _ddzHumanRoom(), random: Random(42));
      server.start();

      expect(server.callLandlordBid(0, 1), isTrue);
      // 同一轮不能重复叫
      expect(server.callLandlordBid(0, 2), isFalse);
      // 不能越序叫
      expect(server.callLandlordBid(2, 0), isFalse);
      // 叫分必须高于当前最高叫分
      expect(server.callLandlordBid(1, 1), isFalse);
      expect(server.callLandlordBid(1, 2), isTrue);
    });

    test('非法牌型被拒绝、合法牌型被接受', () {
      final server = LanGameServer(room: _ddzHumanRoom(), random: Random(42));
      server.start();

      // 0 号位叫地主 → 地主是 0 号位，并由他先出牌
      expect(server.callLandlordBid(0, 3), isTrue);
      expect(server.phase, 'playing');
      expect(server.currentSeat, 0);

      final seat0 = _handOf(server.stateFor('u1'));
      final seat1 = _handOf(server.stateFor('u2'));
      expect(seat0.length, 20);
      expect(seat1.length, 17);

      // 合法牌型：一张单牌
      expect(server.play(0, [seat0.first]), isTrue);
      expect(server.currentSeat, 1);

      // 非法牌型：两张不同点数的牌（既不是对子，也构不成顺子）
      final twoDiff = _twoDifferentRanks(seat1);
      expect(server.play(1, twoDiff), isFalse);

      // 状态没有被这次非法出牌改变
      expect(server.currentSeat, 1);
      expect(_handOf(server.stateFor('u2')).length, 17);
    });

    test('非当前回合出牌被拒绝', () {
      final server = LanGameServer(room: _ddzHumanRoom(), random: Random(42));
      server.start();
      expect(server.callLandlordBid(0, 3), isTrue);

      final seat0 = _handOf(server.stateFor('u1'));
      expect(server.play(0, [seat0.first]), isTrue);
      expect(server.currentSeat, 1);

      // 轮到 1 号位了，0 号位再出牌必须被拒绝
      expect(server.play(0, [seat0[1]]), isFalse);
      expect(server.currentSeat, 1);
      expect(_handOf(server.stateFor('u1')).length, 19);
    });

    test('伪造手里没有的牌被拒绝', () {
      final server = LanGameServer(room: _ddzHumanRoom(), random: Random(42));
      server.start();
      expect(server.callLandlordBid(0, 3), isTrue);

      final seat0 = _handOf(server.stateFor('u1'));
      final fake = Deck.douDiZhu().firstWhere((c) => !seat0.contains(c));
      expect(server.play(0, [fake]), isFalse);
      expect(_handOf(server.stateFor('u1')).length, 20);
    });

    test('stateFor 不泄露别人的手牌', () {
      final server = LanGameServer(room: _ddzHumanRoom(), random: Random(7));
      server.start();
      server.callLandlordBid(0, 3);
      // 打一张牌出去（这是公开信息，不算泄露）
      server.play(0, [_handOf(server.stateFor('u1')).first]);

      final ids = ['u1', 'u2', 'u3'];
      final states = {for (final id in ids) id: server.stateFor(id)};
      final own = {for (final id in ids) id: _keysOf(states[id]!['myHand'])};

      for (final id in ids) {
        final state = states[id]!;
        final all = _collectCardKeys(state);
        final visible = {
          ..._keysOf(state['lastPlayed']),
          ..._keysOf(state['bottomCards']),
        };

        // JSON 里出现的每一张牌，都必须是我的牌或公开的牌
        final allowed = {...own[id]!, ...visible};
        expect(
          all.difference(allowed),
          isEmpty,
          reason: '$id 的状态里出现了不该看到的牌',
        );

        // 别人的手牌一张都不能出现
        for (final other in ids) {
          if (other == id) continue;
          expect(
            all.intersection(own[other]!),
            isEmpty,
            reason: '$id 看到了 $other 的手牌',
          );
        }
      }
    });

    test('没开局时状态是空手牌、currentSeat 合法', () {
      final server = LanGameServer(room: _ddzHumanRoom(), random: Random(42));
      final state = server.stateFor('u1');
      expect(state['phase'], 'waiting');
      expect(state['myHand'], isEmpty);
      expect(state['currentSeat'], 0);
      expect(server.currentSeat, inInclusiveRange(0, 2));
    });
  });

  group('三打哈服务端', () {
    test('发牌后每家 21 张、底牌 8 张', () {
      final server = LanGameServer(room: _sdhHumanRoom(), random: Random(11));
      server.start();

      expect(server.phase, 'bidding');
      final seats = server.stateFor('u1')['seats'] as List;
      expect(seats.length, 4);
      for (final s in seats) {
        expect((s as Map<String, dynamic>)['handSize'], 21);
      }
      for (final id in ['u1', 'u2', 'u3', 'u4']) {
        expect(_handOf(server.stateFor(id)).length, 21);
        expect(server.stateFor(id)['bottomCards'], isEmpty);
      }
    });

    test('叫分与亮主流程', () {
      final server = LanGameServer(room: _sdhHumanRoom(), random: Random(11));
      server.start();

      // 非法：不是当前座位 / 不是 5 的倍数
      expect(server.callBid(1, 20), isFalse);
      expect(server.callBid(0, 21), isFalse);
      expect(server.callBid(0, 85), isFalse);

      // 正常叫分（必须低于当前最高叫分）
      expect(server.callBid(0, 20), isTrue);
      expect(server.callBid(1, 10), isTrue);
      expect(server.callBid(2, 0), isTrue);
      expect(server.callBid(3, 0), isTrue);

      // 最高叫分者是庄家
      expect(server.phase, 'declaringTrump');
      final state = server.stateFor('u1');
      expect(state['dealerSeat'], 0);
      expect((state['seats'] as List)[0]['role'], '庄家');
      expect((state['seats'] as List)[1]['role'], '闲家');

      // 非庄家不能亮主
      expect(server.declareTrump(1, trumpSuit: Suit.heart), isFalse);
      expect(server.phase, 'declaringTrump');

      // 庄家亮主并抠底：21 + 8 = 29 张，并由庄家先出牌
      expect(
        server.declareTrump(0, trumpSuit: Suit.heart, keepBottom: false),
        isTrue,
      );
      expect(server.phase, 'playing');
      expect((server.stateFor('u1')['seats'] as List)[0]['handSize'], 29);
      expect(_handOf(server.stateFor('u1')).length, 29);
      expect(server.currentSeat, 0);
      expect(server.stateFor('u1')['trumpSuit'], Suit.heart.suitIndex);
      expect(server.stateFor('u1')['bottomCards'], hasLength(8));
      expect(server.stateFor('u2')['bottomCards'], isEmpty);
    });

    test('保留底牌（不抠底）时庄家仍是 21 张', () {
      final server = LanGameServer(room: _sdhHumanRoom(), random: Random(11));
      server.start();
      server.callBid(0, 20);
      server.callBid(1, 10);
      server.callBid(2, 0);
      server.callBid(3, 0);

      expect(
        server.declareTrump(0, trumpSuit: Suit.heart, keepBottom: true),
        isTrue,
      );
      expect(_handOf(server.stateFor('u1')).length, 21);
      expect(server.phase, 'playing');
    });

    test('非法跟牌被拒绝', () {
      final server = LanGameServer(room: _sdhHumanRoom(), random: Random(11));
      server.start();
      server.callBid(0, 20);
      server.callBid(1, 10);
      server.callBid(2, 0);
      server.callBid(3, 0);
      server.declareTrump(0, trumpSuit: Suit.heart, keepBottom: false);

      const trump = TrumpContext(trumpSuit: Suit.heart);
      final dealerHand = _handOf(server.stateFor('u1'));
      final farmerHand = _handOf(server.stateFor('u2'));

      // 庄家领出一张普通副牌
      final lead = dealerHand.where((c) => trump.isSideCard(c)).toList();
      expect(lead, isNotEmpty);
      final leadCard = lead.first;
      expect(server.play(0, [leadCard]), isTrue);
      expect(server.currentSeat, 1);

      // 跟不同花色的副牌 → 引擎必须拒绝（副牌必须跟同花色）
      final bad = farmerHand
          .where((c) => trump.isSideCard(c) && c.suit != leadCard.suit)
          .toList();
      expect(bad, isNotEmpty, reason: '测试数据里应该有不同花色的副牌');
      expect(server.play(1, [bad.first]), isFalse);

      // 手里没有的牌（伪造）同样被拒绝
      final fake = Deck.sanDaHa().firstWhere((c) => !farmerHand.contains(c));
      expect(server.play(1, [fake]), isFalse);

      // 状态没有被非法出牌改变
      expect(server.currentSeat, 1);
      expect(_handOf(server.stateFor('u2')).length, 21);
    });

    test('非当前回合出牌被拒绝', () {
      final server = LanGameServer(room: _sdhHumanRoom(), random: Random(11));
      server.start();
      server.callBid(0, 20);
      server.callBid(1, 10);
      server.callBid(2, 0);
      server.callBid(3, 0);
      server.declareTrump(0, trumpSuit: Suit.heart, keepBottom: false);

      final dealerHand = _handOf(server.stateFor('u1'));
      const trump = TrumpContext(trumpSuit: Suit.heart);
      final lead = dealerHand.where((c) => trump.isSideCard(c)).toList();
      expect(server.play(0, [lead.first]), isTrue);
      expect(server.currentSeat, 1);

      // 轮到 1 号位了，0 号位再出牌必须被拒绝
      expect(server.play(0, [dealerHand.first]), isFalse);
      expect(server.currentSeat, 1);
    });
  });

  group('电脑玩家', () {
    test(
      '全电脑斗地主对局能跑完并产生结算',
      () {
        final server = LanGameServer(
          room: _allBotRoom('douDiZhu', 3),
          random: Random(42),
        );
        server.start();

        var guard = 0;
        while (!server.isFinished && guard++ < 5000) {
          server.stepBots();
          // currentSeat 必须始终是合法座位
          expect(server.currentSeat, inInclusiveRange(0, 2));
        }

        expect(server.isFinished, isTrue);
        expect(server.winnerId, isNotNull);
        expect(server.winnerId, isNotEmpty);

        final settlement = server.settlement;
        expect(settlement, isNotNull);
        expect((settlement!['results'] as Map).length, 3);
        expect(settlement['landlordWon'], isA<bool>());
        expect((settlement['scores'] as Map).length, 3);
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );

    test(
      '全电脑三打哈对局能跑完并产生结算',
      () {
        final server = LanGameServer(
          room: _allBotRoom('sanDaHa', 4),
          random: Random(2026),
        );
        server.start();

        var guard = 0;
        while (!server.isFinished && guard++ < 5000) {
          server.stepBots();
          expect(server.currentSeat, inInclusiveRange(0, 3));
        }

        expect(server.isFinished, isTrue);
        expect(server.winnerId, isNotNull);

        final settlement = server.settlement;
        expect(settlement, isNotNull);
        expect((settlement!['results'] as Map).length, 4);
        expect(settlement['resultCode'], isA<String>());
        expect(settlement['score'], isA<int>());
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );

    test('真人回合时 stepBots 不会替真人出牌', () {
      final room = _ddzHumanRoom();
      final server = LanGameServer(room: room, random: Random(42));
      server.start();

      // 叫地主轮到 0 号位（真人 u1）→ 电脑不参与
      server.stepBots();
      expect(server.currentSeat, 0);
      expect(server.phase, 'bidding');

      // 真人叫完地主后，如果轮到真人，stepBots 也不动
      server.callLandlordBid(0, 3);
      server.stepBots();
      expect(server.currentSeat, 0);
      expect(_handOf(server.stateFor('u1')).length, 20);
    });
  });

  group('协议状态', () {
    test('stateFor 的字段齐整', () {
      final server = LanGameServer(room: _ddzHumanRoom(), random: Random(42));
      server.start();
      server.callLandlordBid(0, 3);

      final state = server.stateFor('u2');
      expect(state['kind'], 'douDiZhu');
      expect(state['phase'], 'playing');
      expect(state['currentSeat'], 0);
      expect(state['mySeat'], 1);
      expect(state['winnerId'], isNull);
      expect(state['settlement'], isNull);
      expect(state['lastPlayed'], isEmpty);
      expect(state['lastPlayedSeat'], -1);

      final seats = state['seats'] as List;
      final seat = seats[1] as Map<String, dynamic>;
      expect(seat['seatIndex'], 1);
      expect(seat['name'], '乙');
      expect(seat['isBot'], isFalse);
      expect(seat['isHost'], isFalse);
      expect(seat['online'], isTrue);
      expect(seat['handSize'], 17);
      expect(seat['role'], '农民');
      expect(seat['bid'], 0);

      // 牌的元素格式：{'r': 点数, 's': 花色, 'c': 第几副}
      final hand = state['myHand'] as List;
      expect(hand, hasLength(17));
      final card = hand.first as Map<String, dynamic>;
      expect(card.keys.toSet(), {'r', 's', 'c'});
      expect(card['r'], isA<int>());
      expect(card['s'], isA<int>());
      expect(card['c'], isA<int>());
    });

    test('不在房间的用户拿不到任何手牌', () {
      final server = LanGameServer(room: _ddzHumanRoom(), random: Random(42));
      server.start();
      server.callLandlordBid(0, 3);

      final state = server.stateFor('nobody');
      expect(state['mySeat'], -1);
      expect(state['myHand'], isEmpty);
      expect(_collectCardKeys(state), isEmpty);
    });
  });
}

// ---------------- 测试辅助 ----------------

/// 3 个真人的斗地主房间。
LanRoom _ddzHumanRoom() {
  final m = LanRoomManager();
  final room = m.createRoom(
    hostUserId: 'u1',
    hostName: '甲',
    kind: 'douDiZhu',
    roomName: '斗地主房',
  );
  m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
  m.joinRoom(roomId: room.roomId, userId: 'u3', name: '丙');
  return room;
}

/// 4 个真人的三打哈房间。
LanRoom _sdhHumanRoom() {
  final m = LanRoomManager();
  final room = m.createRoom(
    hostUserId: 'u1',
    hostName: '甲',
    kind: 'sanDaHa',
    roomName: '三打哈房',
  );
  m.joinRoom(roomId: room.roomId, userId: 'u2', name: '乙');
  m.joinRoom(roomId: room.roomId, userId: 'u3', name: '丙');
  m.joinRoom(roomId: room.roomId, userId: 'u4', name: '丁');
  return room;
}

/// 全电脑房间（房主位也是电脑，所以直接拼座位，不走 [LanRoomManager]）。
LanRoom _allBotRoom(String kind, int seatCount) {
  final seats = <LanSeat>[
    for (var i = 0; i < seatCount; i++)
      LanSeat(seatIndex: i)
        ..isBot = true
        ..name = '电脑$i'
        ..online = true
        ..ready = true,
  ];
  seats.first.isHost = true;
  return LanRoom(
    roomId: 'bot_room',
    kind: kind,
    roomName: '全电脑房',
    hostId: 'bot_0',
    seats: seats,
    phase: 'playing',
  );
}

/// 从协议 JSON 还原一张牌。
Card _cardFromJson(Map<String, dynamic> json) => Card(
      Rank.fromIndex(json['r'] as int),
      Suit.fromIndex(json['s'] as int),
      copy: json['c'] as int,
    );

/// 取某个客户端看到的手牌。
List<Card> _handOf(Map<String, dynamic> state) {
  final raw = state['myHand'];
  if (raw is! List) return const [];
  return raw.map((e) => _cardFromJson(e as Map<String, dynamic>)).toList();
}

/// 牌列表 → 牌标识集合。
Set<String> _keysOf(dynamic list) {
  if (list is! List) return <String>{};
  return list.map((e) {
    final m = e as Map<String, dynamic>;
    return '${m['r']}_${m['s']}_${m['c']}';
  }).toSet();
}

/// 递归找出 JSON 里所有「牌」（含 `r`/`s`/`c` 三个键的 Map）。
Set<String> _collectCardKeys(dynamic node) {
  final out = <String>{};
  void walk(dynamic n) {
    if (n is Map) {
      if (n.containsKey('r') && n.containsKey('s') && n.containsKey('c')) {
        out.add('${n['r']}_${n['s']}_${n['c']}');
        return;
      }
      n.values.forEach(walk);
    } else if (n is List) {
      n.forEach(walk);
    }
  }

  walk(node);
  return out;
}

/// 取两张点数不同的牌（凑一个非法牌型）。
List<Card> _twoDifferentRanks(List<Card> hand) {
  if (hand.length < 2) return const [];
  final out = <Card>[hand.first];
  for (final c in hand.skip(1)) {
    if (c.rank != out.first.rank) {
      out.add(c);
      break;
    }
  }
  return out;
}
