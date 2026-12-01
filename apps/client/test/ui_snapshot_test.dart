import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lan_core/lan_core.dart';
import 'package:player_profile/player_profile.dart';
import 'package:qipai_client/core/game_types.dart';
import 'package:qipai_client/core/profile_scope.dart';
import 'package:qipai_client/net/game_client.dart';
import 'package:qipai_client/pages/lan_room_page.dart';
import 'package:qipai_client/pages/lan_table_page.dart';
import 'package:qipai_client/pages/lobby_page.dart';
import 'package:qipai_client/pages/shop_page.dart';
import 'package:qipai_client/pages/table_page.dart';
import 'package:qipai_client/pages/title_page.dart';
import 'package:qipai_client/theme/app_theme.dart';
import 'package:qipai_client/widgets/playing_card.dart';

import 'support/test_fonts.dart';

/// UI 快照工具：把**真实渲染结果**落成 PNG。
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
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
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
  print(
    '[snapshot] wrote ${out.path} '
    '(${(out.lengthSync() / 1024).toStringAsFixed(0)} KB)',
  );
}

/// 等待某个弹窗出现（最多等约 3 秒）。
///
/// **为什么要等**：结算 / 签到里都有一步「写档」是真实文件 I/O，
/// 在 widget test 的 fake async 里它不会自己完成 —— 必须把真实事件循环
/// 放出来跑，再 pump 一次让界面跟上。
Future<void> _waitForDialog(WidgetTester tester, String title) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    if (find.text(title).evaluate().isNotEmpty) {
      // 弹窗入场动画（淡入 + 缩放）走的是 fake clock，要把它推完，
      // 否则快照会拍到半透明的弹窗。
      await tester.pump(const Duration(milliseconds: 400));
      return;
    }
  }
  fail('弹窗「$title」没有出现');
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
    // **只做横屏**：App 锁 landscapeLeft/landscapeRight
    // 2340x1080 @3x = 780x360 逻辑像素
    tester.view.physicalSize = const Size(2340, 1080);
    tester.view.devicePixelRatio = 3.0;
    tester.view.padding = const FakeViewPadding(top: 0, right: 66, bottom: 18);
    addTearDown(tester.view.reset);
  }

  testWidgets('大厅快照', (WidgetTester tester) async {
    setPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeWithFonts(),
        home: const RepaintBoundary(key: ValueKey('lobby'), child: LobbyPage()),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('lobby'), 'lobby.png');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('大厅快照（已装备角色）', (WidgetTester tester) async {
    setPhone(tester);
    // 大厅右上角的头像显示当前装备的角色立绘（AI 生成的写实国潮半身像）。
    // 这里塞一份已装备角色的档案，让快照能看出真实效果。
    final original = ProfileScope.instance.profile;
    final p = PlayerProfile(userId: 'u_host', displayName: '本地玩家', score: 940);
    p.wallet.coins = 1260;
    p.wallet.points = 85;
    p.ownedItemIds.add('char_moyi_ke');
    p.equippedCharacterId = 'char_moyi_ke';
    ProfileScope.instance.replace(p);
    addTearDown(() => ProfileScope.instance.replace(original));

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeWithFonts(),
        home: const RepaintBoundary(
          key: ValueKey('lobbyEquipped'),
          child: LobbyPage(),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('lobbyEquipped'), 'lobby_equipped.png');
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
    await _snap(
      tester,
      const ValueKey('table3'),
      'table_doudizhu_selected.png',
    );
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

  testWidgets('局域网搜索页快照', (WidgetTester tester) async {
    setPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeWithFonts(),
        home: const RepaintBoundary(
          key: ValueKey('lanSearch'),
          child: LanRoomPage(
            autoDiscover: false,
            initialRooms: [
              LanRoomInfo(
                roomId: 'lan_demo_1',
                roomName: '老王的茶馆',
                kind: 'douDiZhu',
                hostName: '阿强',
                port: 45456,
                players: 2,
                maxPlayers: 3,
                hostIp: '192.168.1.5',
              ),
              LanRoomInfo(
                roomId: 'lan_demo_2',
                roomName: '雀友三缺一',
                kind: 'sanDaHa',
                hostName: '老李',
                port: 45456,
                players: 3,
                maxPlayers: 4,
                hostIp: '192.168.1.9',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('lanSearch'), 'lan_search.png');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('局域网房间座位板快照', (WidgetTester tester) async {
    setPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeWithFonts(),
        home: const RepaintBoundary(
          key: ValueKey('lanRoom'),
          child: LanRoomPage(
            autoDiscover: false,
            initialRoom: LanRoomState(
              roomId: 'lan_demo_1',
              kind: 'douDiZhu',
              roomName: '老王的茶馆',
              hostId: 'u_host',
              mySeat: 0,
              canStart: true,
              phase: 'waiting',
              seats: [
                LanSeatInfo(
                  seatIndex: 0,
                  userId: 'u_host',
                  name: '本地玩家',
                  isBot: false,
                  isHost: true,
                  ready: true,
                  online: true,
                ),
                LanSeatInfo(
                  seatIndex: 1,
                  userId: '',
                  name: '电脑玩家',
                  isBot: true,
                  isHost: false,
                  ready: true,
                  online: true,
                ),
                LanSeatInfo(
                  seatIndex: 2,
                  userId: 'u_guest',
                  name: '阿强',
                  isBot: false,
                  isHost: false,
                  ready: true,
                  online: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('lanRoom'), 'lan_room.png');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('局域网对局牌桌快照', (WidgetTester tester) async {
    setPhone(tester);
    // 不连真服务器：只用来订阅消息流，状态由 initialState 提供
    final client = GameClient(baseUrl: 'ws://127.0.0.1:1/ws');
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeWithFonts(),
        home: RepaintBoundary(
          key: const ValueKey('lanTable'),
          child: LanTablePage(
            client: client,
            kind: GameKind.douDiZhu,
            roomName: '老王的茶馆',
            initialState: _fakeDouDiZhuState(),
          ),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('lanTable'), 'lan_table.png');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('商城快照', (WidgetTester tester) async {
    setPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeWithFonts(),
        home: RepaintBoundary(
          key: const ValueKey('shop'),
          child: ShopPage(profile: _fakeProfile()),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('shop'), 'shop.png');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('商城快照（角色页）', (WidgetTester tester) async {
    setPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeWithFonts(),
        home: RepaintBoundary(
          key: const ValueKey('shopChars'),
          child: ShopPage(profile: _fakeProfile()),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);
    // 切到「角色」分类 —— 4 位角色的立绘
    await tester.tap(find.text('角色'));
    await tester.pump();
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('shopChars'), 'shop_chars.png');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('头衔页快照', (WidgetTester tester) async {
    setPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeWithFonts(),
        home: RepaintBoundary(
          key: const ValueKey('titles'),
          child: TitlePage(profile: _fakeProfile()),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('titles'), 'titles.png');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('每日签到面板快照', (WidgetTester tester) async {
    setPhone(tester);
    // 造一个「已连签 3 天、今天还没领」的档案 —— 面板里才有中段阶梯可看，
    // 第 1~3 天是已领、第 4 天是今天。
    final original = ProfileScope.instance.profile;
    final p = PlayerProfile(userId: 'u_host', displayName: '本地玩家', score: 940);
    p.wallet.coins = 1260;
    p.wallet.points = 85;
    p.dailyStreak = 3;
    p.lastDailyClaimDate = PlayerProfile.dateKey(
      DateTime.now().subtract(const Duration(days: 1)),
    );
    ProfileScope.instance.replace(p);
    addTearDown(() => ProfileScope.instance.replace(original));

    await tester.pumpWidget(
      // **RepaintBoundary 必须包在 MaterialApp 外面**：签到面板是
      // Navigator overlay 里的弹窗，包在 home 里的话快照拍不到它。
      RepaintBoundary(
        key: const ValueKey('dailyLogin'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: _themeWithFonts(),
          home: const LobbyPage(),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);

    await tester.tap(find.byKey(const ValueKey('dailyLoginEntry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('dailyLogin'), 'daily_login.png');
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('结算明细面板快照', (WidgetTester tester) async {
    setPhone(tester);
    // 造一个「连胜 2 场、系统池有 60 币」的档案 ——
    // 这局赢下来会同时触发 3 连胜奖励与系统池返还，明细面板才有看头。
    final original = ProfileScope.instance.profile;
    final p = PlayerProfile(userId: 'u_host', displayName: '本地玩家', score: 940);
    p.wallet.coins = 1260;
    p.wallet.points = 85;
    p.winStreak = 2;
    p.systemPool = 60;
    ProfileScope.instance.replace(p);
    addTearDown(() => ProfileScope.instance.replace(original));

    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('settlement'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: _themeWithFonts(),
          home: const TablePage(kind: GameKind.douDiZhu),
        ),
      ),
    );
    await tester.pump();
    await _settleWithAssets(tester);

    // 本地演示牌桌的胜负判定是「把手牌出完」—— 选满 17 张打出去即通关。
    final cards = find.byType(PlayingCardWidget);
    expect(cards, findsNWidgets(17));
    for (var i = 0; i < 17; i++) {
      final target = cards.at(i);
      // 牌是水平直排且互相叠压，只有左上角是露出来的可点区域。
      final origin = tester.getTopLeft(target);
      await tester.tapAt(origin + const Offset(10, 14));
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('已选 17 张'), findsOneWidget);

    await tester.tap(find.text('出牌'));
    await tester.pump();
    // 结算里有一步「写档」是**真实文件 I/O**：在 widget test 的 fake async 里
    // 它要靠真实事件循环才跑得完，所以循环给时间 + pump，直到结算弹窗出现。
    await _waitForDialog(tester, '本局获胜');
    await _settleWithAssets(tester);
    await _snap(tester, const ValueKey('settlement'), 'settlement.png');
  }, timeout: const Timeout(Duration(minutes: 3)));
}

/// 造一个「我当地主、轮到我出牌」的斗地主牌局状态（与服务端下发的格式一致）。
Map<String, dynamic> _fakeDouDiZhuState() {
  List<Map<String, dynamic>> cards(List<List<int>> raw) => [
    for (final item in raw) {'r': item[0], 's': item[1], 'c': 0},
  ];

  // 我的手牌 17 张（3~2 各一张 + 一对 5 + 王）
  final myHand = <List<int>>[
    [0, 0],
    [1, 1],
    [2, 2],
    [3, 3],
    [4, 0],
    [4, 1],
    [5, 2],
    [6, 3],
    [7, 0],
    [8, 1],
    [9, 2],
    [10, 3],
    [11, 0],
    [12, 1],
    [13, 0],
    [14, 0],
    [0, 1],
  ];

  return {
    'roomId': 'lan_demo_1',
    'kind': 'douDiZhu',
    'phase': 'playing',
    'currentSeat': 0,
    'mySeat': 0,
    'seats': [
      {
        'seatIndex': 0,
        'playerId': 'u_host',
        'userId': 'u_host',
        'name': '本地玩家',
        'isBot': false,
        'isHost': true,
        'online': true,
        'handSize': 17,
        'role': '地主',
        'roleCode': 'landlord',
        'bid': 3,
      },
      {
        'seatIndex': 1,
        'playerId': 'u_guest',
        'userId': 'u_guest',
        'name': '阿强',
        'isBot': false,
        'isHost': false,
        'online': true,
        'handSize': 14,
        'role': '农民',
        'roleCode': 'farmer',
        'bid': 0,
      },
      {
        'seatIndex': 2,
        'playerId': '',
        'userId': '',
        'name': '电脑玩家',
        'isBot': true,
        'isHost': false,
        'online': true,
        'handSize': 11,
        'role': '农民',
        'roleCode': 'farmer',
        'bid': 0,
      },
    ],
    'myHand': cards(myHand),
    'lastPlayed': cards([
      [5, 0],
      [6, 1],
      [7, 2],
    ]),
    'lastPlayedSeat': 2,
    'bottomCards': cards([
      [8, 0],
      [9, 3],
      [10, 1],
    ]),
    'winnerId': null,
    'settlement': null,
    'landlordId': 'u_host',
    'landlordSeat': 0,
  };
}

/// 造一个「有一定余额、已经有点段位分」的档案。
PlayerProfile _fakeProfile() {
  final p = PlayerProfile(userId: 'u_host', displayName: '本地玩家', score: 940);
  p.wallet.coins = 1260;
  p.wallet.points = 85;
  p.stats.gamesPlayed = 12;
  p.stats.gamesWon = 7;
  p.ownedItemIds.add('outfit_yunwen_jinpao');
  p.equippedOutfitIds.add('outfit_yunwen_jinpao');
  return p;
}
