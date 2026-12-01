import 'package:player_profile/player_profile.dart';
import 'package:test/test.dart';

/// 造一个有钱的档案，方便测购买逻辑。
PlayerProfile _rich({
  int coins = 100000,
  int points = 100000,
}) =>
    PlayerProfile(
      userId: 'u1',
      displayName: '测试员',
      wallet: Wallet(coins: coins, points: points),
    );

void main() {
  group('商城购买', () {
    test('钱够则购买成功：扣款 + 入已购', () {
      final profile = _rich(coins: 1000, points: 0);
      const item = ShopItem(
        id: 'outfit_a',
        name: '测试袍',
        description: '测试用',
        priceCoins: 300,
        pricePoints: 0,
        category: ShopCategory.outfit,
        rarity: ShopRarity.common,
      );

      expect(profile.purchase(item), isTrue);
      expect(profile.wallet.coins, 700);
      expect(profile.owns('outfit_a'), isTrue);
    });

    test('钱不够：返回 false 且不扣款、不入已购', () {
      final profile = _rich(coins: 100, points: 0);
      const item = ShopItem(
        id: 'outfit_a',
        name: '测试袍',
        description: '测试用',
        priceCoins: 300,
        pricePoints: 0,
        category: ShopCategory.outfit,
        rarity: ShopRarity.common,
      );

      expect(profile.purchase(item), isFalse);
      expect(profile.wallet.coins, 100, reason: '钱不够不能扣');
      expect(profile.owns('outfit_a'), isFalse);
    });

    test('积分不足同样失败且不扣款', () {
      final profile = _rich(coins: 0, points: 10);
      const item = ShopItem(
        id: 'outfit_b',
        name: '积分袍',
        description: '测试用',
        priceCoins: 0,
        pricePoints: 100,
        category: ShopCategory.outfit,
        rarity: ShopRarity.epic,
      );

      expect(profile.purchase(item), isFalse);
      expect(profile.wallet.points, 10);
      expect(profile.owns('outfit_b'), isFalse);
    });

    test('重复购买同一物品不重复扣款', () {
      final profile = _rich(coins: 1000, points: 0);
      const item = ShopItem(
        id: 'outfit_a',
        name: '测试袍',
        description: '测试用',
        priceCoins: 300,
        pricePoints: 0,
        category: ShopCategory.outfit,
        rarity: ShopRarity.common,
      );

      expect(profile.purchase(item), isTrue);
      expect(profile.purchase(item), isTrue);
      expect(profile.wallet.coins, 700, reason: '第二次购买不能再扣钱');
      expect(profile.ownedItemIds.length, 1);
    });

    test('两种货币都能买的商品：金币够时先扣币', () {
      final profile = _rich(coins: 1000, points: 1000);
      const item = ShopItem(
        id: 'outfit_c',
        name: '双价袍',
        description: '测试用',
        priceCoins: 400,
        pricePoints: 60,
        category: ShopCategory.outfit,
        rarity: ShopRarity.rare,
      );

      expect(profile.purchase(item), isTrue);
      expect(profile.wallet.coins, 600);
      expect(profile.wallet.points, 1000);
    });

    test('两种货币都能买的商品：币不够时用积分', () {
      final profile = _rich(coins: 100, points: 1000);
      const item = ShopItem(
        id: 'outfit_c',
        name: '双价袍',
        description: '测试用',
        priceCoins: 400,
        pricePoints: 60,
        category: ShopCategory.outfit,
        rarity: ShopRarity.rare,
      );

      expect(profile.purchase(item), isTrue);
      expect(profile.wallet.coins, 100);
      expect(profile.wallet.points, 940);
    });
  });

  group('装备', () {
    const character = ShopItem(
      id: 'char_a',
      name: '角色甲',
      description: '测试用',
      priceCoins: 100,
      pricePoints: 0,
      category: ShopCategory.character,
      rarity: ShopRarity.rare,
    );
    const characterB = ShopItem(
      id: 'char_b',
      name: '角色乙',
      description: '测试用',
      priceCoins: 100,
      pricePoints: 0,
      category: ShopCategory.character,
      rarity: ShopRarity.rare,
    );
    const outfit = ShopItem(
      id: 'outfit_a',
      name: '衣服甲',
      description: '测试用',
      priceCoins: 100,
      pricePoints: 0,
      category: ShopCategory.outfit,
      rarity: ShopRarity.common,
    );
    const outfitB = ShopItem(
      id: 'outfit_b',
      name: '衣服乙',
      description: '测试用',
      priceCoins: 100,
      pricePoints: 0,
      category: ShopCategory.outfit,
      rarity: ShopRarity.common,
    );

    test('未拥有的物品不能装备', () {
      final profile = _rich();
      expect(profile.equip(outfit), isFalse);
      expect(profile.equippedOutfitIds, isEmpty);
      expect(profile.equippedCharacterId, isNull);
    });

    test('服装可以叠加多件', () {
      final profile = _rich();
      profile.purchase(outfit);
      profile.purchase(outfitB);
      expect(profile.equip(outfit), isTrue);
      expect(profile.equip(outfitB), isTrue);
      expect(profile.equippedOutfitIds.length, 2);
      expect(profile.isEquippedOutfit('outfit_a'), isTrue);
      expect(profile.isEquippedOutfit('outfit_b'), isTrue);
    });

    test('角色只能装备一个，换角色后旧的自动卸下', () {
      final profile = _rich();
      profile.purchase(character);
      profile.purchase(characterB);

      expect(profile.equip(character), isTrue);
      expect(profile.equippedCharacterId, 'char_a');

      expect(profile.equip(characterB), isTrue);
      expect(profile.equippedCharacterId, 'char_b');
      expect(profile.isEquippedCharacter('char_a'), isFalse);
    });

    test('unequipOutfit 脱下衣服', () {
      final profile = _rich();
      profile.purchase(outfit);
      profile.equip(outfit);
      expect(profile.unequipOutfit('outfit_a'), isTrue);
      expect(profile.equippedOutfitIds, isEmpty);
      expect(profile.unequipOutfit('outfit_a'), isFalse, reason: '没穿就不能脱');
    });

    test('装备不影响已购集合与余额', () {
      final profile = _rich(coins: 1000);
      profile.purchase(outfit);
      final coinsAfterBuy = profile.wallet.coins;
      profile.equip(outfit);
      expect(profile.wallet.coins, coinsAfterBuy);
      expect(profile.owns('outfit_a'), isTrue);
    });
  });

  group('内置商品清单', () {
    test('至少 8 个服装 + 4 个角色，id 唯一', () {
      final outfits = ShopCatalog.byCategory(ShopCategory.outfit);
      final characters = ShopCatalog.byCategory(ShopCategory.character);
      expect(outfits.length, greaterThanOrEqualTo(8));
      expect(characters.length, greaterThanOrEqualTo(4));

      final ids = ShopCatalog.all.map((e) => e.id).toList();
      expect(ids.toSet().length, ids.length, reason: 'id 不能重复');
    });

    test('存在只收积分、只收金币、两种都收的商品', () {
      expect(ShopCatalog.all.any((e) => e.priceCoins == 0 && e.pricePoints > 0),
          isTrue, reason: '要有积分专属商品');
      expect(ShopCatalog.all.any((e) => e.priceCoins > 0 && e.pricePoints == 0),
          isTrue, reason: '要有金币专属商品');
      expect(ShopCatalog.all.any((e) => e.priceCoins > 0 && e.pricePoints > 0),
          isTrue, reason: '要有两种货币都能买的商品');
    });

    test('价格合理：没有免费商品，也没有 0 价陷阱', () {
      for (final item in ShopCatalog.all) {
        expect(item.isFree, isFalse, reason: '${item.id} 不应该是免费商品');
        expect(item.name.isNotEmpty, isTrue);
        expect(item.description.isNotEmpty, isTrue);
      }
    });

    test('byId 能查到，查不到返回 null', () {
      expect(ShopCatalog.byId('outfit_yunwen_jinpao'), isNotNull);
      expect(ShopCatalog.byId('not_exists'), isNull);
    });
  });
}
