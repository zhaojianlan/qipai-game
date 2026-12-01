import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:qipai_client/core/game_types.dart';
import 'package:qipai_client/widgets/playing_card.dart';

/// 花色矢量绘制的像素级测试。
///
/// **为什么必须做像素测试**：花色的"柄"（♠ 的花梗、♣ 的花梗）是和主体
/// **绕行方向相反**的子路径。如果用 `addPath` 合成一条 Path 再 fill，
/// nonZero 填充规则会把重叠处算成 winding=0 → **花柄被挖空**，
/// 黑桃会渲染成一颗心。这种 bug 看路径代码是看不出来的，只能看像素。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 把花色画到白底上，返回每个扫描行的暗像素数量。
  Future<List<int>> scanRows(Suit suit) async {
    const w = 100.0;
    const h = 100.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    // 花色路径以**原点**为中心，调用方负责 translate
    canvas.translate(w / 2, h / 2);
    CardSuits.draw(
      canvas,
      Paint()..color = const Color(0xFF000000),
      suit,
      90,
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(w.toInt(), h.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    final bytes = data!.buffer.asUint8List();

    final rows = List<int>.filled(h.toInt(), 0);
    for (var y = 0; y < h.toInt(); y++) {
      for (var x = 0; x < w.toInt(); x++) {
        final i = (y * w.toInt() + x) * 4;
        if (bytes[i] < 128) rows[y]++;
      }
    }
    return rows;
  }

  test('四种花色都画得出来', () async {
    for (final suit in Suit.values) {
      final rows = await scanRows(suit);
      final total = rows.fold<int>(0, (a, b) => a + b);
      expect(total, greaterThan(300),
          reason: '$suit 花色几乎没画出来（暗像素 $total）');
    }
  });

  test('黑桃与梅花的花柄没被挖空', () async {
    // 花柄在形状底部：归一化 y ∈ [0.28, 0.5] → 画布上大约 y ∈ 72..95
    for (final suit in const [Suit.spade, Suit.club]) {
      final rows = await scanRows(suit);
      final bottom = rows.sublist(70, 100).fold<int>(0, (a, b) => a + b);
      expect(bottom, greaterThan(5),
          reason: '$suit 的花柄被 nonZero 填充规则挖空了（底部暗像素 $bottom）');
    }
  });

  test('红桃与方块底部收尖（没有多出来的柄）', () async {
    for (final suit in const [Suit.heart, Suit.diamond]) {
      final rows = await scanRows(suit);
      final bottom = rows.sublist(92, 100).fold<int>(0, (a, b) => a + b);
      expect(bottom, lessThan(40),
          reason: '$suit 底部不该有粗柄（暗像素 $bottom）');
    }
  });
}
