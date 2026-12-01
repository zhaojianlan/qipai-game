# 棋牌堂 — 斗地主 / 三打哈

跨端棋牌游戏 App，支持 **Android** 与 **HarmonyOS（鸿蒙）**，
含 **人机对战** 与 **联网对战** 两种模式，UI 美术由 AI 生成。

## 游戏

| 游戏 | 人数 | 玩法要点 |
|---|---|---|
| **斗地主** | 3 人 | 经典叫地主，牌型含顺子/连对/飞机/四带二/炸弹/王炸 |
| **三打哈** | 4 人 | 两副牌去掉 3、4（92 张），王/2/7 为常主，拖拉机+甩牌+抠底，三打一 |

两款游戏的规则差异见 [DESIGN.md](DESIGN.md) 第 1.3 节。

## 架构

```
packages/game_core/   纯 Dart 规则引擎（零 Flutter 依赖）
apps/client/          Flutter 客户端 → Android APK / 鸿蒙 HAP
apps/server/          Dart WebSocket 服务端 → 权威裁决
assets/art_b64/       AI 生成的 UI 美术（base64 存储）
```

**关键设计**：客户端与服务端**共用同一份 `game_core`**，
规则判定逻辑只写一遍，从根上杜绝「客户端能出、服务端判非法」这类 bug，
同时堵死伪造牌型/伪造手牌的作弊路径。

## 当前进度

| 模块 | 状态 | 验证 |
|---|---|---|
| 规则引擎（斗地主 + 三打哈 + AI） | ✅ | 62 个单测全绿 |
| 端到端联机（3 客户端） | ✅ | 13 项检查全通过 |
| 客户端 UI（大厅/牌桌/牌面） | ✅ | 6 个 widget 测试全绿 |
| Android APK | ✅ | release 49.5MB，可安装运行 |
| 鸿蒙 HAP | ⏳ | 需装 DevEco Studio + OpenHarmony SDK |

### 构建产物

```
apps/client/build/app/outputs/flutter-apk/app-release.apk   (49.5MB)
```

## 环境

- Flutter **3.50.1**（鸿蒙需换用 OpenHarmony-SIG 的 `flutter_flutter` 分支，见 DESIGN.md §1.1）
- Android SDK 35 + Build-Tools 35.0.0 + JDK 17
- 鸿蒙侧：OpenHarmony SDK API 12 + DevEco Studio 5.0

> ⚠️ **Gradle 无法处理中文路径**。若工程位于中文目录，
> 请用 `subst` 映射到 ASCII 盘符，详见 DESIGN.md「附二：实施过程中的实测坑」。

## 开发

```bash
# 规则引擎单测
cd packages/game_core && dart test

# 客户端
cd apps/client && flutter run

# 服务端
cd apps/server && dart run lib/server.dart

# 端到端联机测试（需先启动服务端）
cd apps/server && dart run tool/e2e_test.dart
```

## 美术

UI 资源由 AI 生成。仓库里以 **base64 文本** 存储（二进制文件无法通过 GitHub MCP
的文本接口提交），还原方式：

```bash
python tools/restore_art.py          # assets/art_b64/*.b64 → assets/art/*.jpg
```

| 文件 | 用途 |
|---|---|
| `lobby_bg.jpg` | 大厅背景（江南园林 + 翡翠绒面） |
| `table_bg.jpg` | 牌桌背景（绿绒 + 暗金回纹桌沿） |
| `card_back.jpg` | 牌背（暗红丝绸 + 烫金团花） |
| `app_logo.jpg` | 应用图标（祥云龙纹徽章） |

牌面本身用 Flutter `CustomPainter` 程序绘制 —— 54 种组合的点数花色必须绝对准确，
AI 出图无法保证，且放大后模糊。
