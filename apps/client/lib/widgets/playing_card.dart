import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/game_types.dart';
import '../theme/app_theme.dart';

/// 花色矢量绘制（对外暴露，便于复用与测试）。
class CardSuits {
  const CardSuits._();

  /// 在画布上画一个花色。
  ///
  /// [size] 是花色的总高（路径已归一化到 y ∈ [-0.5, 0.5]）。
  ///
  /// **路径以原点为中心**：调用方需要自己 `canvas.translate()` 到目标位置。
  static void draw(Canvas canvas, Paint paint, Suit suit, double size) {
    _CardPainter.drawSuitShape(canvas, paint, suit, size);
  }
}

/// 牌面各元素的尺寸比例（相对牌宽）。
///
/// 单独抽出来，是为了让扇形布局的几何测试和绘制**用同一套数字** ——
/// 点数画多大、离边多远，决定了相邻牌叠压时会不会把数字切掉半个。
class CardFaceMetrics {
  const CardFaceMetrics._();

  /// 角上点数字号比例。
  static const double cornerRankScale = 0.24;

  /// 角上点数距牌左边的比例。
  static const double cornerRankInset = 0.06;

  /// 角上小花色尺寸比例。
  static const double cornerPipScale = 0.15;

  /// 中央大花色尺寸比例。
  static const double centerPipScale = 0.46;
}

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
        border: Border.all(color: AppTheme.goldLight, width: width * 0.035),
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

/// 花色矢量图形。
///
/// 单独暴露出来是为了复用：大厅卡片的水印、牌桌装饰都可以直接用，
/// 不用再依赖字体里的 ♠♥♦♣ 码位。
class SuitGlyph extends StatelessWidget {
  const SuitGlyph({
    super.key,
    required this.suit,
    this.size = 40,
    this.color = AppTheme.ink,
    this.opacity = 1.0,
  });

  final Suit suit;
  final double size;
  final Color color;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _SuitGlyphPainter(
        suit: suit,
        color: color.withValues(alpha: opacity),
      ),
    );
  }
}

class _SuitGlyphPainter extends CustomPainter {
  const _SuitGlyphPainter({required this.suit, required this.color});

  final Suit suit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    // 路径已归一化到 y ∈ [-0.5, 0.5]，乘 0.92 留一点边距不出框
    _CardPainter.drawSuitShape(canvas, paint, suit, size.width * 0.92);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SuitGlyphPainter old) =>
      old.suit != suit || old.color != color;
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
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFFDF7), AppTheme.ivory],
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
      _drawSuit(
        canvas,
        center,
        card.suit,
        size.width * CardFaceMetrics.centerPipScale,
        color,
      );
    }

    if (dimmed) {
      canvas.drawRRect(
        r,
        Paint()..color = Colors.black.withValues(alpha: 0.45),
      );
    }
  }

  void _drawCorner(
    Canvas canvas,
    Size size,
    Color color, {
    required bool alignTopLeft,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        // 大小王在角上只画一个「王」：两个字的「大王」太宽，
        // 扇形叠压时会被右邻牌切掉。完整身份看中央。
        text: card.rank.isJoker ? '王' : card.rank.label,
        style: AppTheme.font(
          TextStyle(
            color: color,
            fontSize: size.width * CardFaceMetrics.cornerRankScale,
            fontWeight: FontWeight.w800,
            height: 1.0,
          ),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final dx = size.width * CardFaceMetrics.cornerRankInset;
    final dy = size.height * 0.035;

    void drawGroup() {
      tp.paint(canvas, Offset(dx, dy));
      if (!card.rank.isJoker) {
        _drawSuit(
          canvas,
          Offset(dx + tp.width / 2, dy + tp.height * 1.12),
          card.suit,
          size.width * CardFaceMetrics.cornerPipScale,
          color,
        );
      }
    }

    if (alignTopLeft) {
      drawGroup();
    } else {
      canvas.save();
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
      drawGroup();
      canvas.restore();
    }
  }

  /// 大小王中央文字。
  void _drawJoker(Canvas canvas, Size size, Offset center, Color color) {
    final isBig = card.rank == Rank.jokerBig;
    final tp = TextPainter(
      text: TextSpan(
        text: isBig ? '大\n王' : '小\n王',
        style: AppTheme.font(
          TextStyle(
            color: color,
            fontSize: size.width * 0.24,
            fontWeight: FontWeight.w800,
            height: 1.05,
          ),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  /// 绘制花色符号。
  ///
  /// **用矢量路径而不是 Unicode 字符**（♠♥♦♣）：
  /// 引擎默认字体（Roboto）根本不含这些码位，靠系统字体 fallback
  /// 随时可能掉成豆腐块；矢量路径在任何设备、任何分辨率下都一致。
  ///
  /// [s] 是花色的**总高**（路径已归一化到 y ∈ [-0.5, 0.5]）。
  static void drawSuitShape(Canvas canvas, Paint paint, Suit suit, double s) {
    switch (suit) {
      case Suit.heart:
        canvas.drawPath(_heartPath(s), paint);
        break;
      case Suit.spade:
        // 柄单独 fill：它与主体**绕行方向相反**，若 addPath 进同一条 Path，
        // nonZero 填充规则会把重叠处算成 winding=0 → 花柄被挖空。
        canvas.drawPath(_spadeBody(s), paint);
        canvas.drawPath(_spadeStem(s), paint);
        break;
      case Suit.club:
        canvas.drawPath(_clubBody(s), paint);
        canvas.drawPath(_clubStem(s), paint);
        break;
      case Suit.diamond:
        canvas.drawPath(_diamondPath(s), paint);
        break;
    }
  }

  void _drawSuit(
    Canvas canvas,
    Offset center,
    Suit suit,
    double size,
    Color color,
  ) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    drawSuitShape(canvas, paint, suit, size);
    canvas.restore();
  }

  /// 红桃：上圆下尖。y ∈ [-0.5, 0.5]
  static Path _heartPath(double s) {
    return Path()
      ..moveTo(0, 0.50 * s)
      ..cubicTo(-0.62 * s, 0.08 * s, -0.45 * s, -0.50 * s, 0, -0.20 * s)
      ..cubicTo(0.45 * s, -0.50 * s, 0.62 * s, 0.08 * s, 0, 0.50 * s)
      ..close();
  }

  /// 黑桃主体：上两罢、中间收窄、下方尖角。y ∈ [-0.5, 0.34]
  static Path _spadeBody(double s) {
    return Path()
      ..moveTo(0, 0.34 * s)
      ..cubicTo(-0.13 * s, 0.20 * s, -0.54 * s, 0.08 * s, -0.54 * s, -0.16 * s)
      ..cubicTo(
        -0.54 * s,
        -0.38 * s,
        -0.38 * s,
        -0.50 * s,
        -0.22 * s,
        -0.46 * s,
      )
      ..cubicTo(-0.11 * s, -0.43 * s, -0.04 * s, -0.34 * s, 0, -0.26 * s)
      ..cubicTo(0.04 * s, -0.34 * s, 0.11 * s, -0.43 * s, 0.22 * s, -0.46 * s)
      ..cubicTo(0.38 * s, -0.50 * s, 0.54 * s, -0.38 * s, 0.54 * s, -0.16 * s)
      ..cubicTo(0.54 * s, 0.08 * s, 0.13 * s, 0.20 * s, 0, 0.34 * s)
      ..close();
  }

  /// 黑桃花柄。y ∈ [0.28, 0.5]
  static Path _spadeStem(double s) {
    return Path()
      ..moveTo(-0.075 * s, 0.28 * s)
      ..lineTo(-0.075 * s, 0.42 * s)
      ..quadraticBezierTo(-0.075 * s, 0.50 * s, 0, 0.50 * s)
      ..quadraticBezierTo(0.075 * s, 0.50 * s, 0.075 * s, 0.42 * s)
      ..lineTo(0.075 * s, 0.28 * s)
      ..close();
  }

  /// 方块：四角圆润的菱形。y ∈ [-0.5, 0.5]
  static Path _diamondPath(double s) {
    return Path()
      ..moveTo(0, -0.50 * s)
      ..cubicTo(0.11 * s, -0.22 * s, 0.22 * s, -0.11 * s, 0.50 * s, 0)
      ..cubicTo(0.22 * s, 0.11 * s, 0.11 * s, 0.22 * s, 0, 0.50 * s)
      ..cubicTo(-0.11 * s, 0.22 * s, -0.22 * s, 0.11 * s, -0.50 * s, 0)
      ..cubicTo(-0.22 * s, -0.11 * s, -0.11 * s, -0.22 * s, 0, -0.50 * s)
      ..close();
  }

  /// 梅花主体：三罢圆。y ∈ [-0.5, 0.30]
  static Path _clubBody(double s) {
    return Path()
      ..addOval(Rect.fromCircle(center: Offset(0, -0.26 * s), radius: 0.24 * s))
      ..addOval(
        Rect.fromCircle(center: Offset(-0.24 * s, 0.06 * s), radius: 0.24 * s),
      )
      ..addOval(
        Rect.fromCircle(center: Offset(0.24 * s, 0.06 * s), radius: 0.24 * s),
      );
  }

  /// 梅花花柄。y ∈ [0.10, 0.5]
  static Path _clubStem(double s) {
    return Path()
      ..moveTo(-0.08 * s, 0.10 * s)
      ..lineTo(-0.08 * s, 0.42 * s)
      ..quadraticBezierTo(-0.08 * s, 0.50 * s, 0, 0.50 * s)
      ..quadraticBezierTo(0.08 * s, 0.50 * s, 0.08 * s, 0.42 * s)
      ..lineTo(0.08 * s, 0.10 * s)
      ..close();
  }

  @override
  bool shouldRepaint(covariant _CardPainter old) =>
      old.card != card ||
      old.faceDown != faceDown ||
      old.dimmed != dimmed ||
      old.highlightColor != highlightColor;
}
