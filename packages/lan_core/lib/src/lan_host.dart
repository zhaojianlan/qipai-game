import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:game_core/game_core.dart';

import 'lan_game_server.dart';
import 'lan_protocol.dart';
import 'lan_room.dart';

/// 房主端：内置 WebSocket 服务 + UDP 房间发现应答。
///
/// **架构**：局域网模式下，**房主的手机就是服务器**。
/// 房主 App 起一个 WebSocket 服务（同网段的人连它），同时起一个 UDP 端口
/// 响应房间查询。
///
/// **纯 Dart**：`HttpServer` + `WebSocketTransformer` 全在 dart:io 里，
/// 不需要任何原生插件 —— 这对「安卓 + 鸿蒙双端零原生依赖」是硬要求。
class LanHost {
  LanHost._({
    required this.wsPort,
    required this.udpPort,
    required this.roomManager,
  });

  /// 房主内置 WebSocket 服务端口。
  int wsPort;

  /// UDP 房间发现端口。
  int udpPort;

  final LanRoomManager roomManager;

  HttpServer? _wsServer;
  RawDatagramSocket? _udpSocket;
  final Map<WebSocket, _HostClient> _clients = {};

  /// 当前进行中的牌局（每个房主一般只有一个房间）。
  ///
  /// **服务端权威**：出牌合法性全部由 [LanGameServer] 用 `game_core` 判定，
  /// 客户端只发「意图」。
  LanGameServer? _game;

  /// 房间状态变化时回调（用来向房内所有客户端广播）。
  void Function(LanRoom room)? onRoomChanged;

  /// 房间开始对局时回调（用来下发各自手牌）。
  void Function(LanRoom room)? onGameStart;

  /// 启动房主服务。
  ///
  /// [wsPort] 传 0 表示随机端口（实际端口从 [LanHost.wsPort] 读，
  /// 会通过 UDP 广播告诉客户端）。
  static Future<LanHost> start({
    int wsPort = LanProtocol.defaultWsPort,
    int udpPort = LanProtocol.udpPort,
    LanRoomManager? roomManager,
  }) async {
    final host = LanHost._(
      wsPort: wsPort,
      udpPort: udpPort,
      roomManager: roomManager ?? LanRoomManager(),
    );
    await host._listen();
    return host;
  }

  Future<void> _listen() async {
    // 用 HttpServer 而不是 ServerSocket：dart:io 的
    // WebSocketTransformer.upgrade 只接受 HttpRequest（要先走 HTTP Upgrade）。
    final ws = await HttpServer.bind(InternetAddress.anyIPv4, wsPort);
    wsPort = ws.port;
    _wsServer = ws;
    ws.listen((request) => _handleRequest(request));

    final udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, udpPort);
    udpPort = udp.port;
    _udpSocket = udp;
    udp.listen(_handleUdp);
  }

  /// WebSocket 地址（房主自己连自己时也用这个）。
  String get wsUrl => 'ws://127.0.0.1:$wsPort/ws';

  // ---------------- UDP 房间发现 ----------------

  void _handleUdp(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final socket = _udpSocket;
    if (socket == null) return;

    final dg = socket.receive();
    if (dg == null) return;

    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(String.fromCharCodes(dg.data));
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {
      return;
    }
    if (json == null) return;

    // 只认自己的协议包
    if (json['q'] != LanProtocol.tag) return;
    if ((json['v'] as int?) != LanProtocol.version) return;

    // **单播**回复到请求来源地址。
    //
    // 不用「房主周期广播」：安卓收广播要申请 multicast lock，部分机型
    // + 省电策略下收不到；客户端主动问、房主按来源地址回，最稳。
    final reply = jsonEncode(_discoveryReply());
    try {
      socket.send(
        utf8.encode(reply),
        dg.address,
        dg.port,
      );
    } catch (_) {
      // 目标不可达，忽略
    }
  }

  Map<String, dynamic> _discoveryReply() {
    final rooms = roomManager.rooms;
    if (rooms.isEmpty) {
      return {'q': LanProtocol.tag, 'v': LanProtocol.version, 'rooms': []};
    }
    final room = rooms.first;
    return {
      'q': LanProtocol.tag,
      'v': LanProtocol.version,
      'id': room.roomId,
      'name': room.roomName,
      'kind': room.kind,
      'host': _hostName(room),
      'port': wsPort,
      'players': room.humanCount,
      'max': room.maxPlayers,
    };
  }

  String _hostName(LanRoom room) {
    final host = room.seatOf(room.hostId);
    return host?.name ?? '房主';
  }

  // ---------------- WebSocket 房间服务 ----------------

  Future<void> _handleRequest(HttpRequest request) async {
    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      request.response.statusCode = 400;
      await request.response.close();
      return;
    }
    try {
      final ws = await WebSocketTransformer.upgrade(request);
      final client = _HostClient(ws);
      _clients[ws] = client;

      ws.listen(
        (dynamic raw) => _handleMessage(client, raw as String),
        onDone: () => _removeClient(client),
        onError: (Object _) => _removeClient(client),
        cancelOnError: true,
      );
    } catch (_) {
      // 升级失败，忽略
    }
  }

  void _removeClient(_HostClient client) {
    _clients.remove(client.channel);
    final room = client.room;
    if (room == null) return;
    roomManager.leaveRoom(client.userId);
    _broadcastRoom(room);
  }

  void _handleMessage(_HostClient client, String raw) {
    final msg = _parse(raw);
    if (msg == null) return;

    switch (msg.type) {
      case LanProtocol.login:
        client
          ..userId = (msg.data['userId'] as String?) ?? ''
          ..name = (msg.data['name'] as String?) ?? '玩家';
        break;

      case LanProtocol.createRoom:
        _createRoom(client, msg.data);
        break;

      case LanProtocol.joinRoom:
        _joinRoom(client, msg.data);
        break;

      case LanProtocol.setSeatBot:
        _setSeatBot(client, msg.data);
        break;

      case LanProtocol.startRoom:
        _startRoom(client);
        break;

      case LanProtocol.play:
        _handlePlay(client, msg.data);
        break;

      case LanProtocol.pass:
        _handlePass(client);
        break;

      case LanProtocol.callLandlordBid:
        _handleLandlordBid(client, msg.data);
        break;

      case LanProtocol.callBid:
        _handleBid(client, msg.data);
        break;

      case LanProtocol.declareTrump:
        _handleDeclareTrump(client, msg.data);
        break;

      case LanProtocol.walletReport:
        _handleWalletReport(client, msg.data);
        break;

      case LanProtocol.leaveRoom:
        final room = client.room;
        client.room = null;
        if (room != null) {
          roomManager.leaveRoom(client.userId);
          _broadcastRoom(room);
        }
        break;
    }
  }

  static _Msg? _parse(String raw) {
    try {
      final obj = jsonDecode(raw);
      if (obj is! Map<String, dynamic>) return null;
      final t = obj['t'];
      if (t is! String) return null;
      final data = obj['data'];
      return _Msg(t, data is Map<String, dynamic> ? data : const {});
    } catch (_) {
      return null;
    }
  }

  void _createRoom(_HostClient client, Map<String, dynamic> data) {
    if (client.userId.isEmpty) {
      _sendError(client, 'not_login', '请先登录');
      return;
    }
    final kind = (data['kind'] as String?) ?? 'douDiZhu';
    final roomName = (data['roomName'] as String?) ?? '棋牌堂房间';
    final botCount = (data['botCount'] as int?) ?? 0;

    final room = roomManager.createRoom(
      hostUserId: client.userId,
      hostName: client.name,
      kind: kind,
      roomName: roomName,
      botCount: botCount,
    );
    client.room = room;
    _broadcastRoom(room);
  }

  void _joinRoom(_HostClient client, Map<String, dynamic> data) {
    if (client.userId.isEmpty) {
      _sendError(client, 'not_login', '请先登录');
      return;
    }
    final roomId = (data['roomId'] as String?) ?? '';
    final room = roomManager.roomById(roomId);
    if (room == null) {
      _sendError(client, 'room_not_found', '房间不存在或已解散');
      return;
    }
    final seat = roomManager.joinRoom(
      roomId: roomId,
      userId: client.userId,
      name: client.name,
    );
    if (seat == null) {
      _sendError(client, 'room_full', '房间已满');
      return;
    }
    client.room = room;
    _broadcastRoom(room);
  }

  void _setSeatBot(_HostClient client, Map<String, dynamic> data) {
    final room = client.room;
    if (room == null) {
      _sendError(client, 'no_room', '你不在房间里');
      return;
    }
    final seatIndex = (data['seatIndex'] as int?) ?? -1;
    final isBot = (data['isBot'] as bool?) ?? false;
    final ok = roomManager.setSeatBot(
      roomId: room.roomId,
      hostUserId: client.userId,
      seatIndex: seatIndex,
      isBot: isBot,
    );
    if (!ok) {
      _sendError(client, 'no_permission', '只有房主可以设置电脑玩家');
      return;
    }
    _broadcastRoom(room);
  }

  void _startRoom(_HostClient client) {
    final room = client.room;
    if (room == null) {
      _sendError(client, 'no_room', '你不在房间里');
      return;
    }
    final ok = roomManager.startRoom(
      roomId: room.roomId,
      hostUserId: client.userId,
    );
    if (!ok) {
      _sendError(client, 'cannot_start', '座位未坐满或没有真人玩家');
      return;
    }
    onGameStart?.call(room);
    _broadcastRoom(room);

    // **开局**：建牌局 → 发牌 → 让电脑先走 → 给每个客户端下发自己的手牌
    try {
      _game = LanGameServer(room: room);
      _game!.start();
      _game!.stepBots();
      _broadcastGameState(room);
    } catch (e) {
      // 不能让异常把整条消息处理链打断 —— 那样客户端只会一直等，
      // 收不到任何提示（最难查的那种"服务静默死亡"）。
      _game = null;
      _sendError(client, 'start_failed', '开局失败：$e');
    }
  }

  // ---------------- 牌局指令 ----------------

  /// 找到该客户端在当前牌局里的座位。
  int? _seatOf(_HostClient client) {
    final game = _game;
    final room = client.room;
    if (game == null || room == null) return null;
    if (room.phase != 'playing') return null;
    final seat = game.seatOfUser(client.userId);
    return seat < 0 ? null : seat;
  }

  /// 客户端上报自己的游戏币余额。
  ///
  /// 房主端靠它算跨端局注转移（谁输了要付多少、赢家收多少）。
  void _handleWalletReport(_HostClient client, Map<String, dynamic> data) {
    final game = _game;
    if (game == null) return;
    final coins = (data['coins'] as num?)?.toInt();
    if (coins == null) return;
    game.reportWallet(client.userId, coins);
  }

  void _handlePlay(_HostClient client, Map<String, dynamic> data) {
    final game = _game;
    final seat = _seatOf(client);
    if (game == null || seat == null) {
      _sendGameError(client, 'no_game', '牌局还没开始');
      return;
    }
    final cards = _decodeCards(data['cards']);
    if (cards == null) {
      _sendGameError(client, 'bad_cards', '牌数据非法');
      return;
    }
    final ok = game.play(seat, cards);
    if (!ok) {
      _sendGameError(client, 'illegal_play', '这手牌不合法，或者还没轮到你');
    }
    game.stepBots();
    _broadcastGameState(client.room!);
  }

  void _handlePass(_HostClient client) {
    final game = _game;
    final seat = _seatOf(client);
    if (game == null || seat == null) {
      _sendGameError(client, 'no_game', '牌局还没开始');
      return;
    }
    if (!game.pass(seat)) {
      _sendGameError(client, 'cannot_pass', '现在不能过（首家必须出牌）');
    }
    game.stepBots();
    _broadcastGameState(client.room!);
  }

  void _handleLandlordBid(_HostClient client, Map<String, dynamic> data) {
    final game = _game;
    final seat = _seatOf(client);
    if (game == null || seat == null) {
      _sendGameError(client, 'no_game', '牌局还没开始');
      return;
    }
    final bid = (data['bid'] as int?) ?? 0;
    if (!game.callLandlordBid(seat, bid)) {
      _sendGameError(client, 'illegal_bid', '现在不能叫这个分');
    }
    game.stepBots();
    _broadcastGameState(client.room!);
  }

  void _handleBid(_HostClient client, Map<String, dynamic> data) {
    final game = _game;
    final seat = _seatOf(client);
    if (game == null || seat == null) {
      _sendGameError(client, 'no_game', '牌局还没开始');
      return;
    }
    final bid = (data['bid'] as int?) ?? 0;
    if (!game.callBid(seat, bid)) {
      _sendGameError(client, 'illegal_bid', '现在不能叫这个分');
    }
    game.stepBots();
    _broadcastGameState(client.room!);
  }

  void _handleDeclareTrump(_HostClient client, Map<String, dynamic> data) {
    final game = _game;
    final seat = _seatOf(client);
    if (game == null || seat == null) {
      _sendGameError(client, 'no_game', '牌局还没开始');
      return;
    }
    final suitIndex = (data['trumpSuit'] as int?) ?? -1;
    final keepBottom = (data['keepBottom'] as bool?) ?? false;
    final suit =
        (suitIndex >= 0 && suitIndex <= 3) ? Suit.values[suitIndex] : null;
    if (!game.declareTrump(seat, trumpSuit: suit, keepBottom: keepBottom)) {
      _sendGameError(client, 'illegal_trump', '现在不能亮主');
    }
    game.stepBots();
    _broadcastGameState(client.room!);
  }

  /// 解析客户端发来的牌（`{'r': int, 's': int, 'c': int}` 数组）。
  static List<Card>? _decodeCards(Object? raw) {
    if (raw is! List) return null;
    final out = <Card>[];
    for (final item in raw) {
      if (item is! Map<String, dynamic>) return null;
      final r = item['r'];
      final s = item['s'];
      final c = (item['c'] as int?) ?? 0;
      if (r is! int || s is! int) return null;
      if (r < 0 || r > 14 || s < 0 || s > 3 || c < 0 || c > 1) return null;
      out.add(Card(Rank.fromIndex(r), Suit.fromIndex(s), copy: c));
    }
    return out;
  }

  void _sendGameError(_HostClient client, String code, String message) {
    client.channel.add(jsonEncode({
      't': LanProtocol.gameError,
      'data': {'code': code, 'message': message},
    }));
  }

  /// 向房内所有客户端广播**牌局状态**。
  ///
  /// 每个客户端只能收到**自己的手牌** —— 所以必须逐个用 `stateFor(userId)` 生成。
  void _broadcastGameState(LanRoom room) {
    final game = _game;
    if (game == null) return;
    for (final client in _clients.values) {
      if (client.room?.roomId != room.roomId) continue;
      client.channel.add(jsonEncode({
        't': LanProtocol.gameState,
        'data': game.stateFor(client.userId),
      }));
    }
  }

  void _sendError(_HostClient client, String code, String message) {
    client.channel.add(jsonEncode({
      't': LanProtocol.roomError,
      'data': {'code': code, 'message': message},
    }));
  }

  /// 向房内所有客户端广播房间状态。
  ///
  /// 每个客户端收到的 `mySeat` 不同，所以要逐个发。
  void _broadcastRoom(LanRoom room) {
    for (final client in _clients.values) {
      if (client.room?.roomId != room.roomId) continue;
      client.channel.add(jsonEncode({
        't': LanProtocol.roomState,
        'data': room.toStateJson(client.userId),
      }));
    }
    onRoomChanged?.call(room);
  }

  Future<void> dispose() async {
    // **必须先拷贝再关**：关闭 WebSocket 会触发 onDone → _removeClient →
    // 从 _clients 里删元素。直接遍历 _clients.values 会在遍历中改表，
    // 抛 ConcurrentModificationError，后面的 _wsServer.close() 就执行不到了
    // —— 结果是端口一直被占着，下一次建房会连到上一个（已销毁的）服务。
    final clients = _clients.values.toList();
    _clients.clear();
    for (final client in clients) {
      await client.channel.close();
    }
    _game = null;
    // RawDatagramSocket.close() 返回 void，不是 Future
    _udpSocket?.close();
    _udpSocket = null;
    await _wsServer?.close();
    _wsServer = null;
  }
}

/// 房主端记录的一个连接。
class _HostClient {
  _HostClient(this.channel);

  final WebSocket channel;
  String userId = '';
  String name = '';
  LanRoom? room;
}

/// 房主端解析出来的协议消息。
class _Msg {
  const _Msg(this.type, this.data);

  final String type;
  final Map<String, dynamic> data;
}
