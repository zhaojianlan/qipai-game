import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/profile_scope.dart';
import 'pages/lobby_page.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // **只做横屏**：手牌要"整齐地一直排开"才看得清。
  // 竖屏 360 逻辑宽排不下 17 张牌，横屏 780 宽可以几乎完全展开。
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  // 读本地存档（钱包 / 段位 / 已购商品 / 战绩）。
  // **不 await** —— 不阻塞首帧；读完后 ProfileScope 会 notifyListeners，
  // 大厅与牌桌上的 wallet chip 自动刷新。
  unawaited(ProfileScope.instance.load());

  runApp(const QiPaiApp());
}

/// 棋牌游戏客户端入口。
class QiPaiApp extends StatelessWidget {
  const QiPaiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '棋牌堂',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      // **不传 onStartGame** —— 用 LobbyPage 的默认路由：
      // 人机对战 → 本地牌桌；联网对战 → 局域网房间大厅（建/搜/加房）。
      home: const LobbyPage(),
    );
  }
}
