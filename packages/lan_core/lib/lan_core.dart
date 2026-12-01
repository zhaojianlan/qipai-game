/// 局域网联机核心。
///
/// 包含四块：
/// - [LanRoom] / [LanRoomManager]：房间与座位管理（纯逻辑，可单测）
/// - [LanHost]：房主端 —— 内置 WebSocket 服务 + UDP 房间发现应答
/// - [LanGameServer]：房主端 —— 牌局裁决（发牌 / 叫牌 / 出牌 / 电脑玩家驱动）
/// - [LanDiscovery]：客户端 —— 广播查询局域网房间
library;

export 'src/lan_discovery.dart';
export 'src/lan_game_server.dart';
export 'src/lan_host.dart';
export 'src/lan_protocol.dart';
export 'src/lan_room.dart';
