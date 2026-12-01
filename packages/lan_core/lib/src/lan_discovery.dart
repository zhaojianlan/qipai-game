import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'lan_protocol.dart';

/// 局域网房间搜索。
///
/// **机制**（"客户端问、房主答"）：
/// 1. 客户端绑定一个随机 UDP 端口，**广播**查询包到 `LanDiscovery.udpPort`；
/// 2. 房主收到查询后，用**单播**把房间信息回给请求来源地址；
/// 3. 客户端解析回包，房间列表实时更新。
///
/// **为什么不用"房主周期广播房间列表"**：安卓接收 UDP 广播需要申请
/// multicast lock，部分机型 + 省电策略下收不到；而**发送**广播没有这个限制。
/// 所以让客户端主动问最稳。
///
/// **兜底**：有些网络（企业 WiFi / 访客网络）会屏蔽 UDP 广播，
/// 这时搜索不到房间 —— 所以 UI 上同时提供「手动输入房主 IP」入口。
class LanDiscovery {
  LanDiscovery();

  RawDatagramSocket? _socket;
  Timer? _timer;

  final _rooms = <String, LanRoomInfo>{};
  final _roomsController = StreamController<List<LanRoomInfo>>.broadcast();

  /// 房间列表流（去重后按房间 ID 合并）。
  Stream<List<LanRoomInfo>> get rooms => _roomsController.stream;

  /// 当前搜到的房间。
  List<LanRoomInfo> get currentRooms => _rooms.values.toList(growable: false);

  bool _running = false;

  bool get isRunning => _running;

  /// 开始搜索。
  ///
  /// [interval] 是广播查询的周期。广播失败（网络不允许）不会抛异常，
  /// 只是搜不到房间 —— 属于可预期情况。
  Future<void> start({
    Duration interval = const Duration(seconds: 2),
  }) async {
    if (_running) return;
    _running = true;

    try {
      final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      _socket = socket;
      socket.listen(_onEvent);
    } catch (e) {
      _running = false;
      rethrow;
    }

    // 立刻发一次，然后按周期发
    unawaited(_broadcastQuery());
    _timer = Timer.periodic(interval, (_) => unawaited(_broadcastQuery()));
  }

  void _onEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final socket = _socket;
    if (socket == null) return;

    final dg = socket.receive();
    if (dg == null) return;

    final text = String.fromCharCodes(dg.data);
    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {
      return; // 不是 JSON，丢弃
    }
    if (json == null) return;

    // 房主可能回"当前没有房间"
    if (json['rooms'] is List && json['id'] == null) {
      return;
    }

    final room = LanRoomInfo.fromJson(json, dg.address.address);
    if (room == null) return;

    final before = _rooms.length;
    _rooms[room.roomId] = room;
    if (_rooms.length != before) _emit();
  }

  /// 主动发一次查询（房主新建房后可以立刻刷新）。
  Future<void> refresh() => _broadcastQuery();

  /// **单播**查询指定 IP 的房主。
  ///
  /// 用于「手动输入房主 IP」—— 有些网络（企业 WiFi / 访客网络）会屏蔽
  /// UDP 广播，广播搜不到时还能用单播找到房主。
  Future<void> queryHost(String ip) async {
    final socket = _socket;
    if (socket == null) return;
    try {
      socket.send(
        utf8.encode(LanRoomInfo.buildQuery()),
        InternetAddress(ip),
        LanProtocol.udpPort,
      );
    } catch (_) {
      // 目标不可达，忽略（UI 上会超时提示）
    }
  }

  Future<void> _broadcastQuery() async {
    final socket = _socket;
    if (socket == null) return;
    final payload = utf8.encode(LanRoomInfo.buildQuery());

    // 目标：全局广播 + 本机各网卡的 /24 广播地址
    final targets = <String>{'255.255.255.255'};
    for (final addr in await _localIPv4Addresses()) {
      final parts = addr.split('.');
      if (parts.length != 4) continue;
      targets.add('${parts[0]}.${parts[1]}.${parts[2]}.255');
    }

    for (final host in targets) {
      try {
        socket.send(payload, InternetAddress(host), LanProtocol.udpPort);
      } catch (_) {
        // 某些目标不可达，忽略
      }
    }
  }

  /// 本机所有 IPv4 地址（不含回环）。
  Future<List<String>> _localIPv4Addresses() async {
    try {
      final ifaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      return ifaces
          .expand((i) => i.addresses)
          .map((a) => a.address)
          .where((a) => !a.startsWith('127.'))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  void _emit() {
    if (_roomsController.isClosed) return;
    _roomsController.add(currentRooms);
  }

  /// 停止搜索。
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    _socket?.close();
    _socket = null;
    _running = false;
    _rooms.clear();
    _emit();
  }

  Future<void> dispose() async {
    await stop();
    await _roomsController.close();
  }
}
