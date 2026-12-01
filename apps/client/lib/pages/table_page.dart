import 'package:flutter/material.dart';

import '../core/game_types.dart';
import '../theme/app_theme.dart';
import '../widgets/fan_hand.dart';
import '../widgets/playing_card.dart';

/// 牌桌页面（斗地主 / 三打哈共用布局，按人数自适应）。
///
/// 座位按国内牌桌习惯排布：
/// - 自己（玩家）在**下方**
/// - 下家在**右**、对家在**上**、上家在**左**
/// 斗地主 3 人 → 下家(右) + 对家(上)；三打哈 4 人 → 下家(右) + 对家(上) + 上家(左)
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
  int _baseScore = 10;
  int _multiplier = 1;

  @override
  void initState() {
    super.initState();
    final deck = Deck.shuffled(
      widget.kind == GameKind.douDiZhu ? Deck.douDiZhu() : Deck.sanDaHa(),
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
      final parser = SanDaHaComboParser(trump);
      final checker = SanDaHaFollowChecker(trump);
      final candidates = <List<PlayingCard>>[];
      for (final c in _hand) {
        final combo = parser.parse([c]);
        if (combo == null) continue;
        if (_lastPlayed.isEmpty ||
            checker.check(
              lead: parser.parse(_lastPlayed),
              hand: _hand,
              play: combo,
            ).ok) {
          candidates.add([c]);
        }
      }
      if (candidates.isEmpty) return null;
      candidates.sort((a, b) =>
          trump.slotOf(a.first).compareTo(trump.slotOf(b.first)));
      return candidates.first;
    }

    // 斗地主：枚举所有合法组合，取主点数最小、张数最少的
    const parser = DouDiZhuComboParser();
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
    final cards =
        _hand.where((c) => _selected.contains(c.id)).toList();
    setState(() {
      _lastPlayed = cards;
      _hand.removeWhere((c) => _selected.contains(c.id));
      _selected.clear();
      _hintMode = false;
      _multiplier = _multiplier * 2;
    });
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
                AppTheme.bgDeep.withValues(alpha: 0.18),
                AppTheme.bgDeep.withValues(alpha: 0.90),
              ],
              stops: const [0, 0.42, 1],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                _TopBar(
                  kind: widget.kind,
                  baseScore: _baseScore,
                  multiplier: _multiplier,
                ),
                Expanded(
                  child: Stack(
                    children: [
                      for (var i = 0; i < _opponentCount; i++)
                        _seatSlot(i),
                      // 中央出牌区
                      Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 96),
                          child: _CenterPlayArea(
                            lastPlayed: _lastPlayed,
                            kind: widget.kind,
                          ),
                        ),
                      ),
                      // 牌桌状态条
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: _StatusBar(
                            kind: widget.kind,
                            phase: _lastPlayed.isEmpty ? '出牌中' : '跟牌',
                            handCount: _hand.length,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                FanHand(
                  cards: _hand,
                  selected: _selected,
                  hintIds: _hintMode ? _selected : const <int>{},
                  onToggle: _toggleCard,
                ),
                _ActionBar(
                  onHint: _showHint,
                  onClear: _clearSelection,
                  onPlay: _playCards,
                  canPlay: _selected.isNotEmpty,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 按座位标签把对手摆到桌面的三个方位。
  Widget _seatSlot(int i) {
    final seatLabel = const ['下家', '对家', '上家'][i];
    final name = i < widget.playerNames.length
        ? widget.playerNames[i]
        : '玩家${i + 1}';

    final seat = _OpponentSeat(
      name: name,
      seatLabel: seatLabel,
      cardCount: 17,
      isCurrent: i == 0,
    );

    switch (seatLabel) {
      case '下家':
        return Align(
          alignment: Alignment.centerRight,
          child: Padding(
              padding: const EdgeInsets.only(right: 8), child: seat),
        );
      case '对家':
        return Align(
          alignment: Alignment.topCenter,
          child: Padding(
              padding: const EdgeInsets.only(top: 2), child: seat),
        );
      default:
        return Align(
          alignment: Alignment.centerLeft,
          child: Padding(
              padding: const EdgeInsets.only(left: 8), child: seat),
        );
    }
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.kind,
    required this.baseScore,
    required this.multiplier,
  });

  final GameKind kind;
  final int baseScore;
  final int multiplier;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_ios_new,
                size: 18, color: AppTheme.goldLight),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  kind.label,
                  style: AppTheme.withFallback(
                    const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.goldLight,
                      letterSpacing: 3,
                    ),
                  ),
                ),
                Text(
                  '经典规则 · 第 1 局',
                  style: AppTheme.withFallback(
                    TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _ScorePill(label: '底分', value: '$baseScore'),
          const SizedBox(width: 6),
          _ScorePill(label: '倍数', value: '×$multiplier'),
          const SizedBox(width: 2),
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.settings_outlined,
                size: 20, color: AppTheme.goldLight),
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.bgDeep.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(
          color: AppTheme.goldDim.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppTheme.font(
              TextStyle(
                fontSize: 9,
                color: AppTheme.textSecondary.withValues(alpha: 0.75),
              ),
            ),
          ),
          Text(
            value,
            style: AppTheme.font(
              TextStyle(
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
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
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
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.jade,
              border: Border.all(
                  color: AppTheme.goldDim.withValues(alpha: 0.8), width: 1.2),
            ),
            child: Center(
              child: Text(
                name.characters.first,
                style: AppTheme.font(
                  const TextStyle(
                    color: AppTheme.goldLight,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                style: AppTheme.font(
                  const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                '$seatLabel · $cardCount 张',
                style: AppTheme.font(
                  TextStyle(
                    fontSize: 10,
                    color: AppTheme.textSecondary.withValues(alpha: 0.75),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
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
    final shown = count.clamp(0, 6);
    return SizedBox(
      width: shown == 0 ? 0 : 12 + (shown - 1) * 5.0,
      height: 30,
      child: Stack(
        children: [
          for (var i = 0; i < shown; i++)
            Positioned(
              left: i * 5.0,
              top: 0,
              child: Container(
                width: 15,
                height: 22,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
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
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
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
            Icon(Icons.style_outlined,
                size: 15,
                color: AppTheme.textSecondary.withValues(alpha: 0.55)),
            const SizedBox(width: 8),
            Text(
              '等待出牌',
              style: AppTheme.withFallback(
                TextStyle(
                  color: AppTheme.textSecondary.withValues(alpha: 0.7),
                  fontSize: 13,
                  letterSpacing: 2,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // 出牌区：牌互相叠压，只露出上半部分，像真的把牌甩在桌上
    const cw = 64.0;
    const step = 34.0;
    final width = (lastPlayed.length - 1) * step + cw;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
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
            style: AppTheme.withFallback(
              TextStyle(
                fontSize: 11,
                color: AppTheme.goldLight,
                letterSpacing: 2,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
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

/// 牌桌底部的状态条：底分 / 倍数 / 规则要点。
class _StatusBar extends StatelessWidget {
  const _StatusBar({
    required this.kind,
    required this.phase,
    required this.handCount,
  });

  final GameKind kind;
  final String phase;
  final int handCount;

  @override
  Widget build(BuildContext context) {
    final rule = kind == GameKind.douDiZhu ? '炸弹翻倍' : '常主 王·2·7';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.bgDeep.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.goldDim.withValues(alpha: 0.45),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StatusItem(label: '阶段', value: phase),
          _dot(),
          _StatusItem(label: '规则', value: rule),
          _dot(),
          _StatusItem(label: '我方剩牌', value: '$handCount'),
        ],
      ),
    );
  }

  Widget _dot() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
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
              fontSize: 11,
              color: AppTheme.textSecondary.withValues(alpha: 0.7),
            ),
          ),
        ),
        Text(
          value,
          style: AppTheme.font(
            TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.goldLight,
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.onHint,
    required this.onClear,
    required this.onPlay,
    required this.canPlay,
  });

  final VoidCallback onHint;
  final VoidCallback onClear;
  final VoidCallback onPlay;
  final bool canPlay;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: onHint,
              style: AppTheme.secondaryButtonStyle(height: 48, fontSize: 15),
              child: const Text('提示'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              onPressed: onClear,
              style: AppTheme.secondaryButtonStyle(height: 48, fontSize: 15),
              child: const Text('不要'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton(
              onPressed: canPlay ? onPlay : null,
              style: AppTheme.primaryButtonStyle(height: 48, fontSize: 16),
              child: const Text('出牌'),
            ),
          ),
        ],
      ),
    );
  }
}
