import 'shop_item.dart';

/// 内置商城商品清单。
///
/// 价格分布：
/// - 便宜的几百币（普通服装）；
/// - 中档 1000~2500 币（稀有 / 史诗外观、常规角色）；
/// - 贵的几千币（传说角色）；
/// - **积分专属**商品（`priceCoins = 0`）：只能用积分买，比同档金币价更划算，
///   但积分只有每局结算才涨，得攒一阵子；
/// - **两种都能买**的商品（两个价格都 > 0）：玩家自选用哪种货币结算。
class ShopCatalog {
  ShopCatalog._();

  /// 全部商品（服装在前、角色在后，按稀有度从低到高）。
  static const List<ShopItem> all = <ShopItem>[
    // ---------------- 服装（8 件） ----------------
    ShopItem(
      id: 'outfit_yunwen_jinpao',
      name: '云纹锦袍',
      description: '素青底子绣云纹，棋牌堂入门行头',
      priceCoins: 300,
      pricePoints: 0,
      category: ShopCategory.outfit,
      rarity: ShopRarity.common,
      assetPath: 'assets/chars/outfit_yunwen_jinpao.png',
    ),
    ShopItem(
      id: 'outfit_liuyun_jian',
      name: '流云肩',
      description: '肩线如流云，落子时自带风度',
      priceCoins: 600,
      pricePoints: 0,
      category: ShopCategory.outfit,
      rarity: ShopRarity.common,
      assetPath: 'assets/chars/outfit_liuyun_jian.png',
    ),
    ShopItem(
      id: 'outfit_anwen_xuanjia',
      name: '暗纹玄甲',
      description: '黑甲压暗金纹，护住要害',
      priceCoins: 1200,
      pricePoints: 0,
      category: ShopCategory.outfit,
      rarity: ShopRarity.rare,
      assetPath: 'assets/chars/outfit_anwen_xuanjia.png',
    ),
    ShopItem(
      id: 'outfit_cuijin_xiapei',
      name: '翠金霞帔',
      description: '翡翠为底、金线勾边，两种货币都能买',
      priceCoins: 800,
      pricePoints: 60,
      category: ShopCategory.outfit,
      rarity: ShopRarity.rare,
      assetPath: 'assets/chars/outfit_cuijin_xiapei.png',
    ),
    ShopItem(
      id: 'outfit_zijin_xiaoyi',
      name: '紫绛绡金衣',
      description: '积分专属 · 轻纱透金，只认积分',
      priceCoins: 0,
      pricePoints: 100,
      category: ShopCategory.outfit,
      rarity: ShopRarity.epic,
      assetPath: 'assets/chars/outfit_zijin_xiaoyi.png',
    ),
    ShopItem(
      id: 'outfit_baiyun_dieyi',
      name: '白云叠影氅',
      description: '叠影如白云翻涌，气度沉静',
      priceCoins: 2000,
      pricePoints: 0,
      category: ShopCategory.outfit,
      rarity: ShopRarity.epic,
      assetPath: 'assets/chars/outfit_baiyun_dieyi.png',
    ),
    ShopItem(
      id: 'outfit_xingchen_daopao',
      name: '星辰袍',
      description: '暗夜缀星，传说级行头',
      priceCoins: 3600,
      pricePoints: 0,
      category: ShopCategory.outfit,
      rarity: ShopRarity.legendary,
      assetPath: 'assets/chars/outfit_xingchen_daopao.png',
    ),
    ShopItem(
      id: 'outfit_longwen_jinyi',
      name: '龙纹金缕衣',
      description: '积分专属 · 金缕织龙，典藏之宝',
      priceCoins: 0,
      pricePoints: 200,
      category: ShopCategory.outfit,
      rarity: ShopRarity.legendary,
      assetPath: 'assets/chars/outfit_longwen_jinyi.png',
    ),

    // ---------------- 角色（4 位） ----------------
    ShopItem(
      id: 'char_moyi_ke',
      name: '墨衣客',
      description: '一身墨衣，稳重持牌',
      priceCoins: 800,
      pricePoints: 0,
      category: ShopCategory.character,
      rarity: ShopRarity.common,
      assetPath: 'assets/chars/char_moyi_ke.png',
    ),
    ShopItem(
      id: 'char_qingshan_shusheng',
      name: '青衫书生',
      description: '青衫折扇，谈笑之间定胜负',
      priceCoins: 1500,
      pricePoints: 80,
      category: ShopCategory.character,
      rarity: ShopRarity.rare,
      assetPath: 'assets/chars/char_qingshan_shusheng.png',
    ),
    ShopItem(
      id: 'char_hongyi_xianv',
      name: '红衣侠女',
      description: '积分专属 · 红衣如火，剑出无回',
      priceCoins: 0,
      pricePoints: 150,
      category: ShopCategory.character,
      rarity: ShopRarity.epic,
      assetPath: 'assets/chars/char_hongyi_xianv.png',
    ),
    ShopItem(
      id: 'char_baima_jianke',
      name: '白发剑客',
      description: '白发执剑，一剑破万法',
      priceCoins: 5000,
      pricePoints: 0,
      category: ShopCategory.character,
      rarity: ShopRarity.legendary,
      assetPath: 'assets/chars/char_baima_jianke.png',
    ),
  ];

  /// 按分类筛选；传 null 表示「全部」。
  static List<ShopItem> byCategory(ShopCategory? category) {
    if (category == null) return all;
    return all.where((item) => item.category == category).toList();
  }

  /// 按 id 查商品；找不到返回 null。
  static ShopItem? byId(String id) {
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }
}
