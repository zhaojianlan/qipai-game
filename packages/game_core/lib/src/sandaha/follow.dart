import '../cards/card.dart';
import 'combo.dart';

/// 三打哈跟牌校验结果。
class FollowResult {
  const FollowResult.valid(this.reason)
      : ok = true,
        isPadding = false;
  const FollowResult.invalid(this.reason)
      : ok = false,
        isPadding = false;

  /// **垫牌**（无该花色且无法用主牌毙，只能垫别的花色）。
  const FollowResult.padding(this.reason)
      : ok = false,
        isPadding = true;

  final bool ok;
  final bool isPadding;
  final String reason;
}

/// 三打哈的跟牌规则校验器。
///
/// 这是三打哈最复杂的部分，规则要点：
/// 1. **必须先出该花色**：首家出了红桃，手上有红桃就必须出红桃
/// 2. **牌型必须一致**：首家出对子，有对子必须出对子；首家出拖拉机，有拖拉机必须出拖拉机
/// 3. **类型递减**：首家出拖拉机 → 有拖拉机出拖拉机，无拖拉机但有对子出对子，
///    再无则出单张
/// 4. **毙牌约束**：用主牌毙首家时，若首家出的是对子/拖拉机，
///    毙牌必须也是同数量的对子/拖拉机
/// 5. 副牌**不准甩牌**
class SanDaHaFollowChecker {
  const SanDaHaFollowChecker(this.trump);

  final TrumpContext trump;

  /// 校验一次跟牌。
  ///
  /// [lead] 为上一手牌（首家出牌时为 null）。
  /// [hand] 是当前玩家的全部手牌。
  /// [play] 是本次想出的牌。
  FollowResult check({
    required SanDaHaCombo? lead,
    required List<Card> hand,
    required SanDaHaCombo play,
  }) {
    if (lead == null) {
      // 首家出牌：只校验牌型合法性与甩牌规则
      return _checkLead(play);
    }
    if (lead.isSingle) {
      return _checkFollowSingle(lead, hand, play);
    }
    return _checkFollowMulti(lead, hand, play);
  }

  /// 首家出牌校验。
  FollowResult _checkLead(SanDaHaCombo play) {
    if (play.isSingle) return const FollowResult.valid('首家出单张');
    if (play.isPair) return const FollowResult.valid('首家出对子');
    return const FollowResult.valid('首家出拖拉机');
  }

  /// 跟单张。
  FollowResult _checkFollowSingle(
    SanDaHaCombo lead,
    List<Card> hand,
    SanDaHaCombo play,
  ) {
    if (play.length != 1) {
      return const FollowResult.invalid('跟单张必须出单张');
    }
    final l = lead.cards.first;
    final p = play.cards.first;

    final lSide = trump.isSideCard(l);
    final pSide = trump.isSideCard(p);

    // 出的是普通副牌
    if (pSide) {
      if (!lSide) {
        // 上家是常主或主牌 → 普通副牌压不过
        return const FollowResult.invalid('必须大于上家');
      }
      // 上家也是普通副牌 → 必须同花色
      // （花色约束优先于大小：牌型不匹配时先报花色错误）
      if (p.suit != l.suit) {
        return const FollowResult.invalid('副牌必须跟同花色');
      }
      if (!trump.beats(p, l)) {
        return const FollowResult.invalid('必须大于上家');
      }
      return const FollowResult.valid('同花色副牌');
    }

    // 出的是常主或主牌（毙牌）
    if (!trump.beats(p, l)) {
      return const FollowResult.invalid('必须大于上家');
    }
    // 上家是主牌（亮主花色的 A~5）→ 只能跟同花色主牌，或用常主毙
    if (!lSide && !trump.isTrumpBase(l) && !trump.isTrumpBase(p)) {
      if (p.suit != l.suit) {
        return const FollowResult.invalid('主牌必须跟同花色');
      }
    }
    return const FollowResult.valid('主牌毙牌');
  }

  /// 跟对子 / 拖拉机。
  FollowResult _checkFollowMulti(
    SanDaHaCombo lead,
    List<Card> hand,
    SanDaHaCombo play,
  ) {
    final leadSuit = lead.suit;

    // 首家出的是跨花色主牌拖拉机 → 只能跟同类型的拖拉机或主牌毙
    if (leadSuit == null) {
      if (play.isTractor &&
          play.chainLength == lead.chainLength &&
          trump.beats(
            play.cards.reduce((a, b) =>
                trump.slotOf(a) > trump.slotOf(b) ? a : b),
            lead.cards.reduce((a, b) =>
                trump.slotOf(a) > trump.slotOf(b) ? a : b),
          )) {
        return const FollowResult.valid('主牌拖拉机');
      }
      return const FollowResult.invalid('必须跟同类型拖拉机');
    }

    final hasLeadSuit = hand.any((c) => c.suit == leadSuit);
    final playHasLeadSuit = play.cards.any((c) => c.suit == leadSuit);

    // 规则：有该花色必须出该花色
    if (hasLeadSuit && !playHasLeadSuit) {
      // 除非用主牌毙（类型数量必须匹配）
      final allTrump = play.cards.every((c) => trump.isTrump(c));
      if (!allTrump) {
        return const FollowResult.invalid('有该花色必须跟该花色');
      }
      if (!_bypassTypeMatches(lead, play)) {
        return const FollowResult.invalid('主牌毙牌必须同类型同数量');
      }
      if (play.strength <= lead.strength) {
        return const FollowResult.invalid('主牌毙牌必须大于首家');
      }
      return const FollowResult.valid('主牌毙牌');
    }

    // 出了该花色 → 必须类型匹配
    if (playHasLeadSuit) {
      if (!_typeMatches(lead, play)) {
        return const FollowResult.invalid('牌型必须与首家一致');
      }
      if (play.strength <= lead.strength) {
        return const FollowResult.invalid('必须大于上家');
      }
      return const FollowResult.valid('同花色同类型');
    }

    // 没有该花色且没出该花色 → 垫牌（除非全是主牌）
    final allTrump = play.cards.every((c) => trump.isTrump(c));
    if (allTrump) {
      if (!_bypassTypeMatches(lead, play)) {
        return const FollowResult.invalid('主牌毙牌必须同类型同数量');
      }
      if (play.strength <= lead.strength) {
        return const FollowResult.invalid('主牌必须大于首家');
      }
      return const FollowResult.valid('主牌毙牌');
    }

    // 垫牌：牌型必须与首家一致（但不必同花色），且强度不限
    if (!_typeMatches(lead, play)) {
      return const FollowResult.invalid('垫牌仍需同牌型');
    }
    return const FollowResult.padding('无该花色，垫牌');
  }

  /// 牌型必须一致：对子跟对子，拖拉机跟拖拉机。
  bool _typeMatches(SanDaHaCombo lead, SanDaHaCombo play) {
    if (lead.isSingle) return play.isSingle;
    if (lead.isPair) return play.isPair;
    if (lead.isTractor) return play.isTractor;
    return false;
  }

  /// 主牌毙牌的类型匹配：首家出对 → 毙牌必须是对；
  /// 首家出拖拉机 → 毙牌必须是同等对数的拖拉机。
  bool _bypassTypeMatches(SanDaHaCombo lead, SanDaHaCombo play) {
    if (lead.isPair) return play.isPair;
    if (lead.isTractor) {
      return play.isTractor && play.chainLength == lead.chainLength;
    }
    return true; // 单张随便
  }
}
