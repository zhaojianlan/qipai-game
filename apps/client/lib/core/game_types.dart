export 'package:game_core/game_core.dart'
    show
        Card,
        Rank,
        Suit,
        Deck,
        Combo,
        ComboType,
        DouDiZhuComboParser,
        DouDiZhuEngine,
        DouDiZhuPlayerState,
        DouDiZhuRole,
        DouDiZhuPhase,
        DouDiZhuSettlement,
        PlayOutcome,
        SanDaHaCombo,
        SanDaHaComboType,
        SanDaHaComboParser,
        SanDaHaEngine,
        SanDaHaFollowChecker,
        SanDaHaPhase,
        SanDaHaPlayerState,
        SanDaHaResult,
        SanDaHaRole,
        SanDaHaSettlement,
        TrumpContext,
        DouDiZhuAi,
        AiDifficulty,
        SanDaHaAi,
        SanDaHaAiDifficulty;

import 'package:game_core/game_core.dart';

/// 游戏类型。
enum GameKind { douDiZhu, sanDaHa }

/// 对战模式。
enum BattleMode { ai, online }

extension GameKindX on GameKind {
  String get label => this == GameKind.douDiZhu ? '斗地主' : '三打哈';

  /// 该游戏的玩家人数。
  int get playerCount => this == GameKind.douDiZhu ? 3 : 4;
}

/// 客户端统一使用的牌类型别名。
///
/// Flutter 的 `material.dart` 也有一个 `Card`（卡片 widget），
/// 与 game_core 的扑克牌 `Card` 撞名。
/// 客户端统一用 `PlayingCard` 指代扑克牌，避免 import 冲突。
typedef PlayingCard = Card;

/// 客户端统一使用的点数、花色枚举别名。
typedef PlayingRank = Rank;
typedef PlayingSuit = Suit;
