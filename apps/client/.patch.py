import io, re
p = r"R:\apps\client\lib\widgets\playing_card.dart"
raw = open(p, 'rb').read()
nl = b'\r\n' if b'\r\n' in raw else b'\n'
text = raw.decode('utf-8')
lines = text.split(nl.decode())

new_block = '''  /// 绘制花色符号。
  ///
  /// **用矢量路径而不是 Unicode 字符**（\u2660\u2665\u2666\u2663）：
  /// 引擎默认字体（Roboto）根本不含这些码位，靠系统字体 fallback
  /// 随时可能掉成豆腐块；矢量路径在任何设备、任何分辨率下都一致。
  ///
  /// [s] 是花色的**总高**（路径已归一化到 y \u2208 [-0.5, 0.5]）。
  static void drawSuitShape(
      Canvas canvas, Paint paint, Suit suit, double s) {
    switch (suit) {
      case Suit.heart:
        canvas.drawPath(_heartPath(s), paint);
        break;
      case Suit.spade:
        // 柄单独 fill：它与主体**绕行方向相反**，若 addPath 进同一条 Path，
        // nonZero 填充规则会把重叠处算成 winding=0 \u2192 花柄被挖空。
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
      Canvas canvas, Offset center, Suit suit, double size, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    drawSuitShape(canvas, paint, suit, size);
    canvas.restore();
  }

  /// \u7ea2\u6843\uff1a\u4e0a\u5706\u4e0b\u5c16\u3002y \u2208 [-0.5, 0.5]
  static Path _heartPath(double s) {
    return Path()
      ..moveTo(0, 0.50 * s)
      ..cubicTo(-0.62 * s, 0.08 * s, -0.45 * s, -0.50 * s, 0, -0.20 * s)
      ..cubicTo(0.45 * s, -0.50 * s, 0.62 * s, 0.08 * s, 0, 0.50 * s)
      ..close();
  }

  /// \u9ed1\u6843\u4e3b\u4f53\uff1a\u4e0a\u4e24\u7f62\u3001\u4e2d\u95f4\u6536\u7a84\u3001\u4e0b\u65b9\u5c16\u89d2\u3002y \u2208 [-0.5, 0.34]
  static Path _spadeBody(double s) {
    return Path()
      ..moveTo(0, 0.34 * s)
      ..cubicTo(-0.13 * s, 0.20 * s, -0.54 * s, 0.08 * s, -0.54 * s, -0.16 * s)
      ..cubicTo(-0.54 * s, -0.38 * s, -0.38 * s, -0.50 * s, -0.22 * s, -0.46 * s)
      ..cubicTo(-0.11 * s, -0.43 * s, -0.04 * s, -0.34 * s, 0, -0.26 * s)
      ..cubicTo(0.04 * s, -0.34 * s, 0.11 * s, -0.43 * s, 0.22 * s, -0.46 * s)
      ..cubicTo(0.38 * s, -0.50 * s, 0.54 * s, -0.38 * s, 0.54 * s, -0.16 * s)
      ..cubicTo(0.54 * s, 0.08 * s, 0.13 * s, 0.20 * s, 0, 0.34 * s)
      ..close();
  }

  /// \u9ed1\u6843\u82b1\u67c4\u3002y \u2208 [0.28, 0.5]
  static Path _spadeStem(double s) {
    return Path()
      ..moveTo(-0.075 * s, 0.28 * s)
      ..lineTo(-0.075 * s, 0.42 * s)
      ..quadraticBezierTo(-0.075 * s, 0.50 * s, 0, 0.50 * s)
      ..quadraticBezierTo(0.075 * s, 0.50 * s, 0.075 * s, 0.42 * s)
      ..lineTo(0.075 * s, 0.28 * s)
      ..close();
  }

  /// \u65b9\u5757\uff1a\u56db\u89d2\u5706\u6da6\u7684\u83f1\u5f62\u3002y \u2208 [-0.5, 0.5]
  static Path _diamondPath(double s) {
    return Path()
      ..moveTo(0, -0.50 * s)
      ..cubicTo(0.11 * s, -0.22 * s, 0.22 * s, -0.11 * s, 0.50 * s, 0)
      ..cubicTo(0.22 * s, 0.11 * s, 0.11 * s, 0.22 * s, 0, 0.50 * s)
      ..cubicTo(-0.11 * s, 0.22 * s, -0.22 * s, 0.11 * s, -0.50 * s, 0)
      ..cubicTo(-0.22 * s, -0.11 * s, -0.11 * s, -0.22 * s, 0, -0.50 * s)
      ..close();
  }

  /// \u6885\u82b1\u4e3b\u4f53\uff1a\u4e09\u7f62\u5706\u3002y \u2208 [-0.5, 0.30]
  static Path _clubBody(double s) {
    return Path()
      ..addOval(Rect.fromCircle(
          center: Offset(0, -0.26 * s), radius: 0.24 * s))
      ..addOval(Rect.fromCircle(
          center: Offset(-0.24 * s, 0.06 * s), radius: 0.24 * s))
      ..addOval(Rect.fromCircle(
          center: Offset(0.24 * s, 0.06 * s), radius: 0.24 * s));
  }

  /// \u6885\u82b1\u82b1\u67c4\u3002y \u2208 [0.10, 0.5]
  static Path _clubStem(double s) {
    return Path()
      ..moveTo(-0.08 * s, 0.10 * s)
      ..lineTo(-0.08 * s, 0.42 * s)
      ..quadraticBezierTo(-0.08 * s, 0.50 * s, 0, 0.50 * s)
      ..quadraticBezierTo(0.08 * s, 0.50 * s, 0.08 * s, 0.42 * s)
      ..lineTo(0.08 * s, 0.10 * s)
      ..close();
  }'''

# 替换 340..422 (1-based) -> 索引 339..421
lines[339:422] = new_block.split('\n')
out = nl.decode().join(lines)
open(p, 'wb').write(out.encode('utf-8'))
print('patched, lines now', len(lines))
