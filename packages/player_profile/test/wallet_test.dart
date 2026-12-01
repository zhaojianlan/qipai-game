import 'package:player_profile/player_profile.dart';
import 'package:test/test.dart';

void main() {
  group('钱包', () {
    test('初始余额为 0', () {
      final wallet = Wallet();
      expect(wallet.coins, 0);
      expect(wallet.points, 0);
    });

    test('加币 / 加分', () {
      final wallet = Wallet();
      wallet.addCoins(120);
      wallet.addPoints(30);
      expect(wallet.coins, 120);
      expect(wallet.points, 30);
    });

    test('负数是扣减，扣到 0 为止（余额永不为负）', () {
      final wallet = Wallet(coins: 50, points: 10);
      wallet.addCoins(-80);
      wallet.addPoints(-999);
      expect(wallet.coins, 0);
      expect(wallet.points, 0);
    });

    test('直接赋值负数也会被夹到 0', () {
      final wallet = Wallet(coins: 10);
      wallet.coins = -5;
      expect(wallet.coins, 0);
    });

    test('canAffordCoins / canAffordPoints', () {
      final wallet = Wallet(coins: 100, points: 10);
      expect(wallet.canAffordCoins(100), isTrue);
      expect(wallet.canAffordCoins(101), isFalse);
      expect(wallet.canAffordPoints(10), isTrue);
      expect(wallet.canAffordPoints(11), isFalse);
    });

    test('spendCoins 余额不足返回 false 且余额不变', () {
      final wallet = Wallet(coins: 50, points: 10);
      final ok = wallet.spendCoins(80);
      expect(ok, isFalse);
      expect(wallet.coins, 50, reason: '余额不足时不能扣款');
      expect(wallet.points, 10, reason: '余额不足时不能动积分');
    });

    test('spendPoints 余额不足返回 false 且余额不变', () {
      final wallet = Wallet(coins: 50, points: 5);
      final ok = wallet.spendPoints(6);
      expect(ok, isFalse);
      expect(wallet.points, 5);
    });

    test('spendCoins / spendPoints 够钱时扣款成功', () {
      final wallet = Wallet(coins: 100, points: 20);
      expect(wallet.spendCoins(40), isTrue);
      expect(wallet.spendPoints(15), isTrue);
      expect(wallet.coins, 60);
      expect(wallet.points, 5);
    });

    test('spendEither 优先扣金币', () {
      final wallet = Wallet(coins: 1000, points: 100);
      final ok = wallet.spendEither(coinsPrice: 300, pointsPrice: 60);
      expect(ok, isTrue);
      expect(wallet.coins, 700);
      expect(wallet.points, 100, reason: '金币够就不动积分');
    });

    test('spendEither 金币不够时整体改用积分', () {
      final wallet = Wallet(coins: 100, points: 200);
      final ok = wallet.spendEither(coinsPrice: 300, pointsPrice: 60);
      expect(ok, isTrue);
      expect(wallet.coins, 100, reason: '金币不够就一分不动');
      expect(wallet.points, 140);
    });

    test('spendEither 两种货币都不够时返回 false 且不扣任何钱', () {
      final wallet = Wallet(coins: 10, points: 5);
      final ok = wallet.spendEither(coinsPrice: 300, pointsPrice: 60);
      expect(ok, isFalse);
      expect(wallet.coins, 10);
      expect(wallet.points, 5);
    });

    test('spendEither 可以指定优先用积分', () {
      final wallet = Wallet(coins: 1000, points: 200);
      final ok = wallet.spendEither(
        coinsPrice: 300,
        pointsPrice: 60,
        preferCoins: false,
      );
      expect(ok, isTrue);
      expect(wallet.coins, 1000);
      expect(wallet.points, 140);
    });

    test('spendEither 只支持一种货币时按那一种结算', () {
      final onlyCoins = Wallet(coins: 1000, points: 0);
      expect(
        onlyCoins.spendEither(coinsPrice: 300, pointsPrice: 0),
        isTrue,
      );
      expect(onlyCoins.coins, 700);

      final onlyPoints = Wallet(coins: 0, points: 100);
      expect(
        onlyPoints.spendEither(coinsPrice: 0, pointsPrice: 60),
        isTrue,
      );
      expect(onlyPoints.points, 40);
    });

    test('JSON 往返', () {
      final wallet = Wallet(coins: 1234, points: 56);
      final restored = Wallet.fromJson(wallet.toJson());
      expect(restored.coins, 1234);
      expect(restored.points, 56);
      expect(restored, wallet);
    });
  });
}
