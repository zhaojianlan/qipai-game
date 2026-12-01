import 'package:flutter/material.dart';

/// 棋牌游戏视觉规范。
///
/// 风格定位：国潮古典 · 翡翠绿 + 暗金。
/// 所有颜色、圆角、间距集中在此，保证界面风格统一。
class AppTheme {
  const AppTheme._();

  // ---- 基础色板 ----
  static const Color jadeDeep = Color(0xFF0E2B22); // 最深背景
  static const Color jadeDark = Color(0xFF14382C); // 暗底
  static const Color jade = Color(0xFF1B4A3A); // 主色（翡翠）
  static const Color jadeLight = Color(0xFF2A6B52); // 亮主色
  static const Color crimson = Color(0xFF8C2F28); // 暗红（牌背/强调）
  static const Color gold = Color(0xFFC9A227); // 暗金主色
  static const Color goldLight = Color(0xFFE8C766); // 亮金（文字/描边）
  static const Color goldDim = Color(0xFF8A6E1C); // 暗金（描边/次要）
  static const Color ivory = Color(0xFFF2E9D8); // 象牙白（卡片/正文）
  static const Color ink = Color(0xFF1A1A18); // 墨色（牌面点数）

  // ---- 语义色 ----
  static const Color bgDeep = jadeDeep;
  static const Color surface = jadeDark;
  static const Color surfaceRaised = jade;
  static const Color primary = gold;
  static const Color onPrimary = Color(0xFF241D05);
  static const Color textPrimary = ivory;
  static const Color textSecondary = Color(0xFFB8C4BC);
  static const Color danger = Color(0xFFC0392B);
  static const Color success = Color(0xFF2E9E5B);

  // ---- 尺寸 ----
  static const double radiusSm = 8;
  static const double radiusMd = 14;
  static const double radiusLg = 22;

  /// 牌桌背景图的资源路径。
  static const String tableBgAsset = 'assets/art/table_bg.jpg';
  static const String lobbyBgAsset = 'assets/art/lobby_bg.jpg';
  static const String cardBackAsset = 'assets/art/card_back.jpg';

  /// 统一的暗金描边装饰框。
  static BoxDecoration goldBorder({
    double radius = radiusMd,
    Color fill = Colors.transparent,
    double width = 1.5,
    List<BoxShadow>? shadow,
  }) {
    return BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: goldDim.withValues(alpha: 0.85), width: width),
      boxShadow: shadow,
    );
  }

  /// 主按钮样式（暗金渐变）。
  static ButtonStyle primaryButtonStyle({
    double height = 52,
    double fontSize = 18,
  }) {
    return ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size.fromHeight(height)),
      textStyle: WidgetStatePropertyAll(
        TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: onPrimary,
          letterSpacing: 2,
        ),
      ),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return goldDim;
        }
        return gold;
      }),
      foregroundColor: WidgetStatePropertyAll(onPrimary),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusMd)),
      ),
      elevation: const WidgetStatePropertyAll(0),
    );
  }

  /// 次按钮样式（描边）。
  static ButtonStyle secondaryButtonStyle({
    double height = 48,
    double fontSize = 16,
  }) {
    return ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size.fromHeight(height)),
      textStyle: WidgetStatePropertyAll(
        TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: goldLight,
          letterSpacing: 1.5,
        ),
      ),
      backgroundColor: WidgetStatePropertyAll(Colors.transparent),
      foregroundColor: WidgetStatePropertyAll(goldLight),
      side: WidgetStatePropertyAll(
        BorderSide(color: goldDim.withValues(alpha: 0.9), width: 1.4),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusMd)),
      ),
      elevation: const WidgetStatePropertyAll(0),
    );
  }

  /// 全局 ThemeData。
  static ThemeData build() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: bgDeep,
      colorScheme: base.colorScheme.copyWith(
        primary: gold,
        secondary: jadeLight,
        surface: surface,
        onSurface: textPrimary,
        error: danger,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: textPrimary,
        displayColor: textPrimary,
      ),
      splashFactory: InkRipple.splashFactory,
      highlightColor: gold.withValues(alpha: 0.08),
    );
  }
}
