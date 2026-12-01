import 'dart:math';

import 'package:game_core/game_core.dart';
import 'package:player_profile/player_profile.dart';

import 'lan_room.dart';

/// 局域网对局的**服务端权威裁决器**。
///
/// 局域网模式下「房主的手机就是服务器」：房主进程里跑着本类，
/// 它持有**全部真实手牌**，负责发牌、推进阶段、判定每一次出牌是否合法，
/// 并只把「该玩家自己的牌」下发给客户端。
///
/// ## 与 game_core 的关系
///
/// 所有**规则判定**都委托给 `package:game_core` 的引擎
/// （[DouDiZhuEngine] / [SanDaHaEngine]）与 AI，本类**不重复实现任何牌型规则**：
/// - 出牌合法性 → [DouDiZhuEngine.validatePlay] / [SanDaHaEngine.validatePlay]
/// - 出牌 / 过牌 → 引擎的 `play` / `pass`
/// - 结算 → 引擎的 `settle`
/// - 电脑出牌 → [DouDiZhuAi] / [SanDaHaAi]
///
/// 本类只做三件事：**发牌与座位编排**、**阶段推进**、**把裁决结果翻译成协议 JSON**。
///
/// ## 阶段
///
/// 斗地主：`bidding`（叫地主）→ `playing`（出牌）→ `finished`（结束）。
/// 三打哈：`bidding`（叫分）→ `declaringTrump`（亮主/抠底）→ `playing`（出牌）→ `finished`（结束）。
///
/// ## 手牌可见性（服务端权威的核心）
///
/// [stateFor] 只会把**请求者自己**的手牌放进 `myHand`，
/// 别人的手牌**绝不**出现在任何字段里 —— 连 `settlement` 里也没有。
/// `bottomCards`（底牌）只有地主/庄家本人、以及牌局结束后才可见。
class LanGameServer {
  LanGameServer({
    required this.room,
    Random? random,
  }) : _random = random ?? Random();

  /// 本局所属的房间。
  final LanRoom room;

  final Random _random;

  // ---------------- 阶段常量 ----------------

  /// 未开局。
  static const String phaseWaiting = 'waiting';

  /// 叫分阶段（斗地主叫地主 / 三打哈叫分）。
  static const String phaseBidding = 'bidding';

  /// 三打哈亮主阶段。
  static const String phaseDeclaringTrump = 'declaringTrump';

  /// 出牌阶段。
  static const String phasePlaying = 'playing';

  /// 牌局结束（已结算）。
  static const String phaseFinished = 'finished';

  // ---------------- 规则常量 ----------------

  /// 斗地主叫地主的最高分（3 分 = 叫地主）。
  static const int maxLandlordBid = 3;

  /// 斗地主一轮全部不叫时，最多重新洗牌几轮（保底，绝不卡死）。
  static const int maxBidRounds = 5;

  /// 三打哈默认庄分（没人叫分时用最高档）。
  static const int defaultDealerScore = 80;

  /// 一次 [stepBots] 最多推进多少步（防御性上限，避免死循环）。
  static const int maxBotSteps = 2000;

  /// 当前阶段，取值见 phaseXxx 常量。
  String _phase = phaseWaiting;

  // ---- 斗地主 ----

  /// 斗地主引擎（定地主之后才存在；叫地主阶段引擎还没建）。
  DouDiZhuEngine? _ddzEngine;

  /// 叫地主阶段的服务端手牌（引擎创建前的临时存放）。
  List<List<Card>>? _ddzHands;

  /// 斗地主底牌（3 张）。
  List<Card> _ddzBottom = const [];

  /// 本轮各座位的叫分（座位 → 分数）。
  final Map<int, int> _ddzBids = {};

  /// 当前该叫分的座位。
  int _ddzBidSeat = 0;

  /// 已经重发过几轮牌。
  int _ddzBidRounds = 0;

  /// 地主座位。
  int? _landlordSeat;

  /// 斗地主结算结果。
  DouDiZhuSettlement? _ddzSettlement;

  // ---- 三打哈 ----

  /// 三打哈引擎（发牌即存在）。
  SanDaHaEngine? _sdhEngine;

  /// 庄家座位。
  int? _dealerSeat;

  /// 三打哈结算结果。
  SanDaHaSettlement? _sdhSettlement;

  /// 当前这一轮还没判给赢家的分牌合计。
  int _sdhPendingScore = 0;

  /// 当前这一轮最后出牌的人（= 本轮赢家）。
  int? _sdhTrickWinnerSeat;

  // ---- 经济（局注跨端转移） ----

  /// 客户端上报的游戏币余额（userId → 币）。
  ///
  /// 房主端没有钱包系统，靠客户端主动上报来算「失败方实际付出了多少局注」。
  final Map<String, int> _balances = <String, int>{};

  /// 房主侧的**系统池**：替**电脑玩家**垫付局注的钱。
  ///
  /// 电脑没有钱包，所以：
  /// - 电脑输了 → 系统池替它出一份局注，给真人赢家；
  /// - 电脑赢了 → 真人败者付的局注进系统池。
  ///
  /// 这与单机人机局的「玩家自己的系统池」是同一套机制的房主侧版本，
  /// 保证联网打电脑时真人赢家的收益与人机局接近。
  int _systemPool = MatchEconomy.starterPool;

  /// 本局结算出的经济明细（playerId → 明细），算一次缓存。
  Map<String, dynamic>? _economy;

  /// 斗地主 AI（电脑出牌）。
  final DouDiZhuAi _ddzAi = DouDiZhuAi(difficulty: AiDifficulty.normal);

  /// 三打哈 AI（需要主牌上下文，因此用回调注入）。
  late final SanDaHaAi _sdhAi = SanDaHaAi.withTrump(
    () => _sdhEngine?.trump ?? const TrumpContext(),
  );

  // ---------------- 只读状态 ----------------

  /// 当前阶段（字符串）。
  String get phase => _phase;

  /// 牌局是否已结束。
  bool get isFinished => _phase == phaseFinished;

  /// 当前该行动（或该叫分）的座位。
  int get currentSeat {
    if (room.kind == 'douDiZhu') {
      if (_phase == phaseBidding) return _ddzBidSeat;
      final e = _ddzEngine;
      return e == null ? 0 : e.currentSeat;
    }
    final e = _sdhEngine;
    if (e == null) return 0;
    if (_phase == phaseDeclaringTrump) return e.dealerSeat;
    return e.currentSeat;
  }

  /// 本局赢家（牌局结束后才有值）。
  String? get winnerId {
    if (_phase != phaseFinished) return null;
    if (room.kind == 'douDiZhu') {
      final e = _ddzEngine;
      if (e == null) return null;
      for (final p in e.players) {
        if (p.handSize == 0) return p.playerId;
      }
      return null;
    }
    final e = _sdhEngine;
    if (e == null) return null;
    for (final p in e.players) {
      if (p.handSize == 0) return p.playerId;
    }
    return null;
  }

  /// 结算结果（牌局结束后才有值）。
  Map<String, dynamic>? get settlement => _settlementJson();

  /// 当前这一轮的**领出牌型**（上一手还没人跟牌时为 null）。
  ///
  /// 客户端要跟牌时需要知道自己得压什么；测试里也靠它驱动 AI 出牌。
  /// 斗地主与三打哈的牌型类型不同，所以分成两个 getter。
  Combo? get lastCombo => _ddzEngine?.lastCombo;

  /// 三打哈的领出牌型（见 [lastCombo]）。
  SanDaHaCombo? get lastSanDaHaCombo => _sdhEngine?.lastCombo;

  /// 某个用户在房间里的座位号；不在房间返回 -1。
  int seatOfUser(String userId) {
    if (userId.isEmpty) return -1;
    for (final s in room.seats) {
      if (s.userId == userId) return s.seatIndex;
    }
    return -1;
  }

  /// 某个座位的玩家 id（电脑位是 `bot_<座位号>`）。
  String playerIdOfSeat(int seatIndex) => _playerIdOfSeat(seatIndex);

  // ---------------- 发牌 ----------------

  /// 发牌并进入第一阶段（斗地主叫地主 / 三打哈叫分）。
  ///
  /// 座位顺序严格按 [LanRoom.seats] 的 `seatIndex`：
  /// 轮转发牌（第 i 张给第 i 个座位），因此座位号小的先拿到牌。
  void start() {
    switch (room.kind) {
      case 'douDiZhu':
        _requireSeatCount(3);
        _ddzSettlement = null;
        _landlordSeat = null;
        _ddzEngine = null;
        _ddzBids.clear();
        _ddzBidRounds = 0;
        _dealDouDiZhu();
        break;

      case 'sanDaHa':
        _requireSeatCount(4);
        _sdhSettlement = null;
        _dealerSeat = null;
        _sdhPendingScore = 0;
        _sdhTrickWinnerSeat = null;
        _dealSanDaHa();
        break;

      default:
        throw ArgumentError('不支持的游戏类型：${room.kind}');
    }
  }

  void _requireSeatCount(int expected) {
    if (room.seats.length != expected) {
      throw ArgumentError(
        '${room.kind} 需要 $expected 个座位，当前房间有 ${room.seats.length} 个',
      );
    }
  }

  /// 斗地主发牌：54 张 = 17 张 × 3 家 + 3 张底牌。
  void _dealDouDiZhu() {
    final seatCount = room.seats.length;
    final deck = Deck.shuffled(Deck.douDiZhu(), random: _random);

    final hands = List<List<Card>>.generate(seatCount, (_) => <Card>[]);
    for (var i = 0; i < 17; i++) {
      for (var seat = 0; seat < seatCount; seat++) {
        hands[seat].add(deck[i * seatCount + seat]);
      }
    }
    for (final h in hands) {
      h.sort();
    }

    _ddzHands = hands;
    _ddzBottom = deck.sublist(17 * seatCount, 17 * seatCount + 3);
    _ddzBidSeat = 0;
    _phase = phaseBidding;
  }

  /// 三打哈发牌：92 张 = 21 张 × 4 家 + 8 张底牌。
  void _dealSanDaHa() {
    final seatCount = room.seats.length;
    final deck = Deck.shuffled(Deck.sanDaHa(), random: _random);

    final hands = List<List<Card>>.generate(seatCount, (_) => <Card>[]);
    for (var i = 0; i < 21; i++) {
      for (var seat = 0; seat < seatCount; seat++) {
        hands[seat].add(deck[i * seatCount + seat]);
      }
    }
    for (final h in hands) {
      h.sort();
    }

    final bottom = deck.sublist(21 * seatCount, 21 * seatCount + 8);
    final players = <SanDaHaPlayerState>[];
    for (var seat = 0; seat < seatCount; seat++) {
      players.add(SanDaHaPlayerState(
        playerId: _playerIdOfSeat(seat),
        name: _nameOfSeat(seat),
        hand: hands[seat],
      ));
    }

    // 庄家此时还没确定（要等叫分），先随便给 0 号位，等叫分结束后重建引擎。
    _sdhEngine = SanDaHaEngine(
      players: players,
      dealerSeat: 0,
      bottomCards: bottom,
      dealerScore: defaultDealerScore,
    );
    _phase = phaseBidding;
  }

  // ---------------- 叫分阶段 ----------------

  /// 斗地主叫分。
  ///
  /// - [bid] 0 表示不叫；1~3 表示分数，**3 分即叫地主**。
  /// - 非 0 的叫分必须**高于**当前最高叫分（标准斗地主规则）。
  /// - 按座位顺序依次叫，一轮结束后最高分者为地主，其余为农民，底牌归地主。
  ///
  /// 非法调用返回 false 且不改变任何状态。
  bool callLandlordBid(int seat, int bid) {
    if (room.kind != 'douDiZhu') return false;
    if (_phase != phaseBidding) return false;
    if (_ddzEngine != null) return false; // 地主已定
    if (seat < 0 || seat >= room.seats.length) return false;
    if (bid < 0 || bid > maxLandlordBid) return false;
    if (_ddzBids.containsKey(seat)) return false; // 本轮已经叫过了
    if (seat != _ddzBidSeat) return false; // 必须按顺序叫

    final maxBid = _ddzBids.values.fold<int>(0, (m, b) => b > m ? b : m);
    if (bid != 0 && bid <= maxBid) return false; // 叫不过最高分

    _ddzBids[seat] = bid;
    _ddzBidSeat = (seat + 1) % room.seats.length;

    // 叫到 3 分直接定地主；否则等这一轮三家都叫完
    if (bid == maxLandlordBid || _ddzBids.length == room.seats.length) {
      _settleLandlordBidding();
    }
    return true;
  }

  /// 斗地主叫分结束：定地主并建立引擎。
  void _settleLandlordBidding() {
    final maxBid = _ddzBids.values.fold<int>(0, (m, b) => b > m ? b : m);

    if (maxBid == 0) {
      // 一轮下来没人叫 → 重新洗牌再来一轮
      _ddzBidRounds++;
      if (_ddzBidRounds < maxBidRounds) {
        _ddzBids.clear();
        _dealDouDiZhu();
        return;
      }
      // 保底：手牌最强的座位当地主（绝不把牌局卡死）
      _createDdzEngine(_strongestHandSeat());
      return;
    }

    var landlord = 0;
    var best = -1;
    for (final e in _ddzBids.entries) {
      if (e.value > best) {
        best = e.value;
        landlord = e.key;
      }
    }
    _createDdzEngine(landlord);
  }

  /// 建立斗地主引擎：地主的 17 张手牌 + 3 张底牌，地主先出牌。
  void _createDdzEngine(int landlordSeat) {
    final hands = _ddzHands;
    if (hands == null) return;

    final players = <DouDiZhuPlayerState>[];
    for (var seat = 0; seat < hands.length; seat++) {
      final isLandlord = seat == landlordSeat;
      players.add(DouDiZhuPlayerState(
        playerId: _playerIdOfSeat(seat),
        name: _nameOfSeat(seat),
        role: isLandlord ? DouDiZhuRole.landlord : DouDiZhuRole.farmer,
        hand: isLandlord ? [...hands[seat], ..._ddzBottom] : hands[seat],
        bid: _ddzBids[seat] ?? 0,
      ));
    }

    _ddzEngine = DouDiZhuEngine(
      players: players,
      landlordId: _playerIdOfSeat(landlordSeat),
      bottomCards: _ddzBottom,
      currentSeat: landlordSeat,
    );
    _landlordSeat = landlordSeat;
    _ddzHands = null; // 之后手牌以引擎为准
    _phase = phasePlaying;
  }

  /// 三打哈叫分。
  ///
  /// 规则完全复用引擎（[SanDaHaEngine.callBid]）：
  /// 0 表示不叫；否则必须是 5 的倍数且不超过 80，并且**低于**当前最高叫分。
  ///
  /// 非法调用返回 false 且不改变任何状态。
  bool callBid(int seat, int bid) {
    if (room.kind != 'sanDaHa') return false;
    final e = _sdhEngine;
    if (e == null) return false;
    if (_phase != phaseBidding) return false;

    if (!e.callBid(seat, bid)) return false;

    // 四家都叫完 → 最高叫分者为庄家 → 用真正的庄家重建引擎
    if (e.phase == SanDaHaPhase.declaringTrump) {
      final dealer = _highestBidSeat(e);
      final dealerBid = e.players[dealer].bid;
      _rebuildSdhEngine(dealer, dealerBid > 0 ? dealerBid : defaultDealerScore);
    }
    return true;
  }

  /// 三打哈亮主（**仅庄家**可以调用）。
  ///
  /// - [trumpSuit] 为 null 表示不亮主（四色皆副）。
  /// - [keepBottom] 为 true 表示保留底牌不抠（底牌不进手牌），
  ///   为 false 表示抠底（底牌并入庄家手牌）。
  ///
  /// 非法调用返回 false 且不改变任何状态。
  bool declareTrump(int seat, {Suit? trumpSuit, bool keepBottom = false}) {
    if (room.kind != 'sanDaHa') return false;
    final e = _sdhEngine;
    if (e == null) return false;
    if (_phase != phaseDeclaringTrump) return false;
    if (seat != e.dealerSeat) return false; // 只有庄家能亮主

    if (!e.declareTrump(trumpSuit: trumpSuit, keepBottom: keepBottom)) {
      return false;
    }
    _phase = phasePlaying;
    return true;
  }

  /// 叫分结束后用真正的庄家重建三打哈引擎。
  ///
  /// 引擎的庄家座位在**构造时**就固定了，而庄家要等叫分结束才知道，
  /// 所以这里用同样的手牌重建一次，并把叫分阶段快速推进到「亮主」。
  void _rebuildSdhEngine(int dealerSeat, int dealerScore) {
    final old = _sdhEngine;
    if (old == null) return;

    final players = <SanDaHaPlayerState>[];
    for (var seat = 0; seat < old.players.length; seat++) {
      final p = old.players[seat];
      players.add(SanDaHaPlayerState(
        playerId: p.playerId,
        name: p.name,
        role: seat == dealerSeat ? SanDaHaRole.dealer : SanDaHaRole.farmer,
        hand: p.hand,
        bid: p.bid,
      ));
    }

    final engine = SanDaHaEngine(
      players: players,
      dealerSeat: dealerSeat,
      bottomCards: old.bottomCards,
      dealerScore: dealerScore,
    );

    // 叫分阶段已经结束：用 0 分把新引擎推进到「亮主」阶段
    // （引擎只在四家都叫过时才切阶段，而 0 分不会覆盖已记录的叫分）。
    for (var seat = 0; seat < room.seats.length; seat++) {
      engine.callBid(seat, 0);
    }

    _sdhEngine = engine;
    _dealerSeat = dealerSeat;
    _phase = phaseDeclaringTrump;
  }

  /// 叫分最高的座位。
  int _highestBidSeat(SanDaHaEngine engine) {
    var seat = 0;
    var best = -1;
    for (var i = 0; i < engine.players.length; i++) {
      if (engine.players[i].bid > best) {
        best = engine.players[i].bid;
        seat = i;
      }
    }
    return seat;
  }

  // ---------------- 出牌阶段 ----------------

  /// 出牌（服务端权威裁决）。
  ///
  /// 合法性由引擎判定：牌型非法、压不过上家、轮不到该座位、
  /// 或者牌不在手里（伪造手牌），一律返回 false 且不改变状态。
  bool play(int seat, List<Card> cards) {
    if (cards.isEmpty) return false;

    if (room.kind == 'douDiZhu') {
      final e = _ddzEngine;
      if (e == null || _phase != phasePlaying) return false;
      if (e.validatePlay(seat: seat, cards: cards) == null) return false;
      final outcome = e.play(seat, cards);
      if (outcome == null) return false;
      if (e.phase == DouDiZhuPhase.finished) _finishDouDiZhu();
      return true;
    }

    if (room.kind == 'sanDaHa') {
      final e = _sdhEngine;
      if (e == null || _phase != phasePlaying) return false;
      if (e.validatePlay(seat: seat, cards: cards) == null) return false;
      final outcome = e.play(seat, cards);
      if (outcome == null) return false;
      // 本轮分牌先记着，等这一轮结束再判给本轮赢家
      _sdhPendingScore += outcome.trickScore;
      _sdhTrickWinnerSeat = seat;
      if (e.phase == SanDaHaPhase.finished) _finishSanDaHa();
      return true;
    }

    return false;
  }

  /// 过牌（不出）。
  ///
  /// 由引擎判定：不是当前座位不能过；本轮首家（还没人出过牌）也不能过。
  bool pass(int seat) {
    if (room.kind == 'douDiZhu') {
      final e = _ddzEngine;
      if (e == null || _phase != phasePlaying) return false;
      return e.pass(seat);
    }

    if (room.kind == 'sanDaHa') {
      final e = _sdhEngine;
      if (e == null || _phase != phasePlaying) return false;
      final hadCombo = e.lastCombo != null;
      if (!e.pass(seat)) return false;
      // 三家都过 → 本轮结束 → 本轮分牌归最后出牌的人
      if (hadCombo && e.lastCombo == null) {
        _awardTrickScore();
      }
      return true;
    }

    return false;
  }

  /// 斗地主牌局结束：调用引擎结算。
  void _finishDouDiZhu() {
    final e = _ddzEngine;
    if (e == null) return;
    _ddzSettlement = e.settle();
    _phase = phaseFinished;
    _economy = _computeEconomy();
  }

  /// 三打哈牌局结束：调用引擎结算。
  void _finishSanDaHa() {
    final e = _sdhEngine;
    if (e == null) return;
    // 最后一轮的分牌同样归赢家
    _awardTrickScore();
    _sdhSettlement = e.settle();
    _phase = phaseFinished;
    _economy = _computeEconomy();
  }

  // ---------------- 经济：跨端局注转移 ----------------

  /// 客户端上报自己的游戏币余额。
  ///
  /// 房主端靠这个数算出「失败方实际付出了多少局注」——
  /// 客户端不知道别人余额，所以**必须由房主算完再下发**。
  void reportWallet(String userId, int coins) {
    if (userId.isEmpty) return;
    _balances[userId] = coins < 0 ? 0 : coins;
  }

  /// 某个玩家当前被房主记账的余额（没上报过按 0 算）。
  int balanceOf(String userId) => _balances[userId] ?? 0;

  /// 本局的胜负表（playerId → 是否获胜）。
  Map<String, bool>? _resultsMap() {
    final ddz = _ddzSettlement;
    if (ddz != null) return ddz.results;
    final sdh = _sdhSettlement;
    if (sdh != null) return sdh.results;
    return null;
  }

  /// 结算时的局注转移（**只算一次**，结果缓存）。
  ///
  /// 规则（和 `packages/player_profile` 的经济规则一致）：
  /// - 每个**真人**败者付出 `min(自己的余额, 标准局注)`；
  /// - 每个**电脑**败者由房主的系统池代付一份局注（池子不够就少付）；
  /// - 彩池分给**真人赢家**（多个赢家平分，余数给靠前的）；
  /// - 没有真人赢家（电脑赢了）→ 彩池整个进系统池。
  Map<String, dynamic> _computeEconomy() {
    final results = _resultsMap();
    if (results == null || results.isEmpty) return <String, dynamic>{};

    final stake = MatchEconomy.stakeFor(room.seats.length);

    final humanLosers = <String>[];
    final botLosers = <String>[];
    final humanWinners = <String>[];
    for (final entry in results.entries) {
      final isBot = entry.key.startsWith('bot_');
      if (entry.value) {
        if (!isBot) humanWinners.add(entry.key);
      } else {
        if (isBot) {
          botLosers.add(entry.key);
        } else {
          humanLosers.add(entry.key);
        }
      }
    }

    // 1) 真人败者付钱
    var pot = 0;
    final paidBy = <String, int>{};
    for (final pid in humanLosers) {
      final balance = _balances[pid] ?? 0;
      final paid = balance < stake ? balance : stake;
      paidBy[pid] = paid;
      pot += paid;
      if (paid > 0) _balances[pid] = balance - paid;
    }

    // 2) 电脑败者：系统池代付
    for (final _ in botLosers) {
      if (_systemPool >= stake) {
        _systemPool -= stake;
        pot += stake;
      }
    }

    // 3) 分彩池
    final collectedBy = <String, int>{};
    if (humanWinners.isEmpty) {
      // 电脑赢了：真人输掉的币进系统池
      _systemPool += pot;
    } else {
      final share = pot ~/ humanWinners.length;
      var remainder = pot - share * humanWinners.length;
      for (final pid in humanWinners) {
        var got = share;
        if (remainder > 0) {
          got += 1;
          remainder -= 1;
        }
        collectedBy[pid] = got;
        _balances[pid] = (_balances[pid] ?? 0) + got;
      }
    }

    final economy = <String, dynamic>{};
    for (final pid in results.keys) {
      economy[pid] = <String, dynamic>{
        'stakePaid': paidBy[pid] ?? 0,
        'stakeCollected': collectedBy[pid] ?? 0,
        'stake': stake,
      };
    }
    return economy;
  }

  /// 把本轮累积的分牌判给本轮赢家。
  ///
  /// 说明：引擎的 `capturedScore` 字段是给结算用的，但引擎自己不会写它
  /// （引擎只算牌型与跟牌合法性）。这里由服务端按「本轮最后出牌的人拿走本轮分牌」
  /// 这一基本规则补上，否则结算永远是 0 分。
  void _awardTrickScore() {
    final e = _sdhEngine;
    if (e == null) return;
    final seat = _sdhTrickWinnerSeat;
    if (seat != null && _sdhPendingScore > 0) {
      e.players[seat].capturedScore += _sdhPendingScore;
    }
    _sdhPendingScore = 0;
    _sdhTrickWinnerSeat = null;
  }

  // ---------------- 电脑玩家 ----------------

  /// 驱动电脑玩家行动，直到**轮到真人**或牌局结束。
  ///
  /// 叫分 / 叫地主 / 亮主 / 出牌 四个阶段都会自动推进。
  void stepBots() {
    var steps = 0;
    while (steps++ < maxBotSteps) {
      if (_phase == phaseFinished) return;

      final seat = _currentActorSeat();
      if (seat < 0) return;
      if (!_isBotSeat(seat)) return; // 轮到真人 → 等客户端
      if (!_runBotTurn(seat)) return; // 电脑没能行动 → 停下，避免死循环
    }
  }

  /// 当前该行动（或该叫分）的座位。
  int _currentActorSeat() {
    if (room.kind == 'douDiZhu') {
      if (_phase == phaseBidding) return _ddzBidSeat;
      final e = _ddzEngine;
      return e == null ? -1 : e.currentSeat;
    }
    final e = _sdhEngine;
    if (e == null) return -1;
    if (_phase == phaseDeclaringTrump) return e.dealerSeat;
    return e.currentSeat;
  }

  /// 让某个电脑座位走一步。返回 false 表示这一步没能执行。
  bool _runBotTurn(int seat) {
    if (room.kind == 'douDiZhu') {
      if (_phase == phaseBidding) {
        final maxBid = _ddzBids.values.fold<int>(0, (m, b) => b > m ? b : m);
        var bid = _botLandlordBid(_handOf(seat));
        if (bid <= maxBid) bid = 0; // 叫不过最高分就不叫
        return callLandlordBid(seat, bid);
      }
      return _botDdzPlay(seat);
    }

    if (_phase == phaseBidding) {
      return callBid(seat, _botSdhBid(seat));
    }
    if (_phase == phaseDeclaringTrump) {
      return declareTrump(
        seat,
        trumpSuit: _botTrumpSuit(_handOf(seat)),
        keepBottom: false, // 电脑默认抠底
      );
    }
    return _botSdhPlay(seat);
  }

  /// 斗地主电脑出牌：用 [DouDiZhuAi] 决策。
  bool _botDdzPlay(int seat) {
    final e = _ddzEngine;
    if (e == null) return false;
    final hand = e.players[seat].hand;
    if (hand.isEmpty) return false;

    final decision = _ddzAi.decide(
      hand: hand,
      lead: e.lastCombo,
      cardsLeftInPlay: hand.length,
    );

    if (decision.isPass) {
      if (pass(seat)) return true;
      return _playSmallestSingle(seat, hand);
    }
    if (play(seat, decision.cards)) return true;
    return _playSmallestSingle(seat, hand);
  }

  /// 三打哈电脑出牌：用 [SanDaHaAi] 决策。
  bool _botSdhPlay(int seat) {
    final e = _sdhEngine;
    if (e == null) return false;
    final hand = e.players[seat].hand;
    if (hand.isEmpty) return false;

    final decision = _sdhAi.decide(
      hand: hand,
      lead: e.lastCombo,
      isDealer: seat == e.dealerSeat,
    );

    if (decision.isPass) {
      if (pass(seat)) return true;
      return _playSmallestSingle(seat, hand);
    }
    if (play(seat, decision.cards)) return true;
    return _playSmallestSingle(seat, hand);
  }

  /// 兜底动作：出一张点数最小的单牌（再不行就过牌）。
  bool _playSmallestSingle(int seat, List<Card> hand) {
    if (hand.isEmpty) return false;
    var min = hand.first;
    for (final c in hand) {
      if (c.rankOrder < min.rankOrder) min = c;
    }
    if (play(seat, [min])) return true;
    return pass(seat);
  }

  /// 斗地主电脑叫分：按手牌「硬牌」数量打分。
  int _botLandlordBid(List<Card> hand) {
    var power = 0;
    for (final c in hand) {
      if (c.rank == Rank.jokerBig) {
        power += 4;
      } else if (c.rank == Rank.jokerSmall) {
        power += 3;
      } else if (c.rank == Rank.r2) {
        power += 2;
      } else if (c.rank == Rank.rA) {
        power += 1;
      }
    }
    if (power >= 10) return 3;
    if (power >= 6) return 2;
    if (power >= 3) return 1;
    return 0;
  }

  /// 三打哈电脑叫分：手牌越硬叫得越高，但必须**低于**当前最高叫分。
  int _botSdhBid(int seat) {
    final e = _sdhEngine;
    if (e == null) return 0;
    final maxBid = e.players.fold<int>(0, (m, p) => p.bid > m ? p.bid : m);

    var power = 0;
    for (final c in e.players[seat].hand) {
      if (c.rank == Rank.jokerBig) {
        power += 4;
      } else if (c.rank == Rank.jokerSmall) {
        power += 3;
      } else if (c.rank == Rank.r2) {
        power += 2;
      } else if (c.rank == Rank.rA) {
        power += 1;
      }
    }

    var want = 0;
    if (power >= 14) {
      want = 80;
    } else if (power >= 10) {
      want = 60;
    } else if (power >= 7) {
      want = 40;
    } else if (power >= 4) {
      want = 20;
    }

    if (maxBid > 0) {
      // 引擎规则：叫分必须严格低于当前最高叫分 → 降一档
      if (want >= maxBid) want = ((maxBid - 5) ~/ 5) * 5;
      if (want <= 0) return 0;
    }
    return want;
  }

  /// 三打哈电脑亮主：选手里副牌最多的花色。
  Suit? _botTrumpSuit(List<Card> hand) {
    final counts = <Suit, int>{};
    for (final c in hand) {
      if (c.isTrumpBase) continue; // 王 / 2 / 7 恒为主，与花色无关
      counts[c.suit] = (counts[c.suit] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;

    var bestSuit = Suit.spade;
    var best = -1;
    for (final e in counts.entries) {
      if (e.value > best) {
        best = e.value;
        bestSuit = e.key;
      }
    }
    return bestSuit;
  }

  /// 手牌里点数最强的座位（叫分全部不叫时的保底用）。
  int _strongestHandSeat() {
    final hands = _ddzHands;
    if (hands == null || hands.isEmpty) return 0;

    var bestSeat = 0;
    var best = -1;
    for (var seat = 0; seat < hands.length; seat++) {
      final power = _handPower(hands[seat]);
      if (power > best) {
        best = power;
        bestSeat = seat;
      }
    }
    return bestSeat;
  }

  /// 手牌强度估值（大王 > 小王 > 2 > A）。
  int _handPower(List<Card> hand) {
    var power = 0;
    for (final c in hand) {
      if (c.rank == Rank.jokerBig) {
        power += 4;
      } else if (c.rank == Rank.jokerSmall) {
        power += 3;
      } else if (c.rank == Rank.r2) {
        power += 2;
      } else if (c.rank == Rank.rA) {
        power += 1;
      }
    }
    return power;
  }

  // ---------------- 状态序列化 ----------------

  /// 生成发给某个客户端的牌局状态。
  ///
  /// **只有 `myHand` 里是请求者自己的牌**，别人的手牌不会出现在任何字段。
  Map<String, dynamic> stateFor(String userId) {
    final mySeat = seatOfUser(userId);

    final json = <String, dynamic>{
      'roomId': room.roomId,
      'kind': room.kind,
      'phase': _phase,
      'currentSeat': currentSeat,
      'mySeat': mySeat,
      'seats': _seatsJson(),
      'myHand': mySeat >= 0 ? _cardsJson(_handOf(mySeat)) : _emptyCards(),
      'lastPlayed': _cardsJson(_lastPlayedCards()),
      'lastPlayedSeat': _lastPlayedSeat(),
      'bottomCards': _bottomCardsJson(mySeat),
      'winnerId': winnerId,
      'settlement': _settlementJson(),
    };

    if (room.kind == 'douDiZhu') {
      json['landlordId'] =
          _landlordSeat == null ? '' : _playerIdOfSeat(_landlordSeat!);
      json['landlordSeat'] = _landlordSeat ?? -1;
    } else {
      json['dealerSeat'] = _dealerSeat ?? -1;
      json['trumpSuit'] = _sdhEngine?.trump.trumpSuit?.suitIndex ?? -1;
    }

    return json;
  }

  /// 各座位信息（不含任何人的手牌，只有张数）。
  List<Map<String, dynamic>> _seatsJson() {
    final list = <Map<String, dynamic>>[];
    for (final seat in room.seats) {
      final index = seat.seatIndex;
      list.add({
        'seatIndex': index,
        'playerId': _playerIdOfSeat(index),
        'userId': seat.userId ?? '',
        'name': seat.name,
        'isBot': seat.isBot,
        'isHost': seat.isHost,
        'online': seat.online,
        'handSize': _handSizeOf(index),
        'role': _roleLabelOf(index),
        'roleCode': _roleCodeOf(index),
        'bid': _bidOf(index),
      });
    }
    return list;
  }

  /// 某座位的角色中文名（地主/农民/庄家/闲家；未定时为空串）。
  String _roleLabelOf(int seat) {
    if (room.kind == 'douDiZhu') {
      final e = _ddzEngine;
      if (e == null) return '';
      return e.players[seat].role.label;
    }
    final e = _sdhEngine;
    if (e == null) return '';
    return e.players[seat].role.label;
  }

  /// 某座位的角色代码（landlord/farmer/dealer/unknown）。
  String _roleCodeOf(int seat) {
    if (room.kind == 'douDiZhu') {
      final e = _ddzEngine;
      if (e == null) return 'unknown';
      return e.players[seat].role == DouDiZhuRole.landlord
          ? 'landlord'
          : 'farmer';
    }
    final e = _sdhEngine;
    if (e == null) return 'unknown';
    return e.players[seat].role == SanDaHaRole.dealer ? 'dealer' : 'farmer';
  }

  /// 某座位当前的叫分。
  int _bidOf(int seat) {
    if (room.kind == 'douDiZhu') return _ddzBids[seat] ?? 0;
    final e = _sdhEngine;
    if (e == null) return 0;
    return e.players[seat].bid;
  }

  /// 某座位的手牌张数（只给张数，不给牌）。
  int _handSizeOf(int seat) {
    if (room.kind == 'douDiZhu') {
      final e = _ddzEngine;
      if (e != null) return e.players[seat].handSize;
      final hands = _ddzHands;
      if (hands == null || seat >= hands.length) return 0;
      return hands[seat].length;
    }
    final e = _sdhEngine;
    if (e == null) return 0;
    return e.players[seat].handSize;
  }

  /// 某座位的手牌（服务端内部用；**不会**直接下发给客户端）。
  List<Card> _handOf(int seat) {
    if (room.kind == 'douDiZhu') {
      final e = _ddzEngine;
      if (e != null) return e.players[seat].hand;
      final hands = _ddzHands;
      if (hands == null || seat >= hands.length) return const [];
      return hands[seat];
    }
    final e = _sdhEngine;
    if (e == null) return const [];
    return e.players[seat].hand;
  }

  /// 上一手打出的牌（公开信息）。
  List<Card> _lastPlayedCards() {
    if (room.kind == 'douDiZhu') return _ddzEngine?.lastPlayed ?? const [];
    return _sdhEngine?.lastPlayed ?? const [];
  }

  /// 上一手牌是哪个座位打的（-1 表示还没有）。
  int _lastPlayedSeat() {
    if (room.kind == 'douDiZhu') return _ddzEngine?.lastComboSeat ?? -1;
    return _sdhEngine?.lastComboSeat ?? -1;
  }

  /// 底牌：只有地主/庄家本人、以及牌局结束后才可见。
  List<Map<String, dynamic>> _bottomCardsJson(int mySeat) {
    final ownerSeat = room.kind == 'douDiZhu' ? _landlordSeat : _dealerSeat;
    final visible =
        _phase == phaseFinished || (ownerSeat != null && ownerSeat == mySeat);
    if (!visible) return _emptyCards();
    if (room.kind == 'douDiZhu') return _cardsJson(_ddzBottom);
    return _cardsJson(_sdhEngine?.bottomCards ?? const []);
  }

  /// 结算结果（未结束为 null）。
  Map<String, dynamic>? _settlementJson() {
    final ddz = _ddzSettlement;
    if (ddz != null) {
      final scores = <String, dynamic>{};
      for (final p in ddz.results.keys) {
        scores[p] =
            p == ddz.landlordId ? ddz.landlordScore : -ddz.landlordScore;
      }
      return {
        'landlordId': ddz.landlordId,
        'landlordWon': ddz.landlordWon,
        'landlordScore': ddz.landlordScore,
        'results': Map<String, dynamic>.from(ddz.results),
        'scores': scores,
        'economy': _economy ?? const <String, dynamic>{},
      };
    }

    final sdh = _sdhSettlement;
    if (sdh != null) {
      final scores = <String, dynamic>{};
      for (final p in sdh.results.keys) {
        final isDealer = p == sdh.dealerId;
        final sign = sdh.dealerWon ? 1 : -1;
        scores[p] = isDealer ? sign * sdh.multiplier : -sign * sdh.multiplier;
      }
      return {
        'dealerId': sdh.dealerId,
        'dealerWon': sdh.dealerWon,
        'result': sdh.result.label,
        'resultCode': sdh.result.name,
        'score': sdh.score,
        'dealerScore': sdh.dealerScore,
        'multiplier': sdh.multiplier,
        'results': Map<String, dynamic>.from(sdh.results),
        'scores': scores,
        'economy': _economy ?? const <String, dynamic>{},
      };
    }

    return null;
  }

  // ---------------- 小工具 ----------------

  /// 牌 → 协议格式 `{'r': 点数, 's': 花色, 'c': 第几副}`。
  static List<Map<String, dynamic>> _cardsJson(List<Card> cards) {
    return cards
        .map((c) => {
              'r': c.rank.rankIndex,
              's': c.suit.suitIndex,
              'c': c.copy,
            })
        .toList();
  }

  static List<Map<String, dynamic>> _emptyCards() => <Map<String, dynamic>>[];

  /// 某个座位号对应的座位。
  LanSeat _seatAt(int seatIndex) {
    for (final s in room.seats) {
      if (s.seatIndex == seatIndex) return s;
    }
    return LanSeat(seatIndex: seatIndex);
  }

  /// 某个座位是不是电脑玩家。
  bool _isBotSeat(int seatIndex) => _seatAt(seatIndex).isBot;

  /// 某个座位的玩家 id（电脑位固定为 `bot_<座位号>`）。
  String _playerIdOfSeat(int seatIndex) {
    final seat = _seatAt(seatIndex);
    if (seat.isBot) return 'bot_$seatIndex';
    final id = seat.userId;
    if (id != null && id.isNotEmpty) return id;
    return 'seat_$seatIndex';
  }

  /// 某个座位的显示名。
  String _nameOfSeat(int seatIndex) {
    final seat = _seatAt(seatIndex);
    if (seat.name.isNotEmpty) return seat.name;
    return '玩家$seatIndex';
  }
}
