import 'dart:convert';
import 'dart:io';

import 'player_profile.dart';

/// 玩家档案的存取。
///
/// **为什么用 dart:io 而不是 shared_preferences**：
/// 本项目要求「纯 Dart、零原生依赖」，而 shared_preferences 会引入
/// Android / HarmonyOS 原生插件代码，破坏这一约束。这里直接用 [File] +
/// [jsonEncode] 写一个 JSON 文件，客户端与将来的服务端都能复用。
class ProfileStore {
  ProfileStore({PlayerProfile? profile})
      : profile = profile ?? PlayerProfile.defaults();

  /// 当前持有的档案。
  PlayerProfile profile;

  /// 默认存档路径：应用私有目录下的 `qipai_profile.json`。
  ///
  /// [Directory.systemTemp] 在 Android / HarmonyOS 上就是**应用私有缓存目录**，
  /// 外部应用读不到；桌面端则落在系统临时目录。
  static String defaultPath() {
    final sep = Platform.pathSeparator;
    return '${Directory.systemTemp.path}${sep}qipai_profile.json';
  }

  /// 读取档案。
  ///
  /// - 文件不存在 → 返回**新建的默认档案**，不抛异常。
  /// - 文件内容损坏（非法 JSON）→ 同样回落到默认档案，不抛异常。
  ///
  /// 读取成功后会同步到 [profile]。
  Future<PlayerProfile> load(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      profile = PlayerProfile.defaults();
      return profile;
    }
    try {
      final raw = await file.readAsString(encoding: utf8);
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        profile = PlayerProfile.defaults();
        return profile;
      }
      profile = PlayerProfile.fromJson(decoded.cast<String, dynamic>());
    } catch (_) {
      // 存档损坏不应当让客户端起不来 —— 回落默认档案即可。
      profile = PlayerProfile.defaults();
    }
    return profile;
  }

  /// 写入档案（**UTF-8 无 BOM**）。
  ///
  /// 父目录不存在会自动创建。
  Future<void> save(String path) async {
    final file = File(path);
    final dir = file.parent;
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    await file.writeAsString(
      jsonEncode(profile.toJson()),
      encoding: utf8,
      flush: true,
    );
  }
}
