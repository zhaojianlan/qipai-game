import 'dart:math';

/// 房间里的一个座位。
///
/// 三种状态互斥：
/// - **电脑玩家**：[isBot] 为 true（房主设置的）
/// - **真人**：[userId] 非空且 [isBot] 为 false
/// - **空位**：两者都不是
class LanSeat {
  LanSeat({required this.seatIndex});

  final int seatIndex;

  /// 占座真人的用户 id；空位与电脑位为 null。
  String? userId;

  /// 座位显示名（电脑位为「电脑玩家」）。
  String name = '';

  /// 是否电脑玩家。
  bool isBot = false;

  /// 是否房主。
  bool isHost = false;

  /// 真人是否在线（断线后保留座位一段时间）。
  bool online = false;

  /// 是否已准备。
  bool ready = false;

  /// 切成电脑位时记住原来的真人，切回时恢复。
  String? botFormerUserId;
  String? botFormerName;

  bool get isEmpty => !isBot && (userId == null || userId!.isEmpty);
  bool get isHuman => !isBot && userId != null && userId!.isNotEmpty;

  /// 座位能否直接开局（真人在线，或电脑）。
  bool get isPlayable => isBot || (isHuman && online);

  /// 协议里的座位表示。
  Map<String, dynamic> toJson() => {
        'seatIndex': seatIndex,
        'userId': userId ?? '',
        'name': name,
        'isBot': isBot,
        'isHost': isHost,
        'ready': ready,
        'online': online,
      };
}

/// 一个局域网房间。
class LanRoom {
  LanRoom({
    required this.roomId,
    required this.kind,
    required this.roomName,
    required this.hostId,
    required this.seats,
    required this.phase,
  });

  final String roomId;

  /// 游戏类型：`douDiZhu` / `sanDaHa`。
  final String kind;
  final String roomName;

  /// 房主的 userId。
  final String hostId;

  final List<LanSeat> seats;

  /// `waiting` / `playing`。
  String phase;

  /// 真人玩家数（不含电脑）。
  int get humanCount => seats.where((s) => s.isHuman).length;

  /// 已占用座位数（真人 + 电脑）。
  int get occupiedCount => seats.where((s) => !s.isEmpty).length;

  int get maxPlayers => seats.length;

  /// 能否开局。
  ///
  /// 条件：每个座位都是「在线真人」或「电脑」，且至少 1 个真人
  /// （不能整桌都是电脑 —— 那样没人可控场）。
  bool get canStart {
    if (!seats.every((s) => s.isPlayable)) return false;
    return seats.any((s) => s.isHuman);
  }

  /// 找到某个用户所在的座位。
  LanSeat? seatOf(String userId) {
    for (final s in seats) {
      if (s.userId == userId) return s;
    }
    return null;
  }

  /// 生成给客户端的 `roomState` 数据。
  Map<String, dynamic> toStateJson(String myUserId) {
    return {
      'roomId': roomId,
      'kind': kind,
      'roomName': roomName,
      'hostId': hostId,
      'mySeat': seatOf(myUserId)?.seatIndex ?? -1,
      'seats': seats.map((s) => s.toJson()).toList(),
      'canStart': canStart,
      'phase': phase,
    };
  }
}

/// 局域网房间管理器。
class LanRoomManager {
  LanRoomManager({Random? random}) : _random = random ?? Random();

  final Random _random;

  final Map<String, LanRoom> _rooms = {};

  int _seq = 0;

  /// 当前所有房间（房主视角只会有一个）。
  List<LanRoom> get rooms => _rooms.values.toList(growable: false);

  LanRoom? roomById(String roomId) => _rooms[roomId];

  /// 游戏类型对应的座位数。
  static int seatCountOf(String kind) => kind == 'sanDaHa' ? 4 : 3;

  /// 创建房间，创建者自动成为房主并占 0 号位。
  ///
  /// [botCount] 是开局前先放几个电脑玩家占位（座位 1..botCount）。
  LanRoom createRoom({
    required String hostUserId,
    required String hostName,
    required String kind,
    required String roomName,
    int botCount = 0,
  }) {
    _seq++;
    final roomId = 'lan${_seq}_${_random.nextInt(1 << 32).toRadixString(36)}';

    final seats = <LanSeat>[
      for (var i = 0; i < seatCountOf(kind); i++) LanSeat(seatIndex: i),
    ];

    seats.first
      ..userId = hostUserId
      ..name = hostName
      ..isHost = true
      ..online = true
      ..ready = true;

    final bots = botCount.clamp(0, seats.length - 1);
    for (var i = 0; i < bots; i++) {
      seats[i + 1]
        ..isBot = true
        ..name = '电脑玩家'
        ..online = true
        ..ready = true;
    }

    final room = LanRoom(
      roomId: roomId,
      kind: kind,
      roomName: roomName,
      hostId: hostUserId,
      seats: seats,
      phase: 'waiting',
    );
    _rooms[roomId] = room;
    return room;
  }

  /// 加入房间。房间不存在或坐满返回 null。
  LanSeat? joinRoom({
    required String roomId,
    required String userId,
    required String name,
  }) {
    final room = _rooms[roomId];
    if (room == null) return null;

    // 已经在这个房间 → 返回原座位
    final existing = room.seatOf(userId);
    if (existing != null) {
      existing
        ..online = true
        ..name = name;
      return existing;
    }

    // 优先坐真人空位；没有就坐被电脑占用的座位（房主设的电脑位可以被顶替吗？
    // 不行 —— 电脑位是房主指定的，保留）。
    final seat = room.seats.cast<LanSeat?>().firstWhere(
          (s) => s != null && s.isEmpty,
          orElse: () => null,
        );
    if (seat == null) return null;

    seat
      ..userId = userId
      ..name = name
      ..isBot = false
      ..online = true
      ..botFormerUserId = null
      ..botFormerName = null;
    return seat;
  }

  /// 离开房间。房主离开 → 房间解散。返回被解散的房间（若有）。
  LanRoom? leaveRoom(String userId) {
    for (final room in _rooms.values) {
      final seat = room.seatOf(userId);
      if (seat == null) continue;

      if (seat.isHost) {
        _rooms.remove(room.roomId);
        return room; // 解散
      }

      seat
        ..userId = null
        ..name = ''
        ..online = false
        ..ready = false;
      return null;
    }
    return null;
  }

  /// 把座位设为电脑 / 切回真人。**仅房主**可操作。
  ///
  /// - 设为电脑：记住原真人信息
  /// - 切回真人：如果之前是从真人切成电脑的，恢复那个真人；
  ///   否则（本来就是电脑位）置为空位 —— 不能凭空造一个真人。
  bool setSeatBot({
    required String roomId,
    required String hostUserId,
    required int seatIndex,
    required bool isBot,
  }) {
    final room = _rooms[roomId];
    if (room == null) return false;
    if (room.hostId != hostUserId) return false;
    if (seatIndex < 0 || seatIndex >= room.seats.length) return false;

    final seat = room.seats[seatIndex];
    if (seat.isHost) return false; // 房主位不能改

    if (isBot) {
      if (seat.isBot) return true; // 已经是电脑
      if (seat.isHuman) {
        seat
          ..botFormerUserId = seat.userId
          ..botFormerName = seat.name;
      }
      seat
        ..isBot = true
        ..userId = null
        ..name = '电脑玩家'
        ..online = true
        ..ready = true;
      return true;
    }

    // 切回真人
    if (!seat.isBot) return true; // 本来就是真人
    final formerId = seat.botFormerUserId;
    if (formerId != null && formerId.isNotEmpty) {
      seat
        ..userId = formerId
        ..name = seat.botFormerName ?? seat.name
        ..isBot = false
        ..online = true
        ..botFormerUserId = null
        ..botFormerName = null;
    } else {
      seat
        ..isBot = false
        ..userId = null
        ..name = ''
        ..online = false
        ..ready = false;
    }
    return true;
  }

  /// 标记房间开始对局。
  bool startRoom({required String roomId, required String hostUserId}) {
    final room = _rooms[roomId];
    if (room == null) return false;
    if (room.hostId != hostUserId) return false;
    if (!room.canStart) return false;
    room.phase = 'playing';
    return true;
  }

  /// 清理所有房间（测试用）。
  void reset() => _rooms.clear();
}
