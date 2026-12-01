/// 棋牌游戏规则引擎公共导出。
///
/// 客户端（Flutter App）与服务端（Dart）都只依赖这一个入口，
/// 保证规则判定逻辑**只有一份实现**，杜绝两端分叉。
library game_core;

export 'src/cards/card.dart';
export 'src/doudizhu/combo.dart';
export 'src/doudizhu/engine.dart';
export 'src/sandaha/combo.dart';
export 'src/sandaha/engine.dart';
export 'src/sandaha/follow.dart';
export 'src/ai/doudizhu_ai.dart';
export 'src/ai/sandaha_ai.dart';
