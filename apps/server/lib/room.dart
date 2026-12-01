import 'dart:math';

import 'package:game_core/game_core.dart';

import 'protocol.dart';

/// 一个已连接的客户端。
class Client {
  Client({
    required this.userId,
    required this.name,
    required this.send,
  });

  final String userId;
  final String name;
  final void Function(WsMessage message) send;

  /// 当前所在房间。
  Room? room;

  /// 匹配队列中等待的游戏类型。
  GameKind? matching;
}

/// 匹配模式。
enum MatchMode { rank, casual }

/// 游戏类型（与客户端的 `GameKind` 对应，协议层用字符串互传）。
enum GameKind { douDiZhu, sanDaHa }

extension GameKindX on GameKind {
  String get label => this == GameKind.douDiZhu ? '斗地主' : '三打哈';
}

/// 房间内的一个座位。
class Seat {
  Seat({required this.client, required this.seatIndex});

  final Client client;
  final int seatIndex;
}

/// 游戏房间。
class Room {
  Room({
    required this.roomId,
    required this.kind,
    required this.mode,
    required this.seats,
    required this.engine,
  });

  final String roomId;
  final GameKind kind;
  final MatchMode mode;
  final List<Seat> seats;

  /// 权威规则引擎（服务端持有真实手牌）。
  final Object engine;

  /// 断线保留座位的时间。
  static const Duration reconnectGrace = Duration(seconds: 60);
}

/// 匹配器：按「游戏类型 + 模式」分队列，满员即成房。
class MatchMaker {
  MatchMaker({Random? random}) : _random = random ?? Random();

  final Random _random;

  /// 等待队列：key = "kind:mode"
  final Map<String, List<Client>> _queues = {};

  int _roomSeq = 0;

  /// 加入匹配队列。成房时返回房间，否则返回 null。
  Room? join(Client client, GameKind kind, MatchMode mode) {
    final key = '${kind.name}:${mode.name}';
    final queue = _queues.putIfAbsent(key, () => []);

    // 已经在队列里的先移除
    queue.removeWhere((c) => c.userId == client.userId);

    final needed = kind == GameKind.douDiZhu ? 3 : 4;
    queue.add(client);
    client.matching = kind;

    if (queue.length < needed) return null;

    final matched = queue.take(needed).toList();
    for (final c in matched) {
      c.matching = null;
    }
    return _createRoom(matched, kind, mode);
  }

  /// 取消匹配。
  void cancel(Client client) {
    for (final queue in _queues.values) {
      queue.removeWhere((c) => c.userId == client.userId);
    }
    client.matching = null;
  }

  /// 某个游戏当前排队人数。
  int waitingCount(GameKind kind, MatchMode mode) =>
      _queues['${kind.name}:${mode.name}']?.length ?? 0;

  Room _createRoom(List<Client> clients, GameKind kind, MatchMode mode) {
    _roomSeq++;
    final roomId = 'r${_roomSeq}_${_random.nextInt(1 << 32).toRadixString(36)}';

    final seats = <Seat>[];
    for (var i = 0; i < clients.length; i++) {
      final seat = Seat(client: clients[i], seatIndex: i);
      seats.add(seat);
      clients[i].room = null; // 稍后由 caller 关联
    }

    final engine = kind == GameKind.douDiZhu
        ? _createDouDiZhuEngine(clients)
        : _createSanDaHaEngine(clients);

    return Room(
      roomId: roomId,
      kind: kind,
      mode: mode,
      seats: seats,
      engine: engine,
    );
  }

  DouDiZhuEngine _createDouDiZhuEngine(List<Client> clients) {
    final deck = Deck.shuffled(Deck.douDiZhu());
    final hands = <List<Card>>[
      deck.sublist(0, 17),
      deck.sublist(17, 34),
      deck.sublist(34, 51),
    ];
    final bottom = deck.sublist(51, 54);

    final players = <DouDiZhuPlayerState>[];
    for (var i = 0; i < clients.length; i++) {
      players.add(DouDiZhuPlayerState(
        playerId: clients[i].userId,
        name: clients[i].name,
        hand: hands[i],
      ));
    }
    // 第一个进房者为地主（简化：真实实现应走叫地主流程）
    players[0].role = DouDiZhuRole.landlord;
    players[0].addCards(bottom);

    return DouDiZhuEngine(
      players: players,
      landlordId: clients[0].userId,
      bottomCards: bottom,
    );
  }

  SanDaHaEngine _createSanDaHaEngine(List<Client> clients) {
    final deck = Deck.shuffled(Deck.sanDaHa());
    final hands = <List<Card>>[
      deck.sublist(0, 21),
      deck.sublist(21, 42),
      deck.sublist(42, 63),
      deck.sublist(63, 84),
    ];
    final bottom = deck.sublist(84, 92);

    final players = <SanDaHaPlayerState>[];
    for (var i = 0; i < clients.length; i++) {
      players.add(SanDaHaPlayerState(
        playerId: clients[i].userId,
        name: clients[i].name,
        hand: hands[i],
      ));
    }

    return SanDaHaEngine(
      players: players,
      dealerSeat: 0,
      bottomCards: bottom,
    );
  }
}
