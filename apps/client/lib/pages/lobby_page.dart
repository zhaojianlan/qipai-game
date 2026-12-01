import 'package:flutter/material.dart';

import '../core/game_types.dart';
import '../theme/app_theme.dart';
import '../widgets/playing_card.dart';
import 'table_page.dart';

/// 大厅页面。
///
/// 入口：斗地主 / 三打哈，各自可选「人机对战」与「联网对战」。
class LobbyPage extends StatelessWidget {
  const LobbyPage({super.key, this.onStartGame});

  /// 点击某个游戏入口时的回调，参数为游戏类型。
  ///
  /// 传 null 时使用默认行为（直接进入本地人机牌桌）。
  final void Function(GameKind kind, BattleMode mode)? onStartGame;

  @override
  Widget build(BuildContext context) {
    void start(GameKind kind, BattleMode mode) {
      final callback = onStartGame;
      if (callback != null) {
        callback(kind, mode);
        return;
      }
      // 默认：进入本地人机牌桌
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TablePage(kind: kind, mode: mode),
        ),
      );
    }

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage(AppTheme.lobbyBgAsset),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
          ),
        ),
        child: Container(
          // 顶部渐变遮罩，保证标题可读
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppTheme.bgDeep.withValues(alpha: 0.85),
                AppTheme.bgDeep.withValues(alpha: 0.35),
                AppTheme.bgDeep.withValues(alpha: 0.92),
              ],
              stops: const [0, 0.42, 1],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                const _Header(),
                const SizedBox(height: 16),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight - 16,
                          ),
                          child: IntrinsicHeight(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _GameCard(
                                  title: '斗地主',
                                  subtitle: '三人对战 · 叫地主',
                                  desc: '经典三人斗地主：叫地主、抢地主，炸弹与王炸决胜负',
                                  accent: AppTheme.gold,
                                  glyph: Suit.spade,
                                  onTap: (mode) => start(GameKind.douDiZhu, mode),
                                ),
                                const SizedBox(height: 14),
                                _GameCard(
                                  title: '三打哈',
                                  subtitle: '四人对战 · 三打一',
                                  desc: '两副牌去掉 3、4，王 2、7 为常主，闲家联手斗庄家',
                                  accent: AppTheme.jadeBright,
                                  glyph: Suit.club,
                                  onTap: (mode) => start(GameKind.sanDaHa, mode),
                                ),
                                const Spacer(),
                                const SizedBox(height: 18),
                                const _PlayerCard(),
                                const SizedBox(height: 12),
                                const _FooterNote(),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 12, 0),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              image: const DecorationImage(
                image: AssetImage('assets/art/app_logo.jpg'),
                fit: BoxFit.cover,
              ),
              border: Border.all(color: AppTheme.gold, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.gold.withValues(alpha: 0.28),
                  blurRadius: 14,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '棋 牌 堂',
                style: AppTheme.font(
                  const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.goldLight,
                    letterSpacing: 4,
                  ),
                ),
              ),
              Text(
                '斗地主 · 三打哈',
                style: AppTheme.font(
                  TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary.withValues(alpha: 0.9),
                    letterSpacing: 2,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.person_outline, color: AppTheme.goldLight),
          ),
        ],
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  const _GameCard({
    required this.title,
    required this.subtitle,
    required this.desc,
    required this.accent,
    required this.glyph,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String desc;
  final Color accent;
  final PlayingSuit glyph;
  final void Function(BattleMode mode) onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppTheme.panel(radius: AppTheme.radiusLg),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 34,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: [
                      BoxShadow(
                          color: accent.withValues(alpha: 0.5), blurRadius: 8),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: AppTheme.font(
                    const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                      letterSpacing: 2,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.20),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: accent.withValues(alpha: 0.75)),
                  ),
                  child: Text(
                    subtitle,
                    style: AppTheme.font(
                      TextStyle(
                        fontSize: 11,
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                // 花色徽章：小而完整，不压任何文字
                SuitGlyph(suit: glyph, size: 30, color: accent, opacity: 0.55),
              ],
            ),
            const SizedBox(height: 12),
            // 固定两行高度：两张卡片的描述行数不同也不会把卡片撑得高矮不一
            SizedBox(
              height: 40,
              child: Text(
                desc,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.font(
                  TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: AppTheme.textSecondary.withValues(alpha: 0.95),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => onTap(BattleMode.ai),
                    icon: const Icon(Icons.smart_toy_outlined, size: 18),
                    label: const Text('人机对战'),
                    style:
                        AppTheme.primaryButtonStyle(height: 46, fontSize: 15),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => onTap(BattleMode.online),
                    icon: const Icon(Icons.groups_outlined, size: 18),
                    label: const Text('联网对战'),
                    style: AppTheme.secondaryButtonStyle(
                        height: 46, fontSize: 15),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 底部玩家名片：把原先的空白区变成有用的信息区。
class _PlayerCard extends StatelessWidget {
  const _PlayerCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppTheme.panel(
        radius: AppTheme.radiusMd,
        opacity: 0.92,
        shadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.jade,
              border: Border.all(
                  color: AppTheme.goldDim.withValues(alpha: 0.9), width: 1.2),
            ),
            child: const Center(
              child: Icon(Icons.person, color: AppTheme.goldLight, size: 20),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '本地玩家',
                  style: AppTheme.font(
                    const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '战绩与对局记录尚未接入',
                  style: AppTheme.font(
                    TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _MiniStat(label: '胜率', value: '—'),
          const SizedBox(width: 14),
          _MiniStat(label: '场次', value: '0'),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: AppTheme.font(
            const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppTheme.goldLight,
            ),
          ),
        ),
        Text(
          label,
          style: AppTheme.font(
            TextStyle(
              fontSize: 10,
              color: AppTheme.textSecondary.withValues(alpha: 0.7),
            ),
          ),
        ),
      ],
    );
  }
}

class _FooterNote extends StatelessWidget {
  const _FooterNote();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.info_outline,
            size: 14, color: AppTheme.textSecondary.withValues(alpha: 0.6)),
        const SizedBox(width: 6),
        Text(
          '经典规则 · 支持鸿蒙与安卓',
          style: AppTheme.font(
            TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary.withValues(alpha: 0.6),
            ),
          ),
        ),
      ],
    );
  }
}
