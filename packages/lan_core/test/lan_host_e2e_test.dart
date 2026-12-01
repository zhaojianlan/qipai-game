import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:lan_core/lan_core.dart';
import 'package:test/test.dart';

/// 端到端联调测试：真起房主服务、真连 WebSocket、真走一遍建房→加入→
/// 设电脑→开局→出牌→广播的完整链路。
///
/// **为什么必须真连**：单元测试只能证明「函数返回了对的东西」，
/// 证明不了「消息真的按这个格式发出去、真能收到」。
void main() {
  group('局域网房主端到端', () {
    late LanHost host;
    late _TestClient hostClient;
    late _TestClient guestClient;

    setUp(() async {
      // 端口传 0 = 随机端口，避免和别的测试/本机服务撞端口
      host = await LanHost.start(wsPort: 0, udpPort: 0);
      hostClient = await _TestClient.connect(host.wsPort, 'u_host', '房主');
      guestClient = await _TestClient.connect(host.wsPort, 'u_guest', '阿强');
    });

    tearDown(() async {
      await hostClient.close();
      await guestClient.close();
      await host.dispose();
    });

    test('建房 → 加入 → 设电脑 → 开局 → 双方拿到各自手牌', () async {
      // 1. 房主建房
      hostClient.send('createRoom', {
        'kind': 'douDiZhu',
        'roomName': '端到端测试房',
        'botCount': 0,
      });
      final roomState = await hostClient.waitFor('roomState');
      final roomId = roomState['data']['roomId'] as String;
      expect(roomId, isNotEmpty);
      expect((roomState['data']['seats'] as List).length, 3);

      // 2. 第二个人加入
      guestClient.send('joinRoom', {'roomId': roomId});
      final guestRoom = await guestClient.waitFor('roomState');
      expect(guestRoom['data']['roomId'], roomId);
      final seats = guestRoom['data']['seats'] as List;
      expect(seats.where((s) => s['userId'] == 'u_guest').length, 1);

      // 3. 房主把 2 号位设成电脑玩家（凑不齐也能开局）
      hostClient.send('setSeatBot', {'seatIndex': 2, 'isBot': true});
      // 房主会收到多条 roomState（建房 / 有人加入 / 设电脑），
      // 必须等到**座位真的变成电脑**的那一条。
      final afterBot = await hostClient.waitForRoomState(
        (data) =>
            ((data['seats'] as List)
                .firstWhere((s) => s['seatIndex'] == 2)['isBot']) ==
            true,
      );
      final botSeat = (afterBot['data']['seats'] as List)
          .firstWhere((s) => s['seatIndex'] == 2);
      expect(botSeat['isBot'], isTrue);

      // 4. 房主开局 → 双方各收到 gameState（此时是**叫地主**阶段）
      hostClient.send('startRoom');
      final hostGame = await hostClient.waitFor('gameState');
      final guestGame = await guestClient.waitFor('gameState');
      expect(hostGame['data']['phase'], 'bidding');

      // 5. 各自只拿到自己的 17 张牌
      final hostHand = hostGame['data']['myHand'] as List;
      final guestHand = guestGame['data']['myHand'] as List;
      expect(hostHand.length, 17);
      expect(guestHand.length, 17);

      // 6. **不能泄露对方手牌** —— 服务端权威的核心。
      //    两人的手牌张数一样，但**具体的牌不可能完全相同**（实体牌不重复），
      //    所以对方的牌不该出现在我的 JSON 里。
      final guestRaw = jsonEncode(guestGame['data']);
      final hostRanks = hostHand.map((c) => c['r'] as int).toSet();
      final guestRawRanks =
          (guestHand.map((c) => c['r'] as int).toSet()).difference(hostRanks);
      // 断言方式：把 guest 的 myHand 去掉后，剩下的 JSON 里不应该还有第二份手牌
      expect(guestRaw.contains('"myHand"'), isTrue);
      final guestHandOccurrences = '"myHand"'.allMatches(guestRaw).length;
      expect(guestHandOccurrences, 1);
      expect(guestRawRanks, isNotEmpty);

      // 7. 叫地主：轮到谁谁叫 3 分（= 叫地主）
      final settled = await _settleLandlord(
        hostClient,
        guestClient,
        hostGame,
        guestGame,
      );
      expect(settled.phase, 'playing');

      // 8. **底牌只有地主能看到**
      final landlordIsHost = settled.landlordSeat == 0;
      final landlordGame = landlordIsHost ? settled.host : settled.guest;
      final farmerGame = landlordIsHost ? settled.guest : settled.host;
      expect((landlordGame['data']['bottomCards'] as List).length, 3);
      expect((farmerGame['data']['bottomCards'] as List), isEmpty);
    });

    test('非法牌型被服务端拒绝，并回一条 gameError', () async {
      // botCount 留 1 个位置给客人（否则客人进来就是「房间已满」）
      hostClient.send('createRoom', {
        'kind': 'douDiZhu',
        'roomName': '非法出牌测试',
        'botCount': 1,
      });
      final roomState = await hostClient.waitFor('roomState');
      final roomId = roomState['data']['roomId'] as String;

      guestClient.send('joinRoom', {'roomId': roomId});
      await guestClient.waitFor('roomState');

      hostClient.send('startRoom');
      final hostGame = await hostClient.waitFor('gameState');
      await guestClient.waitFor('gameState');

      // 房主是 0 号位，第一个叫分 → 叫 3 分直接当地主
      hostClient.send('callLandlordBid', {'bid': 3});
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final playing = await hostClient.waitFor('gameState');
      expect(playing['data']['phase'], 'playing');
      expect(playing['data']['currentSeat'], 0);

      // 现在轮到房主。房主手里挑**两个点数不同**的牌 —— 斗地主里
      // 两张牌只能是对子，所以这是非法牌型，服务端必须拒绝。
      final hand = playing['data']['myHand'] as List;
      final bad = <Map<String, dynamic>>[];
      for (final card in hand) {
        if (bad.isEmpty) {
          bad.add(card);
        } else if (bad.first['r'] != card['r']) {
          bad.add(card);
          break;
        }
      }
      expect(bad.length, 2, reason: '手牌里应该能找到两个点数不同的牌');

      hostClient.send('play', {'cards': bad});
      final err = await hostClient.waitFor('gameError');
      expect(err['data']['code'], 'illegal_play');
      expect(hostGame['data']['kind'], 'douDiZhu');
    });

    test('不是自己的回合时出牌会被拒绝', () async {
      hostClient.send('createRoom', {
        'kind': 'douDiZhu',
        'roomName': '回合测试',
        'botCount': 1,
      });
      final roomState = await hostClient.waitFor('roomState');
      final roomId = roomState['data']['roomId'] as String;

      guestClient.send('joinRoom', {'roomId': roomId});
      await guestClient.waitFor('roomState');

      hostClient.send('startRoom');
      await hostClient.waitFor('gameState');
      await guestClient.waitFor('gameState');

      // 叫地主：房主叫 3 分 → 房主当地主，轮房主先出
      hostClient.send('callLandlordBid', {'bid': 3});
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final playing = await guestClient.waitFor('gameState');
      expect(playing['data']['currentSeat'], 0);

      // 客人抢先出牌 → 不是自己的回合 → 拒绝
      final hand = playing['data']['myHand'] as List;
      expect(hand, isNotEmpty);
      guestClient.send('play', {
        'cards': [hand.first],
      });
      final err = await guestClient.waitFor('gameError');
      expect(err['data']['code'], 'illegal_play');
    });
  });
}

/// 叫地主阶段的结算结果。
class _BidResult {
  _BidResult({
    required this.phase,
    required this.landlordSeat,
    required this.host,
    required this.guest,
  });

  final String phase;
  final int landlordSeat;
  final Map<String, dynamic> host;
  final Map<String, dynamic> guest;
}

/// 推进叫地主阶段：轮到谁谁叫 3 分（= 叫地主），直到进入出牌阶段。
///
/// [hostState] / [guestState] 是**已经收到**的开局状态 —— 不能再等一条新的，
/// 否则会一直等到超时（开局只推一次 gameState）。
Future<_BidResult> _settleLandlord(
  _TestClient hostClient,
  _TestClient guestClient,
  Map<String, dynamic> hostState,
  Map<String, dynamic> guestState,
) async {
  for (var i = 0; i < 8; i++) {
    if (hostState['data']['phase'] != 'bidding') break;
    final currentSeat = hostState['data']['currentSeat'] as int;
    // 座位 0 = 房主，座位 1 = 客人，座位 2 = 电脑
    if (currentSeat == 0) {
      hostClient.send('callLandlordBid', {'bid': 3});
    } else if (currentSeat == 1) {
      guestClient.send('callLandlordBid', {'bid': 3});
    }
    // 电脑玩家由服务端自动叫（stepBots）
    await Future<void>.delayed(const Duration(milliseconds: 150));
    hostState = await hostClient.waitFor('gameState');
    guestState = await guestClient.waitFor('gameState');
  }

  return _BidResult(
    phase: hostState['data']['phase'] as String,
    landlordSeat: hostState['data']['landlordSeat'] as int,
    host: hostState,
    guest: guestState,
  );
}

/// 测试用的极简 WebSocket 客户端。
class _TestClient {
  _TestClient(this._ws, this._inbox);

  final WebSocket _ws;
  final List<Map<String, dynamic>> _inbox;

  static Future<_TestClient> connect(
      int port, String userId, String name) async {
    final ws = await WebSocket.connect('ws://127.0.0.1:$port/ws');
    final inbox = <Map<String, dynamic>>[];
    ws.listen((dynamic raw) {
      try {
        final obj = jsonDecode(raw as String);
        if (obj is Map<String, dynamic>) inbox.add(obj);
      } catch (_) {
        // 忽略非 JSON
      }
    });
    final client = _TestClient(ws, inbox);
    client.send('login', {'userId': userId, 'name': name});
    return client;
  }

  void send(String type, [Map<String, dynamic> data = const {}]) {
    _ws.add(jsonEncode({'t': type, 'data': data}));
  }

  /// 等一条指定类型的消息（取走并返回）。
  Future<Map<String, dynamic>> waitFor(
    String type, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      final idx = _inbox.indexWhere((m) => m['t'] == type);
      if (idx >= 0) return _inbox.removeAt(idx);
      if (DateTime.now().isAfter(deadline)) {
        throw StateError(
          '等待消息 "$type" 超时；已收到 ${_inbox.map((m) => jsonEncode(m)).toList()}',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Future<void> close() async {
    await _ws.close();
  }

  /// 等一条满足条件的 `roomState`。
  ///
  /// 房主在一次会话里会收到**多条** roomState（建房 / 有人加入 / 设电脑），
  /// 直接 `waitFor('roomState')` 可能拿到过期的那条。
  Future<Map<String, dynamic>> waitForRoomState(
    bool Function(Map<String, dynamic> data) predicate, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      final idx = _inbox.indexWhere(
        (m) =>
            m['t'] == 'roomState' &&
            predicate(m['data'] as Map<String, dynamic>),
      );
      if (idx >= 0) return _inbox.removeAt(idx);
      if (DateTime.now().isAfter(deadline)) {
        throw StateError(
          '等待符合条件的 roomState 超时；已收到 ${_inbox.map((m) => jsonEncode(m)).toList()}',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }
}
