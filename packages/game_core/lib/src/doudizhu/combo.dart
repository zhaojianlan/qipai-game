import '../cards/card.dart';

/// 斗地主牌型。
enum ComboType {
  single, // 单张
  pair, // 对子
  triple, // 三张
  tripleOne, // 三带一
  tripleTwo, // 三带二
  straight, // 顺子（5 张起）
  pairStraight, // 连对（3 对起）
  airplane, // 飞机（连续三张）
  airplaneOne, // 飞机带单翅膀
  airplaneTwo, // 飞机带对翅膀
  fourTwo, // 四带二（两单）
  fourTwoPairs, // 四带两对
  bomb, // 炸弹
  rocket, // 王炸
}

/// 牌型判定结果。
class Combo {
  const Combo({
    required this.type,
    required this.cards,
    required this.mainRank,
    required this.length,
    this.chainLength = 0,
  });

  final ComboType type;
  final List<Card> cards;

  /// 主点数：比大小看这个。单张/对子/三张看自身点数；
  /// 顺子/连对/飞机看**最小**点数；带牌型看主体点数。
  final int mainRank;

  /// 牌的总张数。
  final int length;

  /// 连续主体长度（顺子 5、飞机 3、连对 3；其他为 0）。
  final int chainLength;

  bool get isBomb => type == ComboType.bomb;

  bool get isRocket => type == ComboType.rocket;

  /// 炸弹/王炸可以压任何非炸弹非王炸的牌。
  bool get isUnbeatable => isBomb || isRocket;

  @override
  String toString() => 'Combo(${type.name}, $length张, 主点数=$mainRank)';
}

/// 斗地主牌型识别器。
///
/// 判定规则（经典规则）：
/// - 顺子：5 张及以上连续单牌，不含 2 和王
/// - 连对：3 对及以上连续对子，不含 2 和王
/// - 飞机：2 组及以上连续三张；可带翅膀（单翅膀数=主体数，牌型需互不相同）
/// - 四带二：四张 + 两张单牌（或两对）
/// - 炸弹：四张同点；王炸：大小王
class DouDiZhuComboParser {
  const DouDiZhuComboParser();

  /// 判定一组牌是什么牌型。不是合法牌型返回 null。
  Combo? parse(List<Card> cards) {
    if (cards.isEmpty) return null;
    final sorted = List<Card>.of(cards)..sort();
    final byRank = <int, List<Card>>{};
    for (final c in sorted) {
      byRank.putIfAbsent(c.rank.rankIndex, () => []).add(c);
    }
    final counts = byRank.map((k, v) => MapEntry(k, v.length));
    final n = cards.length;

    // 王炸
    if (n == 2 && byRank.containsKey(Rank.jokerSmall.index) &&
        byRank.containsKey(Rank.jokerBig.index)) {
      return Combo(
        type: ComboType.rocket,
        cards: sorted,
        mainRank: Rank.jokerBig.index,
        length: 2,
      );
    }

    // 炸弹
    if (n == 4 && counts.length == 1 && counts.values.first == 4) {
      final r = counts.keys.first;
      return Combo(
        type: ComboType.bomb,
        cards: sorted,
        mainRank: r,
        length: 4,
      );
    }

    if (counts.length == 1) {
      final r = counts.keys.first;
      final c = counts.values.first;
      if (c == 1) {
        return Combo(type: ComboType.single, cards: sorted, mainRank: r, length: 1);
      }
      if (c == 2) {
        return Combo(type: ComboType.pair, cards: sorted, mainRank: r, length: 2);
      }
      if (c == 3) {
        return Combo(type: ComboType.triple, cards: sorted, mainRank: r, length: 3);
      }
      return null; // 5 张以上同点 → 非法
    }

    // 顺子：全部为单牌且点数连续
    if (counts.values.every((c) => c == 1)) {
      final combo = _tryStraight(counts.keys.toList()..sort());
      if (combo != null) {
        return Combo(
          type: ComboType.straight,
          cards: sorted,
          mainRank: combo,
          length: n,
          chainLength: n,
        );
      }
      return null;
    }

    // 连对：全部为对子且点数连续
    if (counts.values.every((c) => c == 2)) {
      final combo = _tryPairStraight(counts.keys.toList()..sort());
      if (combo != null) {
        return Combo(
          type: ComboType.pairStraight,
          cards: sorted,
          mainRank: combo,
          length: n,
          chainLength: n ~/ 2,
        );
      }
      return null;
    }

    // 三带一 / 三带二
    if (n == 4 || n == 5) {
      final triples = counts.entries.where((e) => e.value == 3).toList();
      if (triples.length == 1) {
        final t = triples.first;
        final rest = counts.entries.where((e) => e.key != t.key).toList();
        if (n == 4 && rest.length == 1 && rest.first.value == 1) {
          return Combo(
            type: ComboType.tripleOne,
            cards: sorted,
            mainRank: t.key,
            length: 4,
          );
        }
        if (n == 5 && rest.length == 1 && rest.first.value == 2) {
          return Combo(
            type: ComboType.tripleTwo,
            cards: sorted,
            mainRank: t.key,
            length: 5,
          );
        }
      }
      return null;
    }

    // 四带二（4 + 2 单）/ 四带两对（4 + 2 对）
    if (n == 6 || n == 8) {
      final quads = counts.entries.where((e) => e.value == 4).toList();
      if (quads.length == 1) {
        final q = quads.first;
        final rest = counts.entries.where((e) => e.key != q.key).toList();
        if (n == 6) {
          // 四带两单：剩余是 2 张散牌，或 1 个对子
          final total = rest.fold<int>(0, (s, e) => s + e.value);
          if (total == 2 && rest.length <= 2) {
            return Combo(
              type: ComboType.fourTwo,
              cards: sorted,
              mainRank: q.key,
              length: 6,
            );
          }
        } else {
          // 四带两对：剩余必须是 2 个对子
          if (rest.length == 2 && rest.every((e) => e.value == 2)) {
            return Combo(
              type: ComboType.fourTwoPairs,
              cards: sorted,
              mainRank: q.key,
              length: 8,
            );
          }
        }
      }
      return null;
    }

    // 飞机 / 飞机带翅膀
    return _tryAirplane(counts, sorted, n);
  }

  /// 连续性检测：返回最小点数，若不连续返回 null。
  ///
  /// 注意：2 和王不参与顺子/连对/飞机，且 RANK 需要连续。
  int? _tryStraight(List<int> ranks) {
    if (ranks.length < 5) return null;
    for (final r in ranks) {
      if (!Rank.fromIndex(r).inStraightRange || r == Rank.r2.rankIndex) {
        return null;
      }
    }
    for (var i = 1; i < ranks.length; i++) {
      if (ranks[i] != ranks[i - 1] + 1) return null;
    }
    return ranks.first;
  }

  int? _tryPairStraight(List<int> ranks) {
    if (ranks.length < 3) return null;
    for (final r in ranks) {
      if (!Rank.fromIndex(r).inStraightRange || r == Rank.r2.rankIndex) {
        return null;
      }
    }
    for (var i = 1; i < ranks.length; i++) {
      if (ranks[i] != ranks[i - 1] + 1) return null;
    }
    return ranks.first;
  }

  /// 飞机（含带翅膀）。
  ///
  /// 规则：
  /// - 纯飞机：主体是 k 组连续三张（k>=2），总张数 = 3k
  /// - 飞机带单翅膀：3k + k 张，k 个翅膀不能与主体点数相同，且翅膀点数两两不同
  /// - 飞机带对翅膀：3k + 2k 张，k 个对子翅膀，点数不能与主体相同，翅膀点数两两不同
  Combo? _tryAirplane(
      Map<int, int> counts, List<Card> sorted, int n) {
    final triples = counts.entries.where((e) => e.value == 3).toList();
    if (triples.length < 2) return null;

    final tripleRanks = triples.map((e) => e.key).toList()..sort();
    // 主体必须连续
    for (var i = 1; i < tripleRanks.length; i++) {
      if (tripleRanks[i] != tripleRanks[i - 1] + 1) return null;
    }
    final mainRank = tripleRanks.first;
    final k = tripleRanks.length;

    // 主体点数不能是 2 或王
    if (!Rank.fromIndex(mainRank).inStraightRange ||
        mainRank == Rank.r2.rankIndex ||
        !Rank.fromIndex(tripleRanks.last).inStraightRange ||
        tripleRanks.last == Rank.r2.rankIndex) {
      return null;
    }

    final rest = counts.entries.where((e) => !tripleRanks.contains(e.key)).toList();

    // 纯飞机
    if (n == 3 * k && rest.isEmpty) {
      return Combo(
        type: ComboType.airplane,
        cards: sorted,
        mainRank: mainRank,
        length: n,
        chainLength: k,
      );
    }

    // 飞机带单翅膀：翅膀数 = k
    if (n == 4 * k && rest.isNotEmpty) {
      final wingTotal = rest.fold<int>(0, (s, e) => s + e.value);
      if (wingTotal != k) return null;
      // 翅膀点数必须两两不同
      if (rest.length != k) return null;
      return Combo(
        type: ComboType.airplaneOne,
        cards: sorted,
        mainRank: mainRank,
        length: n,
        chainLength: k,
      );
    }

    // 飞机带对翅膀：翅膀数 = k 对
    if (n == 5 * k && rest.isNotEmpty) {
      final wingTotal = rest.fold<int>(0, (s, e) => s + e.value);
      if (wingTotal != 2 * k) return null;
      if (rest.length != k) return null;
      if (!rest.every((e) => e.value == 2)) return null;
      return Combo(
        type: ComboType.airplaneTwo,
        cards: sorted,
        mainRank: mainRank,
        length: n,
        chainLength: k,
      );
    }

    return null;
  }

  /// 判断 a 能否压过 b。
  ///
  /// - 炸弹压一切非炸弹非王炸；王炸压一切
  /// - 非炸弹只能压**相同牌型、相同张数**，且主点数更大
  /// - 特殊：四带二与四带两对不互相压制（张数不同）
  bool canBeat(Combo a, Combo b) {
    if (a == null || b == null) return true;
    if (a.isRocket) return !b.isRocket;
    if (b.isRocket) return false;
    if (a.isBomb) {
      if (b.isBomb) return a.mainRank > b.mainRank;
      return true;
    }
    if (b.isBomb) return false;
    if (a.type != b.type) return false;
    if (a.length != b.length) return false;
    return a.mainRank > b.mainRank;
  }
}
