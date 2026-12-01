import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:qipai_client/widgets/hand_row.dart';
import 'package:qipai_client/widgets/playing_card.dart';

import 'support/test_fonts.dart';

/// 水平直排手牌的几何约束测试。
///
/// 直排是这版的核心改动（用户明确要求"整齐的一直排开，不做扇型"），
/// 两条硬约束用测试钉死：
///  1. 整排不能超出可用宽度；
///  2. 每张牌露出的宽度必须够显示完整点数（不能被右邻牌切掉半个数字）。
void main() {
  setUpAll(loadTestFonts);

  /// 用**真实字体**度量角上点数所需宽度。
  ///
  /// 必须显式指定 Roboto：不指定会落到引擎测试字体，那个字体每个字形按
  /// 1em 算宽度，量出来的数会虚高近一倍。
  double rankNeededWidth(double cardWidth) {
    final tp = TextPainter(
      text: TextSpan(
        text: '10', // 最宽的角上点数（两个字符）
        style: TextStyle(
          fontFamily: 'Roboto',
          fontSize: cardWidth * CardFaceMetrics.cornerRankScale,
          fontWeight: FontWeight.w800,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return cardWidth * CardFaceMetrics.cornerRankInset + tp.width + 1;
  }

  // 横屏下手牌区可用宽度（780 逻辑宽 - 左栏 176 - 边距）
  const available = 588.0;

  for (final n in const [13, 17, 18, 20, 21]) {
    group('$n 张手牌（横屏 $available 宽）', () {
      final g = HandGeometry.of(n, available);

      test('整排不超出可用宽度', () {
        expect(
          g.totalWidth,
          lessThanOrEqualTo(available),
          reason: '整排宽 ${g.totalWidth.toStringAsFixed(1)}px，超出可用宽度',
        );
      });

      test('每张牌的点数完整露出', () {
        final need = rankNeededWidth(g.cardWidth);
        expect(
          g.step,
          greaterThanOrEqualTo(need),
          reason:
              '每张只露 ${g.step.toStringAsFixed(2)}px，'
              '但点数需要 ${need.toStringAsFixed(2)}px',
        );
      });

      test('牌宽随张数自适应', () {
        expect(g.cardWidth, greaterThanOrEqualTo(48));
        expect(g.cardHeight, greaterThan(g.cardWidth));
      });
    });
  }

  test('张数越多牌越窄', () {
    final widths = [8, 12, 15, 19, 21].map(HandGeometry.cardWidthFor).toList();
    for (var i = 1; i < widths.length; i++) {
      expect(widths[i], lessThan(widths[i - 1]));
    }
  });

  test('竖屏宽度下也能排下（退一步保证不溢出）', () {
    const narrow = 320.0;
    for (final n in const [17, 21]) {
      final g = HandGeometry.of(n, narrow);
      expect(
        g.totalWidth,
        lessThanOrEqualTo(narrow),
        reason: '$n 张牌在 ${narrow}px 宽下排不下',
      );
    }
  });
}
