import '../cards/card.dart';
import 'combo.dart';
import 'follow.dart';

/// 三打哈阶段。
enum SanDaHaPhase {
  bidding('叫分'),
  declaringTrump('亮主/抠底'),
  playing('出牌'),
  settling('计分'),
  finished('结束');

  const SanDaHaPhase(this.label);
  final String label;
}

/// 三打哈角色。
enum SanDaHaRole {
  dealer('庄家'),
  farmer('闲家');

  const SanDaHaRole(this.label);
  final String label;
}

/// 叫分结果档位（按闲家得分与庄分比较）。
enum SanDaHaResult {
  clearLight('清光'), // 得分 0
  smallLight('小光'), // 得分 < 30
  keepDealer('保庄'), // 30 ≤ 得分 < 庄分
  crossDealer('跨庄'), // 庄分 ≤ 得分 < 庄分+40
  smallOver('小倒'), // 庄分+40 ≤ 得分 < 庄分+70
  bigOver('大倒'); // 得分 ≥ 庄分+70

  const SanDaHaResult(this.label);
  final String label;
}

/// 三打哈玩家状态。
class SanDaHaPlayerState {
  SanDaHaPlayerState({
    required this.playerId,
    required this.name,
    required List<Card> hand,
    this.role = SanDaHaRole.farmer,
    this.bid = 0,
  }) : _hand = List.of(hand);

  final String playerId;
  final String name;
  SanDaHaRole role;
  int bid;

  final List<Card> _hand;

  List<Card> get hand => List.unmodifiable(_hand);
  int get handSize => _hand.length;

  /// 已抓到的分牌累计分。
  int capturedScore = 0;

  void removeCards(Iterable<Card> cards) {
    final set = cards.toSet();
    _hand.removeWhere((c) => set.contains(c));
  }

  void addCards(Iterable<Card> cards) => _hand.addAll(cards);
}

/// 三打哈牌局状态机。
///
/// 阶段：发牌 → 叫分 → 亮主/抠底 → 出牌 → 计分
class SanDaHaEngine {
  SanDaHaEngine({
    required List<SanDaHaPlayerState> players,
    required this.dealerSeat,
    required List<Card> bottomCards,
    this.dealerScore = 80,
  })  : assert(players.length == 4, '三打哈为四人游戏'),
        _players = List.of(players),
        _bottomCards = List.of(bottomCards);

  final List<SanDaHaPlayerState> _players;
  final List<Card> _bottomCards;

  /// 庄家座位。
  final int dealerSeat;

  /// 庄分（叫分时的承诺分，默认 80 最高档）。
  final int dealerScore;

  SanDaHaPhase _phase = SanDaHaPhase.bidding;
  TrumpContext _trump = const TrumpContext();
  int _currentSeat = 0;

  SanDaHaCombo? _lastCombo;
  int? _lastComboSeat;
  List<Card> _lastPlayed = const [];

  /// 本轮各玩家是否已 pass。
  final Set<int> _passed = {};

  List<SanDaHaPlayerState> get players => List.unmodifiable(_players);
  List<Card> get bottomCards => List.unmodifiable(_bottomCards);
  SanDaHaPhase get phase => _phase;
  TrumpContext get trump => _trump;
  int get currentSeat => _currentSeat;
  SanDaHaCombo? get lastCombo => _lastCombo;
  int? get lastComboSeat => _lastComboSeat;
  List<Card> get lastPlayed => List.unmodifiable(_lastPlayed);
  int get dealerScoreTarget => dealerScore;

  SanDaHaPlayerState get currentPlayer => _players[_currentSeat];
  SanDaHaPlayerState get dealer => _players[dealerSeat];

  SanDaHaPlayerState playerById(String id) =>
      _players.firstWhere((p) => p.playerId == id);

  /// 叫分阶段处理一次叫分。
  ///
  /// [bid] 为 0 表示不叫；否则为 5 的倍数且需低于当前最高叫分。
  bool callBid(int seat, int bid) {
    if (_phase != SanDaHaPhase.bidding) return false;
    if (seat != _currentSeat) return false;

    final currentMax = _players.fold<int>(0, (m, p) => p.bid > m ? p.bid : m);
    if (bid != 0) {
      if (bid % 5 != 0) return false;
      if (bid > 80) return false;
      // 必须低于当前最高叫分（首次叫分除外）
      if (currentMax > 0 && bid >= currentMax) return false;
      _players[seat].bid = bid;
    }

    _currentSeat = (seat + 1) % 4;
    // 四家都叫完 → 进入亮主阶段
    if (_currentSeat == 0) {
      _phase = SanDaHaPhase.declaringTrump;
    }
    return true;
  }

  /// 庄家亮主。
  ///
  /// [trumpSuit] 为 null 表示不亮主（四色皆副）。
  /// [keepBottom] 为 true 表示保留底牌不换。
  bool declareTrump({Suit? trumpSuit, bool keepBottom = false}) {
    if (_phase != SanDaHaPhase.declaringTrump) return false;
    _trump = TrumpContext(trumpSuit: trumpSuit);

    if (!keepBottom) {
      // 抠底：底牌加入手牌
      final d = dealer;
      d.addCards(_bottomCards);
    }
    _phase = SanDaHaPhase.playing;
    _currentSeat = dealerSeat;
    return true;
  }

  /// 校验一次出牌是否合法。
  SanDaHaCombo? validatePlay({
    required int seat,
    required List<Card> cards,
  }) {
    if (_phase != SanDaHaPhase.playing) return null;
    if (seat != _currentSeat) return null;

    final player = _players[seat];
    final handSet = player.hand.toSet();
    for (final c in cards) {
      if (!handSet.contains(c)) return null;
    }

    final parser = SanDaHaComboParser(_trump);
    final combo = parser.parse(cards);
    if (combo == null) return null;

    final checker = SanDaHaFollowChecker(_trump);
    final res = checker.check(
      lead: _lastCombo,
      hand: player.hand,
      play: combo,
    );
    if (!res.ok) return null;
    return combo;
  }

  /// 执行出牌。
  SanDaHaPlayOutcome? play(int seat, List<Card> cards) {
    final combo = validatePlay(seat: seat, cards: cards);
    if (combo == null) return null;

    final player = _players[seat];
    player.removeCards(cards);

    // 记分：本轮出的分牌计入出牌者（赢家）
    var trickScore = 0;
    for (final c in cards) {
      trickScore += c.scoreValue;
    }

    _lastCombo = combo;
    _lastComboSeat = seat;
    _lastPlayed = List.of(cards);
    _passed.clear();

    final isWinner = player.handSize == 0;
    if (isWinner) {
      // 有人出完牌 → 牌局结束，进入结算
      _phase = SanDaHaPhase.finished;
    } else {
      _currentSeat = (seat + 1) % 4;
    }

    return SanDaHaPlayOutcome(
      seat: seat,
      cards: List.of(cards),
      combo: combo,
      trickScore: trickScore,
      winnerId: isWinner ? player.playerId : null,
    );
  }

  /// 不出（pass）。
  bool pass(int seat) {
    if (_phase != SanDaHaPhase.playing) return false;
    if (seat != _currentSeat) return false;
    if (_lastCombo == null) return false;

    _passed.add(seat);
    _currentSeat = (seat + 1) % 4;

    // 三家都 pass → 本轮结束，最后出牌者重新领出
    if (_passed.length >= 3 && _lastComboSeat != null) {
      _currentSeat = _lastComboSeat!;
      _lastCombo = null;
      _lastPlayed = const [];
      _passed.clear();
    }
    return true;
  }

  /// 计算分牌总分（不含底牌）。
  int get capturedScore {
    var total = 0;
    for (final p in _players) {
      total += p.capturedScore;
    }
    return total;
  }

  /// 计分。
  ///
  /// 规则：
  /// - 闲家得分 ≥ 庄分 → 庄家下庄；超过庄分 40 分为小光，超过 70 分为大光
  /// - 闲家得分 < 30 → 闲家小光；得 0 分为清光
  /// - 30 ≤ 得分 < 庄分 → 保庄
  SanDaHaSettlement settle() {
    _phase = SanDaHaPhase.settling;

    final score = capturedScore;
    final SanDaHaResult result;
    if (score == 0) {
      result = SanDaHaResult.clearLight;
    } else if (score < 30) {
      result = SanDaHaResult.smallLight;
    } else if (score < dealerScore) {
      result = SanDaHaResult.keepDealer;
    } else if (score < dealerScore + 40) {
      result = SanDaHaResult.crossDealer;
    } else if (score < dealerScore + 70) {
      result = SanDaHaResult.smallOver;
    } else {
      result = SanDaHaResult.bigOver;
    }

    // 庄家赢：保庄/清光/小光；闲家赢：跨庄/小倒/大倒
    final dealerWon = result == SanDaHaResult.keepDealer ||
        result == SanDaHaResult.clearLight ||
        result == SanDaHaResult.smallLight;

    // 倍率
    final multiplier = switch (result) {
      SanDaHaResult.clearLight => dealerWon ? 3 : 1,
      SanDaHaResult.smallLight => dealerWon ? 2 : 1,
      SanDaHaResult.keepDealer => 1,
      SanDaHaResult.crossDealer => 1,
      SanDaHaResult.smallOver => 2,
      SanDaHaResult.bigOver => 3,
    };

    final results = <String, bool>{};
    for (final p in _players) {
      results[p.playerId] =
          p.role == SanDaHaRole.dealer ? dealerWon : !dealerWon;
    }

    _phase = SanDaHaPhase.finished;
    return SanDaHaSettlement(
      dealerId: dealer.playerId,
      dealerWon: dealerWon,
      result: result,
      score: score,
      dealerScore: dealerScore,
      multiplier: multiplier,
      results: results,
    );
  }
}

/// 三打哈出牌结果。
class SanDaHaPlayOutcome {
  const SanDaHaPlayOutcome({
    required this.seat,
    required this.cards,
    required this.combo,
    required this.trickScore,
    this.winnerId,
  });

  final int seat;
  final List<Card> cards;
  final SanDaHaCombo combo;

  /// 本轮出牌中的分牌合计。
  final int trickScore;

  final String? winnerId;
}

/// 三打哈结算。
class SanDaHaSettlement {
  const SanDaHaSettlement({
    required this.dealerId,
    required this.dealerWon,
    required this.result,
    required this.score,
    required this.dealerScore,
    required this.multiplier,
    required this.results,
  });

  final String dealerId;
  final bool dealerWon;
  final SanDaHaResult result;

  /// 闲家抓到的分牌总分。
  final int score;

  /// 庄分。
  final int dealerScore;

  /// 倍率。
  final int multiplier;

  /// playerId → 是否获胜。
  final Map<String, bool> results;
}
