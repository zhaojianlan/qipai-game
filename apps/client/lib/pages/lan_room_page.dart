import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lan_core/lan_core.dart';

import '../core/game_types.dart';
import '../net/game_client.dart';
import '../theme/app_theme.dart';
import 'lan_table_page.dart';

/// 局域网房间页（**只做横屏**）。
///
/// 两种用法：
/// - **房主**：点「创建房间」→ 本机起内置 WebSocket 服务 + UDP 房间发现，
///   其他同网段设备就能搜到并加入。房主还能把某个座位设成**电脑玩家**。
/// - **玩家**：搜到房间后加入；搜不到时可手动输入房主 IP（有些网络屏蔽 UDP 广播）。
class LanRoomPage extends StatefulWidget {
  const LanRoomPage({
    super.key,
    this.onGameStart,
    this.initialKind,
    this.autoDiscover = true,
    this.initialRoom,
    this.initialRooms = const [],
  });

  /// 服务端下发开局时回调（参数：房间状态与自己的手牌）。
  final void Function(LanRoomState room, List<PlayingCard> hand)? onGameStart;

  /// 进入页面时预选的游戏类型（从大厅点「联网对战」带进来）。
  final GameKind? initialKind;

  /// 是否自动开始 UDP 房间搜索。
  ///
  /// 截图 / 页面测试里要关掉 —— 否则 [Timer.periodic] 会在测试收尾时
  /// 报「pending timer」，而且会真的去绑 UDP 端口。
  final bool autoDiscover;

  /// 预览用：直接进入房间视图（跳过搜索页）。
  ///
  /// 正常流程里这个值来自服务端下发的 `roomState`；
  /// 截图与联调时可以直接塞一个构造好的状态来看布局。
  final LanRoomState? initialRoom;

  /// 预览用：搜索页初始显示的房间列表（正常流程来自 UDP 发现）。
  final List<LanRoomInfo> initialRooms;

  @override
  State<LanRoomPage> createState() => _LanRoomPageState();
}

class _LanRoomPageState extends State<LanRoomPage> {
  final LanDiscovery _discovery = LanDiscovery();
  final TextEditingController _roomNameCtrl = TextEditingController(
    text: '棋牌堂房间',
  );
  final TextEditingController _hostIpCtrl = TextEditingController();

  GameClient? _client;
  LanHost? _host;

  LanRoomState? _room;
  List<LanRoomInfo> _rooms = const [];
  String? _error;
  String? _notice;
  bool _connecting = false;
  bool _startingHost = false;

  /// 建房时选择的游戏类型。
  GameKind _kind = GameKind.douDiZhu;

  /// 建房时先放几个电脑玩家占位（之后还能在座位板上增减）。
  int _botCount = 0;

  StreamSubscription<List<LanRoomInfo>>? _roomsSub;

  /// 本机标识（局域网内无需注册中心，简单用时间戳区分）。
  late final String _userId =
      'u${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  static const String _playerName = '本地玩家';

  @override
  void initState() {
    super.initState();
    final kind = widget.initialKind;
    if (kind != null) {
      _kind = kind;
      _botCount = 0;
    }
    _room = widget.initialRoom;
    if (widget.initialRooms.isNotEmpty) _rooms = widget.initialRooms;
    if (!widget.autoDiscover) return;
    _roomsSub = _discovery.rooms.listen((list) {
      if (!mounted) return;
      setState(() => _rooms = list);
    });
    // 广播被网络屏蔽时 start 会抛异常 —— 这不影响手动输入 IP 加入
    _discovery.start().catchError((Object e) {
      if (mounted) {
        setState(() => _error = '无法广播搜索（$e），可手动输入房主 IP');
      }
    });
  }

  @override
  void dispose() {
    _roomsSub?.cancel();
    _discovery.dispose();
    _client?.dispose();
    _host?.dispose();
    _roomNameCtrl.dispose();
    _hostIpCtrl.dispose();
    super.dispose();
  }

  // ---------------- 连接 ----------------

  Future<void> _connect(String wsUrl) async {
    setState(() {
      _connecting = true;
      _error = null;
    });
    try {
      final client = GameClient(baseUrl: wsUrl);
      await client.connect(userId: _userId, name: _playerName);
      client.messages.listen(_onMessage);
      _client = client;
    } catch (e) {
      setState(() {
        _error = '连接失败：$e';
        _connecting = false;
      });
    }
  }

  void _onMessage(ServerMessage msg) {
    if (!mounted) return;
    switch (msg.type) {
      case LanProtocol.roomState:
        setState(() {
          _room = LanRoomState.fromJson(msg.data);
          _connecting = false;
          _error = null;
        });
        break;
      case LanProtocol.roomError:
        setState(() {
          _error = msg.data['message']?.toString() ?? '操作失败';
          _connecting = false;
        });
        break;
      case LanProtocol.gameStart:
        final room = LanRoomState.fromJson(msg.data);
        final hand = _decodeHand(msg.data['hand']);
        setState(() => _notice = '对局开始（$hand 张手牌）');
        widget.onGameStart?.call(room!, hand);
        break;

      case LanProtocol.gameState:
        // 服务端开始下发牌局状态 → 进入对局牌桌
        _openTable(msg.data);
        break;
    }
  }

  /// 打开局域网对局牌桌。
  void _openTable(Map<String, dynamic> data) {
    final client = _client;
    if (client == null) return;
    final kind = data['kind'] == 'sanDaHa'
        ? GameKind.sanDaHa
        : GameKind.douDiZhu;
    final roomName = _room?.roomName ?? '局域网房间';
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LanTablePage(
          client: client,
          kind: kind,
          roomName: roomName,
          initialState: data,
        ),
      ),
    );
  }

  List<PlayingCard> _decodeHand(Object? raw) {
    if (raw is! List) return const [];
    final out = <PlayingCard>[];
    for (final item in raw) {
      if (item is Map<String, dynamic>) {
        final r = item['r'];
        final s = item['s'];
        final c = item['c'] ?? 0;
        if (r is int &&
            s is int &&
            c is int &&
            r >= 0 &&
            r <= 14 &&
            s >= 0 &&
            s <= 3) {
          out.add(
            PlayingCard(
              PlayingRank.fromIndex(r),
              PlayingSuit.fromIndex(s),
              copy: c,
            ),
          );
        }
      }
    }
    return out;
  }

  Future<void> _joinRoom(LanRoomInfo info) async {
    if (info.isFull) {
      setState(() => _error = '房间已满');
      return;
    }
    await _connect(info.wsUrl);
    _client?.joinRoom(info.roomId);
  }

  /// 创建房间：先在本机起内置服务，再连自己建房。
  Future<void> _createRoom() async {
    setState(() {
      _startingHost = true;
      _error = null;
      _notice = null;
    });
    try {
      final host = await LanHost.start();
      _host = host;
      // 连自己的内置服务（用 127.0.0.1）
      final client = GameClient(baseUrl: 'ws://127.0.0.1:${host.wsPort}/ws');
      await client.connect(userId: _userId, name: _playerName);
      client.messages.listen(_onMessage);
      _client = client;
      client.createRoom(
        kind: _kind,
        roomName: _roomNameCtrl.text.trim().isEmpty
            ? '棋牌堂房间'
            : _roomNameCtrl.text.trim(),
        botCount: _botCount,
      );
      setState(() => _notice = '已开启房间，其他人在同一网络即可搜索加入');
    } catch (e) {
      setState(() => _error = '创建房间失败：$e');
    } finally {
      if (mounted) setState(() => _startingHost = false);
    }
  }

  /// 手动输入房主 IP 查询。
  Future<void> _queryByIp() async {
    final ip = _hostIpCtrl.text.trim();
    if (ip.isEmpty) return;
    setState(() => _notice = '正在查询 $ip …');
    await _discovery.queryHost(ip);
  }

  void _toggleBot(int seatIndex) {
    final room = _room;
    if (room == null) return;
    final seat = room.seats.firstWhere(
      (s) => s.seatIndex == seatIndex,
      orElse: () => const LanSeatInfo(
        seatIndex: -1,
        userId: '',
        name: '',
        isBot: false,
        isHost: false,
        ready: false,
        online: false,
      ),
    );
    if (seat.isHost) return;
    _client?.setSeatBot(seatIndex, !seat.isBot);
  }

  Future<void> _leave() async {
    _client?.send(LanProtocol.leaveRoom);
    await _client?.disconnect();
    _client = null;
    setState(() => _room = null);
  }

  // ---------------- UI ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage(AppTheme.tableBgAsset),
            fit: BoxFit.cover,
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppTheme.bgDeep.withValues(alpha: 0.72),
                AppTheme.bgDeep.withValues(alpha: 0.35),
                AppTheme.bgDeep.withValues(alpha: 0.92),
              ],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                _topBar(),
                Expanded(child: _room != null ? _roomView() : _searchView()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 14, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.arrow_back_ios_new,
              size: 17,
              color: AppTheme.goldLight,
            ),
            visualDensity: VisualDensity.compact,
          ),
          Text(
            '局域网房间',
            style: AppTheme.font(
              const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.goldLight,
                letterSpacing: 3,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _error ?? _notice ?? '同一 WiFi / 手机热点下搜索房间',
              style: AppTheme.font(
                TextStyle(
                  fontSize: 11,
                  color: _error != null
                      ? AppTheme.danger
                      : AppTheme.textSecondary.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
          if (_connecting)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
    );
  }

  Widget _searchView() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 6, child: _roomList()),
          const SizedBox(width: 14),
          Expanded(flex: 5, child: _createPanel()),
        ],
      ),
    );
  }

  Widget _roomList() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: AppTheme.panel(
        radius: AppTheme.radiusMd,
        opacity: 0.9,
        shadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '附近的房间',
                style: AppTheme.font(
                  const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${_rooms.length} 个',
                style: AppTheme.font(
                  TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary.withValues(alpha: 0.7),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _MiniButton(
                icon: Icons.refresh,
                label: '刷新',
                onTap: () => _discovery.refresh(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _rooms.isEmpty
                ? Center(
                    child: Text(
                      '没搜到房间。\n同一 WiFi 下让对方先创建房间，\n或手动输入房主 IP。',
                      textAlign: TextAlign.center,
                      style: AppTheme.font(
                        TextStyle(
                          fontSize: 12,
                          height: 1.6,
                          color: AppTheme.textSecondary.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: _rooms.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, i) => _roomTile(_rooms[i]),
                  ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _hostIpCtrl,
                  style: AppTheme.font(
                    const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '手动输入房主 IP（如 192.168.1.5）',
                    hintStyle: AppTheme.font(
                      TextStyle(
                        fontSize: 11,
                        color: AppTheme.textSecondary.withValues(alpha: 0.45),
                      ),
                    ),
                    prefixIcon: const Icon(
                      Icons.lan_outlined,
                      size: 16,
                      color: AppTheme.goldDim,
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _MiniButton(icon: Icons.search, label: '查找', onTap: _queryByIp),
            ],
          ),
        ],
      ),
    );
  }

  Widget _roomTile(LanRoomInfo info) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
      decoration: BoxDecoration(
        color: AppTheme.bgDeep.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(
          color: AppTheme.goldDim.withValues(alpha: 0.45),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.meeting_room_outlined,
            size: 16,
            color: AppTheme.goldDim,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.roomName,
                  style: AppTheme.font(
                    const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                Text(
                  '房主 ${info.hostName} · ${info.kind == 'sanDaHa' ? '三打哈' : '斗地主'}'
                  ' · ${info.players}/${info.maxPlayers} 人',
                  style: AppTheme.font(
                    TextStyle(
                      fontSize: 10,
                      color: AppTheme.textSecondary.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _MiniButton(
            icon: Icons.login,
            label: '加入',
            filled: true,
            onTap: () => _joinRoom(info),
          ),
        ],
      ),
    );
  }

  Widget _createPanel() {
    final seatCount = _kind == GameKind.douDiZhu ? 3 : 4;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: AppTheme.panel(
        radius: AppTheme.radiusMd,
        opacity: 0.9,
        shadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '创建房间',
            style: AppTheme.font(
              const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          // 表单区单独可滚动 —— 横屏高度只有 360 逻辑像素，
          // 字段一多就必然溢出（Fixed 布局在横屏必炸）。
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        '游戏类型',
                        style: AppTheme.font(
                          TextStyle(
                            fontSize: 11,
                            color: AppTheme.textSecondary.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Row(
                          children: [
                            for (final k in GameKind.values) ...[
                              Expanded(
                                child: _Segment(
                                  label: k.label,
                                  selected: _kind == k,
                                  onTap: () => setState(() {
                                    _kind = k;
                                    _botCount = _botCount.clamp(
                                      0,
                                      k == GameKind.douDiZhu ? 2 : 3,
                                    );
                                  }),
                                ),
                              ),
                              if (k != GameKind.values.last)
                                const SizedBox(width: 8),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _roomNameCtrl,
                    style: AppTheme.font(
                      const TextStyle(
                        fontSize: 13,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: '房间名称',
                      labelStyle: TextStyle(fontSize: 12),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        '电脑玩家',
                        style: AppTheme.font(
                          TextStyle(
                            fontSize: 11,
                            color: AppTheme.textSecondary.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '$_botCount / ${seatCount - 1}',
                        style: AppTheme.font(
                          const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.goldLight,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 7,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 14,
                      ),
                    ),
                    child: Slider(
                      value: _botCount.toDouble(),
                      min: 0,
                      max: (seatCount - 1).toDouble(),
                      divisions: seatCount - 1,
                      activeColor: AppTheme.gold,
                      inactiveColor: AppTheme.goldDim.withValues(alpha: 0.4),
                      label: '$_botCount',
                      onChanged: (v) => setState(() => _botCount = v.round()),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _startingHost ? null : _createRoom,
            icon: const Icon(Icons.add_home_work_outlined, size: 17),
            label: Text(_startingHost ? '正在开启…' : '创建房间并等待玩家'),
            style: AppTheme.primaryButtonStyle(height: 44, fontSize: 14),
          ),
          const SizedBox(height: 6),
          Text(
            '房主设备会开启本地服务，同网络的其他设备即可搜索加入。',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.font(
              TextStyle(
                fontSize: 10,
                height: 1.4,
                color: AppTheme.textSecondary.withValues(alpha: 0.55),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _roomView() {
    final room = _room!;
    final iAmHost = room.isHost;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 7, child: _seatBoard(room)),
          const SizedBox(width: 14),
          Expanded(flex: 4, child: _roomSidePanel(room, iAmHost)),
        ],
      ),
    );
  }

  Widget _seatBoard(LanRoomState room) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: AppTheme.panel(
        radius: AppTheme.radiusMd,
        opacity: 0.9,
        shadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                room.roomName,
                style: AppTheme.font(
                  const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.goldLight,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                room.kind == 'sanDaHa' ? '三打哈' : '斗地主',
                style: AppTheme.font(
                  TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary.withValues(alpha: 0.7),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${room.occupiedCount}/${room.maxPlayers} 已就位',
                style: AppTheme.font(
                  TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Row(
              children: [
                for (final seat in room.seats) ...[
                  Expanded(child: _seatCard(seat, room.mySeat)),
                  if (seat != room.seats.last) const SizedBox(width: 10),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _seatCard(LanSeatInfo seat, int mySeat) {
    final isMe = seat.seatIndex == mySeat;
    return GestureDetector(
      onTap: () => _toggleBot(seat.seatIndex),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.bgDeep.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(
            color: isMe
                ? AppTheme.gold
                : seat.isBot
                ? AppTheme.jadeBright.withValues(alpha: 0.7)
                : AppTheme.goldDim.withValues(alpha: 0.4),
            width: isMe ? 1.8 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: seat.isBot ? AppTheme.jadeLight : AppTheme.jade,
                border: Border.all(
                  color: seat.isBot
                      ? AppTheme.jadeBright
                      : AppTheme.goldDim.withValues(alpha: 0.9),
                  width: 1.4,
                ),
              ),
              child: Icon(
                seat.isBot ? Icons.smart_toy_outlined : Icons.person,
                color: AppTheme.goldLight,
                size: 22,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              seat.displayName,
              style: AppTheme.font(
                const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _seatBadge(seat, isMe),
              style: AppTheme.font(
                TextStyle(
                  fontSize: 10,
                  color: AppTheme.textSecondary.withValues(alpha: 0.75),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _seatBadge(LanSeatInfo seat, bool isMe) {
    final tags = <String>[];
    if (seat.isHost) tags.add('房主');
    if (isMe) tags.add('我');
    if (seat.isBot) tags.add('电脑');
    if (tags.isEmpty) tags.add(seat.isEmpty ? '空位（可设为电脑）' : '玩家');
    return tags.join(' · ');
  }

  Widget _roomSidePanel(LanRoomState room, bool iAmHost) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: AppTheme.panel(
        radius: AppTheme.radiusMd,
        opacity: 0.9,
        shadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            iAmHost ? '我是房主' : '等待房主开始',
            style: AppTheme.font(
              const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            iAmHost ? '点击座位可以把它改成电脑玩家，或把电脑改回空位。' : '房主可以把空座位改成电脑玩家，凑不齐也能开局。',
            style: AppTheme.font(
              TextStyle(
                fontSize: 11,
                height: 1.6,
                color: AppTheme.textSecondary.withValues(alpha: 0.7),
              ),
            ),
          ),
          const Spacer(),
          if (iAmHost)
            FilledButton.icon(
              onPressed: room.canStart ? () => _client?.startRoom() : null,
              icon: const Icon(Icons.play_arrow, size: 18),
              label: Text(room.canStart ? '开始游戏' : '座位未就绪'),
              style: AppTheme.primaryButtonStyle(height: 44, fontSize: 15),
            )
          else
            OutlinedButton.icon(
              onPressed: null,
              icon: const Icon(Icons.hourglass_empty, size: 18),
              label: const Text('等待房主开始'),
              style: AppTheme.secondaryButtonStyle(height: 44, fontSize: 15),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _leave,
            icon: const Icon(Icons.logout, size: 16),
            label: const Text('离开房间'),
            style: AppTheme.secondaryButtonStyle(height: 38, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// 小圆角按钮。
class _MiniButton extends StatelessWidget {
  const _MiniButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: filled ? AppTheme.gold : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(
            color: filled
                ? AppTheme.gold
                : AppTheme.goldDim.withValues(alpha: 0.8),
            width: 1.2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: filled ? AppTheme.onPrimary : AppTheme.goldLight,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: AppTheme.font(
                TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: filled ? AppTheme.onPrimary : AppTheme.goldLight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 分段选择器。
class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppTheme.gold : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(
            color: selected
                ? AppTheme.gold
                : AppTheme.goldDim.withValues(alpha: 0.7),
            width: 1.2,
          ),
        ),
        child: Text(
          label,
          style: AppTheme.font(
            TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected ? AppTheme.onPrimary : AppTheme.goldLight,
            ),
          ),
        ),
      ),
    );
  }
}
