import '../cards/card.dart';
import '../doudizhu/combo.dart';

/// AI 难度等级。
enum AiDifficulty {
  easy('简单'),
  normal('普通'),
  hard('困难');

  const AiDifficulty(this.label);
  final String label;
}

/// AI 的一个出牌决策。
class AiDecision {
  const AiDecision({
    required this.cards,
    required this.reason,
    this.combo,
  });

  /// 要出的牌。**为空表示过牌（pass）**。
  final List<Card> cards;
  final String reason;
  final Combo? combo;

  /// 是否应当过牌。
  ///
  /// 当 AI 手里**没有任何能压过上家的牌**时必须过牌 ——
  /// 此时若强行出牌就是非法牌，会被引擎拒绝。
  bool get isPass => cards.isEmpty;
}

/// 斗地主 AI。
///
/// 设计原则：**AI 只在合法牌型中挑选**，绝不构造非法牌。
/// 做法是从手牌中枚举所有合法出牌候选，再按启发式打分。
class DouDiZhuAi {
  DouDiZhuAi({this.difficulty = AiDifficulty.normal});

  final AiDifficulty difficulty;
  final DouDiZhuComboParser _parser = const DouDiZhuComboParser();

  /// 决定出牌。
  ///
  /// [lead] 为上一手牌；null 表示本轮由我首家出牌。
  /// [hand] 为我的全部手牌。
  AiDecision decide({
    required List<Card> hand,
    required Combo? lead,
    required int cardsLeftInPlay,
  }) {
    final candidates = _enumerateLegal(hand, lead);
    if (candidates.isEmpty) {
      // 手里没有任何能压过上家的牌 → 必须过牌。
      // （强行出最小牌是非法牌，会被引擎拒绝）
      return const AiDecision(cards: [], reason: '无牌可压，过牌');
    }

    if (lead == null) {
      // 首家出牌：出最小的组合，保留大牌
      final best = _chooseOpening(candidates, hand);
      return AiDecision(
        cards: best.cards,
        combo: best,
        reason: '首家出牌：出最小可用牌型',
      );
    }

    final best = _chooseResponse(candidates, lead, hand, cardsLeftInPlay);
    return AiDecision(
      cards: best.cards,
      combo: best,
      reason: '跟牌：最小可压制组合',
    );
  }

  /// 枚举所有合法出牌。
  ///
  /// 采用**子集枚举**（手牌 ≤ 20 张时 2^20 太大，所以用分组枚举 + 限制）：
  /// 按点数分组，每组取 1..4 张，枚举所有组合再判定牌型。
  List<Combo> _enumerateLegal(List<Card> hand, Combo? lead) {
    final byRank = <int, List<Card>>{};
    for (final c in hand) {
      byRank.putIfAbsent(c.rank.rankIndex, () => []).add(c);
    }
    final rankKeys = byRank.keys.toList()..sort();

    // 枚举：每个点数取 0..min(4, 该点数张数) 张
    final choices = <List<Card>>[];
    void rec(int idx, List<Card> acc) {
      if (idx == rankKeys.length) {
        if (acc.isNotEmpty) choices.add(List.of(acc));
        return;
      }
      final bucket = byRank[rankKeys[idx]]!;
      final maxTake = bucket.length > 4 ? 4 : bucket.length;
      for (var take = 0; take <= maxTake; take++) {
        rec(idx + 1, [...acc, ...bucket.take(take)]);
      }
    }

    rec(0, []);

    final result = <Combo>[];
    for (final subset in choices) {
      if (subset.length > 20) continue;
      final combo = _parser.parse(subset);
      if (combo == null) continue;
      if (lead == null) {
        result.add(combo);
      } else if (_parser.canBeat(combo, lead)) {
        result.add(combo);
      }
    }
    return result;
  }

  /// 首家出牌选择。
  ///
  /// 策略：优先出「能把手牌拆得更整齐」的最小牌型。
  /// 简单难度直接出最小单牌；普通/困难倾向于出长顺子或长连对来减少手数。
  Combo _chooseOpening(List<Combo> candidates, List<Card> hand) {
    if (difficulty == AiDifficulty.easy) {
      return candidates
          .where((c) => c.type == ComboType.single)
          .fold(candidates.first, (a, b) => a.mainRank <= b.mainRank ? a : b);
    }

    // 评分：长组合优先、主点数小优先
    Combo best = candidates.first;
    var bestScore = double.negativeInfinity;
    for (final c in candidates) {
      final score = _openingScore(c);
      if (score > bestScore) {
        bestScore = score;
        best = c;
      }
    }
    return best;
  }

  double _openingScore(Combo c) {
    // 长度权重 + 拆牌影响
    var score = c.length * 10.0;
    // 保留大牌：小点数优先（大牌留到最后）
    score -= c.mainRank * 1.5;
    // 火箭和炸弹不要开头用
    if (c.isRocket) score -= 1000;
    if (c.isBomb) score -= 400;
    // 顺子/连对/飞机能一次出多张，优先
    if (c.type == ComboType.straight ||
        c.type == ComboType.pairStraight ||
        c.type == ComboType.airplane ||
        c.type == ComboType.airplaneOne ||
        c.type == ComboType.airplaneTwo) {
      score += 25;
    }
    // 三带一/三带二会拆散对子，轻微惩罚
    if (c.type == ComboType.tripleOne || c.type == ComboType.tripleTwo) {
      score -= 8;
    }
    return score;
  }

  /// 跟牌选择。
  Combo _chooseResponse(
      List<Combo> candidates, Combo lead, List<Card> hand, int cardsLeft) {
    if (difficulty == AiDifficulty.easy) {
      // 简单：能小则小
      final sorted = [...candidates]..sort((a, b) {
        final c = a.mainRank.compareTo(b.mainRank);
        if (c != 0) return c;
        return b.length.compareTo(a.length);
      });
      return sorted.first;
    }

    // 普通/困难：分「必须应」和「不该应」两种情况
    final sorted = [...candidates]..sort((a, b) {
      final c = a.mainRank.compareTo(b.mainRank);
      if (c != 0) return c;
      return b.length.compareTo(a.length);
    });

    if (difficulty == AiDifficulty.normal) {
      // 快要走完时，优先出能一次走完的大组合
      final canFinish = sorted.where((c) => c.length == cardsLeft);
      if (canFinish.isNotEmpty) return canFinish.first;
      return sorted.first;
    }

    // 困难：保留大牌，控制节奏
    // 原则：能用小牌接就不动大牌；炸弹只在对手快走完或自己快走完时用
    final nonBomb = sorted.where((c) => !c.isBomb && !c.isRocket).toList();
    final pool = nonBomb.isNotEmpty ? nonBomb : sorted;

    // 如果对手牌很少（威胁大），尝试直接打大牌
    if (cardsLeft <= 2) {
      final big = pool.where((c) => c.length == cardsLeft).toList();
      if (big.isNotEmpty) return big.first;
    }

    // 否则选最小的能压的牌
    return pool.first;
  }
}
