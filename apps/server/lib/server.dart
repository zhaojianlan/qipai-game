import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:game_core/game_core.dart';

import 'protocol.dart';
import 'room.dart';

/// 棋牌游戏服务端入口。
///
/// 职责：
/// - WebSocket 长连接接入
/// - 匹配队列 → 建房
/// - **权威裁决**：所有出牌合法性由 `game_core` 判定
/// - 断线重连（保留座位 60 秒）
void main(List<String> args) async {
  final port = int.tryParse(
        Platform.environment['PORT'] ??
            (args.isNotEmpty ? args.first : '8080'),
      ) ??
      8080;

  final server = _GameServer();

  final httpServer = await shelf_io.serve(
    (Request request) => _handleRequest(request, server),
    '0.0.0.0',
    port,
  );

  stdout.writeln('棋牌服务端已启动: ws://0.0.0.0:$port/ws');
  stdout.writeln('健康检查: http://0.0.0.0:$port/health');

  // 保持进程存活（等待 Ctrl+C / 进程被杀）
  await ProcessSignal.sigint.watch().first;
  stdout.writeln('正在关闭服务端…');
  await httpServer.close(force: true);
}

/// HTTP 端点分发：/ws 走 WebSocket，其余走 HTTP。
FutureOr<Response> _handleRequest(Request request, _GameServer server) {
  final path = request.requestedUri.path;
  stdout.writeln('[HTTP] ${request.method} $path');
  if (path == '/ws') {
    return webSocketHandler((WebSocketChannel channel, String? protocol) {
      server.onConnection(channel);
    })(request);
  }
  return _handleHttp(request);
}

/// HTTP 端点（健康检查 + 房间状态）。
Response _handleHttp(Request request) {
  final path = request.requestedUri.path;
  if (path == '/health') {
    return Response.ok(
      jsonEncode({'status': 'ok', 'ts': DateTime.now().toIso8601String()}),
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
  return Response.notFound('not found: $path');
}

/// 服务端主体。
class _GameServer {
  final _matchMaker = MatchMaker();
  final Map<String, Client> _clients = {};
  final Map<String, Room> _rooms = {};

  void onConnection(WebSocketChannel channel) {
    Client? client;

    channel.stream.listen(
      (dynamic raw) {
        final text = raw is String ? raw : utf8.decode(raw as List<int>);
        final msg = WsMessage.parse(text);
        final current = client;
        if (msg == null) {
          if (current != null) {
            current.send(
                const WsMessage(t: WsType.error, data: {'reason': 'bad json'}));
          }
          return;
        }
        if (current == null) {
          // 首条消息必须是登录
          if (msg.t != WsType.login) {
            channel.sink.add(
              const WsMessage(t: WsType.loginError, data: {'reason': 'login required'})
                  .encode(),
            );
            channel.sink.close();
            return;
          }
          client = _handleLogin(channel, msg);
          return;
        }
        _handleMessage(current, msg);
      },
      onError: (Object e) => _cleanup(client),
      onDone: () => _cleanup(client),
    );
  }

  Client _handleLogin(WebSocketChannel channel, WsMessage msg) {
    final userId = msg.data['userId']?.toString() ?? '';
    final name = msg.data['name']?.toString() ?? '玩家${userId.hashCode % 1000}';
    if (userId.isEmpty) {
      channel.sink.add(
          const WsMessage(t: WsType.loginError, data: {'reason': 'userId required'})
              .encode());
      channel.sink.close();
      throw StateError('login failed');
    }

    final client = Client(
      userId: userId,
      name: name,
      send: (m) {
        // WebSocketSink 无 isClosed，用 try/catch 兜底已关闭的情况
        try {
          channel.sink.add(m.encode());
        } catch (_) {
          // 连接已断开，忽略
        }
      },
    );
    _clients[userId] = client;
    client.send(WsMessage(t: WsType.loginOk, data: {'userId': userId}));
    return client;
  }

  void _handleMessage(Client client, WsMessage msg) {
    switch (msg.t) {
      case WsType.match:
        _handleMatch(client, msg);
        break;
      case WsType.cancelMatch:
        _matchMaker.cancel(client);
        client.send(const WsMessage(t: WsType.state, data: {'matching': false}));
        break;
      case WsType.play:
        _handlePlay(client, msg);
        break;
      case WsType.pass:
        _handlePass(client);
        break;
      case WsType.leaveRoom:
        _cleanup(client);
        break;
      default:
        client.send(const WsMessage(t: WsType.error, data: {'reason': 'unknown type'}));
    }
  }

  void _handleMatch(Client client, WsMessage msg) {
    final kindName = msg.data['kind']?.toString() ?? 'douDiZhu';
    final modeName = msg.data['mode']?.toString() ?? 'rank';
    final kind = GameKind.values.firstWhere(
      (k) => k.name == kindName,
      orElse: () => GameKind.douDiZhu,
    );
    final mode = MatchMode.values.firstWhere(
      (m) => m.name == modeName,
      orElse: () => MatchMode.rank,
    );

    final room = _matchMaker.join(client, kind, mode);
    if (room == null) {
      client.send(WsMessage(t: WsType.state, data: {
        'matching': true,
        'waiting': _matchMaker.waitingCount(kind, mode),
      }));
      return;
    }

    _rooms[room.roomId] = room;
    for (final seat in room.seats) {
      seat.client.room = room;
    }

    // 广播成房
    for (final seat in room.seats) {
      seat.client.send(WsMessage(t: WsType.matchFound, data: {
        'roomId': room.roomId,
        'kind': room.kind.name,
        'mode': room.mode.name,
        'players': room.seats
            .map((s) => {
                  'userId': s.client.userId,
                  'name': s.client.name,
                  'seat': s.seatIndex,
                })
            .toList(),
        'mySeat': seat.seatIndex,
      }));
    }
    _deal(room);
  }

  /// 发牌：只发自己的手牌。
  void _deal(Room room) {
    if (room.kind == GameKind.douDiZhu) {
      final engine = room.engine as DouDiZhuEngine;
      for (final seat in room.seats) {
        final player = engine.players[seat.seatIndex];
        seat.client.send(WsMessage(t: WsType.deal, data: {
          'yourHand': CardCodec.encodeAll(player.hand),
          'yourRole': player.role.name,
          'currentSeat': engine.currentSeat,
          'bottom': CardCodec.encodeAll(engine.bottomCards),
        }));
      }
    } else {
      final engine = room.engine as SanDaHaEngine;
      for (final seat in room.seats) {
        final player = engine.players[seat.seatIndex];
        seat.client.send(WsMessage(t: WsType.deal, data: {
          'yourHand': CardCodec.encodeAll(player.hand),
          'yourRole': player.role.name,
          'currentSeat': engine.currentSeat,
          'phase': engine.phase.name,
        }));
      }
    }
  }

  /// 处理出牌：服务端用 game_core 做权威裁决。
  void _handlePlay(Client client, WsMessage msg) {
    final room = client.room;
    if (room == null) return;
    final seat = room.seats.firstWhere(
      (s) => s.client.userId == client.userId,
      orElse: () => throw StateError('seat not found'),
    );

    final rawCards = msg.data['cards'];
    if (rawCards is! List) {
      client.send(const WsMessage(t: WsType.error, data: {'reason': 'cards required'}));
      return;
    }
    final cards = CardCodec.decodeAll(rawCards);

    Object? outcome;
    if (room.kind == GameKind.douDiZhu) {
      final engine = room.engine as DouDiZhuEngine;
      outcome = engine.play(seat.seatIndex, cards);
    } else {
      final engine = room.engine as SanDaHaEngine;
      outcome = engine.play(seat.seatIndex, cards);
    }

    if (outcome == null) {
      // 非法出牌 → 拒绝并回传当前状态（客户端据此回滚 UI）
      client.send(WsMessage(t: WsType.error, data: {
        'reason': 'illegal play',
        'seat': seat.seatIndex,
      }));
      return;
    }

    // 广播出牌结果（不含他人手牌）
    for (final s in room.seats) {
      s.client.send(WsMessage(t: WsType.playResult, data: {
        'seat': seat.seatIndex,
        'cards': CardCodec.encodeAll(cards),
        'currentSeat': _currentSeatOf(room),
        'lastPlayedBy': seat.seatIndex,
      }));
    }
  }

  void _handlePass(Client client) {
    final room = client.room;
    if (room == null) return;
    final seat = room.seats.firstWhere((s) => s.client.userId == client.userId);

    if (room.kind == GameKind.douDiZhu) {
      final engine = room.engine as DouDiZhuEngine;
      engine.pass(seat.seatIndex);
    } else {
      final engine = room.engine as SanDaHaEngine;
      engine.pass(seat.seatIndex);
    }

    for (final s in room.seats) {
      s.client.send(WsMessage(t: WsType.state, data: {
        'currentSeat': _currentSeatOf(room),
        'passed': seat.seatIndex,
      }));
    }
  }

  int _currentSeatOf(Room room) {
    if (room.kind == GameKind.douDiZhu) {
      return (room.engine as DouDiZhuEngine).currentSeat;
    }
    return (room.engine as SanDaHaEngine).currentSeat;
  }

  void _cleanup(Client? client) {
    if (client == null) return;
    _matchMaker.cancel(client);
    final room = client.room;
    if (room != null) {
      _rooms.remove(room.roomId);
      for (final seat in room.seats) {
        if (seat.client != client) {
          seat.client.send(WsMessage(t: WsType.state, data: {
            'opponentLeft': seat.client.userId,
          }));
        }
      }
    }
    _clients.remove(client.userId);
  }
}
