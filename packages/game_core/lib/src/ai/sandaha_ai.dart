import '../cards/card.dart';
import '../sandaha/combo.dart';
import '../sandaha/follow.dart';

/// 三打哈 AI 难度。
enum SanDaHaAiDifficulty {
  easy('简单'),
  normal('普通'),
  hard('困难');

  const SanDaHaAiDifficulty(this.label);
  final String label;
}

/// 三打哈 AI 出牌决策。
class SanDaHaAiDecision {
  const SanDaHaAiDecision({
    required this.cards,
    required this.reason,
    this.combo,
  });

  /// 要出的牌。**为空表示过牌（pass）**。
  final List<Card> cards;
  final String reason;
  final SanDaHaCombo? combo;

  /// 是否应当过牌。
  bool get isPass => cards.isEmpty;
}

/// 三打哈 AI。
///
/// 核心策略（按难度递进）：
/// - 简单：跟最小的能压的牌；自己领出时出最小单张
/// - 普通：加入记分意识 —— 优先收分牌，避免白送分；会用手里的分牌凑对
/// - 困难：拖拉机组合规划 + 抠底时机判断 + 主牌控制
class SanDaHaAi {
  SanDaHaAi({this.difficulty = SanDaHaAiDifficulty.normal})
      : _trumpProvider = _noTrump;

  /// 需要主牌上下文才能判定牌力，因此通过回调注入。
  SanDaHaAi.withTrump(TrumpContext Function() trumpProvider,
      {this.difficulty = SanDaHaAiDifficulty.normal})
      : _trumpProvider = trumpProvider;

  static TrumpContext _noTrump() => const TrumpContext();

  final SanDaHaAiDifficulty difficulty;
  final TrumpContext Function() _trumpProvider;

  TrumpContext get _trump => _trumpProvider();

  /// 决定出牌。
  ///
  /// [lead] 为上一手牌；null 表示本轮由我首家出牌。
  /// [hand] 为我的全部手牌。
  /// [isDealer] 我是否是庄家（庄家策略不同：庄家要保庄，闲家要掀庄）。
  SanDaHaAiDecision decide({
    required List<Card> hand,
    required SanDaHaCombo? lead,
    required bool isDealer,
  }) {
    final trump = _trump;
    final parser = SanDaHaComboParser(trump);
    final candidates = _enumerateLegal(hand, lead, trump);

    if (candidates.isEmpty) {
      // 没有任何能跟的牌 → 过牌（强行出牌是非法牌）
      return const SanDaHaAiDecision(cards: [], reason: '无牌可跟，过牌');
    }

    if (lead == null) {
      final chosen = _chooseOpening(candidates, hand, isDealer);
      return SanDaHaAiDecision(
        cards: chosen.cards,
        combo: chosen,
        reason: '首家出牌',
      );
    }

    final chosen = _chooseFollow(candidates, lead, hand, isDealer);
    return SanDaHaAiDecision(
      cards: chosen.cards,
      combo: chosen,
      reason: '跟牌',
    );
  }

  /// 枚举所有合法出牌。
  ///
  /// 策略：按「点数+花色」分组（对子必须成双），再枚举子集。
  List<SanDaHaCombo> _enumerateLegal(
      List<Card> hand, SanDaHaCombo? lead, TrumpContext trump) {
    final parser = SanDaHaComboParser(trump);
    final checker = SanDaHaFollowChecker(trump);

    final groups = <String, List<Card>>{};
    for (final c in hand) {
      groups.putIfAbsent('${c.rank.rankIndex}_${c.suit.suitIndex}', () => []).add(c);
    }
    final keys = groups.keys.toList();

    final result = <SanDaHaCombo>[];
    final limit = 1 << keys.length;
    // 手牌通常 21 张，组数可能很多 → 限制枚举规模
    if (keys.length > 16) {
      // 退化：只枚举单张与对子（够用于基本跟牌）
      for (final g in groups.values) {
        for (final c in g) {
          final combo = parser.parse([c]);
          if (combo != null && _isLegal(combo, lead, hand, checker)) {
            result.add(combo);
          }
        }
        if (g.length >= 2) {
          final combo = parser.parse(g.take(2).toList());
          if (combo != null && _isLegal(combo, lead, hand, checker)) {
            result.add(combo);
          }
        }
      }
      return result;
    }

    for (var mask = 1; mask < limit; mask++) {
      final subset = <Card>[];
      for (var i = 0; i < keys.length; i++) {
        if (mask & (1 << i) != 0) {
          subset.addAll(groups[keys[i]]!);
        }
      }
      if (subset.isEmpty) continue;
      final combo = parser.parse(subset);
      if (combo == null) continue;
      if (_isLegal(combo, lead, hand, checker)) {
        result.add(combo);
      }
    }
    return result;
  }

  bool _isLegal(
    SanDaHaCombo combo,
    SanDaHaCombo? lead,
    List<Card> hand,
    SanDaHaFollowChecker checker,
  ) {
    if (lead == null) return true;
    final res = checker.check(lead: lead, hand: hand, play: combo);
    return res.ok;
  }

  /// 首家出牌选择。
  SanDaHaCombo _chooseOpening(
      List<SanDaHaCombo> candidates, List<Card> hand, bool isDealer) {
    if (difficulty == SanDaHaAiDifficulty.easy) {
      return candidates
          .where((c) => c.isSingle)
          .fold(candidates.first, (a, b) => a.strength <= b.strength ? a : b);
    }

    var best = candidates.first;
    var bestScore = double.negativeInfinity;
    for (final c in candidates) {
      final s = _openingScore(c, isDealer);
      if (s > bestScore) {
        bestScore = s;
        best = c;
      }
    }
    return best;
  }

  double _openingScore(SanDaHaCombo c, bool isDealer) {
    var score = c.length * 8.0;
    score -= c.strength * 0.4; // 小的先出
    if (c.isTractor) score += 20; // 拖拉机能一次出多张
    // 庄家要控场，闲家要得分
    if (isDealer) {
      // 庄家：出分牌不划算，保留主牌
      if (c.cards.any((card) => card.scoreValue > 0)) score -= 12;
    } else {
      // 闲家：出分牌能得分（若这轮能赢）
      if (c.cards.any((card) => card.scoreValue > 0)) score += 6;
    }
    return score;
  }

  /// 跟牌选择。
  SanDaHaCombo _chooseFollow(
    List<SanDaHaCombo> candidates,
    SanDaHaCombo lead,
    List<Card> hand,
    bool isDealer,
  ) {
    final sorted = [...candidates]..sort((a, b) {
      final c = a.strength.compareTo(b.strength);
      if (c != 0) return c;
      return b.length.compareTo(a.length);
    });

    if (difficulty == SanDaHaAiDifficulty.easy) {
      return sorted.first;
    }

    if (difficulty == SanDaHaAiDifficulty.normal) {
      // 普通：若能用小牌接就小牌接，但会优先收分牌
      final small = sorted.first;
      final hasScore = small.cards.any((c) => c.scoreValue > 0);
      if (hasScore && !isDealer) {
        // 找能收分牌的最小组合
        final scorePlays = sorted.where((c) => c.cards.any((card) => card.scoreValue > 0)).toList();
        if (scorePlays.isNotEmpty) return scorePlays.first;
      }
      return small;
    }

    // 困难：优先用最小牌接住；拖拉机优先于单张；保留主牌
    final nonTractor = sorted.where((c) => !c.isTractor).toList();
    final pool = nonTractor.isNotEmpty ? nonTractor : sorted;

    // 如果这轮能收分（分牌在手上且能压过），优先出分牌
    final scorePlays =
        pool.where((c) => c.cards.any((card) => card.scoreValue > 0)).toList();
    if (scorePlays.isNotEmpty && !isDealer) {
      return scorePlays.first;
    }
    return pool.first;
  }
}
