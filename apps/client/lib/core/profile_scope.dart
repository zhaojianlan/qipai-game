import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:player_profile/player_profile.dart';

/// 全局玩家档案容器。
///
/// **为什么用全局单例而不是 Provider**：
/// 大厅、牌桌、商城、头衔页都要读写同一份钱包与段位，
/// 而快照测试会直接 `pumpWidget(LobbyPage())`（没有 Provider 祖先）——
/// 用单例 + [ChangeNotifier]，任何页面都能直接拿到，也不会因为
/// 缺少 Provider 祖先而在测试里炸掉。
class ProfileScope extends ChangeNotifier {
  ProfileScope._();

  /// 全局唯一实例。
  static final ProfileScope instance = ProfileScope._();

  /// 存档文件名。
  static const String fileName = 'qipai_profile.json';

  PlayerProfile _profile = PlayerProfile.defaults();

  /// 当前档案（钱包 / 段位 / 已购商品 / 战绩）。
  PlayerProfile get profile => _profile;

  /// 存档路径。
  ///
  /// **为什么用 `Directory.systemTemp`**：项目坚持「零原生依赖」，
  /// 没有 `path_provider` 这类含原生代码的插件就拿不到应用私有目录。
  /// 安卓 / 鸿蒙上 `systemTemp` 落在应用自己的缓存目录里，可写。
  /// 代价是系统可能清理它 —— 真要长期留存，得给两端各写一份
  /// 原生实现，或接受 path_provider 这一个插件。
  File get file => File('${Directory.systemTemp.path}/$fileName');

  /// 从磁盘读档。文件不存在 / 损坏时返回 false（保持默认档案）。
  Future<bool> load() async {
    try {
      final f = file;
      if (!await f.exists()) return false;
      final raw = await f.readAsString();
      if (raw.trim().isEmpty) return false;
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return false;
      _profile = PlayerProfile.fromJson(json);
      notifyListeners();
      return true;
    } catch (_) {
      // 存档坏了就当没有，不要让玩家进不去游戏
      return false;
    }
  }

  /// 写档。
  Future<void> save() async {
    try {
      await file.writeAsString(jsonEncode(_profile.toJson()), flush: true);
    } catch (_) {
      // 写不进去（比如目录不可写）也不能影响游戏进行
    }
  }

  /// 用外部档案替换当前档案（例如从登录信息恢复）。
  void replace(PlayerProfile profile) {
    _profile = profile;
    notifyListeners();
  }

  /// 结算一局：按胜负发放金币 / 积分 / 段位分，并自动存档。
  Future<void> applyMatchResult(bool won) async {
    _profile.applyStandardMatchResult(won);
    notifyListeners();
    await save();
  }

  /// 结算一局人机对战，返回结算明细供 UI 展示。
  ///
  /// [playerCount] 决定标准局注（斗地主 3 人 / 三打哈 4 人），必须按
  /// **实际玩法**传，否则局注会跟对不上。
  Future<MatchSettlement> applyAiMatchResult({
    required bool won,
    required int playerCount,
  }) async {
    final settlement =
        _profile.applyAiMatch(won: won, playerCount: playerCount);
    notifyListeners();
    await save();
    return settlement;
  }

  /// 结算一局局域网对战。collectedStake 由房主端下发（客户端不知道别人余额）。
  Future<MatchSettlement> applyLanMatchResult({
    required bool won,
    required int collectedStake,
    required int playerCount,
  }) async {
    final settlement = _profile.applyLanMatch(
      won: won,
      collectedStake: collectedStake,
      playerCount: playerCount,
    );
    notifyListeners();
    await save();
    return settlement;
  }

  /// 领取今日每日奖励；今天已领过返回 null。
  Future<DailyLoginReward?> claimDailyReward() async {
    final reward = _profile.claimDailyReward();
    notifyListeners();
    await save();
    return reward;
  }

  /// 商品购买 / 装备后调用：刷新界面并存档。
  Future<void> commit() async {
    notifyListeners();
    await save();
  }
}
