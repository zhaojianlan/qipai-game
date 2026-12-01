import 'economy.dart';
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

  /// 累计获得的游戏币（只统计**对局净流入**：系统奖励 + 从败方收来的局注 + 连胜奖励）。
  ///
  /// **不含**系统池返还（那是你自己的钱回来）和每日发放（那是签到给的），
  /// 所以「每日按累计收益的 2% 发放」只随「玩得多」增长。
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
/// 保留这个类是为了兼容旧调用方；新的结算请用 [MatchEconomy]，
/// 它多出了「局注」和「跨玩家转移」。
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
    this.systemPool = 0,
    this.winStreak = 0,
    this.dailyStreak = 0,
    this.lastDailyClaimDate,
  })  : wallet = wallet ?? Wallet(),
        ownedItemIds = ownedItemIds ?? <String>{},
        equippedOutfitIds = equippedOutfitIds ?? <String>{},
        stats = stats ?? PlayerStats();

  /// 新建一个默认档案（本地玩家）。
  ///
  /// 带一份**新手礼包**（[starterCoins] 币 + [starterPoints] 积分），
  /// 这样首次进商城也有钱买第一件衣服，而不是空空如也。
  ///
  /// 系统池预置 [MatchEconomy.starterPool] 币 —— 新玩家第一局赢了就能
  /// 「翻本」，不会因为系统池是空的而感觉赢了没奖励。
  factory PlayerProfile.defaults({String userId = 'local'}) => PlayerProfile(
        userId: userId,
        displayName: '本地玩家',
        wallet: Wallet(coins: starterCoins, points: starterPoints),
        systemPool: MatchEconomy.starterPool,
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

  /// **系统池**：装的是玩家在**人机局**里输掉的局注。
  ///
  /// 玩家赢人机局时，可以从池里拿回**最多一份局注**（翻本机制）。
  /// 联网真人对局不走这个池 —— 败方的局注直接转给赢家。
  ///
  /// 池子里的钱**永远只是玩家自己的钱在内部循环**，
  /// 不会额外创造币，所以人机局和联网局的通胀速率保持一致。
  int systemPool;

  /// 当前**连续胜场**数；输了归零。用来算连胜奖励。
  int winStreak;

  /// **连续签到天数**；中断一天就归零。可以超过 7（7 天一轮循环）。
  int dailyStreak;

  /// 上一次领取每日奖励的日期（`yyyy-MM-dd`）；null 表示还没领过。
  String? lastDailyClaimDate;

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
  ///
  /// 旧接口，保留兼容；新代码请用 [applyAiMatch] / [applyLanMatch]。
  void applyStandardMatchResult(bool won) {
    final reward = MatchReward.of(won);
    applyMatchResult(
      won: won,
      coins: reward.coins,
      points: reward.points,
      scoreDelta: reward.score,
    );
  }

  // ------------------------------------------------------------------
  // 新经济规则：局注 + 跨玩家转移 + 系统池
  // ------------------------------------------------------------------

  /// 结算一局**人机对战**并返回明细。
  ///
  /// - 赢 → 系统奖励 70 币，并从系统池拿回最多一份局注；
  /// - 输 → 付出最多一份局注（进系统池），换少量积分与段位分。
  MatchSettlement applyAiMatch({
    required bool won,
    required int playerCount,
  }) {
    final settlement = MatchEconomy.settleAi(
      won: won,
      selfBalance: wallet.coins,
      systemPool: systemPool,
      playerCount: playerCount,
      currentStreak: winStreak,
    );
    _applySettlement(settlement);
    return settlement;
  }

  /// 结算一局**局域网真人对战**并返回明细。
  ///
  /// [collectedStake] 是房主端算好的「从所有真人败者收来的局注合计」——
  /// 客户端自己不知道别人余额，只能由房主下发。
  MatchSettlement applyLanMatch({
    required bool won,
    required int collectedStake,
    required int playerCount,
  }) {
    final settlement = MatchEconomy.settleLan(
      won: won,
      selfBalance: wallet.coins,
      collectedStake: collectedStake,
      playerCount: playerCount,
      currentStreak: winStreak,
    );
    _applySettlement(settlement);
    return settlement;
  }

  /// 把一份结算明细落到档案上。
  void _applySettlement(MatchSettlement settlement) {
    // 系统池：人机局输了进池，赢了取回。
    if (settlement.mode == MatchMode.ai) {
      systemPool += settlement.stakePaid;
      systemPool -= settlement.poolRefund;
      if (systemPool < 0) systemPool = 0;
    }

    wallet.addCoins(settlement.coinDelta);
    wallet.addPoints(settlement.points);

    stats.gamesPlayed += 1;
    if (settlement.won) stats.gamesWon += 1;

    // 累计收益只记**对局净流入**（不含系统池返还 —— 那是自己的钱回来，
    // 也不含每日发放 —— 那是签到给的），这样「每日按累计收益的 2% 发放」
    // 才真正反映「玩得多」。
    final inflow = settlement.systemCoins +
        settlement.stakeCollected +
        settlement.streakBonus;
    if (inflow > 0) stats.totalCoinsEarned += inflow;
    if (settlement.points > 0) stats.totalPointsEarned += settlement.points;

    winStreak = settlement.won ? settlement.newStreak : 0;

    final nextScore = score + settlement.scoreDelta;
    score = nextScore < 0 ? 0 : nextScore;
    currentTitleId = currentTitle.id;
  }

  // ------------------------------------------------------------------
  // 每日签到
  // ------------------------------------------------------------------

  /// 把日期规整成 `yyyy-MM-dd`（本地时区）。
  static String dateKey(DateTime date) {
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '${date.year}-$m-$d';
  }

  /// 今天是连续签到的第几天（1~7，7 天一循环）。
  int get dailyDayIndex => (dailyStreak % MatchEconomy.dailyCycleDays) + 1;

  /// 今天是否还没领过每日奖励。
  bool get canClaimDaily =>
      lastDailyClaimDate != dateKey(DateTime.now());

  /// 今日可领的奖励预览（不领取）。
  ///
  /// [now] 缺省用当前时间；测试里可以传固定时间。
  DailyLoginReward previewDailyReward({DateTime? now}) {
    final today = now ?? DateTime.now();
    final key = dateKey(today);
    if (lastDailyClaimDate == key) {
      // 今天已经领过了：给出「已领」状态（阶梯按当前进度显示，不发钱）。
      final dayIndex = dailyDayIndex;
      return DailyLoginReward(
        dayIndex: dayIndex,
        baseCoins: MatchEconomy.dailyCoinLadder[dayIndex - 1],
        bonusCoins: 0,
        ratioCoins: 0,
        points: MatchEconomy.dailyPointLadder[dayIndex - 1],
        bonusPoints: 0,
        streakBefore: dailyStreak,
      );
    }

    // 断签检测：上一次不是昨天 → 连续天数归零。
    var streak = dailyStreak;
    if (lastDailyClaimDate != null) {
      final yesterday = dateKey(today.subtract(const Duration(days: 1)));
      if (lastDailyClaimDate != yesterday) streak = 0;
    }

    final dayIndex = (streak % MatchEconomy.dailyCycleDays) + 1;
    final isUnlockDay = dayIndex == MatchEconomy.dailyCycleDays;
    final multiplier = MatchEconomy.multiplierFor(currentTitle.id);

    return DailyLoginReward(
      dayIndex: dayIndex,
      baseCoins: MatchEconomy.dailyCoinLadder[dayIndex - 1],
      bonusCoins: isUnlockDay ? MatchEconomy.dailyUnlockCoins : 0,
      ratioCoins: MatchEconomy.dailyRatioCoins(
        totalCoinsEarned: stats.totalCoinsEarned,
        titleMultiplier: multiplier,
      ),
      points: MatchEconomy.dailyPointLadder[dayIndex - 1],
      bonusPoints: isUnlockDay ? MatchEconomy.dailyUnlockPoints : 0,
      streakBefore: streak,
    );
  }

  /// 领取今日每日奖励。
  ///
  /// - 今天已经领过 → 返回 **null**（不重复发）。
  /// - 第 7 天 → 额外解锁**前 6 天阶梯之和**的游戏币与积分。
  DailyLoginReward? claimDailyReward({DateTime? now}) {
    final today = now ?? DateTime.now();
    final key = dateKey(today);
    if (lastDailyClaimDate == key) return null;

    final reward = previewDailyReward(now: today);
    wallet.addCoins(reward.totalCoins);
    wallet.addPoints(reward.totalPoints);
    dailyStreak = reward.streakBefore + 1;
    lastDailyClaimDate = key;
    return reward;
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
        'systemPool': systemPool,
        'winStreak': winStreak,
        'dailyStreak': dailyStreak,
        'lastDailyClaimDate': lastDailyClaimDate,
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
        systemPool: (json['systemPool'] as num?)?.toInt() ?? 0,
        winStreak: (json['winStreak'] as num?)?.toInt() ?? 0,
        dailyStreak: (json['dailyStreak'] as num?)?.toInt() ?? 0,
        lastDailyClaimDate: json['lastDailyClaimDate'] as String?,
      );

  static Set<String> _stringSet(Object? raw) {
    if (raw is! List) return <String>{};
    return raw.map((e) => e.toString()).toSet();
  }
}
