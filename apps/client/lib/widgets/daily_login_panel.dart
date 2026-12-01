import 'package:flutter/material.dart';
import 'package:player_profile/player_profile.dart';

import '../core/profile_scope.dart';
import '../theme/app_theme.dart';

/// 每日签到面板（7 天阶梯）。
///
/// **为什么单独做一个面板而不是大厅直接领**：签到有「今天第几天、领过没有、
/// 断签没有」三种状态，直接摊在大厅上说不清楚；做成面板后阶梯、今天、
/// 已领一屏可见，玩家一眼知道能拿多少。
///
/// 面板里的**每个数字都来自 [MatchEconomy] / [MatchSettlement]**，
/// UI 不写死任何金额。
class DailyLoginPanel extends StatefulWidget {
  const DailyLoginPanel({super.key});

  @override
  State<DailyLoginPanel> createState() => _DailyLoginPanelState();
}

class _DailyLoginPanelState extends State<DailyLoginPanel> {
  /// 刚刚领取到的奖励（用于展示「获得 N 币 / M 积分」）。
  DailyLoginReward? _claimed;

  /// 领取失败 / 不可领取时的提示。
  String? _notice;

  Future<void> _claim() async {
    final reward = await ProfileScope.instance.claimDailyReward();
    if (!mounted) return;
    setState(() {
      if (reward == null) {
        // 今天已经领过了 —— 必须给反馈，不能做成按了没动静的死按钮。
        _notice = '今天已经领过了，明日再来';
        _claimed = null;
      } else {
        _claimed = reward;
        _notice = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ProfileScope.instance,
      builder: (context, _) {
        final profile = ProfileScope.instance.profile;
        final canClaim = profile.canClaimDaily;
        final preview = profile.previewDailyReward();

        // 「今天」是这一轮的第几天：
        // - 还没领：预览里的 dayIndex 就是今天该领的那天；
        // - 已领：刚领完 dailyStreak 已经 +1，所以今天落在上一格。
        final todayIndex = canClaim
            ? preview.dayIndex
            : ((profile.dailyStreak - 1) % MatchEconomy.dailyCycleDays) + 1;

        // 断签：上次不是昨天 → 连续天数从 1 重新开始。
        final broken = canClaim &&
            profile.lastDailyClaimDate != null &&
            preview.streakBefore == 0;

        return Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(color: AppTheme.gold, width: 1.6),
            boxShadow: [
              BoxShadow(
                color: AppTheme.gold.withValues(alpha: 0.26),
                blurRadius: 26,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(profile, todayIndex, canClaim),
              const SizedBox(height: 8),
              _statusLine(preview, canClaim, broken),
              const SizedBox(height: 10),
              _ladder(todayIndex, canClaim),
              const SizedBox(height: 6),
              Text(
                '阶梯共 ${MatchEconomy.dailyCycleDays} 天 · 全部可见 · '
                '领完进入下一轮',
                style: AppTheme.font(
                  TextStyle(
                    fontSize: 10,
                    color: AppTheme.textSecondary.withValues(alpha: 0.65),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _footer(),
            ],
          ),
        );
      },
    );
  }

  Widget _header(PlayerProfile profile, int todayIndex, bool canClaim) {
    return Row(
      children: [
        const Icon(Icons.card_giftcard, size: 20, color: AppTheme.goldLight),
        const SizedBox(width: 8),
        Text(
          '每日签到',
          style: AppTheme.font(
            const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppTheme.goldLight,
              letterSpacing: 3,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '连续签到 ${profile.dailyStreak} 天',
          style: AppTheme.font(
            TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary.withValues(alpha: 0.9),
            ),
          ),
        ),
        const Spacer(),
        Text(
          '第 $todayIndex / ${MatchEconomy.dailyCycleDays} 天',
          style: AppTheme.font(
            const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.goldLight,
            ),
          ),
        ),
      ],
    );
  }

  /// 状态行：今天能拿多少 / 已领 / 断签提醒。
  Widget _statusLine(
    DailyLoginReward preview,
    bool canClaim,
    bool broken,
  ) {
    final coins = preview.baseCoins +
        preview.bonusCoins +
        preview.ratioCoins;
    final points = preview.points + preview.bonusPoints;

    final parts = <String>[];
    if (canClaim) {
      parts.add('今日可领 $coins 币 / $points 积分');
    } else {
      parts.add('今日奖励已领取');
    }
    if (broken) {
      parts.add('上次签到已断签，连续天数从 1 重新开始');
    }
    if (preview.ratioCoins > 0) {
      parts.add('含累计收益加成 ${preview.ratioCoins} 币');
    }

    return Text(
      parts.join(' · '),
      style: AppTheme.font(
        TextStyle(
          fontSize: 11,
          color: broken
              ? AppTheme.danger
              : AppTheme.textSecondary.withValues(alpha: 0.95),
        ),
      ),
    );
  }

  /// 7 天阶梯。
  ///
  /// **为什么套 [IntrinsicHeight]**：格子要等高对齐，但面板整体高度是不定的，
  /// 直接用 `CrossAxisAlignment.stretch` 会给子节点无限高度约束而报错。
  Widget _ladder(int todayIndex, bool canClaim) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var day = 1; day <= MatchEconomy.dailyCycleDays; day++) ...[
            if (day > 1) const SizedBox(width: 6),
            Expanded(child: _dayCell(day, todayIndex, canClaim)),
          ],
        ],
      ),
    );
  }

  /// 单格：天数、币数、积分、状态标记。
  Widget _dayCell(int day, int todayIndex, bool canClaim) {
    final isUnlockDay = day == MatchEconomy.dailyCycleDays;
    final coins = MatchEconomy.dailyCoinLadder[day - 1];
    final points = MatchEconomy.dailyPointLadder[day - 1];
    final bonusCoins = isUnlockDay ? MatchEconomy.dailyUnlockCoins : 0;
    final bonusPoints = isUnlockDay ? MatchEconomy.dailyUnlockPoints : 0;

    // 今天这一格：还没领 → 高亮待领；已领 → 高亮已领。
    final isToday = day == todayIndex;
    final claimed = isToday && !canClaim;
    // 今天之前的天数都是本轮已经领过的。
    final passed = day < todayIndex;

    final border = isToday
        ? AppTheme.gold
        : (passed || claimed
            ? AppTheme.goldDim.withValues(alpha: 0.7)
            : AppTheme.goldDim.withValues(alpha: 0.35));
    final bg = isToday
        ? AppTheme.gold.withValues(alpha: 0.18)
        : AppTheme.bgDeep.withValues(alpha: 0.45);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: border, width: isToday ? 1.8 : 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '第 $day 天',
            style: AppTheme.font(
              TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: isToday
                    ? AppTheme.goldLight
                    : AppTheme.textSecondary.withValues(alpha: 0.85),
              ),
            ),
          ),
          const SizedBox(height: 3),
          // **为什么要 FittedBox**：横屏格子很窄，第 7 天「50 +112」这类
          // 组合在小屏 / 大字号下会撑破格子。缩放比溢出更安全。
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$coins',
                  style: AppTheme.font(
                    TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: isToday
                          ? AppTheme.goldLight
                          : AppTheme.textPrimary,
                    ),
                  ),
                ),
                if (bonusCoins > 0) ...[
                  const SizedBox(width: 2),
                  Text(
                    '+$bonusCoins',
                    style: AppTheme.font(
                      const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.jadeBright,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              bonusPoints > 0
                  ? '$points + $bonusPoints 积分'
                  : '$points 积分',
              style: AppTheme.font(
                TextStyle(
                  fontSize: 9,
                  color: AppTheme.textSecondary.withValues(alpha: 0.75),
                ),
              ),
            ),
          ),
          const SizedBox(height: 3),
          _badge(day, isToday, claimed, passed, isUnlockDay),
        ],
      ),
    );
  }

  /// 格子底部的状态标记。
  Widget _badge(
    int day,
    bool isToday,
    bool claimed,
    bool passed,
    bool isUnlockDay,
  ) {
    if (claimed) {
      return _tag('已领取', AppTheme.success, Icons.check, size: 9);
    }
    if (isToday) {
      return _tag('今天', AppTheme.gold, Icons.today, size: 9);
    }
    if (passed) {
      return _tag('已领', AppTheme.textSecondary, Icons.check, size: 9);
    }
    if (isUnlockDay) {
      return _tag('解锁', AppTheme.jadeBright, Icons.card_giftcard, size: 9);
    }
    return _tag('第 $day 天', AppTheme.textSecondary, null, size: 9);
  }

  Widget _tag(String text, Color color, IconData? icon, {required double size}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.75)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: size, color: color),
            const SizedBox(width: 2),
          ],
          Text(
            text,
            style: AppTheme.font(
              TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 底部：领取结果 / 提示 + 领取按钮。
  Widget _footer() {
    final claimed = _claimed;
    return Row(
      children: [
        Expanded(
          child: Text(
            _notice ??
                (claimed == null
                    ? '连续签到每天可得游戏币与积分，断签后重新计数'
                    : '获得 ${claimed.totalCoins} 币 / ${claimed.totalPoints} 积分'
                        '（第 ${claimed.dayIndex} 天）'),
            style: AppTheme.font(
              TextStyle(
                fontSize: 11,
                color: _notice != null
                    ? AppTheme.danger
                    : (claimed != null
                        ? AppTheme.goldLight
                        : AppTheme.textSecondary.withValues(alpha: 0.85)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 118,
          child: FilledButton.icon(
            onPressed: _claim,
            icon: const Icon(Icons.card_giftcard, size: 16),
            label: const Text('领取'),
            style: AppTheme.primaryButtonStyle(height: 38, fontSize: 14),
          ),
        ),
      ],
    );
  }
}

/// 打开每日签到面板。
Future<void> showDailyLoginPanel(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: AppTheme.bgDeep.withValues(alpha: 0.72),
    builder: (_) => const Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SizedBox(width: 700, child: DailyLoginPanel()),
    ),
  );
}
