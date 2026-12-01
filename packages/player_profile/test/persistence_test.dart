import 'dart:convert';
import 'dart:io';

import 'package:player_profile/player_profile.dart';
import 'package:test/test.dart';

/// 造一个「什么字段都填满」的档案，用来验证 JSON 往返不丢信息。
PlayerProfile _fullProfile() => PlayerProfile(
      userId: 'u-123',
      displayName: '青衫客',
      score: 1850,
      wallet: Wallet(coins: 4321, points: 765),
      ownedItemIds: <String>{
        'outfit_yunwen_jinpao',
        'outfit_anwen_xuanjia',
        'char_moyi_ke',
      },
      equippedCharacterId: 'char_moyi_ke',
      equippedOutfitIds: <String>{
        'outfit_yunwen_jinpao',
        'outfit_anwen_xuanjia',
      },
      currentTitleId: 'platinum',
      stats: PlayerStats(
        gamesPlayed: 42,
        gamesWon: 27,
        totalCoinsEarned: 2100,
        totalPointsEarned: 1260,
      ),
    );

void main() {
  group('JSON 往返', () {
    test('PlayerProfile.toJson → fromJson 后所有字段一致', () {
      final original = _fullProfile();
      final restored = PlayerProfile.fromJson(
        jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
      );

      expect(restored.userId, original.userId);
      expect(restored.displayName, original.displayName);
      expect(restored.score, original.score);
      expect(restored.wallet.coins, original.wallet.coins);
      expect(restored.wallet.points, original.wallet.points);
      expect(restored.ownedItemIds, original.ownedItemIds);
      expect(restored.equippedCharacterId, original.equippedCharacterId);
      expect(restored.equippedOutfitIds, original.equippedOutfitIds);
      expect(restored.currentTitleId, original.currentTitleId);
      expect(restored.stats.gamesPlayed, original.stats.gamesPlayed);
      expect(restored.stats.gamesWon, original.stats.gamesWon);
      expect(restored.stats.totalCoinsEarned, original.stats.totalCoinsEarned);
      expect(restored.stats.totalPointsEarned, original.stats.totalPointsEarned);
    });

    test('Wallet.toJson → fromJson 往返一致', () {
      final wallet = Wallet(coins: 888, points: 99);
      final restored = Wallet.fromJson(
        jsonDecode(jsonEncode(wallet.toJson())) as Map<String, dynamic>,
      );
      expect(restored.coins, 888);
      expect(restored.points, 99);
    });

    test('空档案也能往返', () {
      final original = PlayerProfile(
        userId: 'u-empty',
        displayName: '空档案',
      );
      final restored = PlayerProfile.fromJson(
        jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
      );
      expect(restored.ownedItemIds, isEmpty);
      expect(restored.equippedOutfitIds, isEmpty);
      expect(restored.equippedCharacterId, isNull);
      expect(restored.currentTitleId, isNull);
      expect(restored.wallet.coins, 0);
      expect(restored.stats.gamesPlayed, 0);
    });

    test('中文昵称经过 JSON 编码后不乱码', () {
      final original = _fullProfile();
      final raw = jsonEncode(original.toJson());
      expect(raw.contains('青衫客'), isTrue);
      final restored = PlayerProfile.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      expect(restored.displayName, '青衫客');
    });
  });

  group('文件持久化', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('player_profile_test');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('save → load 往返一致', () async {
      final path = '${tempDir.path}${Platform.pathSeparator}profile.json';
      final store = ProfileStore(profile: _fullProfile());
      await store.save(path);

      final loaded = await ProfileStore().load(path);

      expect(loaded.userId, 'u-123');
      expect(loaded.displayName, '青衫客');
      expect(loaded.score, 1850);
      expect(loaded.wallet.coins, 4321);
      expect(loaded.wallet.points, 765);
      expect(loaded.ownedItemIds.length, 3);
      expect(loaded.equippedCharacterId, 'char_moyi_ke');
      expect(loaded.equippedOutfitIds.length, 2);
      expect(loaded.currentTitleId, 'platinum');
      expect(loaded.stats.gamesPlayed, 42);
      expect(loaded.stats.gamesWon, 27);
    });

    test('文件不存在时返回默认档案，不抛异常', () async {
      final path = '${tempDir.path}${Platform.pathSeparator}missing.json';
      final loaded = await ProfileStore().load(path);
      expect(loaded.userId, 'local');
      expect(loaded.wallet.coins, PlayerProfile.starterCoins);
    });

    test('文件内容损坏时回落默认档案，不抛异常', () async {
      final path = '${tempDir.path}${Platform.pathSeparator}broken.json';
      await File(path).writeAsString('{ 这不是合法 JSON', encoding: utf8);
      final loaded = await ProfileStore().load(path);
      expect(loaded.userId, 'local');
    });

    test('写出的文件是 UTF-8 无 BOM', () async {
      final path = '${tempDir.path}${Platform.pathSeparator}nobom.json';
      final store = ProfileStore(profile: _fullProfile());
      await store.save(path);

      final bytes = await File(path).readAsBytes();
      expect(bytes.length, greaterThan(3));
      expect(bytes[0], isNot(0xEF), reason: '不能带 UTF-8 BOM');
      expect(bytes[1], isNot(0xBB));
      expect(bytes[2], isNot(0xBF));

      // 重新读一遍中文仍然是好的
      final text = await File(path).readAsString(encoding: utf8);
      expect(text.contains('青衫客'), isTrue);
    });

    test('父目录不存在时自动创建', () async {
      final path =
          '${tempDir.path}${Platform.pathSeparator}sub${Platform.pathSeparator}deep${Platform.pathSeparator}profile.json';
      final store = ProfileStore(profile: _fullProfile());
      await store.save(path);
      expect(await File(path).exists(), isTrue);
    });

    test('save 之后 store.profile 就是当前档案', () async {
      final path = '${tempDir.path}${Platform.pathSeparator}profile.json';
      final store = ProfileStore(profile: _fullProfile());
      await store.save(path);
      expect(store.profile.userId, 'u-123');
    });
  });
}
