import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:qipai_client/core/game_types.dart';
import 'package:qipai_client/pages/lobby_page.dart';
import 'package:qipai_client/pages/table_page.dart';
import 'package:qipai_client/theme/app_theme.dart';
import 'package:qipai_client/widgets/playing_card.dart';

import 'support/test_fonts.dart';

/// UI 快照工具：把**真实渲染结果**落成 PNG。
///
/// 目的不是做像素级回归断言（那会锁死设计迭代），而是让设计与评审
/// 看的是引擎实际画出来的东西，而不是文字描述。
///
/// 产物：<repo>/docs/ui/*.png
/// 设备：1080x2340 @3x（等效 360x780 逻辑像素，典型手机）
///
/// 两个必须踩过的坑（否则出图是错的）：
///  1. widget test 里**真实 I/O 不会被 fake async 泵动**，素材图片永远加载不出来。
///     必须把等待包在 `tester.runAsync()` 里，否则背景图/logo 是空的。
///  2. flutter_tester 不带 MaterialIcons 字体，图标会渲染成豆腐块，
///     必须从 SDK 的 material_fonts 里手动 FontLoader 进来。
///
/// 运行：
///   cd apps/client && flutter test test/ui_snapshot_test.dart
///
/// 三个必须踩过的坑（否则出图是错的）：
///  1. widget test 里**真实 I/O 不会被 fake async 泵动**，素材图片永远加载不出来。
///     必须把等待包在 `tester.runAsync()` 里，否则背景图/logo 是空的。
///  2. flutter_tester 不带 MaterialIcons 字体，图标会渲染成豆腐块，
///     必须从 SDK 的 material_fonts 里手动 FontLoader 进来（见 support/test_fonts.dart）。
///  3. `boundary.toImage()` 的完成回调要靠**真实事件循环**推进，
///     放在 runAsync 外面会死锁 → 测试卡满 3 分钟超时。
ThemeData _themeWithFonts() {
  return AppTheme.build();
}

/// 找到仓库根目录（含 packages/game_core 的那一层）。
String? _repoRoot() {
  Directory dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (Directory('${dir.path}/packages/game_core').existsSync()) {
      return dir.path;
    }
    dir = dir.parent;
  }
  return null;
}

/// 等待真实 I/O（素材解码）完成并重绘。
///
/// 必须在 runAsync 里，否则 AssetImage 的异步解码永远不完成。
Future<void> _settleWithAssets(WidgetTester tester) async {
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _snap(
  WidgetTester tester,
  Key key,
  String fileName, {
  double pixelRatio = 3.0,
}) async {
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final root = _repoRoot();
  final outDir = Directory('${root ?? '.'}/docs/ui');
  outDir.createSync(recursive: true);
  final out = File('${outDir.path}/$fileName');

  // 关键：toImage / toByteData 的完成回调要靠**真实事件循环**推进。
  // 放在 runAsync 外面时，测试体的 fake async 不会泵动它 → 死锁 → 3 分钟超时。
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) {
      throw StateError('toByteData returned null for $fileName');
    }
    out.writeAsBytesSync(data.buffer.asUint8List());
  });
  // ignore: avoid_print
  print('[snapshot] wrote ${out.path} '
      '(${(out.lengthSync() / 1024).toStringAsFixed(0)} KB)');
}

void main() {
  setUpAll(() async {
    await loadTestFonts();
    // 让 TextPainter 里手写的 TextStyle 也用上 Roboto ——
    // 否则它们会落到引擎的测试字体（每个字形画成方块），点数字面全是豆腐块。
    // 真机上这就是平台默认字体，所以快照与真机一致。
    AppTheme.fontFamilyOverride = 'Roboto';
  });

  void setPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    tester.view.padding = const FakeViewPadding(top: 132, bottom: 78);
    addTearDown(tester.view.reset);
  }

  testWidgets('大厅快照', (WidgetTester tester) async {
    setPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeWithFonts(),
        home: const RepaintBoundary(
          key: ValueKey('lobby'),
          child: LobbyPage(),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('lobby'), 'lobby.png');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('斗地主牌桌快照', (WidgetTester tester) async {
    setPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeWithFonts(),
        home: const RepaintBoundary(
          key: ValueKey('table'),
          child: TablePage(kind: GameKind.douDiZhu),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('table'), 'table_doudizhu.png');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('斗地主选牌态快照', (WidgetTester tester) async {
    setPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeWithFonts(),
        home: const RepaintBoundary(
          key: ValueKey('table3'),
          child: TablePage(kind: GameKind.douDiZhu),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);

    // 选中 3 张牌，看抬起 + 高亮效果。
    // 注意：扇形叠压下牌的中心会被右边的牌盖住，要点**露出来的左上角**。
    final cards = find.byType(PlayingCardWidget);
    for (final idx in const [1, 2, 4]) {
      final target = cards.at(idx);
      final origin = tester.getTopLeft(target);
      await tester.tapAt(origin + const Offset(10, 14));
      await tester.pump(const Duration(milliseconds: 220));
    }
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('table3'), 'table_doudizhu_selected.png');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('三打哈牌桌快照', (WidgetTester tester) async {
    setPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeWithFonts(),
        home: const RepaintBoundary(
          key: ValueKey('table2'),
          child: TablePage(kind: GameKind.sanDaHa),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('table2'), 'table_sandaha.png');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
