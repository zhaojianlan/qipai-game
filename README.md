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
assets/art/           AI 生成的 UI 美术资源
```

**关键设计**：客户端与服务端**共用同一份 `game_core`**，
规则判定逻辑只写一遍，从根上杜绝「客户端能出、服务端判非法」这类 bug，
同时堵死伪造牌型/伪造手牌的作弊路径。

## 环境

- Flutter **3.50.1**（鸿蒙需换用 OpenHarmony-SIG 的 `flutter_flutter` 分支，见 DESIGN.md §1.1）
- Android SDK 35 + Build-Tools 35.0.0 + JDK 17
- 鸿蒙侧：OpenHarmony SDK API 12 + DevEco Studio 5.0

## 开发

```bash
# 规则引擎单测
cd packages/game_core && dart test

# 客户端
cd apps/client && flutter run

# 服务端
cd apps/server && dart run bin/server.dart
```

## 美术

UI 资源由 AI 生成，位于 `assets/art/`：
`lobby_bg.jpg`（大厅）、`table_bg.jpg`（牌桌）、`card_back.jpg`（牌背）、`app_logo.jpg`（图标）。

牌面本身用 Flutter `CustomPainter` 程序绘制 —— 54 种组合的点数花色必须绝对准确，
AI 出图无法保证，且放大后模糊。
