import 'title_tier.dart';

/// 对局模式。
///
/// 决定「失败方的游戏币」从哪来：
/// - [ai]：人机对战。对手是 AI（没有钱包），**系统池**扮演有钱包的对手方：
///   玩家输掉的局注进池，玩家赢时从池里拿回来（上限一份局注）。
/// - [lan]：局域网真人对战。失败方的局注**直接转到赢家兜里**，零和。
enum MatchMode { ai, lan }

/// 一局对局的**结算明细**。
///
/// 每一项都对应玩家在结算面板上能看到的一行，方便 UI 直接展示，
/// 也方便单测逐项核对数值。
class MatchSettlement {
  const MatchSettlement({
    required this.won,
    required this.mode,
    required this.stakePaid,
    required this.stakeCollected,
    required this.systemCoins,
    required this.points,
    required this.scoreDelta,
    this.streakBonus = 0,
    this.newStreak = 0,
    this.poolRefund = 0,
  });

  /// 本局是否获胜。
  final bool won;

  /// 本局采用的模式。
  final MatchMode mode;

  /// 本局**实际**付出的局注。
  ///
  /// 余额不足时只会扣到 0（不欠账），所以这个值 ≤ 标准局注。
  final int stakePaid;

  /// 从失败方收来的局注合计（联网真人局才有值）。
  final int stakeCollected;

  /// 系统发放的游戏币（不含连胜奖励、不含系统池返还）。
  final int systemCoins;

  /// 获得的积分（恒为正）。
  final int points;

  /// 段位分变化（恒为正，失败也给安慰分）。
  final int scoreDelta;

  /// 连胜奖励（额外系统币，输的时候为 0）。
  final int streakBonus;

  /// 结算后的连续胜场数（用于展示连胜进度）。
  final int newStreak;

  /// 系统池返还的币（仅人机局获胜时可能 > 0）。
  final int poolRefund;

  /// 游戏币净变化。
  int get coinDelta =>
      systemCoins + stakeCollected + streakBonus + poolRefund - stakePaid;

  /// 复制一份并覆盖指定字段（用于给不可变对象补字段）。
  MatchSettlement copyWith({
    int? stakePaid,
    int? stakeCollected,
    int? systemCoins,
    int? points,
    int? scoreDelta,
    int? streakBonus,
    int? newStreak,
    int? poolRefund,
  }) =>
      MatchSettlement(
        won: won,
        mode: mode,
        stakePaid: stakePaid ?? this.stakePaid,
        stakeCollected: stakeCollected ?? this.stakeCollected,
        systemCoins: systemCoins ?? this.systemCoins,
        points: points ?? this.points,
        scoreDelta: scoreDelta ?? this.scoreDelta,
        streakBonus: streakBonus ?? this.streakBonus,
        newStreak: newStreak ?? this.newStreak,
        poolRefund: poolRefund ?? this.poolRefund,
      );

  /// 结算说明（给 UI 用的中文短句）。
  String get summary {
    final parts = <String>[];
    if (stakeCollected > 0) {
      parts.add('收走败方 $stakeCollected 币');
    }
    if (poolRefund > 0) {
      parts.add('系统池返还 $poolRefund 币');
    }
    if (systemCoins > 0) {
      parts.add('系统奖励 $systemCoins 币');
    }
    if (streakBonus > 0) {
      parts.add('$newStreak 连胜奖励 $streakBonus 币');
    }
    if (stakePaid > 0) {
      parts.add('本局投入 $stakePaid 币');
    }
    if (parts.isEmpty) return '本局无币变动';
    return parts.join(' · ');
  }

  @override
  String toString() => 'MatchSettlement(won: $won, coinDelta: $coinDelta, '
      'points: $points, score: $scoreDelta)';
}

/// 每日签到的一次领取结果。
class DailyLoginReward {
  const DailyLoginReward({
    required this.dayIndex,
    required this.baseCoins,
    required this.bonusCoins,
    required this.ratioCoins,
    required this.points,
    required this.bonusPoints,
    required this.streakBefore,
  });

  /// 这是连续登录的第几天（1~7）。
  final int dayIndex;

  /// 阶梯基础游戏币。
  final int baseCoins;

  /// 第 7 天额外解锁的币（前 6 天阶梯之和）。
  final int bonusCoins;

  /// 每日比例加成币（累计收益 × 比例 × 头衔系数）。
  final int ratioCoins;

  /// 阶梯基础积分。
  final int points;

  /// 第 7 天额外解锁的积分（前 6 天阶梯积分之和）。
  final int bonusPoints;

  /// 领取前的连续天数（领取后 = streakBefore + 1）。
  final int streakBefore;

  /// 本次合计发放的游戏币。
  int get totalCoins => baseCoins + bonusCoins + ratioCoins;

  /// 本次合计发放的积分。
  int get totalPoints => points + bonusPoints;
}

/// 对局经济规则（**全部数值集中在这里**，别处不要写死数字）。
///
/// ## 数值平衡
///
/// 目标是「一周买得到一件稀有外观、传说级是四周目标、全收集约三个月」。
///
/// 一次典型的休闲日（人机 5 局、胜率 50%）：
/// - 局注在赢家与对手之间**零和**，不创造也不销毁币；
/// - 净新增只有一处：系统对局奖励（5 × 0.5 × 35 = 87 币）；
/// - 加上每日发放（阶梯 10~50 + 第 7 天解锁 112 + 比例加成），
///   实测每天净增约 **170 币**，一周约 **1200 币**；
/// - 对照商城总币价 15,800 币 → 约 **13 周全收集**，传说角色（5000 币）
///   约 **4 周**。
///
/// 这些数字不是拍脑袋定的，是 `tool/economy_sim.dart` 跑出来的，
/// `test/economy_test.dart` 的「数值平衡」组会守住上下界。
///
/// 关键不变量：
/// - **局注零和**：系统奖励是唯一的净通胀源，避免无限滚雪球；
/// - **系统注入速率一致**（都是 35/胜局）：联网局单个玩家还能从对手手里
///   拿钱，所以体感收益比人机局高，但**全服总账**两者一样；
/// - **积分只增不减**（除商城消费），产出远慢于游戏币，保证积分商品是长期目标；
/// - **余额永不为负**：余额不足时局注扣到 0 为止，不产生负债。
class MatchEconomy {
  MatchEconomy._();

  // ------------------------------------------------------------------
  // 局注
  // ------------------------------------------------------------------

  /// 斗地主（3 人）每人每局投入的游戏币。
  static const int stakeDouDiZhu = 30;

  /// 三打哈（4 人）每人每局投入的游戏币。
  static const int stakeSanDaHa = 40;

  /// 新档案系统池的初始注（新玩家的「翻本」启动资金）。
  static const int starterPool = 60;

  /// 按玩家人数取标准局注（≥4 人按三打哈算）。
  static int stakeFor(int playerCount) =>
      playerCount >= 4 ? stakeSanDaHa : stakeDouDiZhu;

  // ------------------------------------------------------------------
  // 对局奖励
  // ------------------------------------------------------------------

  /// 胜利方拿到的**系统**游戏币（不含从败方收来的部分）。
  static const int winSystemCoins = 35;

  /// 胜利方拿到的积分。
  static const int winPoints = 6;

  /// 胜利方拿到的段位分。
  static const int winScore = 20;

  /// 失败方拿到的安慰积分（少量）。
  static const int losePoints = 2;

  /// 失败方拿到的安慰段位分。
  static const int loseScore = 3;

  // ------------------------------------------------------------------
  // 连胜奖励
  // ------------------------------------------------------------------

  /// 3 连胜额外奖励的游戏币。
  static const int streak3Coins = 25;

  /// 5 连胜额外奖励的游戏币。
  static const int streak5Coins = 60;

  /// 按当前连胜数取额外奖励（取最高档，不叠加）。
  static int streakBonusFor(int streak) {
    if (streak >= 5) return streak5Coins;
    if (streak >= 3) return streak3Coins;
    return 0;
  }

  // ------------------------------------------------------------------
  // 每日签到
  // ------------------------------------------------------------------

  /// 连续登录阶梯的**基础游戏币**（第 1~7 天）。
  ///
  /// 递增设计：让「连续登录」本身值得追，而不是躺平拿保底。
  /// 一周合计 274 币（含第 7 天解锁的 112），约等于一周总收入的 1/4 ——
  /// 签到是**锦上添花**，不该比打牌赚得多。
  static const List<int> dailyCoinLadder = <int>[10, 12, 15, 20, 25, 30, 50];

  /// 连续登录阶梯的**基础积分**（第 1~7 天）。
  static const List<int> dailyPointLadder = <int>[2, 2, 3, 3, 4, 5, 8];

  /// 连续登录的最大天数（第 7 天是「解锁」日，之后回到第 1 天重新循环）。
  static const int dailyCycleDays = 7;

  /// 每日按累计收益发放的**比例**（1.5%）。
  static const double dailyRatioPercent = 0.015;

  /// 每日比例加成的上限（基础币，封顶避免大号无限刷）。
  static const int dailyRatioCap = 100;

  /// 第 7 天额外解锁的币 = 前 6 天阶梯基础币之和。
  static int get dailyUnlockCoins {
    var sum = 0;
    for (var i = 0; i < dailyCycleDays - 1; i++) {
      sum += dailyCoinLadder[i];
    }
    return sum;
  }

  /// 第 7 天额外解锁的积分 = 前 6 天阶梯积分之和。
  static int get dailyUnlockPoints {
    var sum = 0;
    for (var i = 0; i < dailyCycleDays - 1; i++) {
      sum += dailyPointLadder[i];
    }
    return sum;
  }

  /// 头衔对每日发放的**系数**（与 [TitleLadder] 档位一一对应）。
  ///
  /// 段位越高，每日白嫖的比例加成越多 —— 让长期玩家留在游戏里。
  static const Map<String, double> titleMultipliers = <String, double>{
    'bronze': 1.0,
    'silver': 1.1,
    'gold': 1.25,
    'platinum': 1.4,
    'diamond': 1.6,
    'star': 1.8,
    'glory': 2.0,
    'legend': 2.5,
  };

  /// 取头衔系数；未知头衔按 1.0 算（不惩罚、不奖励）。
  static double multiplierFor(String titleId) =>
      titleMultipliers[titleId] ?? 1.0;

  /// 每日比例加成币。
  ///
  /// `min(floor(累计获得币 × 1.5%), 100) × 头衔系数`，再向下取整。
  static int dailyRatioCoins({
    required int totalCoinsEarned,
    required double titleMultiplier,
  }) {
    final raw = (totalCoinsEarned * dailyRatioPercent).floor();
    final capped = raw > dailyRatioCap ? dailyRatioCap : raw;
    return (capped * titleMultiplier).floor();
  }

  // ------------------------------------------------------------------
  // 结算
  // ------------------------------------------------------------------

  /// 结算一局（人机模式）。
  ///
  /// - [won]：本机玩家是否获胜。
  /// - [selfBalance]：结算前自己的游戏币余额。
  /// - [systemPool]：系统池余额（装的是玩家之前输掉的局注）。
  /// - [playerCount]：本局总人数（决定标准局注）。
  /// - [currentStreak]：结算前的连胜数。
  ///
  /// 人机局的规则：
  /// - 输 → 付出 `min(余额, 局注)`，这笔钱进系统池；
  /// - 赢 → 拿系统奖励 70，并从系统池**最多取回一份局注**（翻本）。
  static MatchSettlement settleAi({
    required bool won,
    required int selfBalance,
    required int systemPool,
    required int playerCount,
    int currentStreak = 0,
  }) {
    final stake = stakeFor(playerCount);

    if (!won) {
      final paid = selfBalance < stake ? selfBalance : stake;
      return MatchSettlement(
        won: false,
        mode: MatchMode.ai,
        stakePaid: paid < 0 ? 0 : paid,
        stakeCollected: 0,
        systemCoins: 0,
        points: losePoints,
        scoreDelta: loseScore,
        streakBonus: 0,
        newStreak: 0,
      );
    }

    final refund = systemPool < stake ? systemPool : stake;
    final nextStreak = currentStreak + 1;
    return MatchSettlement(
      won: true,
      mode: MatchMode.ai,
      stakePaid: 0,
      stakeCollected: 0,
      systemCoins: winSystemCoins,
      points: winPoints,
      scoreDelta: winScore,
      streakBonus: streakBonusFor(nextStreak),
      newStreak: nextStreak,
    ).copyWith(poolRefund: refund < 0 ? 0 : refund);
  }

  /// 结算一局（局域网真人局）。
  ///
  /// - [collectedStake]：从所有真人败者收来的局注合计（由房主端算出后下发）。
  ///   客户端自己算不了 —— 它不知道别人的余额。
  static MatchSettlement settleLan({
    required bool won,
    required int selfBalance,
    required int collectedStake,
    required int playerCount,
    int currentStreak = 0,
  }) {
    final stake = stakeFor(playerCount);

    if (!won) {
      final paid = selfBalance < stake ? selfBalance : stake;
      return MatchSettlement(
        won: false,
        mode: MatchMode.lan,
        stakePaid: paid < 0 ? 0 : paid,
        stakeCollected: 0,
        systemCoins: 0,
        points: losePoints,
        scoreDelta: loseScore,
        streakBonus: 0,
        newStreak: 0,
      );
    }

    final nextStreak = currentStreak + 1;
    return MatchSettlement(
      won: true,
      mode: MatchMode.lan,
      stakePaid: 0,
      stakeCollected: collectedStake < 0 ? 0 : collectedStake,
      systemCoins: winSystemCoins,
      points: winPoints,
      scoreDelta: winScore,
      streakBonus: streakBonusFor(nextStreak),
      newStreak: nextStreak,
    );
  }
}
