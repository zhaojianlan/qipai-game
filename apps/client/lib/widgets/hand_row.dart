import 'package:flutter/material.dart';

import '../core/game_types.dart';
import '../theme/app_theme.dart';
import 'playing_card.dart';

/// 水平直排手牌。
///
/// **为什么不用扇形**：扇形靠旋转错开牌，牌与牌之间的可见区很窄，
/// 17 张挤在竖屏 360 宽里，每张只露 15px，点数随时被切掉半个。
/// 改成**横屏 + 水平直排**后，横向有 600px+，牌可以几乎完全展开，
/// 整整齐齐一行看着清楚，点数也完整。
///
/// 几何由 [HandGeometry] 负责，并有单元测试守住两条硬约束：
/// 1. 整排不能超出可用宽度；
/// 2. 每张牌露出的宽度必须够显示完整点数。
class HandRow extends StatelessWidget {
  const HandRow({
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
      return const SizedBox(height: 96);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final g = HandGeometry.of(cards.length, constraints.maxWidth);
        return SizedBox(
          height: g.cardHeight + 18,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < cards.length; i++)
                Positioned(
                  left: g.leftOf(i),
                  bottom: 0,
                  child: PlayingCardWidget(
                    card: cards[i],
                    width: g.cardWidth,
                    selected: selected.contains(cards[i].id),
                    highlightColor: hintIds.contains(cards[i].id)
                        ? AppTheme.success
                        : null,
                    onTap: () => onToggle(cards[i]),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// 水平直排手牌的几何参数。
@immutable
class HandGeometry {
  const HandGeometry({
    required this.count,
    required this.cardWidth,
    required this.cardHeight,
    required this.step,
  });

  /// 按手牌张数与可用宽度算出直排几何。
  factory HandGeometry.of(int count, double availableWidth) {
    final cw = cardWidthFor(count);
    final ch = cw * 1.42;
    // 牌多就叠一点，保证整排不超宽；牌少就摊开
    final step = count > 1 ? (availableWidth - cw) / (count - 1) : 0.0;
    return HandGeometry(
      count: count,
      cardWidth: cw,
      cardHeight: ch,
      step: step,
    );
  }

  /// 按张数选牌宽。
  static double cardWidthFor(int n) {
    if (n <= 8) return 72;
    if (n <= 12) return 62;
    if (n <= 15) return 56;
    if (n <= 19) return 52;
    return 48;
  }

  final int count;
  final double cardWidth;
  final double cardHeight;

  /// 相邻两张牌的横向间距（即每张牌露出的宽度）。
  final double step;

  /// 第 [index] 张牌的左边位置。
  double leftOf(int index) => index * step;

  /// 整排的总宽。
  double get totalWidth =>
      count > 1 ? (count - 1) * step + cardWidth : cardWidth;
}
