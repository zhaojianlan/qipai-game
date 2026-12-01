/// 扑克牌基础模型。
///
/// 两款游戏（斗地主 / 三打哈）共用底层表示，点数与花色的**语义解释**由各自引擎负责。
/// 斗地主只用一副牌（copy 恒为 0）；三打哈用两副牌（copy ∈ {0,1}）。
library;

import 'dart:math';

/// 花色：0 黑桃 1 红桃 2 梅花 3 方块
enum Suit {
  spade(0, '♠', '黑桃'),
  heart(1, '♥', '红桃'),
  club(2, '♣', '梅花'),
  diamond(3, '♦', '方块');

  const Suit(this.suitIndex, this.symbol, this.chineseName);

  /// 花色序号（0..3）。
  ///
  /// 不能命名为 `index` —— Dart 的 enum 自带 `index` 成员，重名会编译失败。
  final int suitIndex;
  final String symbol;
  final String chineseName;

  static Suit fromIndex(int i) => Suit.values[i % 4];
}

/// 牌点数。
///
/// 采用**升序连续**编码，便于顺子/连对/拖拉机做区间判断：
/// 3=0, 4=1, 5=2, 6=3, 7=4, 8=5, 9=6, 10=7, J=8, Q=9, K=10, A=11, 2=12,
/// 小王=13, 大王=14。
enum Rank {
  r3(0, '3'),
  r4(1, '4'),
  r5(2, '5'),
  r6(3, '6'),
  r7(4, '7'),
  r8(5, '8'),
  r9(6, '9'),
  r10(7, '10'),
  rJ(8, 'J'),
  rQ(9, 'Q'),
  rK(10, 'K'),
  rA(11, 'A'),
  r2(12, '2'),
  jokerSmall(13, '小王'),
  jokerBig(14, '大王');

  const Rank(this.rankIndex, this.label);

  /// 点数序号（0..14）。
  ///
  /// 不能命名为 `index` —— Dart 的 enum 自带 `index` 成员，重名会编译失败。
  final int rankIndex;
  final String label;

  static Rank fromIndex(int i) => Rank.values[i];

  /// 该点数是否为王牌（大小王）
  bool get isJoker => rankIndex >= jokerSmall.rankIndex;

  /// 斗地主顺子的点数区间（3..2，不含王）
  bool get inStraightRange => rankIndex <= r2.rankIndex;
}

/// 一张具体的牌。
///
/// 三打哈需要区分「两副牌中的第几副」，因为同点数同花色的两张牌强度完全相同，
/// 但在跟牌时需要消耗具体的那一张。
class Card implements Comparable<Card> {
  const Card(this.rank, this.suit, {this.copy = 0});

  final Rank rank;
  final Suit suit;

  /// 第几副牌。斗地主恒为 0；三打哈 ∈ {0,1}。
  final int copy;

  /// 唯一标识，用于在 UI 与手牌中区分同点数的不同副本。
  int get id => rank.rankIndex * 100 + suit.suitIndex * 10 + copy;

  /// 斗地主/三打哈通用：不考虑花色时的点数序（王最大）。
  int get rankOrder => rank.rankIndex;

  /// 三打哈用：常主判定（王、2、7 为常主，与花色无关）。
  bool get isTrumpBase =>
      rank == Rank.jokerBig ||
      rank == Rank.jokerSmall ||
      rank == Rank.r2 ||
      rank == Rank.r7;

  /// 三打哈用：分牌（5、10、K）计分牌。
  int get scoreValue {
    switch (rank) {
      case Rank.r5:
        return 5;
      case Rank.r10:
        return 10;
      case Rank.rK:
        return 10;
      default:
        return 0;
    }
  }

  /// 人类可读描述，例如「红桃 A」「大王」。
  String get display {
    if (rank.isJoker) return rank.label;
    return '${suit.chineseName} ${rank.label}';
  }

  /// 简短标签，例如「♥A」「小王」。
  String get shortLabel {
    if (rank.isJoker) return rank.label;
    return '${suit.symbol}${rank.label}';
  }

  Card copyWith({int? copy}) =>
      Card(rank, suit, copy: copy ?? this.copy);

  @override
  int compareTo(Card other) {
    final c = rank.rankIndex.compareTo(other.rank.rankIndex);
    if (c != 0) return c;
    final s = suit.suitIndex.compareTo(other.suit.suitIndex);
    if (s != 0) return s;
    return copy.compareTo(other.copy);
  }

  @override
  bool operator ==(Object other) =>
      other is Card &&
      other.rank == rank &&
      other.suit == suit &&
      other.copy == copy;

  @override
  int get hashCode => Object.hash(rank, suit, copy);

  @override
  String toString() => '$display#${copy + 1}';
}

/// 一副牌组。斗地主 54 张；三打哈 92 张（两副去掉 3、4）。
class Deck {
  Deck._();

  /// 斗地主用牌：一副 54 张（含大小王）。
  static List<Card> douDiZhu() {
    final cards = <Card>[];
    // 3..2 共 13 个点数
    for (var r = Rank.r3.rankIndex; r <= Rank.r2.rankIndex; r++) {
      for (final s in Suit.values) {
        cards.add(Card(Rank.fromIndex(r), s));
      }
    }
    cards.add(const Card(Rank.jokerSmall, Suit.spade));
    cards.add(const Card(Rank.jokerBig, Suit.spade));
    return cards;
  }

  /// 三打哈用牌：两副牌去掉 3、4，共 92 张。
  static List<Card> sanDaHa() {
    final cards = <Card>[];
    for (var copy = 0; copy < 2; copy++) {
      // 5..2 共 11 个点数（去掉 3、4）
      for (var r = Rank.r5.rankIndex; r <= Rank.r2.rankIndex; r++) {
        for (final s in Suit.values) {
          cards.add(Card(Rank.fromIndex(r), s, copy: copy));
        }
      }
      cards.add(Card(Rank.jokerSmall, Suit.spade, copy: copy));
      cards.add(Card(Rank.jokerBig, Suit.spade, copy: copy));
    }
    return cards;
  }

  /// 洗牌（Fisher-Yates）。
  ///
  /// 传入固定 seed 的 [random] 可得到可重现的牌序，便于测试定位问题。
  static List<Card> shuffled(List<Card> cards, {Random? random}) {
    final rng = random ?? Random();
    final out = List<Card>.of(cards);
    for (var i = out.length - 1; i > 0; i--) {
      final j = rng.nextInt(i + 1);
      final tmp = out[i];
      out[i] = out[j];
      out[j] = tmp;
    }
    return out;
  }
}
