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
  static const Color jadeBright = Color(0xFF5FD3A5); // 高亮玉色（标签/强调）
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

  /// 字体兜底链。
  ///
  /// **为什么必须显式写**：`Material(textStyle: ...)`（按钮内部就是这么用的）
  /// 会**整体替换** ThemeData 里的 bodyMedium，而不是与之合并。所以只要
  /// 按钮样式自己带了 textStyle，字体族就丢了 —— 中文会掉回引擎默认字体。
  ///
  /// 引擎默认字体（Roboto）不含汉字与 ♠♥♦♣，没有 fallback 就会渲染成豆腐块。
  /// 这里给一条跨平台兜底链：
  /// - 安卓：`sans-serif` 一定存在
  /// - 鸿蒙：系统字体本身已含汉字，命中前面的项即可
  /// - 桌面/测试环境：可用系统已安装的中文字体
  static const List<String> fontFamilyFallback = <String>[
    'HarmonyOS Sans SC',
    'Noto Sans CJK SC',
    'Source Han Sans SC',
    'PingFang SC',
    'Microsoft YaHei',
    'sans-serif',
  ];

  /// 全局字体族覆盖。
  ///
  /// 正常运行时保持 `null` —— 用平台默认字体（安卓 Roboto / 鸿蒙 HarmonyOS Sans），
  /// 中文靠 [fontFamilyFallback] 兜底。
  ///
  /// **为什么需要这个口子**：`TextPainter` 里手写的 `TextStyle` 不走
  /// `DefaultTextStyle` 继承，fontFamily 为 null 时会落到引擎的**测试字体**
  /// （每个字形画成方块），快照工具里就看不到真实点数了。
  /// 快照工具把它设成 'Roboto'，就能 1:1 复现真机效果。
  static String? fontFamilyOverride;

  /// 给任意文本样式补上字体兜底链。
  static TextStyle? withFallback(TextStyle? style) =>
      style?.copyWith(fontFamilyFallback: fontFamilyFallback);

  /// 同上，但保证返回非空（传入的样式本身非空）。
  static TextStyle font(TextStyle style) => style.copyWith(
        fontFamily: fontFamilyOverride,
        fontFamilyFallback: fontFamilyFallback,
      );

  /// 给整个主题的文本体系补上字体兜底链。
  static TextTheme withFallbackTheme(TextTheme theme) => theme.copyWith(
        displayLarge: withFallback(theme.displayLarge),
        displayMedium: withFallback(theme.displayMedium),
        displaySmall: withFallback(theme.displaySmall),
        headlineLarge: withFallback(theme.headlineLarge),
        headlineMedium: withFallback(theme.headlineMedium),
        headlineSmall: withFallback(theme.headlineSmall),
        titleLarge: withFallback(theme.titleLarge),
        titleMedium: withFallback(theme.titleMedium),
        titleSmall: withFallback(theme.titleSmall),
        bodyLarge: withFallback(theme.bodyLarge),
        bodyMedium: withFallback(theme.bodyMedium),
        bodySmall: withFallback(theme.bodySmall),
        labelLarge: withFallback(theme.labelLarge),
        labelMedium: withFallback(theme.labelMedium),
        labelSmall: withFallback(theme.labelSmall),
      );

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

  /// 半透明面板底色。
  ///
  /// 卡片压在纹理背景上时，单层半透明填充会和背景糊在一起，
  /// 所以这里用「上亮下暗」的竖向渐变 + 顶部一道内高光，把面板「抬」起来。
  static BoxDecoration panel({
    double radius = radiusLg,
    double opacity = 1.0,
    Color tint = surface,
    bool bordered = true,
    List<BoxShadow>? shadow,
  }) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(tint, jadeLight, 0.28)!.withValues(alpha: 0.94 * opacity),
          Color.lerp(tint, jadeDeep, 0.18)!.withValues(alpha: 0.96 * opacity),
        ],
      ),
      border: bordered
          ? Border.all(color: goldDim.withValues(alpha: 0.9), width: 1.5)
          : null,
      boxShadow: shadow ??
          [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: gold.withValues(alpha: 0.10),
              blurRadius: 24,
              spreadRadius: -6,
            ),
          ],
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
        withFallback(
          TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: onPrimary,
            letterSpacing: 2,
          ),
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
        withFallback(
          TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            color: goldLight,
            letterSpacing: 1.5,
          ),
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
      textTheme: withFallbackTheme(
        base.textTheme.apply(
          bodyColor: textPrimary,
          displayColor: textPrimary,
          fontFamily: fontFamilyOverride,
        ),
      ),
      primaryTextTheme: withFallbackTheme(base.primaryTextTheme),
      splashFactory: InkRipple.splashFactory,
      highlightColor: gold.withValues(alpha: 0.08),
    );
  }
}
