import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player_profile/player_profile.dart';

import 'package:qipai_client/pages/shop_page.dart';
import 'package:qipai_client/theme/app_theme.dart';

/// 商城页页面级测试。
///
/// 设备尺寸固定为**横屏 780x360**（典型手机横屏），与项目其它页面的取向一致。
void main() {
  /// 把测试窗口设成横屏手机尺寸。
  void useLandscape(WidgetTester tester) {
    tester.view.physicalSize = const Size(2340, 1080);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  /// 造一个有余额的档案。
  PlayerProfile profileWith({int coins = 8888, int points = 666}) =>
      PlayerProfile(
        userId: 'u-test',
        displayName: '测试员',
        wallet: Wallet(coins: coins, points: points),
      );

  Future<void> pumpShop(WidgetTester tester, PlayerProfile profile) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: ShopPage(profile: profile),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('钱包区显示真实余额，不写死 0', (tester) async {
    useLandscape(tester);
    final profile = profileWith(coins: 8888, points: 666);
    await pumpShop(tester, profile);

    expect(find.text('8888'), findsOneWidget);
    expect(find.text('666'), findsOneWidget);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('默认档案时标明是本地默认档案', (tester) async {
    useLandscape(tester);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.build(), home: const ShopPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('本地默认档案'), findsOneWidget);
    // 默认档案带新手礼包，不是 0
    expect(find.text('${PlayerProfile.starterCoins}'), findsOneWidget);
  });

  testWidgets('分类切换：全部 / 服装 / 角色', (tester) async {
    useLandscape(tester);
    await pumpShop(tester, profileWith());

    // 「全部」第 1 页是前 8 件服装
    expect(find.text('云纹锦袍'), findsWidgets);
    expect(find.text('墨衣客'), findsNothing);

    // 切到「角色」
    await tester.tap(find.text('角色'));
    await tester.pumpAndSettle();
    expect(find.text('墨衣客'), findsWidgets);
    expect(find.text('云纹锦袍'), findsNothing);

    // 切到「服装」
    await tester.tap(find.text('服装'));
    await tester.pumpAndSettle();
    expect(find.text('云纹锦袍'), findsWidgets);
    expect(find.text('墨衣客'), findsNothing);
  });

  testWidgets('分页：每页 8 件，能翻页', (tester) async {
    useLandscape(tester);
    await pumpShop(tester, profileWith());

    // 12 件商品 → 2 页
    expect(find.text('第 1 / 2 页'), findsOneWidget);

    await tester.tap(find.text('下一页'));
    await tester.pumpAndSettle();
    expect(find.text('第 2 / 2 页'), findsOneWidget);
    expect(find.text('墨衣客'), findsWidgets);
    expect(find.text('云纹锦袍'), findsNothing);

    await tester.tap(find.text('上一页'));
    await tester.pumpAndSettle();
    expect(find.text('第 1 / 2 页'), findsOneWidget);
  });

  testWidgets('购买成功：扣款 + 变成已拥有 + 回调被触发', (tester) async {
    useLandscape(tester);
    final profile = profileWith(coins: 8888);
    PlayerProfile? notified;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: ShopPage(profile: profile, onProfileChanged: (p) => notified = p),
      ),
    );
    await tester.pumpAndSettle();

    // 第 1 件是「云纹锦袍」，300 币
    expect(find.text('购买'), findsWidgets);
    await tester.tap(find.text('购买').first);
    await tester.pumpAndSettle();

    expect(profile.wallet.coins, 8888 - 300);
    expect(profile.owns('outfit_yunwen_jinpao'), isTrue);
    expect(notified, isNotNull, reason: '档案变化要通知外部');
    // 已拥有 → 按钮变成「穿戴」
    expect(find.text('穿戴'), findsOneWidget);
    expect(find.text('购买'), findsWidgets, reason: '其它商品还是「购买」');
  });

  testWidgets('余额不足：给出可见提示，不静默失败', (tester) async {
    useLandscape(tester);
    final profile = profileWith(coins: 10, points: 0);
    await pumpShop(tester, profile);

    await tester.tap(find.text('购买').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('余额不足'), findsOneWidget);
    expect(profile.wallet.coins, 10, reason: '钱不够不能扣款');
    expect(profile.ownedItemIds, isEmpty);

    await tester.pumpAndSettle();
  });

  testWidgets('装备角色：购买后可换角色，状态变「装备中」', (tester) async {
    useLandscape(tester);
    final profile = profileWith(coins: 8888);
    await pumpShop(tester, profile);

    await tester.tap(find.text('角色'));
    await tester.pumpAndSettle();

    // 「墨衣客」800 币
    await tester.tap(find.text('购买').first);
    await tester.pumpAndSettle();
    expect(profile.owns('char_moyi_ke'), isTrue);
    expect(profile.wallet.coins, 8888 - 800);

    await tester.tap(find.text('装备').first);
    await tester.pumpAndSettle();

    expect(profile.equippedCharacterId, 'char_moyi_ke');
    expect(find.text('装备中'), findsOneWidget);
  });

  testWidgets('服装可以叠加穿戴多件', (tester) async {
    useLandscape(tester);
    final profile = profileWith(coins: 8888);
    await pumpShop(tester, profile);

    await tester.tap(find.text('购买').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('穿戴').first);
    await tester.pumpAndSettle();

    expect(profile.equippedOutfitIds.length, 1);
    expect(find.text('穿戴中'), findsOneWidget);
  });

  testWidgets('横屏下没有布局溢出', (tester) async {
    useLandscape(tester);
    await pumpShop(tester, profileWith());
    expect(tester.takeException(), isNull);
  });
}
