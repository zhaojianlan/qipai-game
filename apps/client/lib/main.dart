import 'package:flutter/material.dart';

import 'core/game_types.dart';
import 'pages/lobby_page.dart';
import 'pages/table_page.dart';
import 'theme/app_theme.dart';

void main() {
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
      home: const LobbyPage(
        onStartGame: _onStartGame,
      ),
    );
  }
}

/// 大厅入口回调。
///
/// 人机对战 → 进入本地牌桌（AI 由 game_core 驱动）
/// 联网对战 → 连接服务端 → 加入房间 → 进入牌桌
void _onStartGame(GameKind kind, BattleMode mode) {
  debugPrint('开始游戏: ${kind.label} / ${mode.name}');
  // TODO(M3/M4): 接入网络层后，这里改为路由到 TablePage 并注入控制器
}
