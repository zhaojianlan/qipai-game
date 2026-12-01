import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player_profile/player_profile.dart';

import 'package:qipai_client/pages/title_page.dart';
import 'package:qipai_client/theme/app_theme.dart';

/// 头衔页页面级测试。
///
/// 设备尺寸固定为**横屏 780x360**（典型手机横屏）。
void main() {
  /// 把测试窗口设成横屏手机尺寸。
  void useLandscape(WidgetTester tester) {
    tester.view.physicalSize = const Size(2340, 1080);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  /// 造一个指定段位分的档案。
  PlayerProfile profileWithScore(int score) =>
      PlayerProfile(userId: 'u-test', displayName: '测试员', score: score);

  Future<void> pumpTitle(WidgetTester tester, PlayerProfile profile) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: TitlePage(profile: profile),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('展示当前段位名、描述与当前分数', (tester) async {
    useLandscape(tester);
    await pumpTitle(tester, profileWithScore(1850));

    // 1850 分 → 铂金（阈值 1800）
    expect(find.text('铂金'), findsWidgets);
    expect(find.text('当前 1850 分'), findsOneWidget);
    expect(find.text('技高一筹 · 掌控牌桌'), findsWidgets);
  });

  testWidgets('分数不到就是低档', (tester) async {
    useLandscape(tester);
    await pumpTitle(tester, profileWithScore(0));

    expect(find.text('青铜'), findsWidgets);
    expect(find.text('当前 0 分'), findsOneWidget);
    expect(find.text('距离下一档还差 300 分'), findsOneWidget);
  });

  testWidgets('满级时提示已达最高段位', (tester) async {
    useLandscape(tester);
    await pumpTitle(tester, profileWithScore(12000));

    expect(find.text('传说王者'), findsWidgets);
    expect(find.text('已达最高段位'), findsOneWidget);
  });

  testWidgets('阶梯列表分页：每页 5 档，能翻页', (tester) async {
    useLandscape(tester);
    await pumpTitle(tester, profileWithScore(1850));

    // 8 档 → 2 页
    expect(find.text('第 1 / 2 页 · 共 8 档'), findsOneWidget);
    expect(find.text('钻石'), findsWidgets);
    expect(find.text('荣耀王者'), findsNothing);

    await tester.tap(find.text('下一页'));
    await tester.pumpAndSettle();
    expect(find.text('第 2 / 2 页 · 共 8 档'), findsOneWidget);
    expect(find.text('荣耀王者'), findsWidgets);
    expect(find.text('钻石'), findsNothing);

    await tester.tap(find.text('上一页'));
    await tester.pumpAndSettle();
    expect(find.text('第 1 / 2 页 · 共 8 档'), findsOneWidget);
  });

  testWidgets('每档显示所需分数与状态', (tester) async {
    useLandscape(tester);
    await pumpTitle(tester, profileWithScore(1850));

    expect(find.text('0 分'), findsOneWidget); // 青铜
    expect(find.text('300 分'), findsOneWidget); // 白银
    expect(find.text('3200 分'), findsOneWidget); // 钻石
    expect(find.text('当前段位'), findsOneWidget);
    expect(find.text('未达成'), findsOneWidget);
    expect(find.text('已达成'), findsNWidgets(3)); // 青铜 / 白银 / 黄金
  });

  testWidgets('本地默认档案时标明来源', (tester) async {
    useLandscape(tester);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.build(), home: const TitlePage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('本地默认档案'), findsOneWidget);
    expect(find.text('青铜'), findsWidgets);
  });

  testWidgets('横屏下没有布局溢出', (tester) async {
    useLandscape(tester);
    await pumpTitle(tester, profileWithScore(1850));
    expect(tester.takeException(), isNull);
  });
}
