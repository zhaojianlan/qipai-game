// 经济平衡模拟：跑一套「典型休闲玩家」的曲线，把数字打印出来。
//
// 用法：
//   cd packages/player_profile
//   dart run tool/economy_sim.dart
//
// 目的：把「局注 / 系统奖励 / 每日签到」这套规则的实际产出摊开成可核对的数字，
//      避免「数值看起来对、玩起来不对」。
import 'dart:math';

import 'package:player_profile/player_profile.dart';

/// 模拟一个玩家在 [days] 天里的钱包变化。
///
/// - 每天打 [gamesPerDay] 局人机，胜率 [winRate]
/// - 每天签到一次
/// - 起始：新手档案（500 币 / 50 积分）
class SimResult {
  SimResult(this.profile, this.start);

  final PlayerProfile profile;
  final int start;

  int wins = 0;
  int games = 0;
}

/// 用固定随机种子跑模拟，保证结果可复现（不用 `Random()`，避免每次输出不一样）。
SimResult simulate({
  required int days,
  int gamesPerDay = 5,
  double winRate = 0.5,
  int seed = 20261202,
}) {
  final profile = PlayerProfile.defaults();
  final sim = SimResult(profile, profile.wallet.coins);

  // 固定种子 → 同一种子永远同一结果，方便对比不同参数下的曲线。
  // （不能用自制的线性同余取低位：低位分布有偏，胜率会明显偏离设定值。）
  final rng = Random(seed);

  var day = DateTime(2026, 12, 2);
  for (var d = 0; d < days; d++) {
    for (var g = 0; g < gamesPerDay; g++) {
      final won = rng.nextDouble() < winRate;
      profile.applyAiMatch(won: won, playerCount: 3);
      sim.games++;
      if (won) sim.wins++;
    }
    profile.claimDailyReward(now: day);
    day = day.add(const Duration(days: 1));
  }
  return sim;
}

/// 按当前余额算出「买得起哪些商品」。
List<String> affordable(PlayerProfile p) {
  final out = <String>[];
  for (final item in ShopCatalog.all) {
    if (p.owns(item.id)) continue;
    final byCoins = item.priceCoins > 0 && p.wallet.coins >= item.priceCoins;
    final byPoints = item.pricePoints > 0 && p.wallet.points >= item.pricePoints;
    if (byCoins || byPoints) out.add(item.name);
  }
  return out;
}

void main() {
  print('=' * 64);
  print('经济平衡模拟 · 典型休闲玩家（人机 5 局/天，胜率 50%，每天签到）');
  print('=' * 64);

  final sim = simulate(days: 30);
  final p = sim.profile;

  print('');
  print('起始：${sim.start} 币 / ${PlayerProfile.defaults().wallet.points} 积分');
  print('局注：斗地主 ${MatchEconomy.stakeDouDiZhu} 币/人 · '
      '三打哈 ${MatchEconomy.stakeSanDaHa} 币/人');
  print('胜方系统奖励：${MatchEconomy.winSystemCoins} 币 · '
      '${MatchEconomy.winPoints} 积分 · ${MatchEconomy.winScore} 段位分');
  print('每日签到阶梯：${MatchEconomy.dailyCoinLadder.join(' / ')} 币');
  print('第 7 天额外解锁：${MatchEconomy.dailyUnlockCoins} 币 / '
      '${MatchEconomy.dailyUnlockPoints} 积分');
  print('');

  print('-' * 64);
  print('按天推进（每行是当天结束时的钱包）');
  print('-' * 64);
  print('  天数     游戏币     积分   段位分  头衔      连胜');
  for (var d = 1; d <= 30; d++) {
    final s = simulate(days: d);
    final pp = s.profile;
    final day = d % 7 == 0 ? ' ★' : '';
    print('  ${d.toString().padLeft(3)}  '
        '${pp.wallet.coins.toString().padLeft(9)}  '
        '${pp.wallet.points.toString().padLeft(7)}  '
        '${pp.score.toString().padLeft(7)}  '
        '${pp.currentTitle.name.padRight(8)}'
        '${pp.winStreak.toString().padLeft(3)}$day');
  }

  print('');
  print('-' * 64);
  print('30 天后');
  print('-' * 64);
  print('  游戏币余额：${p.wallet.coins}');
  print('  积分余额  ：${p.wallet.points}');
  print('  段位分    ：${p.score}（${p.currentTitle.name}）');
  print('  累计对局  ：${sim.games} 局，胜 ${sim.wins} 局'
      '（胜率 ${(sim.wins / sim.games * 100).toStringAsFixed(1)}%）');
  print('  累计净增  ：${p.wallet.coins - sim.start} 币'
      '（合每天 ${((p.wallet.coins - sim.start) / 30).toStringAsFixed(1)} 币）');
  print('');

  print('-' * 64);
  print('按这个收入，商城里能买到什么');
  print('-' * 64);
  var total = 0;
  for (final item in ShopCatalog.all) {
    total += item.priceCoins;
    print('  ${item.name.padRight(8)} '
        '币 ${item.priceCoins.toString().padLeft(5)}'
        '${item.pricePoints > 0 ? '  / 分 ${item.pricePoints.toString().padLeft(3)}' : '          '}'
        '  ${item.rarity.label}');
  }
  print('  商城币价合计：$total');
  print('');
  print('  30 天后直接买得起：${affordable(p).isEmpty ? '（还没到下一档）' : affordable(p).join('、')}');
  print('');
  print('  理论全收集：${(total / ((p.wallet.coins - sim.start) / 30)).toStringAsFixed(0)} 天');
  print('');
}
