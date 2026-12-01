import 'dart:convert';

import 'package:game_core/game_core.dart';
import 'package:lan_core/lan_core.dart';

/// 服务端与客户端之间的 WebSocket 消息协议。
///
/// 设计原则：**服务端权威**。
/// 客户端只发送「意图」（我要出这几张牌 / 我 pass / 我叫分），
/// 服务端用 `game_core` 判定合法性后才推进状态。
/// 客户端**不接收**其他人的真实手牌。
///
/// **局域网协议常量统一放在 `package:lan_core`** —— 客户端（房主内置服务）
/// 与服务端引用同一份定义，杜绝两端协议漂移。

/// 消息类型。
class WsMessage {
  const WsMessage({required this.t, this.data = const {}});

  /// 从 JSON 字符串解析；格式非法返回 null。
  static WsMessage? parse(String raw) {
    try {
      final obj = jsonDecode(raw);
      if (obj is! Map<String, dynamic>) return null;
      final t = obj['t'];
      if (t is! String) return null;
      final data = obj['data'];
      return WsMessage(
        t: t,
        data: data is Map<String, dynamic> ? data : const {},
      );
    } catch (_) {
      return null;
    }
  }

  final String t;
  final Map<String, dynamic> data;

  Map<String, dynamic> toJson() => {'t': t, 'data': data};

  String encode() => jsonEncode(toJson());

  @override
  String toString() => 'WsMessage($t)';
}

/// 协议消息类型常量。
class WsType {
  const WsType._();

  // 客户端 → 服务端
  static const String login = 'login';
  static const String match = 'match';
  static const String cancelMatch = 'cancelMatch';
  static const String play = 'play';
  static const String pass = 'pass';
  static const String bid = 'bid';
  static const String declareTrump = 'declareTrump';
  static const String ready = 'ready';
  static const String chat = 'chat';
  static const String leaveRoom = 'leaveRoom';

  // 局域网房间：客户端 → 服务端
  // **常量统一来自 package:lan_core**，这里只做别名，避免两份定义漂移。
  /// 创建房间（创建者自动成为房主）
  static const String createRoom = LanProtocol.createRoom;
  /// 加入房间
  static const String joinRoom = LanProtocol.joinRoom;
  /// 把某个座位设为电脑玩家（仅房主）
  static const String setSeatBot = LanProtocol.setSeatBot;
  /// 开始对局（仅房主）
  static const String startRoom = LanProtocol.startRoom;

  // 服务端 → 客户端
  static const String loginOk = 'loginOk';
  static const String loginError = 'loginError';
  static const String matchFound = 'matchFound';
  static const String matchFailed = 'matchFailed';
  static const String deal = 'deal';
  static const String state = 'state';
  static const String playResult = 'playResult';
  static const String error = 'error';
  static const String gameOver = 'gameOver';
  static const String chatMsg = 'chatMsg';
  static const String reconnect = 'reconnect';

  // 局域网房间：服务端 → 客户端
  /// 房间当前状态（座位、房主、能否开始）
  static const String roomState = LanProtocol.roomState;
  /// 房间操作失败
  static const String roomError = LanProtocol.roomError;
  /// 房间开局，下发各自手牌
  static const String gameStart = LanProtocol.gameStart;
}

/// 牌在协议中的传输表示。
///
/// 只传 `rank` / `suit` / `copy` 三个数字，不传中文描述，
/// 减少体积且避免编码问题。
class CardCodec {
  const CardCodec._();

  static Map<String, dynamic> encode(Card card) {
    return {
      'r': card.rank.index,
      's': card.suit.index,
      'c': card.copy,
    };
  }

  static List<Map<String, dynamic>> encodeAll(List<Card> cards) =>
      cards.map(encode).toList();

  /// 从协议还原牌。返回 null 表示数据非法。
  static Card? decode(Map<String, dynamic> json) {
    final r = json['r'];
    final s = json['s'];
    final c = json['c'] ?? 0;
    if (r is! int || s is! int || c is! int) return null;
    if (r < 0 || r > 14 || s < 0 || s > 3 || c < 0 || c > 1) return null;
    return Card(Rank.fromIndex(r), Suit.fromIndex(s), copy: c);
  }

  static List<Card> decodeAll(List<dynamic> list) {
    final out = <Card>[];
    for (final item in list) {
      if (item is Map<String, dynamic>) {
        final c = decode(item);
        if (c != null) out.add(c);
      }
    }
    return out;
  }
}
