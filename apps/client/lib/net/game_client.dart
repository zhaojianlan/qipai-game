import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:lan_core/lan_core.dart';

import '../core/game_types.dart';

/// 服务端消息。
class ServerMessage {
  const ServerMessage(this.type, this.data);

  final String type;
  final Map<String, dynamic> data;

  static ServerMessage parse(String raw) {
    final obj = jsonDecode(raw) as Map<String, dynamic>;
    final t = obj['t'] as String;
    final d = (obj['data'] ?? {}) as Map<String, dynamic>;
    return ServerMessage(t, d);
  }
}

/// 网络连接状态。
enum NetStatus { disconnected, connecting, connected, error }

/// 棋牌游戏网络客户端。
///
/// 负责与服务端建立 WebSocket 连接、收发协议消息。
/// **客户端不做规则判定** —— 出牌是否合法由服务端裁决，
/// 客户端只负责展示服务端下发的状态。
class GameClient {
  GameClient({required this.baseUrl});

  /// 服务端地址，如 `ws://127.0.0.1:8080/ws`。
  final String baseUrl;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;

  final _messages = StreamController<ServerMessage>.broadcast();
  final _status = StreamController<NetStatus>.broadcast();

  Stream<ServerMessage> get messages => _messages.stream;
  Stream<NetStatus> get status => _status.stream;

  NetStatus _currentStatus = NetStatus.disconnected;
  NetStatus get currentStatus => _currentStatus;

  String? _userId;
  String? _roomId;
  int? _mySeat;

  /// 本机登录用的用户 id。
  String? get userId => _userId;
  String? get roomId => _roomId;
  int? get mySeat => _mySeat;

  void _setStatus(NetStatus s) {
    _currentStatus = s;
    if (!_status.isClosed) _status.add(s);
  }

  /// 连接并登录。
  Future<void> connect({required String userId, required String name}) async {
    _setStatus(NetStatus.connecting);
    _userId = userId;
    try {
      final ch = WebSocketChannel.connect(Uri.parse(baseUrl));
      await ch.ready;
      _channel = ch;
      _sub = ch.stream.listen(
        (dynamic raw) {
          try {
            final msg = ServerMessage.parse(raw as String);
            _handle(msg);
          } catch (_) {
            // 忽略无法解析的消息
          }
        },
        onDone: () => _setStatus(NetStatus.disconnected),
        onError: (Object e) => _setStatus(NetStatus.error),
      );
      _setStatus(NetStatus.connected);
      send('login', {'userId': userId, 'name': name});
    } catch (e) {
      _setStatus(NetStatus.error);
      rethrow;
    }
  }

  void _handle(ServerMessage msg) {
    if (msg.type == 'matchFound') {
      _roomId = msg.data['roomId'] as String?;
      _mySeat = msg.data['mySeat'] as int?;
    }
    if (!_messages.isClosed) _messages.add(msg);
  }

  /// 发送消息。
  void send(String type, [Map<String, dynamic> data = const {}]) {
    final ch = _channel;
    if (ch == null) return;
    ch.sink.add(jsonEncode({'t': type, 'data': data}));
  }

  /// 发起匹配。
  void match(GameKind kind, {String mode = 'casual'}) {
    send('match', {'kind': kind.name, 'mode': mode});
  }

  /// 出牌。
  void play(List<PlayingCard> cards) {
    send('play', {
      'cards': cards
          .map(
            (c) => {'r': c.rank.rankIndex, 's': c.suit.suitIndex, 'c': c.copy},
          )
          .toList(),
    });
  }

  /// 不出（pass）。
  void pass() => send('pass');

  // ---- 局域网房间 ----

  /// 创建房间（创建者自动成为房主）。
  ///
  /// [botCount] 是开局前先放几个电脑玩家占位。
  void createRoom({
    required GameKind kind,
    required String roomName,
    int botCount = 0,
  }) {
    send(LanProtocol.createRoom, {
      'kind': kind.name,
      'roomName': roomName,
      'botCount': botCount,
    });
  }

  /// 加入房间。
  void joinRoom(String roomId) =>
      send(LanProtocol.joinRoom, {'roomId': roomId});

  /// 把某个座位设为电脑玩家（仅房主有效）。
  void setSeatBot(int seatIndex, bool isBot) =>
      send(LanProtocol.setSeatBot, {'seatIndex': seatIndex, 'isBot': isBot});

  /// 开始对局（仅房主有效）。
  void startRoom() => send(LanProtocol.startRoom);

  // ---- 局域网对局 ----

  /// 斗地主叫地主。[bid] 为 0..3，其中 3 表示「叫地主」。
  void callLandlordBid(int bid) =>
      send(LanProtocol.callLandlordBid, {'bid': bid});

  /// 三打哈叫分。[bid] 为 0（不叫）或 5 的倍数（≤ 80）。
  void callBid(int bid) => send(LanProtocol.callBid, {'bid': bid});

  /// 三打哈亮主。[trumpSuit] 为花色序号 0..3；传 null 或 -1 表示不亮主。
  void declareTrump({int? trumpSuit, bool keepBottom = false}) => send(
    LanProtocol.declareTrump,
    {'trumpSuit': trumpSuit ?? -1, 'keepBottom': keepBottom},
  );

  /// 上报自己的游戏币余额（房主端用它算跨端局注转移）。
  void reportWallet(int coins) => send(LanProtocol.walletReport, {'coins': coins});

  /// 断开连接。
  Future<void> disconnect() async {
    await _sub?.cancel();
    await _channel?.sink.close();
    _sub = null;
    _channel = null;
    _roomId = null;
    _mySeat = null;
    _setStatus(NetStatus.disconnected);
  }

  Future<void> dispose() async {
    await disconnect();
    await _messages.close();
    await _status.close();
  }
}
