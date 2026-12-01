/// 钱包：游戏币与积分两种**互相独立**的货币。
///
/// - **游戏币（coins）**：局内产出多，用于买服装 / 角色等外观商品。
/// - **积分（points）**：按局结算产出，用于兑换稀有外观（部分商品只能用积分买）。
///
/// 两种货币**永不为负**：任何扣减路径都不会把余额压到 0 以下。
class Wallet {
  Wallet({int coins = 0, int points = 0})
      : _coins = coins < 0 ? 0 : coins,
        _points = points < 0 ? 0 : points;

  int _coins;
  int _points;

  /// 游戏币余额。
  int get coins => _coins;

  /// 直接赋值也会做下限保护（负数按 0 处理）。
  set coins(int value) => _coins = value < 0 ? 0 : value;

  /// 积分余额。
  int get points => _points;

  /// 直接赋值也会做下限保护（负数按 0 处理）。
  set points(int value) => _points = value < 0 ? 0 : value;

  /// 增减游戏币。
  ///
  /// 正数为加，负数为扣；**扣减超过余额时只扣到 0 为止**（余额不会变负）。
  void addCoins(int amount) => coins = _coins + amount;

  /// 增减积分。规则同 [addCoins]。
  void addPoints(int amount) => points = _points + amount;

  /// 游戏币是否够付 [amount]。
  ///
  /// 金额 ≤ 0 视为「不需要付款」，返回 true。
  bool canAffordCoins(int amount) => amount <= 0 || _coins >= amount;

  /// 积分是否够付 [amount]。规则同 [canAffordCoins]。
  bool canAffordPoints(int amount) => amount <= 0 || _points >= amount;

  /// 用游戏币付款。
  ///
  /// 余额不足时**返回 false 且不扣任何币**；成功后返回 true 并扣款。
  bool spendCoins(int amount) {
    if (amount < 0) return false;
    if (!canAffordCoins(amount)) return false;
    _coins -= amount;
    return true;
  }

  /// 用积分付款。规则同 [spendCoins]。
  bool spendPoints(int amount) {
    if (amount < 0) return false;
    if (!canAffordPoints(amount)) return false;
    _points -= amount;
    return true;
  }

  /// 二选一付款：优先用游戏币，游戏币不够时整体改用积分。
  ///
  /// **不做混合支付** —— 不会出现「1 币 = 1 分」这种暗中折算，
  /// 玩家永远知道自己花的是哪一种货币。
  ///
  /// - [coinsPrice]：游戏币价格（≤ 0 表示不支持用币支付）。
  /// - [pointsPrice]：积分价格（≤ 0 表示不支持用积分支付）。
  /// - [preferCoins]：是否优先用币（默认 true）。
  ///
  /// 返回是否付款成功；失败时**两种货币都不会被扣**。
  bool spendEither({
    required int coinsPrice,
    required int pointsPrice,
    bool preferCoins = true,
  }) {
    if (preferCoins) {
      if (coinsPrice > 0 && spendCoins(coinsPrice)) return true;
      if (pointsPrice > 0 && spendPoints(pointsPrice)) return true;
    } else {
      if (pointsPrice > 0 && spendPoints(pointsPrice)) return true;
      if (coinsPrice > 0 && spendCoins(coinsPrice)) return true;
    }
    return false;
  }

  Wallet copyWith({int? coins, int? points}) =>
      Wallet(coins: coins ?? _coins, points: points ?? _points);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'coins': _coins,
        'points': _points,
      };

  factory Wallet.fromJson(Map<String, dynamic> json) => Wallet(
        coins: (json['coins'] as num?)?.toInt() ?? 0,
        points: (json['points'] as num?)?.toInt() ?? 0,
      );

  @override
  bool operator ==(Object other) =>
      other is Wallet && other._coins == _coins && other._points == _points;

  @override
  int get hashCode => Object.hash(_coins, _points);

  @override
  String toString() => 'Wallet(coins: $_coins, points: $_points)';
}
