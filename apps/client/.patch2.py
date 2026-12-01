p = r"R:\apps\client\test\ui_snapshot_test.dart"
t = open(p, "rb").read().decode("utf-8")
lines = t.split("\n")
new_head = '''/// UI 快照工具：把**真实渲染结果**落成 PNG。
///
/// 目的不是做像素级回归断言（那会锁死设计迭代），而是让设计与评审
/// 看的是引擎实际画出来的东西，而不是文字描述。
///
/// 产物：<repo>/docs/ui/*.png
/// 设备：**横屏** 2340x1080 @3x（等效 780x360 逻辑像素，典型手机横屏）
///
/// 四个必须踩过的坑（否则出图是错的）：
///  1. widget test 里**真实 I/O 不会被 fake async 泵动**，素材图片永远加载不出来。
///     必须把等待包在 `tester.runAsync()` 里，否则背景图/logo 是空的。
///  2. flutter_tester 不带 MaterialIcons 字体，图标会渲染成豆腐块，
///     必须从 SDK 的 material_fonts 里手动 FontLoader 进来（见 support/test_fonts.dart）。
///  3. `boundary.toImage()` 的完成回调要靠**真实事件循环**推进，
///     放在 runAsync 外面会死锁 → 测试卡满 3 分钟超时。
///  4. `TextPainter` 里手写的 TextStyle 不走 DefaultTextStyle 继承，
///     fontFamily 为 null 会落到引擎测试字体（字形全是方块、宽度按 1em 算），
///     所以要设 `AppTheme.fontFamilyOverride`。
///
/// 运行：
///   cd apps/client && flutter test test/ui_snapshot_test.dart
ThemeData _themeWithFonts() {
  return AppTheme.build();
}'''
# 替换 17..43 (1-based) -> 索引 16..43
lines[16:43] = new_head.split("\n")
open(p, "wb").write("\n".join(lines).encode("utf-8"))
print("ok")
