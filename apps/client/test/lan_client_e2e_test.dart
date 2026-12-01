import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lan_core/lan_core.dart';

import 'package:qipai_client/core/game_types.dart';
import 'package:qipai_client/net/game_client.dart';

/// 客户端 ↔ 局域网房主服务端的**真联机**测试。
///
/// **为什么必须真连**：客户端解析协议（`roomState` / `gameState`）如果和服务端
/// 发的不一致，单测两边各自都过，真机上就是「房间建好了但卡在等开局」。
/// 这里起一个真的 `LanHost`，用真的 `GameClient` 连上去走一遍。
void main() {
  group('客户端 ↔ 局域网房主', () {
    late LanHost host;
    late GameClient client;
    late List<ServerMessage> inbox;

    setUp(() async {
      host = await LanHost.start(wsPort: 0, udpPort: 0);
      client = GameClient(baseUrl: 'ws://127.0.0.1:${host.wsPort}/ws');
      await client.connect(userId: 'u_me', name: '我');
      inbox = <ServerMessage>[];
      client.messages.listen(inbox.add);
    });

    tearDown(() async {
      await client.dispose();
      await host.dispose();
    });

    /// 等一条满足条件的消息（**广播流不缓冲**，所以先收集再筛）。
    Future<ServerMessage> waitFor(
      bool Function(ServerMessage m) match, {
      Duration timeout = const Duration(seconds: 8),
    }) async {
      final deadline = DateTime.now().add(timeout);
      while (true) {
        for (final m in inbox) {
          if (match(m)) return m;
        }
        if (DateTime.now().isAfter(deadline)) {
          throw StateError('等待消息超时；已收到 ${inbox.map((m) => m.type).toList()}');
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    test('建房 → 收到 roomState → 开局 → 收到 gameState（含自己的 17 张牌）', () async {
      client.createRoom(
        kind: GameKind.douDiZhu,
        roomName: '客户端联机测试',
        botCount: 2,
      );

      // 1) 房间状态能被客户端解析出来
      final roomMsg = await waitFor((m) => m.type == 'roomState');
      final room = LanRoomState.fromJson(roomMsg.data);
      expect(room, isNotNull);
      expect(room!.roomId, isNotEmpty);
      expect(room.seats.length, 3);
      expect(room.mySeat, 0);

      // 2) 开局 → 牌局状态
      client.startRoom();
      final gameMsg = await waitFor((m) => m.type == 'gameState');
      final data = gameMsg.data;
      expect(data['kind'], 'douDiZhu');
      expect(data['phase'], 'bidding');
      expect(data['mySeat'], 0);

      // 3) 自己的手牌是 17 张，格式是 {'r','s','c'}
      final myHand = data['myHand'] as List;
      expect(myHand.length, 17);
      for (final card in myHand) {
        expect(card['r'], isA<int>());
        expect(card['s'], isA<int>());
        expect(card['c'], isA<int>());
      }

      // 4) 别人的手牌不在这份数据里（只有一个 myHand 字段）
      expect(data.keys.where((k) => k == 'myHand').length, 1);
      expect(data.containsKey('hands'), isFalse);

      // 5) 叫地主（3 分 = 叫地主）→ 进入出牌阶段
      client.callLandlordBid(3);
      final playing = await waitFor(
        (m) => m.type == 'gameState' && m.data['phase'] == 'playing',
      );
      expect(playing.data['currentSeat'], 0);
      // 地主会拿到 3 张底牌 → 17 + 3 = 20 张
      expect((playing.data['myHand'] as List).length, 20);
      expect((playing.data['bottomCards'] as List).length, 3);

      // 6) 出一手合法牌 → 服务端接受（不会回 gameError）
      final hand = playing.data['myHand'] as List;
      client.play(_toCards([hand.first]));
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final errors = inbox.where((m) => m.type == 'gameError').toList();
      expect(errors, isEmpty, reason: '合法出牌不应被拒：${errors.map((e) => e.data)}');

      // 7) 服务端会广播新的牌局状态（我的牌少了一张）
      final after = await waitFor(
        (m) =>
            m.type == 'gameState' &&
            m.data['phase'] == 'playing' &&
            ((m.data['myHand'] as List?)?.length ?? 99) == 19,
      );
      expect((after.data['myHand'] as List).length, 19);
    });

    test('不是自己的回合出牌 → 收到 gameError', () async {
      client.createRoom(kind: GameKind.douDiZhu, roomName: '回合测试', botCount: 2);
      await waitFor((m) => m.type == 'roomState');
      client.startRoom();
      final bidding = await waitFor((m) => m.type == 'gameState');

      // 还在叫地主阶段，直接出牌是非法的
      client.play(_toCards([(bidding.data['myHand'] as List).first]));
      final err = await waitFor((m) => m.type == 'gameError');
      expect(err.data['code'], anyOf('illegal_play', 'no_game'));
    });
  });
}

/// 把协议里的牌数组还原成客户端的 PlayingCard。
List<PlayingCard> _toCards(List<dynamic> raw) {
  return [
    for (final item in raw)
      PlayingCard(
        PlayingRank.fromIndex(item['r'] as int),
        PlayingSuit.fromIndex(item['s'] as int),
        copy: (item['c'] as int?) ?? 0,
      ),
  ];
}
