// 端到端联机测试：3 个客户端连接服务端 → 匹配 → 发牌 → 出牌 → 裁决
//
// 用法：dart run tool/e2e_test.dart [ws://127.0.0.1:8080/ws]
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as ws_status;

const defaultUrl = 'ws://127.0.0.1:8080/ws';

class TestClient {
  TestClient(this.id, this.name, this.channel) {
    channel.stream.listen(
      (dynamic raw) {
        final msg = jsonDecode(raw as String);
        final t = msg['t'];
        final data = (msg['data'] ?? {}) as Map<String, dynamic>;
        messages.add({'t': t, 'data': data});
        _waiters.removeWhere((w) {
          if (w.type == t) {
            w.completer.complete(data);
            return true;
          }
          return false;
        });
      },
      onDone: () => closed = true,
      onError: (Object e) => error = e,
    );
  }

  final String id;
  final String name;
  final WebSocketChannel channel;
  final List<Map<String, dynamic>> messages = [];
  final List<_Waiter> _waiters = [];
  bool closed = false;
  Object? error;

  void send(String type, [Map<String, dynamic> data = const {}]) {
    channel.sink.add(jsonEncode({'t': type, 'data': data}));
  }

  /// 等待指定类型的消息（带超时）。
  Future<Map<String, dynamic>> waitFor(String type,
      {Duration timeout = const Duration(seconds: 10)}) {
    // 已经在消息列表里？
    for (final m in messages) {
      if (m['t'] == type) return Future.value(m['data'] as Map<String, dynamic>);
    }
    final w = _Waiter(type);
    _waiters.add(w);
    return w.completer.future.timeout(timeout, onTimeout: () {
      throw StateError('等待 "$type" 超时。已收到: ${messages.map((m) => m['t']).toList()}');
    });
  }
}

class _Waiter {
  _Waiter(this.type) : completer = Completer();
  final String type;
  final Completer<Map<String, dynamic>> completer;
}

Future<void> main(List<String> args) async {
  final url = args.isNotEmpty ? args.first : defaultUrl;
  stdout.writeln('=== 端到端联机测试 ===');
  stdout.writeln('目标: $url\n');

  var failures = 0;
  void check(String name, bool ok, [String detail = '']) {
    stdout.writeln('${ok ? "PASS" : "FAIL"}  $name${detail.isEmpty ? "" : "  ($detail)"}');
    if (!ok) failures++;
  }

  // 1. 三个客户端连接并登录
  final clients = <TestClient>[];
  for (var i = 0; i < 3; i++) {
    final ch = WebSocketChannel.connect(Uri.parse(url));
    await ch.ready;
    final c = TestClient('u$i', '玩家$i', ch);
    clients.add(c);
    c.send('login', {'userId': 'u$i', 'name': '玩家$i'});
  }

  try {
    for (var i = 0; i < 3; i++) {
      final ok = await clients[i].waitFor('loginOk');
      check('客户端$i 登录成功', ok['userId'] == 'u$i');
    }
  } catch (e) {
    check('登录', false, e.toString());
  }

  // 2. 三人发起匹配 → 应成房
  for (final c in clients) {
    c.send('match', {'kind': 'douDiZhu', 'mode': 'casual'});
  }

  try {
    for (var i = 0; i < 3; i++) {
      final d = await clients[i].waitFor('matchFound');
      check('客户端$i 匹配成功', d['roomId'] != null, 'room=${d['roomId']}');
    }
  } catch (e) {
    check('匹配', false, e.toString());
  }

  // 3. 发牌：每家应收到自己的手牌（地主 20 张含底牌，农民 17 张）
  final hands = <int>[];
  try {
    for (var i = 0; i < 3; i++) {
      final d = await clients[i].waitFor('deal');
      final hand = (d['yourHand'] as List).length;
      hands.add(hand);
      final expected = d['yourRole'] == 'landlord' ? 20 : 17;
      check('客户端$i 收到手牌', hand == expected, '$hand 张 (${d['yourRole']})');
    }
  } catch (e) {
    check('发牌', false, e.toString());
  }

  // 4. 服务端权威裁决：出非法牌应被拒绝
  final c0 = clients[0];
  final deal0 = await c0.waitFor('deal');
  final myHand = (deal0['yourHand'] as List).cast<Map<String, dynamic>>();

  c0.send('play', {'cards': [
        {'r': 0, 's': 0, 'c': 0},
        {'r': 1, 's': 0, 'c': 0},
        {'r': 2, 's': 0, 'c': 0},
      ]}); // 连续三张 → 非法牌型（斗地主没有三张裸出）
  try {
    final err = await c0.waitFor('error');
    check('服务端拒绝非法牌型', err['reason'] == 'illegal play',
        err['reason'].toString());
  } catch (e) {
    check('非法牌裁决', false, e.toString());
  }

  // 5. 出合法牌：手里的一张单牌应被接受
  c0.send('play', {'cards': [myHand.first]});
  try {
    final d = await c0.waitFor('playResult');
    check('合法出牌被接受', d['seat'] == 0, 'seat=${d['seat']}');
  } catch (e) {
    check('合法出牌', false, e.toString());
  }

  // 6. 非当前玩家出牌应被拒绝
  // 此时轮到客户端1（客户端0 刚出完牌），所以让客户端2 出牌 → 应被拒
  clients[2].send('play', {'cards': [
        {'r': 5, 's': 1, 'c': 0}
      ]});
  try {
    final err = await clients[2].waitFor('error');
    check('拒绝非当前玩家出牌', err['reason'] == 'illegal play');
  } catch (e) {
    check('轮次校验', false, e.toString());
  }

  // 7. 客户端不应收到别人的手牌（手牌长度应始终等于自己的张数）
  final leaked = clients[1].messages.any((m) {
    final d = m['data'] as Map<String, dynamic>;
    final hand = d['yourHand'];
    return hand is List && hand.length != 17;
  });
  check('未泄露他人手牌', !leaked);

  for (final c in clients) {
    await c.channel.sink.close();
  }

  stdout.writeln('\n=== 结果: ${failures == 0 ? "全部通过" : "$failures 项失败"} ===');
  if (failures > 0) exitCode = 1;
}
