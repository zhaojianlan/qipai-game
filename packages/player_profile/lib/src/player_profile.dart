import 'shop_item.dart';
import 'title_tier.dart';
import 'wallet.dart';

/// 战绩统计。
class PlayerStats {
  PlayerStats({
    this.gamesPlayed = 0,
    this.gamesWon = 0,
    this.totalCoinsEarned = 0,
    this.totalPointsEarned = 0,
  });

  /// 累计对局数。
  int gamesPlayed;

  /// 累计胜场。
  int gamesWon;

  /// 累计获得的游戏币（只统计正收益）。
  int totalCoinsEarned;

  /// 累计获得的积分（只统计正收益）。
  int totalPointsEarned;

  /// 胜率（0~1）；没打过牌为 0。
  double get winRate => gamesPlayed == 0 ? 0 : gamesWon / gamesPlayed;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'gamesPlayed': gamesPlayed,
        'gamesWon': gamesWon,
        'totalCoinsEarned': totalCoinsEarned,
        'totalPointsEarned': totalPointsEarned,
      };

  factory PlayerStats.fromJson(Map<String, dynamic> json) => PlayerStats(
        gamesPlayed: (json['gamesPlayed'] as num?)?.toInt() ?? 0,
        gamesWon: (json['gamesWon'] as num?)?.toInt() ?? 0,
        totalCoinsEarned: (json['totalCoinsEarned'] as num?)?.toInt() ?? 0,
        totalPointsEarned: (json['totalPointsEarned'] as num?)?.toInt() ?? 0,
      );
}

/// 一局结算的**标准奖励规则**。
///
/// 积分与金币按胜负发放（玩一局就有产出，输了也有安慰奖）：
///
/// | 结果 | 游戏币 | 积分 | 段位分 |
/// |------|--------|------|--------|
/// | 胜   | +50    | +30  | +20    |
/// | 负   | +20    | +10  | +5     |
///
/// 段位分（score）用来驱动头衔阶梯，见 [TitleLadder]。
class MatchReward {
  MatchReward._();

  /// 胜利获得的游戏币。
  static const int winCoins = 50;

  /// 失败获得的游戏币。
  static const int loseCoins = 20;

  /// 胜利获得的积分。
  static const int winPoints = 30;

  /// 失败获得的积分。
  static const int losePoints = 10;

  /// 胜利获得的段位分。
  static const int winScore = 20;

  /// 失败获得的段位分。
  static const int loseScore = 5;

  /// 按胜负取奖励值。
  static ({int coins, int points, int score}) of(bool won) => won
      ? (coins: winCoins, points: winPoints, score: winScore)
      : (coins: loseCoins, points: losePoints, score: loseScore);
}

/// 玩家档案。
///
/// 一份档案 = **钱包** + **段位分** + **已购商品** + **当前装备** + **战绩**。
class PlayerProfile {
  PlayerProfile({
    required this.userId,
    required this.displayName,
    this.score = 0,
    Wallet? wallet,
    Set<String>? ownedItemIds,
    this.equippedCharacterId,
    Set<String>? equippedOutfitIds,
    this.currentTitleId,
    PlayerStats? stats,
  })  : wallet = wallet ?? Wallet(),
        ownedItemIds = ownedItemIds ?? <String>{},
        equippedOutfitIds = equippedOutfitIds ?? <String>{},
        stats = stats ?? PlayerStats();

  /// 新建一个默认档案（本地玩家）。
  ///
  /// 带一份**新手礼包**（[starterCoins] 币 + [starterPoints] 积分），
  /// 这样首次进商城也有钱买第一件衣服，而不是空空如也。
  factory PlayerProfile.defaults({String userId = 'local'}) => PlayerProfile(
        userId: userId,
        displayName: '本地玩家',
        wallet: Wallet(coins: starterCoins, points: starterPoints),
      );

  /// 新手礼包金币。
  static const int starterCoins = 500;

  /// 新手礼包积分。
  static const int starterPoints = 50;

  /// 用户 id。
  String userId;

  /// 昵称。
  String displayName;

  /// 段位分（驱动头衔）。不会为负。
  int score;

  /// 钱包（游戏币 / 积分）。
  Wallet wallet;

  /// 已购商品 id 集合。
  Set<String> ownedItemIds;

  /// 当前使用的角色 id；null 表示用默认形象。
  String? equippedCharacterId;

  /// 当前穿戴的服装 id 集合（可多件）。
  Set<String> equippedOutfitIds;

  /// 展示用头衔 id。
  ///
  /// [currentTitle] **始终按分数计算**，不看这个字段；
  /// 这里保留它是为了持久化「玩家自选展示的头衔」，并在结算后自动跟随分数更新。
  String? currentTitleId;

  /// 战绩统计。
  PlayerStats stats;

  /// 是否已拥有某个商品。
  bool owns(String itemId) => ownedItemIds.contains(itemId);

  /// 购买商品。
  ///
  /// - 钱不够 → 返回 **false**，并且**不扣任何钱**。
  /// - 已拥有 → **不重复扣款**，直接返回 true（调用方可以接着去装备）。
  /// - 免费商品（币价与积分价都为 0）→ 直接入账。
  ///
  /// 支付顺序：优先游戏币，币不够时整体改用积分（见 [Wallet.spendEither]）。
  bool purchase(ShopItem item) {
    if (owns(item.id)) return true;
    if (item.isFree) {
      ownedItemIds.add(item.id);
      return true;
    }
    final paid = wallet.spendEither(
      coinsPrice: item.priceCoins,
      pointsPrice: item.pricePoints,
    );
    if (!paid) return false;
    ownedItemIds.add(item.id);
    return true;
  }

  /// 装备商品。
  ///
  /// - **必须已拥有**，否则返回 false。
  /// - **角色**：同一时间只能装备一个，换角色时旧角色**自动卸下**。
  /// - **服装**：可以叠加多件（同时穿好几件）。
  bool equip(ShopItem item) {
    if (!owns(item.id)) return false;
    if (item.category == ShopCategory.character) {
      equippedCharacterId = item.id;
    } else {
      equippedOutfitIds.add(item.id);
    }
    return true;
  }

  /// 脱下某件服装。返回是否真的脱下了（本来就没穿则返回 false）。
  bool unequipOutfit(String itemId) => equippedOutfitIds.remove(itemId);

  /// 卸下当前角色（回到默认形象）。返回是否真的卸下了。
  bool unequipCharacter() {
    if (equippedCharacterId == null) return false;
    equippedCharacterId = null;
    return true;
  }

  /// 是否正穿着某个角色。
  bool isEquippedCharacter(String itemId) => equippedCharacterId == itemId;

  /// 是否正穿着某件服装。
  bool isEquippedOutfit(String itemId) => equippedOutfitIds.contains(itemId);

  /// 当前段位。
  ///
  /// **始终按 [score] 计算**：分数不够就是低档，不看 [currentTitleId]。
  TitleTier get currentTitle => TitleLadder.forScore(score);

  /// 下一个尚未达成的档位；已满级返回 null。
  TitleTier? get nextTitle => TitleLadder.nextForScore(score);

  /// 距离下一档还差多少分；已满级返回 0。
  int get scoreToNextTitle {
    final next = nextTitle;
    if (next == null) return 0;
    return next.minScore - score;
  }

  /// 一局结束后的结算。
  ///
  /// - 加金币 / 加积分（[coins]、[points]）。
  /// - 段位分增加 [scoreDelta]（不会低于 0）。
  /// - 累计战绩（局数、胜场、累计收益）。
  /// - 头衔自动跟随分数更新。
  void applyMatchResult({
    required bool won,
    required int coins,
    required int points,
    int scoreDelta = 0,
  }) {
    wallet.addCoins(coins);
    wallet.addPoints(points);
    stats.gamesPlayed += 1;
    if (won) stats.gamesWon += 1;
    if (coins > 0) stats.totalCoinsEarned += coins;
    if (points > 0) stats.totalPointsEarned += points;
    final nextScore = score + scoreDelta;
    score = nextScore < 0 ? 0 : nextScore;
    currentTitleId = currentTitle.id;
  }

  /// 按**标准奖励规则**结算一局（胜 +50 币 / +30 分 / +20 段位分，负 +20 币 / +10 分 / +5 段位分）。
  void applyStandardMatchResult(bool won) {
    final reward = MatchReward.of(won);
    applyMatchResult(
      won: won,
      coins: reward.coins,
      points: reward.points,
      scoreDelta: reward.score,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'userId': userId,
        'displayName': displayName,
        'score': score,
        'wallet': wallet.toJson(),
        'ownedItemIds': ownedItemIds.toList(),
        'equippedCharacterId': equippedCharacterId,
        'equippedOutfitIds': equippedOutfitIds.toList(),
        'currentTitleId': currentTitleId,
        'stats': stats.toJson(),
      };

  factory PlayerProfile.fromJson(Map<String, dynamic> json) => PlayerProfile(
        userId: json['userId'] as String? ?? 'local',
        displayName: json['displayName'] as String? ?? '本地玩家',
        score: (json['score'] as num?)?.toInt() ?? 0,
        wallet: Wallet.fromJson(
          (json['wallet'] as Map<String, dynamic>?) ?? const <String, dynamic>{},
        ),
        ownedItemIds: _stringSet(json['ownedItemIds']),
        equippedCharacterId: json['equippedCharacterId'] as String?,
        equippedOutfitIds: _stringSet(json['equippedOutfitIds']),
        currentTitleId: json['currentTitleId'] as String?,
        stats: PlayerStats.fromJson(
          (json['stats'] as Map<String, dynamic>?) ?? const <String, dynamic>{},
        ),
      );

  static Set<String> _stringSet(Object? raw) {
    if (raw is! List) return <String>{};
    return raw.map((e) => e.toString()).toSet();
  }
}
