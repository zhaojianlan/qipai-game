import 'package:player_profile/player_profile.dart';
import 'package:test/test.dart';

void main() {
  group('局注', () {
    test('3 人局 30 币 / 4 人局 40 币', () {
      expect(MatchEconomy.stakeFor(3), 30);
      expect(MatchEconomy.stakeFor(4), 40);
      expect(MatchEconomy.stakeFor(2), 30, reason: '少于 3 人按斗地主算');
      expect(MatchEconomy.stakeFor(5), 40, reason: '多于 4 人按三打哈算');
    });
  });

  group('人机局结算', () {
    test('赢：系统奖励 45 + 从系统池取回一份局注', () {
      final p = PlayerProfile.defaults();
      // 初始池 60 >= 局注 30 → 全额返还
      final s = p.applyAiMatch(won: true, playerCount: 3);
      expect(s.won, isTrue);
      expect(s.systemCoins, 35);
      expect(s.poolRefund, 30);
      expect(s.stakePaid, 0);
      expect(s.coinDelta, 65);
      expect(p.wallet.coins, 500 + 65);
    });

    test('赢：系统池不够时只取回池里有的', () {
      final p = PlayerProfile.defaults()..systemPool = 12;
      final s = p.applyAiMatch(won: true, playerCount: 3);
      expect(s.poolRefund, 12);
      expect(s.coinDelta, 35 + 12);
      expect(p.systemPool, 0);
    });

    test('输：付出局注进系统池，换少量积分与段位分', () {
      final p = PlayerProfile.defaults();
      final before = p.wallet.coins;
      final s = p.applyAiMatch(won: false, playerCount: 3);
      expect(s.stakePaid, 30);
      expect(s.points, 2);
      expect(s.scoreDelta, 3);
      expect(s.coinDelta, -30);
      expect(p.wallet.coins, before - 30);
      expect(p.systemPool, 60 + 30, reason: '输掉的局注进池，可以翻本');
    });

    test('输：余额不足只扣到 0，不欠账', () {
      final p = PlayerProfile.defaults();
      p.wallet.coins = 5;
      final s = p.applyAiMatch(won: false, playerCount: 3);
      expect(s.stakePaid, 5);
      expect(p.wallet.coins, 0);
      expect(p.systemPool, 65);
    });

    test('输：余额为 0 也不欠账', () {
      final p = PlayerProfile.defaults();
      p.wallet.coins = 0;
      final s = p.applyAiMatch(won: false, playerCount: 3);
      expect(s.stakePaid, 0);
      expect(p.wallet.coins, 0);
    });

    test('三打哈局注是 40', () {
      final p = PlayerProfile.defaults();
      final s = p.applyAiMatch(won: false, playerCount: 4);
      expect(s.stakePaid, 40);
    });
  });

  group('联网真人局结算', () {
    test('赢：系统奖励 + 收走败方实付的局注', () {
      final p = PlayerProfile.defaults();
      final s = p.applyLanMatch(
        won: true,
        collectedStake: 60,
        playerCount: 3,
      );
      expect(s.stakeCollected, 60);
      expect(s.coinDelta, 35 + 60);
      expect(p.wallet.coins, 500 + 95);
    });

    test('输：付出自己的局注', () {
      final p = PlayerProfile.defaults();
      final s = p.applyLanMatch(
        won: false,
        collectedStake: 0,
        playerCount: 3,
      );
      expect(s.stakePaid, 30);
      expect(s.coinDelta, -30);
      expect(p.systemPool, 60, reason: '联网局不走系统池');
    });

    test('联网局失败不进系统池（币直接转给赢家）', () {
      final p = PlayerProfile.defaults();
      p.applyLanMatch(won: false, collectedStake: 0, playerCount: 3);
      expect(p.systemPool, MatchEconomy.starterPool);
    });
  });

  group('连胜奖励', () {
    test('3 连胜 +30，5 连胜 +70，断连归零', () {
      expect(MatchEconomy.streakBonusFor(0), 0);
      expect(MatchEconomy.streakBonusFor(2), 0);
      expect(MatchEconomy.streakBonusFor(3), 25);
      expect(MatchEconomy.streakBonusFor(4), 25);
      expect(MatchEconomy.streakBonusFor(5), 60);
      expect(MatchEconomy.streakBonusFor(9), 60);
    });

    test('连续胜利时连胜数累加，失败清零', () {
      final p = PlayerProfile.defaults();
      p.applyAiMatch(won: true, playerCount: 3);
      expect(p.winStreak, 1);
      p.applyAiMatch(won: true, playerCount: 3);
      expect(p.winStreak, 2);
      p.applyAiMatch(won: true, playerCount: 3);
      expect(p.winStreak, 3);
      p.applyAiMatch(won: false, playerCount: 3);
      expect(p.winStreak, 0);
    });

    test('第 3 连胜那一局多拿 30 币', () {
      final p = PlayerProfile.defaults();
      final s1 = p.applyAiMatch(won: true, playerCount: 3);
      final s2 = p.applyAiMatch(won: true, playerCount: 3);
      final s3 = p.applyAiMatch(won: true, playerCount: 3);
      expect(s1.streakBonus, 0);
      expect(s2.streakBonus, 0);
      expect(s3.streakBonus, 25);
    });
  });

  group('每日签到', () {
    test('第 1 天发阶梯基础币与积分', () {
      final p = PlayerProfile.defaults();
      final r = p.claimDailyReward(now: DateTime(2026, 12, 2, 10));
      expect(r, isNotNull);
      expect(r!.dayIndex, 1);
      expect(r.baseCoins, 10);
      expect(r.bonusCoins, 0);
      expect(r.points, 2);
      expect(r.totalCoins, 10);
      expect(p.wallet.coins, 500 + 10);
      expect(p.wallet.points, 50 + 2);
    });

    test('连续 7 天：第 7 天额外解锁前 6 天阶梯之和', () {
      final p = PlayerProfile.defaults();
      final base = DateTime(2026, 12, 2, 10);
      for (var i = 0; i < 6; i++) {
        final r = p.claimDailyReward(now: base.add(Duration(days: i)));
        expect(r!.dayIndex, i + 1);
        expect(r.bonusCoins, 0);
      }
      final day7 = p.claimDailyReward(now: base.add(const Duration(days: 6)));
      expect(day7!.dayIndex, 7);
      expect(day7.baseCoins, 50);
      expect(day7.bonusCoins, MatchEconomy.dailyUnlockCoins);
      expect(day7.bonusCoins, 112, reason: '10+12+15+20+25+30 = 112');
      expect(day7.bonusPoints, MatchEconomy.dailyUnlockPoints);
      expect(day7.bonusPoints, 19, reason: '2+2+3+3+4+5 = 19');
    });

    test('7 天一个循环，第 8 天回到第 1 天', () {
      final p = PlayerProfile.defaults();
      final base = DateTime(2026, 12, 2, 10);
      for (var i = 0; i < 7; i++) {
        p.claimDailyReward(now: base.add(Duration(days: i)));
      }
      final day8 = p.claimDailyReward(now: base.add(const Duration(days: 7)));
      expect(day8!.dayIndex, 1);
      expect(day8.bonusCoins, 0);
    });

    test('断签：隔天没领就回到第 1 天', () {
      final p = PlayerProfile.defaults();
      final base = DateTime(2026, 12, 2, 10);
      p.claimDailyReward(now: base);
      p.claimDailyReward(now: base.add(const Duration(days: 1)));
      expect(p.dailyStreak, 2);
      // 跳过第 3 天，第 4 天来领 → 断签归零
      final r = p.claimDailyReward(now: base.add(const Duration(days: 3)));
      expect(r!.dayIndex, 1);
      expect(p.dailyStreak, 1);
    });

    test('同一天重复领取返回 null，不重复发钱', () {
      final p = PlayerProfile.defaults();
      final now = DateTime(2026, 12, 2, 10);
      expect(p.claimDailyReward(now: now), isNotNull);
      final coinsAfterFirst = p.wallet.coins;
      expect(p.claimDailyReward(now: now), isNull);
      expect(p.wallet.coins, coinsAfterFirst);
    });

    test('比例加成 = min(累计收益 × 2%, 150) × 头衔系数', () {
      expect(MatchEconomy.dailyRatioCoins(
        totalCoinsEarned: 0,
        titleMultiplier: 1.0,
      ), 0);
      expect(MatchEconomy.dailyRatioCoins(
        totalCoinsEarned: 1000,
        titleMultiplier: 1.0,
      ), 15);
      expect(MatchEconomy.dailyRatioCoins(
        totalCoinsEarned: 100000,
        titleMultiplier: 1.0,
      ), 100, reason: '封顶 100');
      expect(MatchEconomy.dailyRatioCoins(
        totalCoinsEarned: 1000,
        titleMultiplier: 2.5,
      ), 37, reason: '传说王者 ×2.5');
    });

    test('头衔系数表覆盖全部 8 个档位', () {
      for (final tier in TitleLadder.all) {
        expect(MatchEconomy.titleMultipliers.containsKey(tier.id), isTrue,
            reason: '缺 ${tier.id} 的系数');
      }
      expect(MatchEconomy.multiplierFor('bronze'), 1.0);
      expect(MatchEconomy.multiplierFor('legend'), 2.5);
      expect(MatchEconomy.multiplierFor('unknown'), 1.0);
    });

    test('段位越高，每日比例加成越多', () {
      final p = PlayerProfile.defaults();
      p.stats.totalCoinsEarned = 5000;
      p.score = 0;
      final bronze = p.previewDailyReward(now: DateTime(2026, 12, 2)).ratioCoins;
      p.score = 12000;
      final legend = p.previewDailyReward(now: DateTime(2026, 12, 2)).ratioCoins;
      expect(legend, greaterThan(bronze));
    });
  });

  group('持久化', () {
    test('新字段 JSON 往返不丢', () {
      final p = PlayerProfile.defaults();
      p.applyAiMatch(won: false, playerCount: 3);
      p.applyAiMatch(won: true, playerCount: 3);
      p.claimDailyReward(now: DateTime(2026, 12, 2, 10));

      final restored = PlayerProfile.fromJson(p.toJson());
      expect(restored.systemPool, p.systemPool);
      expect(restored.winStreak, p.winStreak);
      expect(restored.dailyStreak, p.dailyStreak);
      expect(restored.lastDailyClaimDate, p.lastDailyClaimDate);
      expect(restored.wallet.coins, p.wallet.coins);
      expect(restored.wallet.points, p.wallet.points);
    });

    test('旧存档（没有新字段）也能读出来', () {
      final restored = PlayerProfile.fromJson(<String, dynamic>{
        'userId': 'local',
        'displayName': '老玩家',
        'wallet': <String, dynamic>{'coins': 123, 'points': 7},
      });
      expect(restored.wallet.coins, 123);
      expect(restored.systemPool, 0);
      expect(restored.winStreak, 0);
      expect(restored.dailyStreak, 0);
      expect(restored.lastDailyClaimDate, isNull);
    });
  });

  group('数值平衡', () {
    test('人机局：总币变化 = 系统奖励 + 系统池净减少（局注严格零和）', () {
      final p = PlayerProfile.defaults();
      final startCoins = p.wallet.coins;
      final startPool = p.systemPool;
      var wins = 0;
      for (var i = 0; i < 100; i++) {
        final won = i.isEven; // 50% 胜率
        if (won) wins++;
        p.applyAiMatch(won: won, playerCount: 3);
      }
      final grew = p.wallet.coins - startCoins;
      final expected = wins * MatchEconomy.winSystemCoins + (startPool - p.systemPool);
      expect(grew, expected,
          reason: '局注必须严格零和，净增只能是系统奖励 + 系统池里取走的那部分');
    });

    test('联网局：玩家之间零和，系统只出系统奖励', () {
      // 三个玩家各 500 币，轮流赢。赢家收走两个败者的局注。
      final a = PlayerProfile.defaults();
      final b = PlayerProfile.defaults();
      final c = PlayerProfile.defaults();
      final startTotal = a.wallet.coins + b.wallet.coins + c.wallet.coins;

      // 第 1 局 a 赢：b、c 各付 30，a 收 60
      a.applyLanMatch(won: true, collectedStake: 60, playerCount: 3);
      b.applyLanMatch(won: false, collectedStake: 0, playerCount: 3);
      c.applyLanMatch(won: false, collectedStake: 0, playerCount: 3);
      // 第 2 局 b 赢：a、c 各付 30，b 收 60
      a.applyLanMatch(won: false, collectedStake: 0, playerCount: 3);
      b.applyLanMatch(won: true, collectedStake: 60, playerCount: 3);
      c.applyLanMatch(won: false, collectedStake: 0, playerCount: 3);

      final endTotal = a.wallet.coins + b.wallet.coins + c.wallet.coins;
      // 2 局、每局 1 个胜者 = 2 个胜者，各拿系统奖励 45；局注在三人之间零和
      expect(endTotal - startTotal, 2 * MatchEconomy.winSystemCoins);
    });

    test('联网局：单个赢家可以从对手手里拿到钱（体感收益高于人机局）', () {
      final a = PlayerProfile.defaults();
      final start = a.wallet.coins;
      a.applyLanMatch(won: true, collectedStake: 60, playerCount: 3);
      // 45 系统奖励 + 60 收走两个败者的局注
      expect(a.wallet.coins - start, 95);
    });

    test('余额永远不会变成负数（连输 50 局）', () {
      final p = PlayerProfile.defaults();
      for (var i = 0; i < 50; i++) {
        p.applyAiMatch(won: false, playerCount: 3);
        expect(p.wallet.coins, greaterThanOrEqualTo(0));
      }
      expect(p.wallet.coins, 0);
    });

    test('休闲玩家一周能买到一件稀有外观，但买不齐传说级', () {
      // 每天 5 局人机、50% 胜率，加上每天签到 —— 一周后的币数。
      final p = PlayerProfile.defaults();
      final start = p.wallet.coins;
      for (var day = 0; day < 7; day++) {
        for (var g = 0; g < 5; g++) {
          p.applyAiMatch(won: g.isEven, playerCount: 3);
        }
        p.claimDailyReward(now: DateTime(2026, 12, 2 + day, 10));
      }
      final weekCoins = p.wallet.coins - start;
      expect(weekCoins, greaterThanOrEqualTo(1000),
          reason: '一周至少要能买到一件稀有外观（800~1200 币）');
      expect(weekCoins, lessThan(2000),
          reason: '一周不该能买齐传说级外观（3600~5000 币）');
    });

    test('全部商城商品的币价总和是有界的（防止通胀失控）', () {
      var sum = 0;
      for (final item in ShopCatalog.all) {
        sum += item.priceCoins;
      }
      expect(sum, 15800, reason: '商城总币价，数值变了要同步更新平衡目标');
    });
  });
}
