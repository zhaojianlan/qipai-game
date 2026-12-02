import 'dart:math';

import 'package:flutter/material.dart';
import 'package:player_profile/player_profile.dart';

import '../core/game_types.dart';
import '../core/profile_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/hand_row.dart';
import '../widgets/playing_card.dart';
import '../widgets/settlement_panel.dart';

/// 牌桌页面（斗地主 / 三打哈共用布局，按人数自适应）。
///
/// **只做横屏**：手牌要"整齐地一直排开"才看得清，竖屏 360 宽排不下 17 张，
/// 横屏 780 宽可以几乎完全展开。
///
/// 座位按国内牌桌习惯排布：
/// - 自己（玩家）在**左下**，手牌横排在底部
/// - 下家在**右**、对家在**上**、上家在**左**
class TablePage extends StatefulWidget {
  const TablePage({
    super.key,
    required this.kind,
    this.mode = BattleMode.ai,
    this.playerNames = const [],
  });

  final GameKind kind;
  final BattleMode mode;

  /// 对手名称，按座位顺序（下家开始）。
  final List<String> playerNames;

  @override
  State<TablePage> createState() => _TablePageState();
}

class _TablePageState extends State<TablePage> {
  /// 当前选中的牌（用于出牌）。
  final Set<int> _selected = {};

  /// 我的手牌（演示数据；真实实现来自 game_core 引擎）。
  late final List<PlayingCard> _hand;

  /// 上家打出的牌。
  List<PlayingCard> _lastPlayed = const [];

  /// 提示：高亮所有可出的牌。
  bool _hintMode = false;

  /// 底分与倍数（演示）。
  final int _baseScore = 10;
  int _multiplier = 1;

  /// 本局是否已经打完（手牌出完）。
  ///
  /// 本地人机牌桌是**演示牌桌**（没有完整对局流程），
  /// 所以胜负判定就是「把手牌出完」—— 出完即算赢，发放金币 / 积分。
  bool _won = false;

  /// 本局是否已经结束（打完或认输）。
  bool _finished = false;

  /// 本局是否已经结算过（防止重复发钱）。
  bool _settled = false;

  /// 本局结算明细（结算弹窗与横幅都用它，不另外存一份数字）。
  MatchSettlement? _settlement;

  @override
  void initState() {
    super.initState();
    // 演示牌桌用**固定 seed** 洗牌：截图（docs/ui/*.png）和 UI 快照测试要可复现，
    // 否则每次跑出来的手牌都不一样，仓库里存的 base64 预览就对不上。
    // 真对局（局域网 / 公网）仍然走未固定 seed 的随机洗牌。
    final deck = Deck.shuffled(
      widget.kind == GameKind.douDiZhu ? Deck.douDiZhu() : Deck.sanDaHa(),
      random: Random(20261202),
    );
    final count = widget.kind == GameKind.douDiZhu ? 17 : 21;
    _hand = List<PlayingCard>.of(deck.sublist(0, count))..sort();
  }

  int get _opponentCount => widget.kind.playerCount - 1;

  void _toggleCard(PlayingCard c) {
    setState(() {
      if (_selected.contains(c.id)) {
        _selected.remove(c.id);
      } else {
        _selected.add(c.id);
      }
    });
  }

  void _clearSelection() {
    setState(_selected.clear);
  }

  /// 提示：高亮一手**合法的最小牌型**。
  ///
  /// 走的是与 AI 相同的规则引擎，因此提示出来的牌一定能打出。
  void _showHint() {
    final combo = _findSmallestLegalCombo();
    setState(() {
      _hintMode = true;
      _selected.clear();
      if (combo != null) {
        for (final c in combo) {
          _selected.add(c.id);
        }
      }
    });
  }

  /// 找出当前可出的最小合法组合。
  List<PlayingCard>? _findSmallestLegalCombo() {
    if (widget.kind != GameKind.douDiZhu) {
      // 三打哈：提示最小可跟的单牌
      const trump = TrumpContext();
      final parser = const SanDaHaComboParser(trump);
      final checker = const SanDaHaFollowChecker(trump);
      final candidates = <List<PlayingCard>>[];
      for (final c in _hand) {
        final combo = parser.parse([c]);
        if (combo == null) continue;
        if (_lastPlayed.isEmpty ||
            checker
                .check(
                  lead: parser.parse(_lastPlayed),
                  hand: _hand,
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

    // 斗地主：枚举所有合法组合，取主点数最小、张数最少的
    final best = _enumerateLegalCombos();
    if (best.isEmpty) return null;
    best.sort((a, b) {
      final r = a.mainRank.compareTo(b.mainRank);
      if (r != 0) return r;
      return b.length.compareTo(a.length);
    });
    return best.first.cards;
  }

  /// 枚举手牌中所有合法牌型（点数分组子集枚举）。
  List<Combo> _enumerateLegalCombos() {
    const parser = DouDiZhuComboParser();
    final byRank = <int, List<PlayingCard>>{};
    for (final c in _hand) {
      byRank.putIfAbsent(c.rank.rankIndex, () => []).add(c);
    }
    final keys = byRank.keys.toList()..sort();

    final result = <Combo>[];
    void rec(int idx, List<PlayingCard> acc) {
      if (idx == keys.length) {
        if (acc.isEmpty) return;
        final combo = parser.parse(acc);
        if (combo != null) result.add(combo);
        return;
      }
      final bucket = byRank[keys[idx]]!;
      final maxTake = bucket.length > 4 ? 4 : bucket.length;
      for (var take = 0; take <= maxTake; take++) {
        rec(idx + 1, [...acc, ...bucket.take(take)]);
      }
    }

    rec(0, []);
    return result;
  }

  void _playCards() {
    if (_selected.isEmpty) return;
    final cards = _hand.where((c) => _selected.contains(c.id)).toList();
    setState(() {
      _lastPlayed = cards;
      _hand.removeWhere((c) => _selected.contains(c.id));
      _selected.clear();
      _hintMode = false;
      _multiplier = _multiplier * 2;
      if (_hand.isEmpty) {
        _won = true;
        _finished = true;
      }
    });
    // 一局结束就结算：**无论胜负都算** —— 赢了拿系统奖励，输了照样扣局注。
    if (_finished) _settleMatch();
  }

  /// 认输：直接结束本局，按**失败**结算（扣局注、给少量积分）。
  ///
  /// **为什么本地演示牌桌也要有这条路径**：经济系统里"输"和"赢"是两套
  /// 完全不同的结算（输要真扣币），没有出口的话这条分支永远走不到，
  /// 玩家也就看不到"输了会怎样"。
  Future<void> _forfeit() async {
    if (_finished) return;
    setState(() {
      _won = false;
      _finished = true;
    });
    await _settleMatch();
  }

  /// 结算本局并弹出明细。
  ///
  /// 局注按**实际玩法的人数**取（斗地主 3 人 / 三打哈 4 人），
  /// 不写死 —— 写死会让两种玩法的局注对不上。
  Future<void> _settleMatch() async {
    if (_settled) return;
    _settled = true;
    final settlement = await ProfileScope.instance.applyAiMatchResult(
      won: _won,
      playerCount: widget.kind.playerCount,
    );
    if (!mounted) return;
    setState(() => _settlement = settlement);
    await showSettlementDialog(context, settlement);
  }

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
                AppTheme.bgDeep.withValues(alpha: 0.62),
                AppTheme.bgDeep.withValues(alpha: 0.20),
                AppTheme.bgDeep.withValues(alpha: 0.90),
              ],
              stops: const [0, 0.42, 1],
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                Column(
                  children: [
                    _TopBar(
                      kind: widget.kind,
                      baseScore: _baseScore,
                      multiplier: _multiplier,
                      canForfeit: !_finished,
                      onForfeit: _forfeit,
                    ),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 左栏：自己
                          SizedBox(
                            width: 152,
                            child: _SelfPanel(
                              handCount: _hand.length,
                              selectedCount: _selected.length,
                            ),
                          ),
                          // 中区：上家 / 对家 / 下家 + 中央出牌区
                          Expanded(
                            child: Column(
                              children: [
                                SizedBox(
                                  height: 46,
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      if (_opponentCount >= 3)
                                        _seatAt('上家', _opponentCount - 1)
                                      else
                                        const SizedBox.shrink(),
                                      _seatAt('对家', 1),
                                      if (_opponentCount >= 2)
                                        _seatAt('下家', 0)
                                      else
                                        const SizedBox.shrink(),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: Center(
                                    child: _CenterPlayArea(
                                      lastPlayed: _lastPlayed,
                                      kind: widget.kind,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // 手牌：横跨全宽，水平整齐直排（17 张也能几乎完全展开）
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 0),
                      child: HandRow(
                        cards: _hand,
                        selected: _selected,
                        hintIds: _hintMode ? _selected : const <int>{},
                        onToggle: _toggleCard,
                      ),
                    ),
                    _BottomBar(
                      phase: _finished
                          ? (_won ? '已通关' : '已结束')
                          : (_lastPlayed.isEmpty ? '出牌中' : '跟牌'),
                      kind: widget.kind,
                      handCount: _hand.length,
                      canPlay: _selected.isNotEmpty && !_finished,
                      onHint: _finished ? () {} : _showHint,
                      onClear: _finished ? () {} : _clearSelection,
                      onPlay: _playCards,
                    ),
                  ],
                ),
                // 结算横幅（覆盖在牌桌之上）
                if (_finished) _resultBanner(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 结算横幅：显示本局结果与真实奖励明细。
  ///
  /// **数值全部来自 [MatchSettlement]** —— 早期版本这里写死了旧的
  /// 「+50 币 / +30 积分」常量，跟实际结算对不上，是错的。
  Widget _resultBanner() {
    final p = ProfileScope.instance.profile;
    final s = _settlement;
    return Positioned.fill(
      child: Container(
        color: AppTheme.bgDeep.withValues(alpha: 0.72),
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.fromLTRB(28, 18, 28, 18),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(color: AppTheme.gold, width: 1.6),
            boxShadow: [
              BoxShadow(
                color: AppTheme.gold.withValues(alpha: 0.30),
                blurRadius: 26,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _won ? Icons.emoji_events : Icons.info_outline,
                size: 34,
                color: _won ? AppTheme.goldLight : AppTheme.textSecondary,
              ),
              const SizedBox(height: 8),
              Text(
                _won ? '通关！' : '本局结束',
                style: AppTheme.font(
                  const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.goldLight,
                    letterSpacing: 4,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                s == null
                    ? '当前 ${p.currentTitle.name} · ${p.score} 分'
                    : '${s.summary} · +${s.points} 积分 · +${s.scoreDelta} 段位分'
                        ' · 当前 ${p.currentTitle.name} · ${p.score} 分',
                style: AppTheme.font(
                  TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary.withValues(alpha: 0.9),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 按座位标签摆一个对手座位卡。
  ///
  /// [index] 是该对手在座位序列里的下标（下家=0，对家=1，上家=2）。
  Widget _seatAt(String seatLabel, int index) {
    final name = index < widget.playerNames.length
        ? widget.playerNames[index]
        : '玩家${index + 1}';

    return _OpponentSeat(
      name: name,
      seatLabel: seatLabel,
      cardCount: 17,
      isCurrent: index == 0,
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.kind,
    required this.baseScore,
    required this.multiplier,
    required this.canForfeit,
    required this.onForfeit,
  });

  final GameKind kind;
  final int baseScore;
  final int multiplier;

  /// 是否还能认输（本局未结束时）。
  final bool canForfeit;

  /// 认输回调（认输后立刻按失败结算）。
  final Future<void> Function() onForfeit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 8, 0),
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
            kind.label,
            style: AppTheme.font(
              const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.goldLight,
                letterSpacing: 3,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '经典规则 · 第 1 局',
            style: AppTheme.font(
              TextStyle(
                fontSize: 11,
                color: AppTheme.textSecondary.withValues(alpha: 0.7),
              ),
            ),
          ),
          const Spacer(),
          _ScorePill(label: '底分', value: '$baseScore'),
          const SizedBox(width: 6),
          _ScorePill(label: '倍数', value: '×$multiplier'),
          const SizedBox(width: 8),
          // 认输：给本地演示牌桌一个「输了」的入口，
          // 否则失败结算这条分支在单机玩法里永远走不到。
          SizedBox(
            width: 84,
            height: 32,
            child: OutlinedButton.icon(
              onPressed: canForfeit ? onForfeit : null,
              icon: const Icon(Icons.flag_outlined, size: 13),
              label: const Text('认输'),
              style: AppTheme.secondaryButtonStyle(height: 32, fontSize: 12)
                  .copyWith(
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 6),
                    ),
                  ),
            ),
          ),
          IconButton(
            onPressed: () {},
            icon: const Icon(
              Icons.settings_outlined,
              size: 19,
              color: AppTheme.goldLight,
            ),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

/// 顶栏右侧的小数据药丸。
class _ScorePill extends StatelessWidget {
  const _ScorePill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppTheme.bgDeep.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(
          color: AppTheme.goldDim.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppTheme.font(
              TextStyle(
                fontSize: 10,
                color: AppTheme.textSecondary.withValues(alpha: 0.75),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Text(
            value,
            style: AppTheme.font(
              const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.goldLight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 左栏：自己的信息（头衔 / 钱包待接入商城系统）。
class _SelfPanel extends StatelessWidget {
  const _SelfPanel({required this.handCount, required this.selectedCount});

  final int handCount;
  final int selectedCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(6, 4, 2, 6),
      padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
      decoration: BoxDecoration(
        color: AppTheme.bgDeep.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(
          color: AppTheme.goldDim.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          // 横屏可用高度只有 ~370 逻辑像素，这个面板的内容几乎顶满。
          // 真机的字体度量比测试环境略高（同一份字体文件，但行高取值不同），
          // 就会多出零点几像素 → RenderFlex 溢出，真机上出现黄黑溢出条，
          // 底部的「点击手牌选择」提示会被顶出可视区。
          //
          // 这里把内容按可用高度整体缩放：放得下就原尺寸，放不下就等比缩小，
          // 永远不会溢出。（FittedBox 给子节点无界约束，Column 用 min 尺寸。）
          return ClipRect(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: c.maxWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppTheme.jade,
                            border: Border.all(
                              color: AppTheme.goldDim.withValues(alpha: 0.9),
                              width: 1.4,
                            ),
                          ),
                          child: const Icon(
                            Icons.person,
                            color: AppTheme.goldLight,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '本地玩家',
                                style: AppTheme.font(
                                  const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                '剩牌 $handCount',
                                style: AppTheme.font(
                                  TextStyle(
                                    fontSize: 10,
                                    color: AppTheme.textSecondary
                                        .withValues(alpha: 0.75),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // 头衔 + 钱包（**真实数值**，来自全局档案 ProfileScope）
                    AnimatedBuilder(
                      animation: ProfileScope.instance,
                      builder: (context, _) {
                        final p = ProfileScope.instance.profile;
                        final tier = p.currentTitle;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Color(
                                  tier.colorValue,
                                ).withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(
                                  AppTheme.radiusSm,
                                ),
                                border: Border.all(
                                  color: Color(
                                    tier.colorValue,
                                  ).withValues(alpha: 0.7),
                                ),
                              ),
                              child: Text(
                                '${tier.name} · ${p.score} 分',
                                style: AppTheme.font(
                                  const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.goldLight,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                _WalletChip(
                                  icon: Icons.monetization_on_outlined,
                                  value: '${p.wallet.coins}',
                                  label: '币',
                                ),
                                const SizedBox(width: 6),
                                _WalletChip(
                                  icon: Icons.star_outline,
                                  value: '${p.wallet.points}',
                                  label: '分',
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(
                      selectedCount > 0 ? '已选 $selectedCount 张' : '点击手牌选择',
                      style: AppTheme.font(
                        TextStyle(
                          fontSize: 11,
                          color: selectedCount > 0
                              ? AppTheme.goldLight
                              : AppTheme.textSecondary.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WalletChip extends StatelessWidget {
  const _WalletChip({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.bgDeep.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(
            color: AppTheme.goldDim.withValues(alpha: 0.4),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 12, color: AppTheme.goldDim),
            const SizedBox(width: 3),
            // 数字可能很长（几千币）—— 必须能压缩，否则会把面板撑破
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.font(
                  const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.goldLight,
                  ),
                ),
              ),
            ),
            Text(
              label,
              style: AppTheme.font(
                TextStyle(
                  fontSize: 9,
                  color: AppTheme.textSecondary.withValues(alpha: 0.7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OpponentSeat extends StatelessWidget {
  const _OpponentSeat({
    required this.name,
    required this.seatLabel,
    required this.cardCount,
    required this.isCurrent,
  });

  final String name;
  final String seatLabel;
  final int cardCount;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
      decoration: BoxDecoration(
        color: AppTheme.bgDeep.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(
          color: isCurrent
              ? AppTheme.gold
              : AppTheme.goldDim.withValues(alpha: 0.45),
          width: isCurrent ? 1.6 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.jade,
              border: Border.all(
                color: AppTheme.goldDim.withValues(alpha: 0.8),
                width: 1.2,
              ),
            ),
            child: Center(
              child: Text(
                name.characters.first,
                style: AppTheme.font(
                  const TextStyle(
                    color: AppTheme.goldLight,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 7),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                style: AppTheme.font(
                  const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              Text(
                '$seatLabel · $cardCount 张',
                style: AppTheme.font(
                  TextStyle(
                    fontSize: 9,
                    color: AppTheme.textSecondary.withValues(alpha: 0.75),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 7),
          _MiniBacks(count: cardCount),
        ],
      ),
    );
  }
}

/// 对手手牌的小牌背堆（直观表达"还剩多少张"）。
class _MiniBacks extends StatelessWidget {
  const _MiniBacks({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final shown = count.clamp(0, 5);
    return SizedBox(
      width: shown == 0 ? 0 : 10 + (shown - 1) * 4.0,
      height: 26,
      child: Stack(
        children: [
          for (var i = 0; i < shown; i++)
            Positioned(
              left: i * 4.0,
              top: 0,
              child: Container(
                width: 13,
                height: 19,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2.5),
                  border: Border.all(
                    color: AppTheme.goldDim.withValues(alpha: 0.85),
                    width: 1,
                  ),
                  image: const DecorationImage(
                    image: AssetImage(AppTheme.cardBackAsset),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CenterPlayArea extends StatelessWidget {
  const _CenterPlayArea({required this.lastPlayed, required this.kind});

  final List<PlayingCard> lastPlayed;
  final GameKind kind;

  @override
  Widget build(BuildContext context) {
    if (lastPlayed.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.bgDeep.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(
            color: AppTheme.goldDim.withValues(alpha: 0.32),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.style_outlined,
              size: 14,
              color: AppTheme.textSecondary.withValues(alpha: 0.55),
            ),
            const SizedBox(width: 7),
            Text(
              '等待出牌',
              style: AppTheme.font(
                TextStyle(
                  color: AppTheme.textSecondary.withValues(alpha: 0.7),
                  fontSize: 12,
                  letterSpacing: 2,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // 出牌区：牌互相叠压，只露出上半部分，像真的把牌甩在桌上
    const cw = 58.0;
    const step = 30.0;
    final width = (lastPlayed.length - 1) * step + cw;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
          decoration: BoxDecoration(
            color: AppTheme.bgDeep.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppTheme.goldDim.withValues(alpha: 0.5),
              width: 1,
            ),
          ),
          child: Text(
            '上家出牌',
            style: AppTheme.font(
              const TextStyle(
                fontSize: 10,
                color: AppTheme.goldLight,
                letterSpacing: 2,
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        SizedBox(
          height: cw * 1.42,
          width: width,
          child: Stack(
            children: [
              for (var i = 0; i < lastPlayed.length; i++)
                Positioned(
                  left: i * step,
                  top: 0,
                  child: PlayingCardWidget(card: lastPlayed[i], width: cw),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusItem extends StatelessWidget {
  const _StatusItem({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: AppTheme.font(
            TextStyle(
              fontSize: 10,
              color: AppTheme.textSecondary.withValues(alpha: 0.7),
            ),
          ),
        ),
        Text(
          value,
          style: AppTheme.font(
            const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.goldLight,
            ),
          ),
        ),
      ],
    );
  }
}

/// 底部一行：辅助操作（左）+ 状态条（中）+ 出牌主操作（右）。
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.phase,
    required this.kind,
    required this.handCount,
    required this.canPlay,
    required this.onHint,
    required this.onClear,
    required this.onPlay,
  });

  final String phase;
  final GameKind kind;
  final int handCount;
  final bool canPlay;
  final VoidCallback onHint;
  final VoidCallback onClear;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final rule = kind == GameKind.douDiZhu ? '炸弹翻倍' : '常主 王·2·7';
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
      child: Row(
        children: [
          SizedBox(
            width: 104,
            child: OutlinedButton.icon(
              onPressed: onHint,
              icon: const Icon(Icons.lightbulb_outline, size: 15),
              label: const Text('提示'),
              style: AppTheme.secondaryButtonStyle(height: 40, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 104,
            child: OutlinedButton.icon(
              onPressed: onClear,
              icon: const Icon(Icons.close, size: 15),
              label: const Text('不要'),
              style: AppTheme.secondaryButtonStyle(height: 40, fontSize: 13),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.bgDeep.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppTheme.goldDim.withValues(alpha: 0.4),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _StatusItem(label: '阶段', value: phase),
                  _dot(),
                  _StatusItem(label: '规则', value: rule),
                  _dot(),
                  _StatusItem(label: '我方剩牌', value: '$handCount'),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 150,
            child: FilledButton(
              onPressed: canPlay ? onPlay : null,
              style: AppTheme.primaryButtonStyle(height: 40, fontSize: 16),
              child: const Text('出牌'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dot() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Container(
      width: 3,
      height: 3,
      decoration: BoxDecoration(
        color: AppTheme.goldDim.withValues(alpha: 0.8),
        shape: BoxShape.circle,
      ),
    ),
  );
}
