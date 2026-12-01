import 'package:player_profile/player_profile.dart';
import 'package:test/test.dart';

void main() {
  group('对局结算', () {
    test('胜利：加币加分、累计战绩', () {
      final profile = PlayerProfile(
        userId: 'u1',
        displayName: '测试员',
      );

      profile.applyMatchResult(
        won: true,
        coins: MatchReward.winCoins,
        points: MatchReward.winPoints,
        scoreDelta: MatchReward.winScore,
      );

      expect(profile.wallet.coins, 50);
      expect(profile.wallet.points, 30);
      expect(profile.score, 20);
      expect(profile.stats.gamesPlayed, 1);
      expect(profile.stats.gamesWon, 1);
      expect(profile.stats.totalCoinsEarned, 50);
      expect(profile.stats.totalPointsEarned, 30);
    });

    test('失败：给的钱更少，但也有安慰奖', () {
      final profile = PlayerProfile(
        userId: 'u1',
        displayName: '测试员',
      );

      profile.applyMatchResult(
        won: false,
        coins: MatchReward.loseCoins,
        points: MatchReward.losePoints,
        scoreDelta: MatchReward.loseScore,
      );

      expect(profile.wallet.coins, 20);
      expect(profile.wallet.points, 10);
      expect(profile.score, 5);
      expect(profile.stats.gamesPlayed, 1);
      expect(profile.stats.gamesWon, 0);
      expect(profile.stats.totalCoinsEarned, 20);
      expect(profile.stats.totalPointsEarned, 10);
    });

    test('多局累计正确', () {
      final profile = PlayerProfile(
        userId: 'u1',
        displayName: '测试员',
      );

      profile.applyStandardMatchResult(true);
      profile.applyStandardMatchResult(true);
      profile.applyStandardMatchResult(false);

      expect(profile.wallet.coins, 50 + 50 + 20);
      expect(profile.wallet.points, 30 + 30 + 10);
      expect(profile.score, 20 + 20 + 5);
      expect(profile.stats.gamesPlayed, 3);
      expect(profile.stats.gamesWon, 2);
      expect(profile.stats.totalCoinsEarned, 120);
      expect(profile.stats.totalPointsEarned, 70);
      expect(profile.stats.winRate, closeTo(2 / 3, 0.0001));
    });

    test('段位分不会变成负数', () {
      final profile = PlayerProfile(
        userId: 'u1',
        displayName: '测试员',
        score: 3,
      );
      profile.applyMatchResult(
        won: false,
        coins: 0,
        points: 0,
        scoreDelta: -100,
      );
      expect(profile.score, 0);
    });

    test('结算后钱包余额永不为负', () {
      final profile = PlayerProfile(
        userId: 'u1',
        displayName: '测试员',
        wallet: Wallet(coins: 5, points: 5),
      );
      profile.applyMatchResult(won: false, coins: -100, points: -100);
      expect(profile.wallet.coins, 0);
      expect(profile.wallet.points, 0);
      expect(profile.stats.totalCoinsEarned, 0, reason: '负收益不计入累计收益');
      expect(profile.stats.totalPointsEarned, 0);
    });
  });

  group('默认档案', () {
    test('带新手礼包，可以直接进商城买第一件衣服', () {
      final profile = PlayerProfile.defaults();
      expect(profile.userId, 'local');
      expect(profile.wallet.coins, PlayerProfile.starterCoins);
      expect(profile.wallet.points, PlayerProfile.starterPoints);
      expect(profile.score, 0);
      expect(profile.currentTitle.id, 'bronze');
      expect(profile.ownedItemIds, isEmpty);
    });
  });
}
