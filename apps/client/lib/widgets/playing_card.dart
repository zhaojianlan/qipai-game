import 'package:flutter/material.dart';

import '../core/game_types.dart';
import '../theme/app_theme.dart';

/// 扑克牌面组件。
///
/// **用程序绘制而非 AI 生成**：牌面有 54 种组合，AI 出图无法保证
/// 点数与花色的绝对准确，且放大后会模糊。程序绘制保证：
/// - 点数花色 100% 正确
/// - 任意分辨率清晰（矢量绘制）
/// - 可做翻牌/选中/高亮动画
///
/// 牌**背面**用 AI 生成的美术图（`assets/art/card_back.jpg`），
/// 保证质感与整体风格统一。
class PlayingCardWidget extends StatelessWidget {
  const PlayingCardWidget({
    super.key,
    required this.card,
    this.width = 76,
    this.selected = false,
    this.faceDown = false,
    this.dimmed = false,
    this.onTap,
    this.highlightColor,
  });

  final PlayingCard card;
  final double width;

  /// 是否抬起（选中状态）。
  final bool selected;

  /// 是否显示牌背。
  final bool faceDown;

  /// 是否压暗（不可选状态）。
  final bool dimmed;

  final VoidCallback? onTap;

  /// 高亮边框色（如"可出牌"提示）。
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    final height = width * 1.42;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        width: width,
        height: height,
        transform: Matrix4.translationValues(0, selected ? -18 : 0, 0),
        child: faceDown
            ? _CardBackImage(width: width)
            : CustomPaint(
                painter: _CardPainter(
                  card: card,
                  faceDown: false,
                  dimmed: dimmed,
                  highlightColor: highlightColor,
                ),
                child: const SizedBox.expand(),
              ),
      ),
    );
  }
}

/// 牌背：使用 AI 生成的美术图。
class _CardBackImage extends StatelessWidget {
  const _CardBackImage({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final height = width * 1.42;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(width * 0.09),
        border: Border.all(
          color: AppTheme.goldLight,
          width: width * 0.035,
        ),
        image: const DecorationImage(
          image: AssetImage(AppTheme.cardBackAsset),
          fit: BoxFit.cover,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
    );
  }
}

class _CardPainter extends CustomPainter {
  _CardPainter({
    required this.card,
    required this.faceDown,
    required this.dimmed,
    this.highlightColor,
  });

  final PlayingCard card;
  final bool faceDown;
  final bool dimmed;
  final Color? highlightColor;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.width * 0.09),
    );

    if (faceDown) {
      _paintBack(canvas, r, size);
      return;
    }
    _paintFace(canvas, r, size);
  }

  void _paintBack(Canvas canvas, RRect r, Size size) {
    // 兜底底色（正常走 widget 层的图片，这里只保留底色与描边）
    final base = Paint()..color = AppTheme.crimson;
    canvas.drawRRect(r, base);

    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.035
      ..color = AppTheme.goldLight;
    canvas.drawRRect(r.deflate(size.width * 0.018), border);
  }

  void _paintFace(Canvas canvas, RRect r, Size size) {
    // 底：象牙白 + 竖向渐变
    final bg = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [const Color(0xFFFFFDF7), AppTheme.ivory],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(r, bg);

    // 高亮边框
    final borderColor = highlightColor ?? AppTheme.goldDim;
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * (highlightColor != null ? 0.05 : 0.025)
      ..color = borderColor;
    canvas.drawRRect(r.deflate(size.width * 0.014), border);

    final isRed = card.suit == Suit.heart || card.suit == Suit.diamond;
    final color = isRed ? const Color(0xFFB3241C) : AppTheme.ink;

    // 左上角：点数 + 小花色
    _drawCorner(canvas, size, color, alignTopLeft: true);
    // 右下角：旋转 180° 的点数 + 小花色
    _drawCorner(canvas, size, color, alignTopLeft: false);

    // 中央大花色（王用文字）
    final center = Offset(size.width / 2, size.height / 2);
    if (card.rank.isJoker) {
      _drawJoker(canvas, size, center, color);
    } else {
      _drawPip(canvas, size, center, color, size.width * 0.34);
    }

    if (dimmed) {
      canvas.drawRRect(
        r,
        Paint()..color = Colors.black.withValues(alpha: 0.45),
      );
    }
  }

  void _drawCorner(Canvas canvas, Size size, Color color,
      {required bool alignTopLeft}) {
    final tp = TextPainter(
      text: TextSpan(
        text: card.rank.label,
        style: TextStyle(
          color: color,
          fontSize: size.width * 0.24,
          fontWeight: FontWeight.w800,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final symbolSize = size.width * 0.16;
    final symbolTp = TextPainter(
      text: TextSpan(
        text: card.rank.isJoker ? '' : card.suit.symbol,
        style: TextStyle(color: color, fontSize: symbolSize, height: 1.0),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final dx = size.width * 0.09;
    final dy = size.height * 0.045;
    if (alignTopLeft) {
      tp.paint(canvas, Offset(dx, dy));
      symbolTp.paint(canvas, Offset(dx, dy + tp.height * 0.92));
    } else {
      canvas.save();
      canvas.translate(size.width, size.height);
      canvas.rotate(3.14159265);
      tp.paint(canvas, Offset(dx, dy));
      symbolTp.paint(canvas, Offset(dx, dy + tp.height * 0.92));
      canvas.restore();
    }
  }

  /// 中央花色符号。
  void _drawPip(Canvas canvas, Size size, Offset center, Color color, double s) {
    final tp = TextPainter(
      text: TextSpan(
        text: card.suit.symbol,
        style: TextStyle(
          color: color,
          fontSize: s,
          fontWeight: FontWeight.w600,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  /// 大小王中央文字。
  void _drawJoker(Canvas canvas, Size size, Offset center, Color color) {
    final isBig = card.rank == Rank.jokerBig;
    final tp = TextPainter(
      text: TextSpan(
        text: isBig ? '大\n王' : '小\n王',
        style: TextStyle(
          color: color,
          fontSize: size.width * 0.22,
          fontWeight: FontWeight.w800,
          height: 1.05,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _CardPainter old) =>
      old.card != card ||
      old.faceDown != faceDown ||
      old.dimmed != dimmed ||
      old.highlightColor != highlightColor;
}
