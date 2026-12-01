import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lan_core/lan_core.dart';
import 'package:player_profile/player_profile.dart';

import 'package:qipai_client/core/game_types.dart';
import 'package:qipai_client/core/profile_scope.dart';
import 'package:qipai_client/net/game_client.dart';
import 'package:qipai_client/pages/lan_table_page.dart';
import 'package:qipai_client/pages/lobby_page.dart';
import 'package:qipai_client/pages/table_page.dart';
import 'package:qipai_client/theme/app_theme.dart';

import 'support/test_fonts.dart';

/// 新经济系统（局注 / 系统池 / 每日签到 / 跨端钱包上报）的行为测试。
///
/// **为什么单独一个文件**：这些是**跨页面的契约** —— 数值来自 `player_profile`，
/// 页面只负责展示。谁改了数值、谁忘了上报余额，在这里会立刻炸。
void main() {
  setUpAll(() async {
    // 载入真实字体：引擎测试字体每个字形都是 1em 宽，
    // 不载字体的话文字宽度全是假的，会误报溢出。
    await loadTestFonts();
    AppTheme.fontFamilyOverride = 'Roboto';
  });

  /// 换成一个干净的档案，跑完还原。
  void useProfile(void Function(PlayerProfile p) setup) {
    final original = ProfileScope.instance.profile;
    final p = PlayerProfile(userId: 'u_me', displayName: '本地玩家', score: 300);
    p.wallet.coins = 1000;
    p.wallet.points = 20;
    setup(p);
    ProfileScope.instance.replace(p);
    addTearDown(() => ProfileScope.instance.replace(original));
  }

  group('人机局结算', () {
    test('输了要扣一份局注，并给少量积分与段位分', () async {
      useProfile((_) {});
      final before = ProfileScope.instance.profile;

      final s = await ProfileScope.instance.applyAiMatchResult(
        won: false,
        playerCount: 3,
      );

      expect(s.won, isFalse);
      expect(s.stakePaid, MatchEconomy.stakeFor(3));
      expect(s.points, MatchEconomy.losePoints);
      expect(s.scoreDelta, MatchEconomy.loseScore);
      expect(s.coinDelta, -MatchEconomy.stakeFor(3));
      // 输掉的局注进系统池（自己的钱在池里，下一局还能翻本）。
      expect(before.systemPool + s.stakePaid, MatchEconomy.starterPool);
      expect(before.wallet.coins, 1000 - MatchEconomy.stakeFor(3));
    });

    test('赢了拿系统奖励 + 连胜奖励 + 系统池返还', () async {
      useProfile((p) {
        p.winStreak = 2; // 这一局赢了 → 3 连胜
        p.systemPool = MatchEconomy.starterPool;
      });
      final before = ProfileScope.instance.profile;

      final s = await ProfileScope.instance.applyAiMatchResult(
        won: true,
        playerCount: 3,
      );

      expect(s.won, isTrue);
      expect(s.systemCoins, MatchEconomy.winSystemCoins);
      expect(s.streakBonus, MatchEconomy.streakBonusFor(3));
      expect(s.poolRefund, MatchEconomy.stakeFor(3));
      expect(s.points, MatchEconomy.winPoints);
      expect(s.coinDelta,
          MatchEconomy.winSystemCoins +
              MatchEconomy.streakBonusFor(3) +
              MatchEconomy.stakeFor(3));
      expect(before.wallet.coins,
          1000 + MatchEconomy.winSystemCoins +
              MatchEconomy.streakBonusFor(3) +
              MatchEconomy.stakeFor(3));
    });

    test('人数不同局注不同：斗地主 3 人 / 三打哈 4 人', () async {
      useProfile((_) {});
      final ddz =
          await ProfileScope.instance.applyAiMatchResult(won: false, playerCount: 3);
      final sdh =
          await ProfileScope.instance.applyAiMatchResult(won: false, playerCount: 4);

      expect(ddz.stakePaid, MatchEconomy.stakeDouDiZhu);
      expect(sdh.stakePaid, MatchEconomy.stakeSanDaHa);
    });
    testWidgets('本地牌桌认输：按失败结算，扣掉一份局注', (tester) async {
      // 牌桌是横屏布局，按真机尺寸跑。
      tester.view.physicalSize = const Size(2340, 1080);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      useProfile((_) {});
      final before = ProfileScope.instance.profile;

      await tester.pumpWidget(
        const MaterialApp(home: TablePage(kind: GameKind.douDiZhu)),
      );
      await tester.pump();

      await tester.tap(find.text('认输'));
      await tester.pump();
      await _settle(tester);

      // 输了照样结算：扣局注、给安慰积分与段位分。
      expect(find.text('本局落败'), findsOneWidget);
      expect(before.wallet.coins, 1000 - MatchEconomy.stakeFor(3));
      expect(before.wallet.points, 20 + MatchEconomy.losePoints);
    });
  });

  group('局域网局结算', () {
    test('收走败方局注要算进净变化', () async {
      useProfile((_) {});
      final before = ProfileScope.instance.profile;

      final s = await ProfileScope.instance.applyLanMatchResult(
        won: true,
        collectedStake: 60,
        playerCount: 3,
      );

      expect(s.stakeCollected, 60);
      expect(s.coinDelta, MatchEconomy.winSystemCoins + 60);
      expect(before.wallet.coins, 1000 + MatchEconomy.winSystemCoins + 60);
    });
  });

  group('每日签到', () {
    test('领到奖励：币与积分到账，连续天数 +1，同一天不能再领', () async {
      useProfile((_) {});
      final before = ProfileScope.instance.profile;

      final reward = await ProfileScope.instance.claimDailyReward();

      expect(reward, isNotNull);
      expect(reward!.dayIndex, 1);
      expect(reward.baseCoins, MatchEconomy.dailyCoinLadder.first);
      expect(reward.totalCoins, greaterThan(0));
      expect(reward.totalPoints, greaterThan(0));
      expect(before.dailyStreak, 1);
      expect(before.wallet.coins, 1000 + reward.totalCoins);

      // 同一天再领 → 返回 null（不重复发钱）
      final again = await ProfileScope.instance.claimDailyReward();
      expect(again, isNull);
      expect(before.wallet.coins, 1000 + reward.totalCoins);
    });

    test('断签：上次不是昨天，连续天数归零重新算', () async {
      useProfile((p) {
        p.dailyStreak = 5;
        p.lastDailyClaimDate = PlayerProfile.dateKey(
          DateTime.now().subtract(const Duration(days: 3)),
        );
      });
      final p = ProfileScope.instance.profile;

      final preview = p.previewDailyReward();
      expect(preview.streakBefore, 0, reason: '断签后从第 1 天重新开始');
      expect(preview.dayIndex, 1);
    });

    testWidgets('签到面板：点「领取」后到账并给出反馈', (tester) async {
      useProfile((_) {});
      await tester.pumpWidget(
        const MaterialApp(home: LobbyPage()),
      );
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('dailyLoginEntry')));
      await tester.pump();
      expect(find.text('每日签到'), findsOneWidget);

      await tester.tap(find.text('领取'));
      // 领取会写档（真实文件 I/O），要给真实事件循环跑完的时间。
      await _settle(tester);

      expect(find.textContaining('获得'), findsOneWidget);
      expect(ProfileScope.instance.profile.dailyStreak, 1);

      // 再点一次 → 明确提示「今天已经领过了」，不是死按钮。
      await tester.tap(find.text('领取'));
      await _settle(tester);
      expect(find.text('今天已经领过了，明日再来'), findsOneWidget);
    });
  });

  group('局域网钱包上报', () {
    test('reportWallet 发的是 walletReport 协议', () {
      final client = _RecordingClient();
      client.reportWallet(1234);
      expect(client.sent, hasLength(1));
      expect(client.sent.single.type, LanProtocol.walletReport);
      expect(client.sent.single.data['coins'], 1234);
    });

    testWidgets('收到 roomState 就上报一次余额', (tester) async {
      useProfile((_) {});
      final client = _FakeClient();

      await tester.pumpWidget(
        MaterialApp(
          home: LanTablePage(client: client, kind: GameKind.douDiZhu),
        ),
      );
      await tester.pump();

      client.emit(const ServerMessage(LanProtocol.roomState, {'roomId': 'r'}));
      await tester.pump();

      expect(client.wallets, [ProfileScope.instance.profile.wallet.coins]);
    });

    testWidgets('结算后按房主端下发的 economy 结算，并再次上报余额', (tester) async {
      useProfile((_) {});
      final client = _FakeClient();
      final before = ProfileScope.instance.profile;

      await tester.pumpWidget(
        MaterialApp(
          home: LanTablePage(client: client, kind: GameKind.douDiZhu),
        ),
      );
      await tester.pump();

      // 1) 进房（收到 roomState）→ 上报一次当前余额
      client.emit(const ServerMessage(LanProtocol.roomState, {'roomId': 'r'}));
      await tester.pump();
      expect(client.wallets, [1000]);

      // 2) 牌局结束 → 按房主端下发的 economy 结算
      client.emit(ServerMessage(LanProtocol.gameState, _finishedState()));
      await tester.pump();
      // 结算里有写档（真实文件 I/O）。
      await _settle(tester);

      // 房主端说：赢了，收走败方 60 币。
      expect(before.wallet.coins, 1000 + MatchEconomy.winSystemCoins + 60);
      // 3) 余额变了 → 再上报一次给房主（下一局要按新余额算局注）。
      expect(client.wallets, [1000, before.wallet.coins]);
    });
  });
}

/// 让真实文件 I/O 跑完（写档），并把界面 pump 到位。
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// 记录发出去的消息（不连真服务器）。
class _RecordingClient extends GameClient {
  _RecordingClient() : super(baseUrl: 'ws://127.0.0.1:1/ws');

  final List<({String type, Map<String, dynamic> data})> sent = <({String type, Map<String, dynamic> data})>[];

  @override
  void send(String type, [Map<String, dynamic> data = const {}]) {
    sent.add((type: type, data: data));
  }
}

/// 可以手动注入服务端消息、并记录余额上报的假客户端。
class _FakeClient extends GameClient {
  _FakeClient() : super(baseUrl: 'ws://127.0.0.1:1/ws');

  final StreamController<ServerMessage> _ctrl =
      StreamController<ServerMessage>.broadcast();

  /// 客户端上报过的余额。
  final List<int> wallets = <int>[];

  @override
  Stream<ServerMessage> get messages => _ctrl.stream;

  @override
  String? get userId => 'u_me';

  @override
  void reportWallet(int coins) => wallets.add(coins);

  void emit(ServerMessage msg) => _ctrl.add(msg);

  @override
  Future<void> dispose() async {
    await _ctrl.close();
    await super.dispose();
  }
}

/// 造一局「我赢了」的局域网结算数据（含房主端下发的经济明细）。
Map<String, dynamic> _finishedState() {
  return <String, dynamic>{
    'roomId': 'lan_demo_1',
    'kind': 'douDiZhu',
    'phase': 'finished',
    'currentSeat': 0,
    'mySeat': 0,
    'winnerId': 'u_me',
    'seats': [
      {'seatIndex': 0, 'playerId': 'u_me', 'userId': 'u_me', 'name': '我', 'isBot': false, 'isHost': true, 'online': true, 'handSize': 0},
      {'seatIndex': 1, 'playerId': 'bot_1', 'userId': '', 'name': '电脑玩家', 'isBot': true, 'isHost': false, 'online': true, 'handSize': 5},
      {'seatIndex': 2, 'playerId': 'u_other', 'userId': 'u_other', 'name': '阿强', 'isBot': false, 'isHost': false, 'online': true, 'handSize': 8},
    ],
    'myHand': const <Map<String, dynamic>>[],
    'settlement': <String, dynamic>{
      'results': <String, dynamic>{'u_me': true, 'u_other': false},
      'economy': <String, dynamic>{
        'u_me': <String, dynamic>{
          'stakePaid': 0,
          'stakeCollected': 60,
          'stake': MatchEconomy.stakeFor(3),
        },
      },
    },
  };
}
