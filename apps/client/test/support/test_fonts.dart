import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 快照与几何测试共用的字体加载。
///
/// **为什么要自己做**：flutter_tester 不带系统字体：
/// - 默认字体是"每个字形一个方块"的测试字体 → 汉字、数字全是豆腐块，
///   而且**字形宽度也按 1em 算**，拿它量出来的文字宽度完全不准；
/// - MaterialIcons 也不带 → 图标渲染成方块。
///
/// 所以这里从 SDK 的 material_fonts + Windows 字体目录里手动注册。
const String testCjkFamily = 'CJK';

/// <family, 路径列表>。`flutter://material_fonts/xxx` 会被解析到 SDK 目录。
const Map<String, List<String>> testFontPlan = {
  'CJK': [
    'C:\\Windows\\Fonts\\Noto Sans SC.ttf',
    'C:\\Windows\\Fonts\\Dengb.ttf',
    'C:\\Windows\\Fonts\\simhei.ttf',
  ],
  // Material 的默认族 + App 回退链里的每个名字。
  // 真机上 App 不打包中文字体，靠系统字体回退渲染汉字；
  // 这里把中文字体注册到回退链的每个名字上，1:1 复现真机行为。
  'Roboto': [
    'flutter://material_fonts/roboto-regular.ttf',
    'flutter://material_fonts/roboto-bold.ttf',
    'flutter://material_fonts/roboto-medium.ttf',
    'C:\\Windows\\Fonts\\Noto Sans SC.ttf',
  ],
  'sans-serif': [
    'C:\\Windows\\Fonts\\Noto Sans SC.ttf',
  ],
  'Noto Sans CJK SC': [
    'C:\\Windows\\Fonts\\Noto Sans SC.ttf',
  ],
  'Source Han Sans SC': [
    'C:\\Windows\\Fonts\\Noto Sans SC.ttf',
  ],
  'PingFang SC': [
    'C:\\Windows\\Fonts\\Noto Sans SC.ttf',
  ],
  'Microsoft YaHei': [
    'C:\\Windows\\Fonts\\simhei.ttf',
  ],
  'HarmonyOS Sans SC': [
    'C:\\Windows\\Fonts\\Noto Sans SC.ttf',
  ],
  'MaterialIcons': [
    'flutter://material_fonts/materialicons-regular.otf',
  ],
};

String? _materialFontDir() {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null || root.isEmpty) return null;
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  return dir.existsSync() ? dir.path : null;
}

/// 注册测试字体。重复调用安全。
Future<void> loadTestFonts() async {
  final materialDir = _materialFontDir();
  for (final entry in testFontPlan.entries) {
    final loader = FontLoader(entry.key);
    var loaded = 0;
    for (final raw in entry.value) {
      final String path;
      if (raw.startsWith('flutter://material_fonts/')) {
        if (materialDir == null) continue;
        path = '$materialDir/${raw.split('/').last}';
      } else {
        path = raw;
      }
      final file = File(path);
      if (!file.existsSync()) continue;
      try {
        final bytes = await file.readAsBytes();
        loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
        loaded++;
      } catch (e) {
        // ignore: avoid_print
        print('[font] skip $path: $e');
      }
    }
    if (loaded > 0) {
      await loader.load();
      // ignore: avoid_print
      print('[font] family "${entry.key}": $loaded file(s)');
    }
  }
}
