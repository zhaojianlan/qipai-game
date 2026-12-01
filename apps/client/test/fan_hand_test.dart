import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:qipai_client/widgets/fan_hand.dart';
import 'package:qipai_client/widgets/playing_card.dart';

import 'support/test_fonts.dart';

/// 扇形手牌的几何约束测试。
///
/// 这两条是扇形布局的生死线，肉眼判断不可靠（差 0.5px 就会把数字切掉
/// 半个），所以用单元测试钉死：
///   1. 所有牌（含旋转外扩）不能溢出屏幕宽度；
///   2. 每张牌的点数区域必须完整露出，不能被右邻牌切掉。
void main() {
  setUpAll(loadTestFonts);

  /// 用**真实字体**度量角上点数所需宽度。
  ///
  /// 必须显式指定 Roboto：不指定的话会落到引擎的测试字体，
  /// 那个字体每个字形按 1em 算宽度，量出来的数会虚高近一倍。
  double rankNeededWidth(double cardWidth) {
    final tp = TextPainter(
      text: TextSpan(
        // '10' 是最宽的角上点数（两个字符）
        text: '10',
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

  for (final n in const [8, 13, 16, 17, 18, 19, 20, 21]) {
    group('$n 张手牌', () {
      final g = FanGeometry.of(n, 360);

      test('不溢出屏幕', () {
        expect(g.leftEdgeX, greaterThanOrEqualTo(0),
            reason: '最左的牌被切掉了 ${-g.leftEdgeX}px');
        expect(g.rightEdgeX, lessThanOrEqualTo(360),
            reason: '最右的牌超出屏幕 ${g.rightEdgeX - 360}px');
      });

      test('每张牌的点数完整露出', () {
        final need = rankNeededWidth(g.cardWidth);
        for (var i = 0; i < n; i++) {
          expect(g.exposedWidth(i), greaterThanOrEqualTo(need),
              reason: '第 $i 张牌露出 ${g.exposedWidth(i).toStringAsFixed(2)}px，'
                  '但点数需要 ${need.toStringAsFixed(2)}px');
        }
      });

      test('牌宽随张数自适应', () {
        // 牌不能小到看不清点数，也不能大到排不下
        expect(g.cardWidth, greaterThanOrEqualTo(42));
        expect(g.cardHeight, greaterThan(g.cardWidth));
      });
    });
  }

  test('张数越多牌越窄', () {
    final widths = [8, 13, 17, 21].map(FanGeometry.cardWidthFor).toList();
    for (var i = 1; i < widths.length; i++) {
      expect(widths[i], lessThan(widths[i - 1]));
    }
  });
}
