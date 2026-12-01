/// 商城商品分类。
enum ShopCategory {
  /// 服装：可以叠加穿戴多件。
  outfit('outfit', '服装'),

  /// 角色：同一时间只能使用一个。
  character('character', '角色');

  const ShopCategory(this.key, this.label);

  /// 持久化用的稳定 key（不要用 enum 的 index）。
  final String key;

  /// 中文名（UI 直接用）。
  final String label;

  static ShopCategory fromKey(String key) => ShopCategory.values.firstWhere(
        (c) => c.key == key,
        orElse: () => ShopCategory.outfit,
      );
}

/// 商品稀有度。
enum ShopRarity {
  common('common', '普通', 0xFF9AA7A0),
  rare('rare', '稀有', 0xFF4FA8FF),
  epic('epic', '史诗', 0xFFA45CFF),
  legendary('legendary', '传说', 0xFFFFD76E);

  const ShopRarity(this.key, this.label, this.colorValue);

  /// 持久化用的稳定 key。
  final String key;

  /// 中文名（UI 直接用）。
  final String label;

  /// 稀有度描边色（ARGB）。
  ///
  /// 纯 Dart 包不能依赖 Flutter，所以这里只存 int，UI 侧再转成 `Color`。
  final int colorValue;

  static ShopRarity fromKey(String key) => ShopRarity.values.firstWhere(
        (r) => r.key == key,
        orElse: () => ShopRarity.common,
      );
}

/// 商城条目。
class ShopItem {
  const ShopItem({
    required this.id,
    required this.name,
    required this.description,
    required this.priceCoins,
    required this.pricePoints,
    required this.category,
    required this.rarity,
    this.assetPath = '',
  });

  /// 唯一 id（已购集合 / 装备槽都用它做键）。
  final String id;

  /// 名称，例如「云纹锦袍」。
  final String name;

  /// 一行简介。
  final String description;

  /// 游戏币价格；0 表示**不支持**用币购买。
  final int priceCoins;

  /// 积分价格；0 表示**不支持**用积分购买。
  final int pricePoints;

  /// 分类（服装 / 角色）。
  final ShopCategory category;

  /// 稀有度。
  final ShopRarity rarity;

  /// 美术资源路径（指向客户端 assets 下）。
  ///
  /// **没有素材时留空字符串**，由 UI 画一个程序化圆形头像占位
  /// （底色 + 名称首字 + 稀有度描边色）。
  final String assetPath;

  /// 是否有可用美术资源。
  bool get hasAsset => assetPath.isNotEmpty;

  /// 是否能用游戏币购买。
  bool get canBuyWithCoins => priceCoins > 0;

  /// 是否能用积分购买。
  bool get canBuyWithPoints => pricePoints > 0;

  /// 是否是角色（而非服装）。
  bool get isCharacter => category == ShopCategory.character;

  /// 是否是服装。
  bool get isOutfit => category == ShopCategory.outfit;

  /// 是否免费（两种货币都不需要）。
  bool get isFree => priceCoins <= 0 && pricePoints <= 0;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'description': description,
        'priceCoins': priceCoins,
        'pricePoints': pricePoints,
        'category': category.key,
        'rarity': rarity.key,
        'assetPath': assetPath,
      };

  factory ShopItem.fromJson(Map<String, dynamic> json) => ShopItem(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        description: json['description'] as String? ?? '',
        priceCoins: (json['priceCoins'] as num?)?.toInt() ?? 0,
        pricePoints: (json['pricePoints'] as num?)?.toInt() ?? 0,
        category: ShopCategory.fromKey(json['category'] as String? ?? 'outfit'),
        rarity: ShopRarity.fromKey(json['rarity'] as String? ?? 'common'),
        assetPath: json['assetPath'] as String? ?? '',
      );

  @override
  bool operator ==(Object other) =>
      other is ShopItem && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'ShopItem($id / $name)';
}
