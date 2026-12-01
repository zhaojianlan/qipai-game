import 'package:flutter/material.dart';
import 'package:player_profile/player_profile.dart';

import '../core/profile_scope.dart';
import '../theme/app_theme.dart';

/// 一局结束的**结算明细面板**（人机局与局域网局共用）。
///
/// **为什么抽成公共件**：两种模式的明细字段完全一致（都是 [MatchSettlement]），
/// 差别只在「收走败方局注」的来源 —— 人机局本地算，局域网局由房主端下发。
/// 放一起才能保证两边的行数、文案、取值口径永远一致，不会各写各的漂移。
///
/// 面板里的**每个数字都来自 [MatchSettlement]**，UI 不写死任何金额。
class SettlementPanel extends StatelessWidget {
  const SettlementPanel({super.key, required this.settlement});

  /// 本局结算明细。
  final MatchSettlement settlement;

  @override
  Widget build(BuildContext context) {
    final s = settlement;
    final profile = ProfileScope.instance.profile;
    const titleSize = 18.0;
    const labelSize = 12.0;
    const valueSize = 13.0;

    // 明细行：局域网局没有「系统池返还」这回事（败方局注直接转给赢家，
    // 不进系统池），所以按模式取行，别给玩家看一个恒为 0 的假条目。
    final rows = <({String label, String value, bool on})>[
      (label: '本局投入局注', value: '${s.stakePaid} 币', on: s.stakePaid > 0),
      (
        label: '收走败方局注',
        value: '${s.stakeCollected} 币',
        on: s.stakeCollected > 0,
      ),
      (label: '系统奖励', value: '${s.systemCoins} 币', on: s.systemCoins > 0),
      (
        label: '连胜奖励',
        value: s.streakBonus > 0
            ? '${s.streakBonus} 币 · ${s.newStreak} 连胜'
            : '0 币',
        on: s.streakBonus > 0,
      ),
      if (s.mode == MatchMode.ai)
        (label: '系统池返还', value: '${s.poolRefund} 币', on: s.poolRefund > 0),
    ];

    final delta = s.coinDelta;
    final deltaText = '${delta >= 0 ? '+' : ''}$delta 币';

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 14),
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
          Row(
            children: [
              Icon(
                s.won ? Icons.emoji_events : Icons.info_outline,
                size: 24,
                color: s.won ? AppTheme.goldLight : AppTheme.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                s.won ? '本局获胜' : '本局落败',
                style: AppTheme.font(
                  const TextStyle(
                    fontSize: titleSize,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.goldLight,
                    letterSpacing: 3,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                s.mode == MatchMode.ai ? '人机对战' : '局域网对战',
                style: AppTheme.font(
                  TextStyle(
                    fontSize: labelSize,
                    color: AppTheme.textSecondary.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            s.summary,
            style: AppTheme.font(
              TextStyle(
                fontSize: labelSize,
                color: AppTheme.textSecondary.withValues(alpha: 0.95),
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (final r in rows) _row(r.label, r.value, r.on, labelSize, valueSize),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Divider(
              height: 1,
              color: AppTheme.goldDim.withValues(alpha: 0.5),
            ),
          ),
          _row(
            '游戏币净变化',
            deltaText,
            true,
            labelSize,
            valueSize,
            valueColor: delta >= 0 ? AppTheme.goldLight : AppTheme.danger,
          ),
          _row('获得积分', '+${s.points} 积分', true, labelSize, valueSize),
          _row('段位分', '+${s.scoreDelta} 分', true, labelSize, valueSize),
          const SizedBox(height: 8),
          Text(
            '明细共 ${rows.length + 3} 项 · 全部可见 · '
            '当前余额 ${profile.wallet.coins} 币 / ${profile.wallet.points} 积分 · '
            '${profile.currentTitle.name} ${profile.score} 分',
            style: AppTheme.font(
              TextStyle(
                fontSize: labelSize - 1,
                color: AppTheme.textSecondary.withValues(alpha: 0.72),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 一行明细：左边标签，右边数值。
  ///
  /// [on] 为 false 时数值置灰 —— 不是"没有这一项"，而是"这一项为 0"，
  /// 行结构保持稳定，玩家不会因为少一行而怀疑结算漏项。
  Widget _row(
    String label,
    String value,
    bool on,
    double labelSize,
    double valueSize, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTheme.font(
                TextStyle(
                  fontSize: labelSize,
                  color: AppTheme.textSecondary.withValues(
                    alpha: on ? 0.95 : 0.5,
                  ),
                ),
              ),
            ),
          ),
          Text(
            value,
            style: AppTheme.font(
              TextStyle(
                fontSize: valueSize,
                fontWeight: FontWeight.w700,
                color: valueColor ??
                    (on
                        ? AppTheme.goldLight
                        : AppTheme.textSecondary.withValues(alpha: 0.5)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 弹出结算明细对话框。
///
/// 人机局与局域网局共用同一个弹窗，保证两边的结算体验一致。
Future<void> showSettlementDialog(
  BuildContext context,
  MatchSettlement settlement,
) {
  return showDialog<void>(
    context: context,
    barrierColor: AppTheme.bgDeep.withValues(alpha: 0.72),
    builder: (_) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: SizedBox(
        width: 560,
        child: SettlementPanel(settlement: settlement),
      ),
    ),
  );
}
