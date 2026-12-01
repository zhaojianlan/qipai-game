import '../cards/card.dart';
import 'combo.dart';

/// 斗地主角色。
enum DouDiZhuRole {
  landlord('地主'),
  farmer('农民');

  const DouDiZhuRole(this.label);
  final String label;
}

/// 斗地主游戏阶段。
enum DouDiZhuPhase {
  bidding('叫地主'),
  playing('出牌'),
  finished('结束');

  const DouDiZhuPhase(this.label);
  final String label;
}

/// 单个玩家的状态。
class DouDiZhuPlayerState {
  DouDiZhuPlayerState({
    required this.playerId,
    required this.name,
    this.role = DouDiZhuRole.farmer,
    required List<Card> hand,
    this.bid = 0,
  }) : _hand = List.of(hand);

  final String playerId;
  final String name;
  DouDiZhuRole role;

  /// 手牌（服务端保存真实手牌；客户端只收到自己的）。
  final List<Card> _hand;

  int bid;

  List<Card> get hand => List.unmodifiable(_hand);
  int get handSize => _hand.length;
  bool get isEmpty => _hand.isEmpty;

  void removeCards(Iterable<Card> cards) {
    final set = cards.toSet();
    _hand.removeWhere((c) => set.contains(c));
  }

  void addCards(Iterable<Card> cards) {
    _hand.addAll(cards);
    _hand.sort();
  }
}

/// 斗地主牌局状态机。
///
/// 纯 Dart、零 IO —— 同一份代码跑在客户端（本地人机）与服务端（联网权威裁决）。
class DouDiZhuEngine {
  DouDiZhuEngine({
    required List<DouDiZhuPlayerState> players,
    required this.landlordId,
    required List<Card> bottomCards,
    int currentSeat = 0,
  })  : assert(players.length == 3, '斗地主为三人游戏'),
        _players = List.of(players),
        _bottomCards = List.of(bottomCards),
        _currentSeat = currentSeat;

  final List<DouDiZhuPlayerState> _players;
  final List<Card> _bottomCards;

  /// 地主的 playerId。
  final String landlordId;

  int _currentSeat;

  DouDiZhuPhase _phase = DouDiZhuPhase.playing;
  Combo? _lastCombo;
  int? _lastComboSeat;
  List<Card> _lastPlayed = const [];

  List<DouDiZhuPlayerState> get players => List.unmodifiable(_players);
  List<Card> get bottomCards => List.unmodifiable(_bottomCards);
  DouDiZhuPhase get phase => _phase;
  Combo? get lastCombo => _lastCombo;
  int? get lastComboSeat => _lastComboSeat;
  List<Card> get lastPlayed => List.unmodifiable(_lastPlayed);

  DouDiZhuPlayerState get currentPlayer => _players[_currentSeat];
  int get currentSeat => _currentSeat;

  DouDiZhuPlayerState playerById(String id) =>
      _players.firstWhere((p) => p.playerId == id);

  /// 校验一次出牌是否合法；合法则返回解析结果，非法返回 null。
  ///
  /// 服务端必须调用此方法做权威裁决，不能信任客户端的判定。
  Combo? validatePlay({
    required int seat,
    required List<Card> cards,
  }) {
    if (_phase != DouDiZhuPhase.playing) return null;
    if (seat != _currentSeat) return null;

    final player = _players[seat];
    // 每张牌都必须在手里（防作弊：客户端伪造手牌）
    final handSet = player.hand.toSet();
    for (final c in cards) {
      if (!handSet.contains(c)) return null;
    }

    final combo = const DouDiZhuComboParser().parse(cards);
    if (combo == null) return null;

    final lead = _lastCombo;
    // 首家出牌自由出；跟牌必须能压
    if (lead != null && !const DouDiZhuComboParser().canBeat(combo, lead)) {
      return null;
    }
    return combo;
  }

  /// 执行出牌。调用前应先 [validatePlay] 校验。
  ///
  /// 返回本次出牌的结果；非法出牌返回 null 且不改变状态。
  PlayOutcome? play(int seat, List<Card> cards) {
    final combo = validatePlay(seat: seat, cards: cards);
    if (combo == null) return null;

    final player = _players[seat];
    player.removeCards(cards);

    final isWinner = player.handSize == 0;
    _lastCombo = combo;
    _lastComboSeat = seat;
    _lastPlayed = List.of(cards);

    if (isWinner) {
      // 有人出完牌 → 牌局结束，立即进入结算
      _phase = DouDiZhuPhase.finished;
    } else {
      _currentSeat = (seat + 1) % 3;
    }

    return PlayOutcome(
      seat: seat,
      cards: List.of(cards),
      combo: combo,
      winnerId: isWinner ? player.playerId : null,
    );
  }

  /// 不出（pass）。
  ///
  /// 规则：只有两家都 pass，本轮才结束，由最后出牌者重新领出。
  bool pass(int seat) {
    if (_phase != DouDiZhuPhase.playing) return false;
    if (seat != _currentSeat) return false;
    // 首家不能 pass
    if (_lastCombo == null) return false;

    _currentSeat = (seat + 1) % 3;
    // 轮回到最后出牌者 → 本轮结束，清空上家
    if (_currentSeat == _lastComboSeat) {
      _lastCombo = null;
      _lastPlayed = const [];
    }
    return true;
  }

  /// 结算：返回每个玩家的胜负与得分。
  DouDiZhuSettlement settle() {
    final landlord = _players.firstWhere((p) => p.role == DouDiZhuRole.landlord);
    final landlordWon = landlord.handSize == 0;
    _phase = DouDiZhuPhase.finished;

    final results = <String, bool>{}; // playerId -> 是否获胜
    var landlordScore = 0;
    for (final p in _players) {
      final won = p.role == DouDiZhuRole.landlord ? landlordWon : !landlordWon;
      results[p.playerId] = won;
      if (p.role == DouDiZhuRole.landlord) {
        landlordScore = won ? 1 : -1;
      }
    }
    return DouDiZhuSettlement(
      landlordId: landlord.playerId,
      landlordWon: landlordWon,
      landlordScore: landlordScore,
      results: results,
    );
  }
}

/// 一次出牌的结果。
class PlayOutcome {
  const PlayOutcome({
    required this.seat,
    required this.cards,
    required this.combo,
    this.winnerId,
  });

  final int seat;
  final List<Card> cards;
  final Combo combo;
  final String? winnerId;
}

/// 斗地主结算。
class DouDiZhuSettlement {
  const DouDiZhuSettlement({
    required this.landlordId,
    required this.landlordWon,
    required this.landlordScore,
    required this.results,
  });

  final String landlordId;
  final bool landlordWon;

  /// 地主得分：胜 +1，负 -1。
  final int landlordScore;

  /// playerId → 是否获胜。
  final Map<String, bool> results;
}
