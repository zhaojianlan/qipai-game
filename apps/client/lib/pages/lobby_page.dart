import 'package:flutter/material.dart';

import '../core/game_types.dart';
import '../theme/app_theme.dart';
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
                const SizedBox(height: 18),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    child: Column(
                      children: [
                        _GameCard(
                          title: '斗地主',
                          subtitle: '三人对战 · 叫地主',
                          desc: '经典三人斗地主，抢地主、炸弹、王炸一决胜负',
                          accent: AppTheme.gold,
                          onTap: (mode) => start(GameKind.douDiZhu, mode),
                        ),
                        const SizedBox(height: 16),
                        _GameCard(
                          title: '三打哈',
                          subtitle: '四人对战 · 三打一',
                          desc: '两副牌去掉3、4，王2、7为常主，闲家联手斗庄家',
                          accent: AppTheme.jadeLight,
                          onTap: (mode) => start(GameKind.sanDaHa, mode),
                        ),
                        const SizedBox(height: 26),
                        const _FooterNote(),
                      ],
                    ),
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
  Widget build(BuildContext context) {    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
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
              const Text(
                '棋 牌 堂',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.goldLight,
                  letterSpacing: 4,
                ),
              ),
              Text(
                '斗地主 · 三打哈',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary.withValues(alpha: 0.9),
                  letterSpacing: 2,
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
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String desc;
  final Color accent;
  final void Function(BattleMode mode) onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppTheme.goldBorder(
        radius: AppTheme.radiusLg,
        fill: AppTheme.surface.withValues(alpha: 0.82),
        shadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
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
                    BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 8),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(width: 10),
                Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: accent.withValues(alpha: 0.5)),
                ),
                child: Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            desc,
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: AppTheme.textSecondary.withValues(alpha: 0.95),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => onTap(BattleMode.ai),
                  icon: const Icon(Icons.smart_toy_outlined, size: 18),
                  label: const Text('人机对战'),
                  style: AppTheme.primaryButtonStyle(height: 46, fontSize: 15),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => onTap(BattleMode.online),
                  icon: const Icon(Icons.groups_outlined, size: 18),
                  label: const Text('联网对战'),
                  style: AppTheme.secondaryButtonStyle(height: 46, fontSize: 15),
                ),
              ),
            ],
          ),
        ],
      ),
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
          style: TextStyle(
            fontSize: 12,
            color: AppTheme.textSecondary.withValues(alpha: 0.6),
          ),
        ),
      ],
    );
  }
}
