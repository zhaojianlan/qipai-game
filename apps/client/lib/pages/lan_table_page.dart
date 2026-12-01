import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lan_core/lan_core.dart';
import 'package:player_profile/player_profile.dart';

import '../core/game_types.dart';
import '../core/profile_scope.dart';
import '../net/game_client.dart';
import '../theme/app_theme.dart';
import '../widgets/hand_row.dart';
import '../widgets/playing_card.dart';
import '../widgets/settlement_panel.dart';

/// 局域网对局牌桌（**服务端权威**）。
///
/// 与本地的 [TablePage] 完全不同：
/// - 手牌、桌面牌、轮到谁 —— **全部由服务端下发**（`gameState` 消息）
/// - 出牌 / 过牌 —— 客户端只发「意图」，**服务端裁决合法性**
///
/// 所以这里没有任何本地规则判定，只做展示与交互。
class LanTablePage extends StatefulWidget {
  const LanTablePage({
    super.key,
    required this.client,
    required this.kind,
    this.roomName = '局域网房间',
    this.initialState,
  });

  final GameClient client;
  final GameKind kind;
  final String roomName;

  /// 首帧的牌局状态。
  ///
  /// 从房间页跳过来时，服务端下发的第一条 `gameState` 可能已经到过 ——
  /// 把它带进来，避免桌面上第一帧是空的。
  final Map<String, dynamic>? initialState;

  @override
  State<LanTablePage> createState() => _LanTablePageState();
}

class _LanTablePageState extends State<LanTablePage> {
  StreamSubscription<ServerMessage>? _sub;

  /// 服务端下发的最新牌局状态。
  Map<String, dynamic>? _state;

  /// 自己的手牌（来自 `state.myHand`）。
  List<PlayingCard> _myHand = const [];

  /// 选中的牌 id。
  final Set<int> _selected = {};

  /// 「提示」高亮的牌 id。
  final Set<int> _hintIds = {};

  /// 服务端的错误提示（出牌不合法等）。
  String? _notice;

  /// 结算时已经发过奖励（防止重复发）。
  bool _rewarded = false;

  /// 本局结算明细（结算弹窗与结算页都用它）。
  MatchSettlement? _settlement;

  @override
  void initState() {
    super.initState();
    _sub = widget.client.messages.listen(_onMessage);
    final initial = widget.initialState;
    if (initial != null) {
      // 直接赋值，不用 setState —— initState 里还没 build。
      _state = initial;
      _myHand = _decodeCards(initial['myHand']);
      _rewarded = initial['phase'] == 'finished';
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _onMessage(ServerMessage msg) {
    if (!mounted) return;
    switch (msg.type) {
      case LanProtocol.gameState:
        _applyState(msg.data);
        break;
      case LanProtocol.roomState:
        // 收到房间状态 = 已经进房 → 上报一次余额。
        // 房主端靠它算这一局「谁输了要付多少局注」，不上报就按 0 算。
        _reportWallet();
        break;
      case LanProtocol.gameError:
        setState(() {
          _notice = msg.data['message']?.toString() ?? '操作失败';
          _hintIds.clear();
        });
        break;
    }
  }

  /// 上报自己的游戏币余额给房主。
  void _reportWallet() {
    widget.client.reportWallet(ProfileScope.instance.profile.wallet.coins);
  }

  void _applyState(Map<String, dynamic> data) {
    final hand = _decodeCards(data['myHand']);
    setState(() {
      _state = data;
      _myHand = hand;
      // 手牌变了就清掉选中和提示（否则会指向已经不存在的牌）
      _selected.removeWhere((id) => !hand.any((c) => c.id == id));
      _hintIds.removeWhere((id) => !hand.any((c) => c.id == id));
      _notice = null;
    });
    _maybeReward(data);
  }

  /// 牌局结束 → 按胜负结算并弹出明细（只结算一次）。
  void _maybeReward(Map<String, dynamic> data) {
    if (_rewarded) return;
    if (data['phase'] != 'finished') return;
    final settlement = data['settlement'];
    if (settlement is! Map<String, dynamic>) return;
    final results = settlement['results'];
    if (results is! Map) return;
    final myId = widget.client.userId;
    final won = results[myId] == true;
    _rewarded = true;
    _applyReward(won: won, settlement: settlement);
  }

  /// 按房主端下发的经济明细结算本局。
  ///
  /// **局注不能自己算**：客户端不知道别人的余额，「谁输了要付多少」只能由
  /// 房主端算好后随结算一起下发。
  Future<void> _applyReward({
    required bool won,
    required Map<String, dynamic> settlement,
  }) async {
    final collected = _collectedStake(settlement);
    final playerCount = _seats.isEmpty ? widget.kind.playerCount : _seats.length;
    final result = await ProfileScope.instance.applyLanMatchResult(
      won: won,
      collectedStake: collected,
      playerCount: playerCount,
    );
    if (!mounted) return;
    setState(() => _settlement = result);
    // 余额变了 → 再报一次（下一局要按新余额算局注）。
    _reportWallet();
    await showSettlementDialog(context, result);
  }

  /// 从结算数据里取「自己收走的局注」。
  ///
  /// **为什么不能直接按 `Map<String, dynamic>` 取**：协议数据经过 JSON 编解码后
  /// 实际是 `Map`，强转容易在运行时炸掉，所以按 `Map` 逐层取。
  int _collectedStake(Map<String, dynamic> settlement) {
    final myId = widget.client.userId;
    if (myId == null) return 0;
    final economy = settlement['economy'];
    if (economy is! Map) return 0;
    final mine = economy[myId];
    if (mine is! Map) return 0;
    return (mine['stakeCollected'] as num?)?.toInt() ?? 0;
  }

  // ---------------- 状态读取 ----------------

  String get _phase => (_state?['phase'] as String?) ?? 'waiting';

  int get _currentSeat => (_state?['currentSeat'] as int?) ?? -1;

  int get _mySeat => (_state?['mySeat'] as int?) ?? -1;

  bool get _isMyTurn => _currentSeat >= 0 && _currentSeat == _mySeat;

  List<Map<String, dynamic>> get _seats {
    final raw = _state?['seats'];
    if (raw is! List) return const [];
    return raw.whereType<Map<String, dynamic>>().toList();
  }

  List<PlayingCard> get _lastPlayed => _decodeCards(_state?['lastPlayed']);

  int get _lastPlayedSeat => (_state?['lastPlayedSeat'] as int?) ?? -1;

  List<PlayingCard> get _bottomCards => _decodeCards(_state?['bottomCards']);

  /// 除了自己以外的座位，按「下家 → 对家 → 上家」顺序排。
  List<Map<String, dynamic>> get _otherSeats {
    final all = _seats;
    if (all.isEmpty) return const [];
    final ordered = <Map<String, dynamic>>[];
    for (var i = 1; i < all.length; i++) {
      final seatIndex = (_mySeat + i) % all.length;
      final found = all.where((s) => (s['seatIndex'] as int?) == seatIndex);
      if (found.isNotEmpty) ordered.add(found.first);
    }
    return ordered;
  }

  /// 某个座位的显示名。
  String _seatName(Map<String, dynamic> seat) {
    final name = (seat['name'] as String?) ?? '';
    if (name.isEmpty) return seat['isBot'] == true ? '电脑玩家' : '空位';
    return name;
  }

  /// 某个座位的相对位置（我 / 下家 / 对家 / 上家）。
  String _seatRelation(Map<String, dynamic> seat) {
    final idx = (seat['seatIndex'] as int?) ?? -1;
    if (idx == _mySeat) return '我';
    final total = _seats.length;
    if (total <= 1) return '';
    final diff = (idx - _mySeat) % total;
    if (diff == 1) return '下家';
    if (diff == total - 1) return '上家';
    return '对家';
  }

  /// 阶段的中文名。
  String get _phaseLabel {
    switch (_phase) {
      case 'bidding':
        return widget.kind == GameKind.douDiZhu ? '叫地主' : '叫分';
      case 'declaringTrump':
        return '亮主';
      case 'playing':
        return '出牌中';
      case 'finished':
        return '本局结束';
      default:
        return '准备中';
    }
  }

  // ---------------- 交互 ----------------

  void _toggleCard(PlayingCard card) {
    setState(() {
      if (!_selected.remove(card.id)) _selected.add(card.id);
      _hintIds.clear();
    });
  }

  void _playCards() {
    if (_selected.isEmpty) return;
    final cards = _myHand.where((c) => _selected.contains(c.id)).toList();
    widget.client.play(cards);
    setState(() {
      _selected.clear();
      _hintIds.clear();
    });
  }

  void _pass() {
    widget.client.pass();
    setState(() {
      _selected.clear();
      _hintIds.clear();
    });
  }

  /// 「提示」：找出手牌里能压过桌面牌（或任意最小牌）的最小组合。
  ///
  /// **这是客户端的尽力而为提示** —— 服务端才是最终裁决方。
  void _hint() {
    final hint = _findSmallestLegalCombo();
    if (hint == null) {
      setState(() => _notice = '没有能压过桌面牌的牌');
      return;
    }
    setState(() {
      _selected
        ..clear()
        ..addAll(hint.map((c) => c.id));
      _hintIds
        ..clear()
        ..addAll(hint.map((c) => c.id));
    });
  }

  List<PlayingCard>? _findSmallestLegalCombo() {
    if (widget.kind != GameKind.douDiZhu) {
      // 三打哈：提示最小可跟的单牌（主牌未知时按四色皆副算）
      const trump = TrumpContext();
      final parser = const SanDaHaComboParser(trump);
      final checker = const SanDaHaFollowChecker(trump);
      final candidates = <List<PlayingCard>>[];
      for (final c in _myHand) {
        final combo = parser.parse([c]);
        if (combo == null) continue;
        if (_lastPlayed.isEmpty ||
            checker
                .check(
                  lead: parser.parse(_lastPlayed),
                  hand: _myHand,
                  play: combo,
                )
                .ok) {
          candidates.add([c]);
        }
      }
      if (candidates.isEmpty) return null;
      candidates.sort(
        (a, b) => trump.slotOf(a.first).compareTo(trump.slotOf(b.first)),
      );
      return candidates.first;
    }

    // 斗地主：枚举所有合法牌型，取主点数最小、张数最少的
    const parser = DouDiZhuComboParser();
    final last = _lastPlayed;
    final lastCombo = last.isEmpty ? null : parser.parse(last);
    final candidates = <List<PlayingCard>>[];
    final byRank = <int, List<PlayingCard>>{};
    for (final c in _myHand) {
      byRank.putIfAbsent(c.rank.rankIndex, () => []).add(c);
    }
    final keys = byRank.keys.toList()..sort();

    void rec(int idx, List<PlayingCard> acc) {
      if (idx == keys.length) {
        if (acc.isEmpty) return;
        final combo = parser.parse(acc);
        if (combo == null) return;
        if (lastCombo != null && !parser.canBeat(combo, lastCombo)) return;
        candidates.add(acc);
        return;
      }
      final bucket = byRank[keys[idx]]!;
      final maxTake = bucket.length > 4 ? 4 : bucket.length;
      for (var take = 0; take <= maxTake; take++) {
        rec(idx + 1, [...acc, ...bucket.take(take)]);
      }
    }

    rec(0, []);
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) {
      final ra = parser.parse(a)?.mainRank ?? 0;
      final rb = parser.parse(b)?.mainRank ?? 0;
      final r = ra.compareTo(rb);
      if (r != 0) return r;
      return b.length.compareTo(a.length);
    });
    return candidates.first;
  }

  /// 解析协议里的牌数组（`{'r': int, 's': int, 'c': int}`）。
  static List<PlayingCard> _decodeCards(Object? raw) {
    if (raw is! List) return const [];
    final out = <PlayingCard>[];
    for (final item in raw) {
      if (item is! Map<String, dynamic>) continue;
      final r = item['r'];
      final s = item['s'];
      final c = (item['c'] as int?) ?? 0;
      if (r is! int || s is! int) continue;
      if (r < 0 || r > 14 || s < 0 || s > 3 || c < 0 || c > 1) continue;
      out.add(
        PlayingCard(
          PlayingRank.fromIndex(r),
          PlayingSuit.fromIndex(s),
          copy: c,
        ),
      );
    }
    return out;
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
                Expanded(child: _body()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 14, 0),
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
            widget.kind.label,
            style: AppTheme.font(
              const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.goldLight,
                letterSpacing: 2,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            widget.roomName,
            style: AppTheme.font(
              TextStyle(
                fontSize: 11,
                color: AppTheme.textSecondary.withValues(alpha: 0.8),
              ),
            ),
          ),
          const Spacer(),
          if (_notice != null)
            Text(
              _notice!,
              style: AppTheme.font(
                const TextStyle(fontSize: 11, color: AppTheme.danger),
              ),
            ),
          const SizedBox(width: 10),
          _PhaseChip(label: _phaseLabel, active: _isMyTurn),
        ],
      ),
    );
  }

  Widget _body() {
    if (_state == null) {
      return Center(
        child: Text(
          '正在等待服务端发牌…',
          style: AppTheme.font(
            TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary.withValues(alpha: 0.8),
            ),
          ),
        ),
      );
    }

    if (_phase == 'bidding') return _biddingView();
    if (_phase == 'declaringTrump') return _trumpView();
    if (_phase == 'finished') return _finishedView();

    return Column(
      children: [
        _opponentsRow(),
        Expanded(child: _centerArea()),
        _myHandArea(),
      ],
    );
  }

  // ---- 其他玩家 ----

  Widget _opponentsRow() {
    final others = _otherSeats;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final seat in others) ...[
            Expanded(child: _opponentCard(seat)),
            if (seat != others.last) const SizedBox(width: 10),
          ],
        ],
      ),
    );
  }

  Widget _opponentCard(Map<String, dynamic> seat) {
    final isTurn = (seat['seatIndex'] as int?) == _currentSeat;
    final handSize = (seat['handSize'] as int?) ?? 0;
    final role = (seat['role'] as String?) ?? '';
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppTheme.bgDeep.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(
          color: isTurn
              ? AppTheme.gold
              : AppTheme.goldDim.withValues(alpha: 0.4),
          width: isTurn ? 1.8 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: seat['isBot'] == true ? AppTheme.jadeLight : AppTheme.jade,
              border: Border.all(
                color: isTurn
                    ? AppTheme.gold
                    : AppTheme.goldDim.withValues(alpha: 0.85),
                width: 1.3,
              ),
            ),
            child: Icon(
              seat['isBot'] == true ? Icons.smart_toy_outlined : Icons.person,
              color: AppTheme.goldLight,
              size: 17,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        _seatName(seat),
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.font(
                          const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    if (role.isNotEmpty) ...[
                      const SizedBox(width: 5),
                      Text(
                        role,
                        style: AppTheme.font(
                          const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.goldLight,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  '${_seatRelation(seat)} · 剩牌 $handSize'
                  '${isTurn ? ' · 正在出牌' : ''}',
                  style: AppTheme.font(
                    TextStyle(
                      fontSize: 10,
                      color: isTurn
                          ? AppTheme.goldLight
                          : AppTheme.textSecondary.withValues(alpha: 0.72),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // 牌背小堆
          SizedBox(
            width: 40,
            height: 28,
            child: Stack(
              children: [
                for (var i = 0; i < (handSize > 4 ? 4 : handSize); i++)
                  Positioned(
                    left: i * 7,
                    top: 0,
                    child: PlayingCardWidget(
                      card: _dummyCard,
                      width: 18,
                      faceDown: true,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- 中央出牌区 ----

  Widget _centerArea() {
    final cards = _lastPlayed;
    final bottom = _bottomCards;
    // 底牌与桌面牌**并排** —— 横屏高度只有 360 逻辑像素，叠起来会溢出。
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (bottom.isNotEmpty) ...[
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '底牌',
                  style: AppTheme.font(
                    TextStyle(
                      fontSize: 10,
                      color: AppTheme.textSecondary.withValues(alpha: 0.65),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final c in bottom)
                      Padding(
                        padding: const EdgeInsets.only(right: 3),
                        child: PlayingCardWidget(card: c, width: 28),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(width: 18),
          ],
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (cards.isEmpty)
                Text(
                  _isMyTurn ? '轮到你出牌' : '等待其他玩家出牌',
                  style: AppTheme.font(
                    TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary.withValues(alpha: 0.6),
                    ),
                  ),
                )
              else ...[
                Text(
                  _lastPlayedSeat >= 0
                      ? '${_nameOfSeat(_lastPlayedSeat)} 出牌'
                      : '',
                  style: AppTheme.font(
                    TextStyle(
                      fontSize: 10,
                      color: AppTheme.textSecondary.withValues(alpha: 0.65),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final c in cards)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: PlayingCardWidget(card: c, width: 40),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ---- 我的区域 ----

  Widget _myHandArea() {
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
          decoration: BoxDecoration(
            color: AppTheme.bgDeep.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            border: Border.all(color: AppTheme.goldDim.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              Text(
                '我的牌',
                style: AppTheme.font(
                  const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.goldLight,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${_myHand.length} 张',
                style: AppTheme.font(
                  TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary.withValues(alpha: 0.75),
                  ),
                ),
              ),
              const Spacer(),
              _ActionButton(
                icon: Icons.lightbulb_outline,
                label: '提示',
                onTap: _isMyTurn ? _hint : null,
              ),
              const SizedBox(width: 8),
              _ActionButton(
                icon: Icons.close,
                label: '不要',
                onTap: _isMyTurn ? _pass : null,
              ),
              const SizedBox(width: 10),
              _ActionButton(
                icon: Icons.play_arrow,
                label: '出牌',
                filled: true,
                onTap: (_isMyTurn && _selected.isNotEmpty) ? _playCards : null,
              ),
            ],
          ),
        ),
        // 手牌：水平直排
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: HandRow(
            cards: _myHand,
            selected: _selected,
            hintIds: _hintIds,
            onToggle: _isMyTurn ? _toggleCard : (_) {},
          ),
        ),
      ],
    );
  }

  // ---- 叫地主 / 叫分 ----

  Widget _biddingView() {
    final isDdz = widget.kind == GameKind.douDiZhu;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _centerArea()),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              color: AppTheme.bgDeep.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              border: Border.all(
                color: AppTheme.goldDim.withValues(alpha: 0.5),
              ),
            ),
            child: Column(
              children: [
                Text(
                  _isMyTurn
                      ? (isDdz ? '轮到你叫地主' : '轮到你叫分')
                      : '等待其他玩家叫${isDdz ? '地主' : '分'}…',
                  style: AppTheme.font(
                    const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.goldLight,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (_isMyTurn)
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: isDdz
                        ? [
                            _BidButton(
                              label: '不叫',
                              bid: 0,
                              onTap: () => widget.client.callLandlordBid(0),
                            ),
                            _BidButton(
                              label: '1 分',
                              bid: 1,
                              onTap: () => widget.client.callLandlordBid(1),
                            ),
                            _BidButton(
                              label: '2 分',
                              bid: 2,
                              onTap: () => widget.client.callLandlordBid(2),
                            ),
                            _BidButton(
                              label: '叫地主',
                              bid: 3,
                              filled: true,
                              onTap: () => widget.client.callLandlordBid(3),
                            ),
                          ]
                        : [
                            _BidButton(
                              label: '不叫',
                              bid: 0,
                              onTap: () => widget.client.callBid(0),
                            ),
                            for (final b in [10, 20, 30, 40, 50, 60, 70, 80])
                              _BidButton(
                                label: '$b 分',
                                bid: b,
                                onTap: () => widget.client.callBid(b),
                              ),
                          ],
                  ),
                const SizedBox(height: 10),
                _myHandArea(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- 亮主 ----

  Widget _trumpView() {
    final suits = [
      ('黑桃', Suit.spade),
      ('红桃', Suit.heart),
      ('梅花', Suit.club),
      ('方块', Suit.diamond),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _centerArea()),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              color: AppTheme.bgDeep.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              border: Border.all(
                color: AppTheme.goldDim.withValues(alpha: 0.5),
              ),
            ),
            child: Column(
              children: [
                Text(
                  _isMyTurn ? '轮到你亮主' : '等待庄家亮主…',
                  style: AppTheme.font(
                    const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.goldLight,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (_isMyTurn)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final s in suits) ...[
                        _SuitButton(
                          label: s.$1,
                          suit: s.$2,
                          onTap: () => widget.client.declareTrump(
                            trumpSuit: s.$2.suitIndex,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      _ActionButton(
                        icon: Icons.block,
                        label: '不亮主',
                        onTap: () => widget.client.declareTrump(trumpSuit: -1),
                      ),
                    ],
                  ),
                const SizedBox(height: 10),
                _myHandArea(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- 结算 ----

  Widget _finishedView() {
    final settlement = _state?['settlement'];
    final results = settlement is Map<String, dynamic>
        ? settlement['results']
        : null;
    final myId = widget.client.userId;
    final won = results is Map && results[myId] == true;
    final winnerId = (_state?['winnerId'] as String?) ?? '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        children: [
          Expanded(child: _centerArea()),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: AppTheme.bgDeep.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              border: Border.all(
                color: AppTheme.goldDim.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      won ? Icons.emoji_events : Icons.info_outline,
                      size: 30,
                      color: won
                          ? AppTheme.goldLight
                          : AppTheme.textSecondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            won ? '赢了！' : '输了',
                            style: AppTheme.font(
                              const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.goldLight,
                              ),
                            ),
                          ),
                          Text(
                            winnerId.isEmpty
                                ? '本局结束'
                                : '获胜者 ${_nameOf(winnerId)}',
                            style: AppTheme.font(
                              TextStyle(
                                fontSize: 11,
                                color: AppTheme.textSecondary.withValues(
                                  alpha: 0.8,
                                ),
                              ),
                            ),
                          ),
                          Text(
                            '奖励已发放到钱包（${ProfileScope.instance.profile.wallet.coins} 币 / '
                            '${ProfileScope.instance.profile.wallet.points} 分）',
                            style: AppTheme.font(
                              TextStyle(
                                fontSize: 10,
                                color: AppTheme.textSecondary.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // **必须套 SizedBox**：primaryButtonStyle 的
                    // minimumSize 是 Size.fromHeight（宽度无限），
                    // 直接放在 Row 里会触发「infinite width」断言。
                    SizedBox(
                      width: 124,
                      child: FilledButton.icon(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.check, size: 17),
                        label: const Text('返回房间'),
                        style: AppTheme.primaryButtonStyle(
                          height: 42,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                // 结算摘要：**完整明细在结算弹窗里**。
                // 横屏只有 360 逻辑像素高，结算页塞不下整张明细表，
                // 这里只留一行摘要，弹窗关掉后玩家仍能看到关键数字。
                if (_settlement != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${_settlement!.summary} · '
                    '净 ${_settlement!.coinDelta >= 0 ? '+' : ''}'
                    '${_settlement!.coinDelta} 币 · '
                    '+${_settlement!.points} 积分 · '
                    '+${_settlement!.scoreDelta} 段位分',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.font(
                      TextStyle(
                        fontSize: 11,
                        color: AppTheme.goldLight.withValues(alpha: 0.95),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _nameOf(String userId) {
    for (final seat in _seats) {
      if ((seat['playerId'] as String?) == userId) return _seatName(seat);
    }
    return userId;
  }

  /// 按座位号找显示名。
  String _nameOfSeat(int seatIndex) {
    for (final seat in _seats) {
      if ((seat['seatIndex'] as int?) == seatIndex) return _seatName(seat);
    }
    return '玩家';
  }
}

/// 阶段标签。
class _PhaseChip extends StatelessWidget {
  const _PhaseChip({required this.label, required this.active});

  final String label;

  /// 是否轮到我（高亮）。
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: active
            ? AppTheme.gold.withValues(alpha: 0.22)
            : AppTheme.bgDeep.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(
          color: active
              ? AppTheme.gold
              : AppTheme.goldDim.withValues(alpha: 0.55),
          width: 1,
        ),
      ),
      child: Text(
        label,
        style: AppTheme.font(
          TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? AppTheme.goldLight : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// 底部动作按钮。
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final fg = filled
        ? AppTheme.onPrimary
        : (enabled ? AppTheme.goldLight : AppTheme.textSecondary);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: filled
              ? (enabled
                    ? AppTheme.gold
                    : AppTheme.goldDim.withValues(alpha: 0.4))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(
            color: filled
                ? AppTheme.gold
                : AppTheme.goldDim.withValues(alpha: enabled ? 0.8 : 0.3),
            width: 1.2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 4),
            Text(
              label,
              style: AppTheme.font(
                TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 叫分 / 叫地主按钮。
class _BidButton extends StatelessWidget {
  const _BidButton({
    required this.label,
    required this.bid,
    required this.onTap,
    this.filled = false,
  });

  final String label;
  final int bid;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
        child: Text(
          label,
          style: AppTheme.font(
            TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: filled ? AppTheme.onPrimary : AppTheme.goldLight,
            ),
          ),
        ),
      ),
    );
  }
}

/// 亮主花色按钮。
class _SuitButton extends StatelessWidget {
  const _SuitButton({
    required this.label,
    required this.suit,
    required this.onTap,
  });

  final String label;
  final PlayingSuit suit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = suit == Suit.heart || suit == Suit.diamond
        ? const Color(0xFFC0392B)
        : const Color(0xFF1A1A18);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppTheme.bgDeep.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(color: AppTheme.goldDim.withValues(alpha: 0.8)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SuitGlyph(suit: suit, size: 14, color: color, opacity: 1),
            const SizedBox(width: 5),
            Text(
              label,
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
      ),
    );
  }
}

/// 牌背小堆用的占位牌（只需要牌背，不关心点数）。
final PlayingCard _dummyCard = const PlayingCard(PlayingRank.r3, PlayingSuit.spade);
