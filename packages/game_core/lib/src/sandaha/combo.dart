import '../cards/card.dart';

/// 三打哈牌型。
///
/// 与斗地主最大的差异：牌的大小**依赖主牌**（亮主花色），
/// 因此牌型强度不是一个固定数字，而是随「主牌上下文」变化。
enum SanDaHaComboType {
  single, // 单张
  pair, // 对子
  tractor, // 拖拉机（连续对子）
}

/// 三打哈主牌上下文。
///
/// ## 概念区分（三打哈最容易搞错的一点）
///
/// - **常主点数**：王、2、7 —— 这三个点数的牌**永远**是主牌
/// - **主牌**：常主点数 + **亮主花色**的牌（该花色的 A~5 都算主牌）
/// - **普通副牌**：既不是常主点数、也不是亮主花色的牌
///
/// ## 排序槽位（slot）
///
/// 牌的强弱用「槽位」表示，**槽位越小越强**：
///
/// ```
/// 大王(0) > 小王(1) > 主7(2) > 副7(3) > 主2(4) > 副2(5)
///        > 主A(6) > 主K(7) > ... > 主5(14) > 副A(15) > ... > 副5(23)
/// ```
///
/// 不亮主时：王、2、7 各自合并成一个槽位，其余点数各占一个槽位。
///
/// 这套槽位模型能**同时解释**规则里所有拖拉机例子与三个排除项：
///
/// | 组合 | 槽位 | 是否拖拉机 | 规则依据 |
/// |---|---|---|---|
/// | `6688` | 22,21 相邻 | ✅ | 标准拖拉机 |
/// | `AAKK` | 15,16 相邻 | ✅ | 标准拖拉机 |
/// | `小王主7` | 1,2 相邻 | ✅ | 「小王主7两连对」 |
/// | `副7主7` | 3,2 相邻 | ✅ | 「副7主7」是拖拉机 |
/// | `主2副7` | 4,3 相邻 | ✅ | 「主2副7」是拖拉机 |
/// | `AA副2` | 15,5 相邻 | ✅ | 「AA副2」是拖拉机 |
/// | `6677` | 22,2 **不相邻** | ❌ | 「打有主时6677不为拖拉机」 |
/// | `7788` | 3,21 **不相邻** | ❌ | 「7788均不为连对」 |
/// | `7777` | 同槽位 | ❌ | 「打无主时7777不为拖拉机」 |
class TrumpContext {
  const TrumpContext({this.trumpSuit});

  /// 亮主的花色；为 null 表示**不亮主**（四色皆副，王/2/7 仍为常主）。
  final Suit? trumpSuit;

  /// 该牌是否为**常主点数**（王、2、7）——恒为主，与花色无关。
  bool isTrumpBase(Card c) => c.isTrumpBase;

  /// 该牌是否为**普通副牌**（既非常主点数，也不是亮主花色的牌）。
  bool isSideCard(Card c) {
    if (c.isTrumpBase) return false;
    if (trumpSuit == null) return true;
    return c.suit != trumpSuit;
  }

  /// 该牌是否为**主牌**（常主点数，或亮主花色的牌）。
  bool isTrump(Card c) => !isSideCard(c);

  /// 该牌是否是**该点数的「主」**（用于主7/副7、主2/副2 的档位区分）。
  ///
  /// 仅对常主点数（2、7）有意义：
  /// - 亮主花色的 7 → 主7；其他花色的 7 → 副7
  /// - 亮主花色的 2 → 主2；其他花色的 2 → 副2
  /// - 不亮主时，7 和 2 不分主副（同槽位）
  /// - 王不分主副
  bool isMainOfRank(Card c) {
    if (trumpSuit == null) return false;
    if (c.rank != Rank.r7 && c.rank != Rank.r2) return false;
    return c.suit == trumpSuit;
  }

  /// 牌的**排序槽位**（越小越强）。
  int slotOf(Card c) {
    if (c.rank == Rank.jokerBig) return 0;
    if (c.rank == Rank.jokerSmall) return 1;

    if (trumpSuit == null) {
      // 不亮主：常主点数各占一个槽位，其余点数各占一个槽位
      switch (c.rank) {
        case Rank.r7:
          return 2;
        case Rank.r2:
          return 3;
        default:
          return 4 + _sideOrder.indexOf(c.rank);
      }
    }

    // 亮主
    if (c.rank == Rank.r7) return isMainOfRank(c) ? 2 : 3;
    if (c.rank == Rank.r2) return isMainOfRank(c) ? 4 : 5;
    if (c.suit == trumpSuit) {
      // 亮主花色的 A~5：主A(6) 主K(7) ... 主5(14)
      return 6 + _sideOrder.indexOf(c.rank);
    }
    // 其他花色的 A~5：副A(15) 副K(16) ... 副5(23)
    return 15 + _sideOrder.indexOf(c.rank);
  }

  /// 普通副牌的点数顺序：**A K Q J 10 9 8 6 5**。
  ///
  /// 注意 **7 不在其中** —— 7 恒为常主，不参与副牌序，
  /// 所以副牌序里 8 与 6 是相邻的（这正是「6688 是拖拉机」的依据）。
  static const List<Rank> _sideOrder = [
    Rank.rA,
    Rank.rK,
    Rank.rQ,
    Rank.rJ,
    Rank.r10,
    Rank.r9,
    Rank.r8,
    Rank.r6,
    Rank.r5,
  ];

  /// 牌的**强度值**（越大越强），便于直接比较。
  int strengthOf(Card c) => 1000 - slotOf(c) * 10;

  /// a 是否比 b 大。
  bool beats(Card a, Card b) => slotOf(a) < slotOf(b);

  /// 判断两张牌是否构成**拖拉机**（相邻的一对）。
  ///
  /// 判定条件：
  /// 1. 槽位相邻（差 1）
  /// 2. 花色要求：**两张都是普通副牌时必须同花色**；
  ///    若涉及常主或主牌，则按主牌序判断，允许跨花色
  ///    （如「副7主7」「AA副2」「主2副7」「小王主7」都是合法拖拉机）
  bool isAdjacentPair(Card a, Card b) {
    if (a.rank == b.rank && a.suit == b.suit) return false;
    if ((slotOf(a) - slotOf(b)).abs() != 1) return false;
    // 两个普通副牌 → 必须同花色
    if (isSideCard(a) && isSideCard(b) && a.suit != b.suit) return false;
    return true;
  }
}

/// 三打哈牌型判定结果。
class SanDaHaCombo {
  const SanDaHaCombo({
    required this.type,
    required this.cards,
    required this.strength,
    required this.length,
    this.chainLength = 0,
    this.suit,
  });

  final SanDaHaComboType type;
  final List<Card> cards;

  /// 强度值：单张=牌强度；对子=对子强度；拖拉机=**最弱一张**的强度。
  final int strength;
  final int length;

  /// 拖拉机的对数。
  final int chainLength;

  /// 拖拉机的花色（单张/对子为 null）。
  final Suit? suit;

  bool get isSingle => type == SanDaHaComboType.single;
  bool get isPair => type == SanDaHaComboType.pair;
  bool get isTractor => type == SanDaHaComboType.tractor;

  @override
  String toString() =>
      'SanDaHaCombo(${type.name}, $length张, strength=$strength)';
}

/// 三打哈牌型识别器。
class SanDaHaComboParser {
  const SanDaHaComboParser(this.trump);

  final TrumpContext trump;

  /// 判定一组牌。
  ///
  /// 规则要点：
  /// - 副牌**不能**连出（AAK、AKK、AQQ 都非法）
  /// - 单张 / 对子 / 拖拉机 三种牌型
  /// - 拖拉机：相邻的对子连续，长度 >= 2 对
  SanDaHaCombo? parse(List<Card> cards) {
    if (cards.isEmpty) return null;
    final n = cards.length;
    if (n == 1) {
      final c = cards.first;
      return SanDaHaCombo(
        type: SanDaHaComboType.single,
        cards: cards,
        strength: trump.strengthOf(c),
        length: 1,
      );
    }

    // 按「点数 + 花色」分组
    final groups = <String, List<Card>>{};
    for (final c in cards) {
      groups.putIfAbsent('${c.rank.rankIndex}_${c.suit.suitIndex}', () => []).add(c);
    }

    // 全部成对（每组 2 张）才可能是对子或拖拉机
    if (groups.values.every((g) => g.length == 2)) {
      if (n == 2) {
        final g = groups.values.first;
        return SanDaHaCombo(
          type: SanDaHaComboType.pair,
          cards: cards,
          strength: trump.strengthOf(g.first),
          length: 2,
          suit: g.first.suit,
        );
      }
      // 拖拉机
      final tractor = _tryTractor(groups.values.toList());
      if (tractor != null) return tractor;
      return null;
    }

    // 非全部成对 → 副牌连出等非法组合
    return null;
  }

  SanDaHaCombo? _tryTractor(List<List<Card>> groups) {
    if (groups.length < 2) return null;

    // 按槽位排序（越小越强）
    final sorted = List<List<Card>>.of(groups)
      ..sort((a, b) => trump
          .slotOf(a.first)
          .compareTo(trump.slotOf(b.first)));

    // 相邻性逐对校验
    for (var i = 1; i < sorted.length; i++) {
      final prev = sorted[i - 1].first;
      final cur = sorted[i].first;
      if (!trump.isAdjacentPair(prev, cur)) return null;
    }

    // 强度取**最弱**一张（槽位最大）
    final weakest = sorted.last.first;

    // 花色：全部普通副牌时取该花色；否则为 null（跨花色主牌拖拉机）
    final allSide = sorted.every((g) => trump.isSideCard(g.first));
    final suit = allSide ? sorted.first.first.suit : null;

    return SanDaHaCombo(
      type: SanDaHaComboType.tractor,
      cards: groups.expand((g) => g).toList(),
      strength: trump.strengthOf(weakest),
      length: groups.length * 2,
      chainLength: groups.length,
      suit: suit,
    );
  }
}
