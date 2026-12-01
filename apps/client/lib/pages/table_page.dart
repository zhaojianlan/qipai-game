import 'package:flutter/material.dart';

import '../core/game_types.dart';
import '../theme/app_theme.dart';
import '../widgets/playing_card.dart';

/// 牌桌页面（斗地主 / 三打哈共用布局，按人数自适应）。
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
      final trump = const TrumpContext();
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
    });
  }

  @override
  Widget build(BuildContext context) {
    final opponents = _opponentCount;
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
                AppTheme.bgDeep.withValues(alpha: 0.55),
                AppTheme.bgDeep.withValues(alpha: 0.15),
                AppTheme.bgDeep.withValues(alpha: 0.88),
              ],
              stops: const [0, 0.45, 1],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                _TopBar(kind: widget.kind),
                Expanded(
                  child: Stack(
                    children: [
                      // 对手座位
                      for (var i = 0; i < opponents; i++)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 12 + i * 92,
                          child: Center(
                            child: _OpponentSeat(
                              name: i < widget.playerNames.length
                                  ? widget.playerNames[i]
                                  : '玩家${i + 1}',
                              seatLabel: ['下家', '对家', '上家'][i],
                              cardCount: 17,
                              isCurrent: false,
                            ),
                          ),
                        ),
                      // 中央出牌区
                      Center(
                        child: _CenterPlayArea(
                          lastPlayed: _lastPlayed,
                          kind: widget.kind,
                        ),
                      ),
                    ],
                  ),
                ),
                _HandArea(
                  hand: _hand,
                  selected: _selected,
                  hintMode: _hintMode,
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
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.kind});

  final GameKind kind;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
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
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.goldLight,
                    letterSpacing: 3,
                  ),
                ),
                Text(
                  '经典规则 · 第 1 局',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(
          color: isCurrent ? AppTheme.gold : AppTheme.goldDim.withValues(alpha: 0.5),
          width: isCurrent ? 1.8 : 1,
        ),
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
                style: const TextStyle(
                  color: AppTheme.goldLight,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                    fontSize: 13, color: AppTheme.textPrimary),
              ),
              Text(
                '$seatLabel · $cardCount 张',
                style: TextStyle(
                  fontSize: 10,
                  color: AppTheme.textSecondary.withValues(alpha: 0.75),
                ),
              ),
            ],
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.bgDeep.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
        child: Text(
          '等待出牌…',
          style: TextStyle(
            color: AppTheme.textSecondary.withValues(alpha: 0.6),
            fontSize: 13,
            letterSpacing: 2,
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '上家出牌',
          style: TextStyle(
            fontSize: 11,
            color: AppTheme.textSecondary.withValues(alpha: 0.75),
            letterSpacing: 2,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: lastPlayed.length,
            separatorBuilder: (_, __) => const SizedBox(width: 2),
            itemBuilder: (_, i) => PlayingCardWidget(
              card: lastPlayed[i],
              width: 60,
            ),
          ),
        ),
      ],
    );
  }
}

class _HandArea extends StatelessWidget {
  const _HandArea({
    required this.hand,
    required this.selected,
    required this.hintMode,
    required this.onToggle,
  });

  final List<PlayingCard> hand;
  final Set<int> selected;
  final bool hintMode;
  final void Function(PlayingCard) onToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 148,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppTheme.bgDeep.withValues(alpha: 0.0),
            AppTheme.bgDeep.withValues(alpha: 0.75),
          ],
        ),
      ),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        itemCount: hand.length,
        itemBuilder: (_, i) {
          final c = hand[i];
          return PlayingCardWidget(
            card: c,
            width: 68,
            selected: selected.contains(c.id),
            highlightColor:
                hintMode && selected.contains(c.id) ? AppTheme.success : null,
            onTap: () => onToggle(c),
          );
        },
      ),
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
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: onHint,
              style: AppTheme.secondaryButtonStyle(height: 48, fontSize: 15),
              child: const Text('提示'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton(
              onPressed: onClear,
              style: AppTheme.secondaryButtonStyle(height: 48, fontSize: 15),
              child: const Text('不要'),
            ),
          ),
          const SizedBox(width: 12),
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
