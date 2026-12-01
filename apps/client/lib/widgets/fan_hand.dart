import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/game_types.dart';
import '../theme/app_theme.dart';
import 'playing_card.dart';

/// 扇形叠放手牌。
///
/// **为什么不用横向 ListView**：17 张牌按 68px 宽平铺需要 1156px，
/// 360 逻辑宽的屏幕上只能看到 5 张，剩下的要横向滚动才能看到 ——
/// 出牌时根本记不住自己有什么牌。扇形叠压把**全部手牌一屏可见**，
/// 每张牌露出左上角的「点数 + 花色」，够用且好看（各牌类手游的标准做法）。
///
/// 几何由 [FanGeometry] 负责，并配了单元测试守着两条硬约束：
/// 1. 所有牌不能溢出屏幕；
/// 2. 每张牌的点数区域必须完整露出（不能被右邻牌切掉半个数字）。
class FanHand extends StatelessWidget {
  const FanHand({
    super.key,
    required this.cards,
    required this.selected,
    required this.onToggle,
    this.hintIds = const <int>{},
  });

  final List<PlayingCard> cards;
  final Set<int> selected;

  /// 处于"可出牌"提示状态的牌 id。
  final Set<int> hintIds;

  final void Function(PlayingCard card) onToggle;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) {
      return const SizedBox(height: 132);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final g = FanGeometry.of(cards.length, constraints.maxWidth);
        final mid = (cards.length - 1) / 2;

        return SizedBox(
          height: g.cardHeight + g.arc + 16,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < cards.length; i++)
                _buildCard(
                  index: i,
                  geometry: g,
                  mid: mid,
                  card: cards[i],
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCard({
    required int index,
    required FanGeometry geometry,
    required double mid,
    required PlayingCard card,
  }) {
    final t = mid == 0 ? 0.0 : (index - mid) / mid; // -1 .. 1
    final dy = geometry.arc * (1 - t * t); // 中间最低，两侧抬高

    return Positioned(
      left: geometry.leftOf(index),
      // 底边留出弧高：中间那张牌会被 translate 往下推 arc，
      // 不留的话它会顶到下面的操作栏上。
      bottom: geometry.arc,
      child: Transform.translate(
        offset: Offset(0, dy),
        child: Transform.rotate(
          angle: geometry.angleAt(index),
          alignment: Alignment.bottomCenter,
          child: PlayingCardWidget(
            card: card,
            width: geometry.cardWidth,
            selected: selected.contains(card.id),
            highlightColor: hintIds.contains(card.id) ? AppTheme.success : null,
            onTap: () => onToggle(card),
          ),
        ),
      ),
    );
  }
}

/// 扇形手牌的几何参数。
///
/// 抽成独立对象是为了**可测**：眼高手低算不准，靠单元测试守住
/// "不溢出屏幕" 和 "点数完整露出" 两条硬约束。
@immutable
class FanGeometry {
  const FanGeometry({
    required this.count,
    required this.cardWidth,
    required this.cardHeight,
    required this.step,
    required this.angleStep,
    required this.arc,
    required this.padding,
  });

  /// 按手牌张数与可用宽度算出扇形几何。
  factory FanGeometry.of(int count, double viewportWidth) {
    final cw = cardWidthFor(count);
    final ch = cw * 1.42;

    // 末端最大倾角。太大 → 两端牌顶左右外扩太多，牌被挤出屏幕；
    // 太小 → 扇形感弱，牌排成一条直线。
    const maxAngle = 0.155;
    final angleStep = count > 1 ? (maxAngle * 2) / (count - 1) : 0.0;

    // 绕**牌底中心**旋转，牌顶会向外张开 maxAngle 对应的水平位移。
    final overhang = ch * math.sin(maxAngle);
    final padding = overhang + 2;
    final usable = viewportWidth - padding * 2;
    final step = count > 1 ? (usable - cw) / (count - 1) : 0.0;

    return FanGeometry(
      count: count,
      cardWidth: cw,
      cardHeight: ch,
      step: step,
      angleStep: angleStep,
      arc: ch * 0.26,
      padding: padding,
    );
  }

  /// 按张数选牌宽。张数越多牌越小，保证 21 张也能排下。
  ///
  /// 每档宽度都要保证「点数完整露出」（见 fan_hand_test.dart）。
  static double cardWidthFor(int n) {
    if (n <= 8) return 76;
    if (n <= 11) return 66;
    if (n <= 14) return 58;
    if (n <= 17) return 52;
    if (n <= 20) return 45;
    return 42;
  }

  final int count;
  final double cardWidth;
  final double cardHeight;
  final double step;
  final double angleStep;
  final double arc;
  final double padding;

  /// 第 [index] 张牌相对牌底中心的旋转角（弧度）。
  double angleAt(int index) => (index - (count - 1) / 2) * angleStep;

  /// 第 [index] 张牌的摆放左边（相对容器左边）。
  double leftOf(int index) => padding + index * step;

  /// 第 [index] 张牌**顶左角**的横坐标（相对容器左边）。
  double topLeftX(int index) {
    final a = angleAt(index);
    return leftOf(index) +
        cardWidth / 2 -
        cardWidth / 2 * math.cos(a) +
        cardHeight * math.sin(a);
  }

  /// 第 [index] 张牌在**牌顶高度**上被右邻牌遮挡后，实际露出的宽度。
  ///
  /// 数值越小，点数越容易被切掉 —— 这是扇形布局最关键的一个数。
  double exposedWidth(int index) {
    if (index >= count - 1) return cardWidth;
    return topLeftX(index + 1) - topLeftX(index);
  }

  /// 所有牌（含旋转外扩）的最左横坐标。
  double get leftEdgeX {
    var min = double.infinity;
    for (var i = 0; i < count; i++) {
      final a = angleAt(i);
      final x = leftOf(i) + cardWidth / 2 - cardWidth / 2 * math.cos(a) -
          cardHeight * math.sin(a);
      if (x < min) min = x;
    }
    return min;
  }

  /// 所有牌（含旋转外扩）的最右横坐标。
  double get rightEdgeX {
    var max = double.infinity * -1;
    for (var i = 0; i < count; i++) {
      final a = angleAt(i);
      final x = leftOf(i) + cardWidth / 2 + cardWidth / 2 * math.cos(a) +
          cardHeight * math.sin(a);
      if (x > max) max = x;
    }
    return max;
  }
}
