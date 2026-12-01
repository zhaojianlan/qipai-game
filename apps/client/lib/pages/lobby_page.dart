import 'package:flutter/material.dart';
import 'package:player_profile/player_profile.dart';

import '../core/game_types.dart';
import '../core/profile_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/daily_login_panel.dart';
import '../widgets/playing_card.dart';
import 'lan_room_page.dart';
import 'shop_page.dart';
import 'table_page.dart';
import 'title_page.dart';

/// 打开商城（买服装 / 换角色）。
void _openShop(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ShopPage(
        profile: ProfileScope.instance.profile,
        onProfileChanged: (_) {
          ProfileScope.instance.commit();
        },
      ),
    ),
  );
}

/// 打开头衔页（段位阶梯）。
void _openTitles(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => TitlePage(
        profile: ProfileScope.instance.profile,
        onProfileChanged: (_) {
          ProfileScope.instance.commit();
        },
      ),
    ),
  );
}

/// 大厅页面（**只做横屏**）。
///
/// 入口：斗地主 / 三打哈，各自可选「人机对战」与「联网对战」。
class LobbyPage extends StatelessWidget {
  const LobbyPage({super.key, this.onStartGame});

  /// 点击某个游戏入口时的回调，参数为游戏类型。
  ///
  /// 传 null 时使用默认行为：人机对战进本地牌桌，联网对战进局域网房间大厅。
  final void Function(GameKind kind, BattleMode mode)? onStartGame;

  @override
  Widget build(BuildContext context) {
    void start(GameKind kind, BattleMode mode) {
      final callback = onStartGame;
      if (callback != null) {
        callback(kind, mode);
        return;
      }
      // 联网对战 → 局域网房间大厅（建/搜/加房）
      if (mode == BattleMode.online) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => LanRoomPage(initialKind: kind),
          ),
        );
        return;
      }
      // 人机对战 → 本地牌桌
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
          // 渐变遮罩，保证文字可读
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppTheme.bgDeep.withValues(alpha: 0.80),
                AppTheme.bgDeep.withValues(alpha: 0.42),
                AppTheme.bgDeep.withValues(alpha: 0.90),
              ],
              stops: const [0, 0.45, 1],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                const _Header(),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _GameCard(
                            title: '斗地主',
                            subtitle: '三人对战 · 叫地主',
                            desc: '经典三人斗地主：叫地主、抢地主，炸弹与王炸决胜负',
                            accent: AppTheme.gold,
                            glyph: Suit.spade,
                            onTap: (mode) => start(GameKind.douDiZhu, mode),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _GameCard(
                            title: '三打哈',
                            subtitle: '四人对战 · 三打一',
                            desc: '两副牌去掉 3、4，王 2、7 为常主，闲家联手斗庄家',
                            accent: AppTheme.jadeBright,
                            glyph: Suit.club,
                            onTap: (mode) => start(GameKind.sanDaHa, mode),
                          ),
                        ),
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
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 16, 4),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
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
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '棋 牌 堂',
                style: AppTheme.font(
                  const TextStyle(
                    fontSize: 23,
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
                    fontSize: 11,
                    color: AppTheme.textSecondary.withValues(alpha: 0.9),
                    letterSpacing: 2,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          // 钱包与段位（**真实数值**，来自全局档案 ProfileScope）
          AnimatedBuilder(
            animation: ProfileScope.instance,
            builder: (context, _) {
              final p = ProfileScope.instance.profile;
              return Row(
                mainAxisSize: MainAxisSize.min,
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
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => _openTitles(context),
                    child: _TitleChip(tier: p.currentTitle),
                  ),
                  const SizedBox(width: 10),
                  // 每日签到入口（和钱包 / 称号排在一起）
                  GestureDetector(
                    key: const ValueKey('dailyLoginEntry'),
                    onTap: () => showDailyLoginPanel(context),
                    child: _DailyChip(
                      streak: p.dailyStreak,
                      canClaim: p.canClaimDaily,
                    ),
                  ),
                  const SizedBox(width: 10),
                  // 玩家头像 → 商城（买服装 / 换角色）
                  GestureDetector(
                    onTap: () => _openShop(context),
                    child: _PlayerAvatar(profile: p),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// 玩家头像：显示当前装备的角色立绘（AI 生成的写实国潮半身像）。
///
/// 没装备角色、或素材缺失时退回默认人形图标。
class _PlayerAvatar extends StatelessWidget {
  const _PlayerAvatar({required this.profile});

  final PlayerProfile profile;

  @override
  Widget build(BuildContext context) {
    final id = profile.equippedCharacterId;
    final item = id == null ? null : ShopCatalog.byId(id);
    final hasArt = item != null && item.hasAsset;
    const fallback = Icon(
      Icons.person,
      color: AppTheme.goldLight,
      size: 19,
    );
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.jade,
        border: Border.all(
          color: AppTheme.goldDim.withValues(alpha: 0.9),
          width: 1.3,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasArt
          ? Image.asset(
              item.assetPath,
              fit: BoxFit.cover,
              // 半身像的脸在上半部分，往上对齐，圆形裁切后脸还在中间
              alignment: Alignment.topCenter,
              errorBuilder: (_, __, ___) => fallback,
            )
          : fallback,
    );
  }
}

class _TitleChip extends StatelessWidget {
  const _TitleChip({required this.tier});

  /// 当前段位（来自 `player_profile` 的头衔阶梯）。
  final TitleTier tier;

  @override
  Widget build(BuildContext context) {
    final color = Color(tier.colorValue);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.bgDeep.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(color: color.withValues(alpha: 0.85), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.military_tech_outlined, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            tier.name,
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
    );
  }
}

/// 每日签到入口（大厅顶栏）。
///
/// 显示「连续签到 N 天」+ 当前状态：可领时高亮，已领时置灰写「已签到」。
class _DailyChip extends StatelessWidget {
  const _DailyChip({required this.streak, required this.canClaim});

  /// 当前连续签到天数（真实值，可能超过 7 —— 7 天一轮循环）。
  final int streak;

  /// 今天是否还没领。
  final bool canClaim;

  @override
  Widget build(BuildContext context) {
    final accent = canClaim ? AppTheme.gold : AppTheme.goldDim;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: canClaim
            ? AppTheme.gold.withValues(alpha: 0.16)
            : AppTheme.bgDeep.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(color: accent.withValues(alpha: 0.85), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.card_giftcard,
            size: 13,
            color: canClaim ? AppTheme.goldLight : AppTheme.goldDim,
          ),
          const SizedBox(width: 4),
          Text(
            '连续签到 $streak 天',
            style: AppTheme.font(
              TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: canClaim ? AppTheme.goldLight : AppTheme.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: accent.withValues(alpha: 0.8)),
            ),
            child: Text(
              canClaim ? '可领取' : '已签到',
              style: AppTheme.font(
                TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: canClaim ? AppTheme.goldLight : AppTheme.textSecondary,
                ),
              ),
            ),
          ),
        ],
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.bgDeep.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(
          color: AppTheme.goldDim.withValues(alpha: 0.55),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppTheme.goldDim),
          const SizedBox(width: 4),
          // 数字可能很长 —— 可压缩，避免撑破顶栏
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.font(
                const TextStyle(
                  fontSize: 13,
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
                fontSize: 10,
                color: AppTheme.textSecondary.withValues(alpha: 0.7),
              ),
            ),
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
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 32,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.5),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 11),
                Text(
                  title,
                  style: AppTheme.font(
                    const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                      letterSpacing: 2,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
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
                SuitGlyph(suit: glyph, size: 28, color: accent, opacity: 0.55),
              ],
            ),
            const SizedBox(height: 10),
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
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => onTap(BattleMode.ai),
                    icon: const Icon(Icons.smart_toy_outlined, size: 17),
                    label: const Text('人机对战'),
                    style: AppTheme.primaryButtonStyle(
                      height: 44,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => onTap(BattleMode.online),
                    icon: const Icon(Icons.groups_outlined, size: 17),
                    label: const Text('联网对战'),
                    style: AppTheme.secondaryButtonStyle(
                      height: 44,
                      fontSize: 15,
                    ),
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
