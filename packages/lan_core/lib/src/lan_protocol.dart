import 'dart:convert';

/// 局域网联机的协议常量。
///
/// **注意**：`apps/server/lib/protocol.dart` 是**另一套**协议
/// （匹配制 `match`/`deal`/`state` 那套），不是本文件这套房间制协议。
/// 两边各自独立演进 —— 客户端的「联网对战」实际连的是**房主进程内的 LanHost**
/// （走本文件这套），`apps/server` 目前只用于匹配制的手测。
class LanProtocol {
  const LanProtocol._();

  // ---- UDP 房间发现 ----

  /// 房主监听房间查询的 UDP 端口。
  static const int udpPort = 45455;

  /// 房主内置 WebSocket 服务端口。
  static const int defaultWsPort = 45456;

  /// 协议标识（过滤无关 UDP 包）。
  static const String tag = 'qipai_lan';

  /// 协议版本。
  static const int version = 1;

  // ---- WebSocket 消息类型（客户端 → 服务端） ----
  static const String createRoom = 'createRoom';
  static const String joinRoom = 'joinRoom';
  static const String setSeatBot = 'setSeatBot';
  static const String startRoom = 'startRoom';
  static const String leaveRoom = 'leaveRoom';

  // ---- 局域网对局：客户端 → 服务端 ----

  /// 出牌。`data.cards` 是 `{'r': int, 's': int, 'c': int}` 的数组。
  static const String play = 'play';

  /// 不出（pass）。
  static const String pass = 'pass';

  /// 斗地主叫地主：`data.bid` 为 0..3，3 表示叫地主。
  static const String callLandlordBid = 'callLandlordBid';

  /// 三打哈叫分：`data.bid` 为 0 或 5 的倍数（≤ 80）。
  static const String callBid = 'callBid';

  /// 三打哈亮主：`data.trumpSuit` 为花色序号（0..3），-1 表示不亮主；
  /// `data.keepBottom` 表示是否保留底牌。
  static const String declareTrump = 'declareTrump';

  /// 上报自己的游戏币余额：`data.coins` 为当前余额。
  ///
  /// 房主端需要知道每个人的余额，才能在一局结束时算出
  /// 「失败方实际付出了多少局注」并把这笔钱转给赢家。
  /// 客户端在**加入房间后**和**每局结算后**各上报一次。
  static const String walletReport = 'walletReport';

  // ---- WebSocket 消息类型（服务端 → 客户端） ----
  static const String roomState = 'roomState';
  static const String roomError = 'roomError';
  static const String gameStart = 'gameStart';

  /// 牌局状态（含自己的手牌、桌面牌、轮到谁）。
  static const String gameState = 'gameState';

  /// 牌局操作被拒绝（出牌不合法、不是你的回合……）。
  static const String gameError = 'gameError';

  static const String login = 'login';

  /// 座位信息。
  static LanSeatInfo seatFromJson(Map<String, dynamic> json) => LanSeatInfo(
        seatIndex: (json['seatIndex'] as int?) ?? 0,
        userId: (json['userId'] as String?) ?? '',
        name: (json['name'] as String?) ?? '',
        isBot: (json['isBot'] as bool?) ?? false,
        isHost: (json['isHost'] as bool?) ?? false,
        ready: (json['ready'] as bool?) ?? false,
        online: (json['online'] as bool?) ?? false,
      );
}

/// 房间里的一个座位。
class LanSeatInfo {
  const LanSeatInfo({
    required this.seatIndex,
    required this.userId,
    required this.name,
    required this.isBot,
    required this.isHost,
    required this.ready,
    required this.online,
  });

  final int seatIndex;
  final String userId;
  final String name;

  /// 这个座位是不是**电脑玩家**（房主设置）。
  final bool isBot;
  final bool isHost;
  final bool ready;
  final bool online;

  /// 空位（既没有真人也不是电脑）。
  bool get isEmpty => !isBot && userId.isEmpty;

  /// 显示用名字。
  String get displayName {
    if (isBot) return '电脑玩家';
    if (name.isEmpty) return '空位';
    return name;
  }

  Map<String, dynamic> toJson() => {
        'seatIndex': seatIndex,
        'userId': userId,
        'name': name,
        'isBot': isBot,
        'isHost': isHost,
        'ready': ready,
        'online': online,
      };
}

/// 房间当前状态。
class LanRoomState {
  const LanRoomState({
    required this.roomId,
    required this.kind,
    required this.roomName,
    required this.hostId,
    required this.mySeat,
    required this.seats,
    required this.canStart,
    required this.phase,
  });

  final String roomId;
  final String kind;
  final String roomName;
  final String hostId;
  final int mySeat;
  final List<LanSeatInfo> seats;
  final bool canStart;
  final String phase;

  bool get isPlaying => phase == 'playing';

  /// **我**是不是这个房间的房主（看自己座位是不是房主位）。
  bool get isHost => mySeatInfo?.isHost ?? false;

  /// 我的座位。
  LanSeatInfo? get mySeatInfo {
    for (final s in seats) {
      if (s.seatIndex == mySeat) return s;
    }
    return null;
  }

  /// 已占用的座位数（真人 + 电脑）。
  int get occupiedCount => seats.where((s) => !s.isEmpty).length;

  /// 总座位数（斗地主 3 / 三打哈 4）。
  int get maxPlayers => seats.length;

  static LanRoomState? fromJson(Map<String, dynamic> json) {
    final seatsRaw = json['seats'];
    final seats = <LanSeatInfo>[];
    if (seatsRaw is List) {
      for (final item in seatsRaw) {
        if (item is Map<String, dynamic>) {
          seats.add(LanProtocol.seatFromJson(item));
        }
      }
    }
    return LanRoomState(
      roomId: (json['roomId'] as String?) ?? '',
      kind: (json['kind'] as String?) ?? 'douDiZhu',
      roomName: (json['roomName'] as String?) ?? '',
      hostId: (json['hostId'] as String?) ?? '',
      mySeat: (json['mySeat'] as int?) ?? -1,
      seats: seats,
      canStart: (json['canStart'] as bool?) ?? false,
      phase: (json['phase'] as String?) ?? 'waiting',
    );
  }
}

/// UDP 搜索到的一个局域网房间。
class LanRoomInfo {
  const LanRoomInfo({
    required this.roomId,
    required this.roomName,
    required this.kind,
    required this.hostName,
    required this.port,
    required this.players,
    required this.maxPlayers,
    required this.hostIp,
  });

  final String roomId;
  final String roomName;
  final String kind;
  final String hostName;

  /// 房主的 WebSocket 端口。
  final int port;

  /// 当前真人玩家数。
  final int players;

  /// 总座位数。
  final int maxPlayers;

  /// 房主 IP（搜索时从 UDP 包来源地址拿到）。
  final String hostIp;

  bool get isFull => players >= maxPlayers;

  /// 该房间的 WebSocket 地址。
  String get wsUrl => 'ws://$hostIp:$port/ws';

  /// 从 UDP 回包解析。解析失败返回 null。
  static LanRoomInfo? fromJson(Map<String, dynamic> json, String hostIp) {
    if (json['q'] != LanProtocol.tag) return null;
    if ((json['v'] as int?) != LanProtocol.version) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    return LanRoomInfo(
      roomId: id,
      roomName: (json['name'] as String?) ?? '未命名房间',
      kind: (json['kind'] as String?) ?? 'douDiZhu',
      hostName: (json['host'] as String?) ?? '房主',
      port: (json['port'] as int?) ?? LanProtocol.defaultWsPort,
      players: (json['players'] as int?) ?? 0,
      maxPlayers: (json['max'] as int?) ?? 3,
      hostIp: hostIp,
    );
  }

  /// 生成 UDP 查询包。
  static String buildQuery() => jsonEncode({
        'q': LanProtocol.tag,
        'v': LanProtocol.version,
      });
}
