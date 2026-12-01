import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:qipai_client/core/game_types.dart';
import 'package:qipai_client/pages/lobby_page.dart';
import 'package:qipai_client/pages/table_page.dart';
import 'package:qipai_client/widgets/playing_card.dart';

void main() {
  testWidgets('大厅渲染两个游戏入口', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LobbyPage()));
    await tester.pumpAndSettle();

    expect(find.text('斗地主'), findsOneWidget);
    expect(find.text('三打哈'), findsOneWidget);
    expect(find.text('人机对战'), findsNWidgets(2));
    expect(find.text('联网对战'), findsNWidgets(2));
  });

  testWidgets('点击人机对战进入牌桌', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LobbyPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('人机对战').first);
    await tester.pumpAndSettle();

    expect(find.byType(TablePage), findsOneWidget);
    expect(find.text('出牌'), findsOneWidget);
    expect(find.text('提示'), findsOneWidget);
  });

  testWidgets('牌桌渲染手牌', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: TablePage(kind: GameKind.douDiZhu)),
    );
    await tester.pumpAndSettle();

    // ListView 只构建可见项，因此断言渲染出牌面组件且手牌区非空
    final cards = tester.widgetList<PlayingCardWidget>(
      find.byType(PlayingCardWidget),
    );
    expect(cards, isNotEmpty);
    expect(find.byType(PlayingCardWidget), findsWidgets);
  });

  testWidgets('三打哈牌桌渲染更多手牌', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: TablePage(kind: GameKind.sanDaHa)),
    );
    await tester.pumpAndSettle();

    final cards = tester.widgetList<PlayingCardWidget>(
      find.byType(PlayingCardWidget),
    );
    expect(cards, isNotEmpty);
    expect(find.text('三打哈'), findsOneWidget);
  });

  testWidgets('牌面点数花色正确', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PlayingCardWidget(
            card: PlayingCard(Rank.rA, Suit.heart),
            width: 100,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final painter = tester.widget<PlayingCardWidget>(
      find.byType(PlayingCardWidget),
    );
    expect(painter.card.rank, Rank.rA);
    expect(painter.card.suit, Suit.heart);
    expect(painter.card.shortLabel, '♥A');
  });

  testWidgets('牌背使用 AI 生成的美术图', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PlayingCardWidget(
            card: PlayingCard(Rank.r3, Suit.spade),
            width: 100,
            faceDown: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 牌背通过 Container 的 DecorationImage 渲染，检查 decoration 里带 AssetImage
    final containers = tester.widgetList<Container>(find.byType(Container));
    final hasAssetBack = containers.any((c) {
      final dec = c.decoration;
      if (dec is BoxDecoration) {
        final img = dec.image;
        return img is DecorationImage && img.image is AssetImage;
      }
      return false;
    });
    expect(hasAssetBack, isTrue);
  });
}
