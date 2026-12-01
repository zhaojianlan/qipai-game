import 'package:player_profile/player_profile.dart';
import 'package:test/test.dart';

void main() {
  group('头衔阶梯', () {
    test('共 8 档，阈值递增且互不重叠', () {
      expect(TitleLadder.all.length, 8);
      for (var i = 1; i < TitleLadder.all.length; i++) {
        expect(
          TitleLadder.all[i].minScore > TitleLadder.all[i - 1].minScore,
          isTrue,
          reason: '${TitleLadder.all[i].id} 的阈值必须高于上一档',
        );
      }
      expect(TitleLadder.all.first.minScore, 0, reason: '必须从 0 分覆盖起');
    });

    test('档位名参考王者荣耀段位', () {
      expect(
        TitleLadder.all.map((e) => e.name).toList(),
        <String>[
          '青铜',
          '白银',
          '黄金',
          '铂金',
          '钻石',
          '星耀',
          '荣耀王者',
          '传说王者',
        ],
      );
    });

    test('每档都有独立颜色与描述', () {
      final colors = TitleLadder.all.map((e) => e.colorValue).toSet();
      expect(colors.length, TitleLadder.all.length, reason: '颜色不能重复');
      for (final tier in TitleLadder.all) {
        expect(tier.description.isNotEmpty, isTrue);
      }
    });
  });

  group('按分数取档位', () {
    test('score = 0 → 青铜', () {
      expect(TitleLadder.forScore(0).id, 'bronze');
    });

    test('每个档位的边界：恰好等于 minScore 就是该档', () {
      for (final tier in TitleLadder.all) {
        expect(
          TitleLadder.forScore(tier.minScore).id,
          tier.id,
          reason: 'score 恰好等于 ${tier.name} 的阈值就应该落在 ${tier.name}',
        );
      }
    });

    test('每个档位的边界：低于 minScore 就落到上一档', () {
      for (var i = 1; i < TitleLadder.all.length; i++) {
        final tier = TitleLadder.all[i];
        final below = tier.minScore - 1;
        expect(
          TitleLadder.forScore(below).id,
          TitleLadder.all[i - 1].id,
          reason: 'score=$below 应落在 ${TitleLadder.all[i - 1].name}',
        );
      }
    });

    test('超高分仍然是最高档', () {
      expect(TitleLadder.forScore(999999).id, 'legend');
    });
  });

  group('PlayerProfile 的头衔', () {
    test('currentTitle 按分数算，不看 currentTitleId', () {
      final profile = PlayerProfile(
        userId: 'u1',
        displayName: '测试员',
        score: 900,
        currentTitleId: 'bronze', // 故意写错，验证 getter 以分数为准
      );
      expect(profile.currentTitle.id, 'gold');
      expect(profile.currentTitle.name, '黄金');
    });

    test('分数不到就是低档', () {
      final profile = PlayerProfile(
        userId: 'u1',
        displayName: '测试员',
        score: 0,
      );
      expect(profile.currentTitle.id, 'bronze');
    });

    test('nextTitle 是下一个未达成的档位', () {
      final profile = PlayerProfile(
        userId: 'u1',
        displayName: '测试员',
        score: 300,
      );
      expect(profile.nextTitle?.id, 'gold');
      expect(profile.scoreToNextTitle, 600);
    });

    test('满级时 nextTitle 为 null', () {
      final profile = PlayerProfile(
        userId: 'u1',
        displayName: '测试员',
        score: 12000,
      );
      expect(profile.nextTitle, isNull);
      expect(profile.scoreToNextTitle, 0);
      expect(profile.currentTitle.id, 'legend');

      final over = PlayerProfile(
        userId: 'u1',
        displayName: '测试员',
        score: 999999,
      );
      expect(over.nextTitle, isNull);
    });

    test('结算后头衔跟随分数更新', () {
      final profile = PlayerProfile(
        userId: 'u1',
        displayName: '测试员',
      );
      expect(profile.currentTitle.id, 'bronze');
      profile.applyMatchResult(
        won: true,
        coins: 50,
        points: 30,
        scoreDelta: 950,
      );
      expect(profile.score, 950);
      expect(profile.currentTitle.id, 'gold');
      expect(profile.currentTitleId, 'gold', reason: '结算后展示头衔同步更新');
    });
  });
}
