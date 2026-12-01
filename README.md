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
| 客户端 UI（大厅/牌桌/牌面） | ✅ | 38 个测试全绿（含几何 + 像素级） |
| UI 真实渲染快照 | ✅ | 4 张 1080×2340 PNG，跑一次测试即重新生成 |
| Android APK | ✅ | release 44.0MB（arm64 + armeabi-v7a + x86_64），可安装运行 |
| 鸿蒙 HAP | ✅ | debug / release，免签名（签名需华为开发者账号） |

### 构建产物

```
dist/qipai-release.apk                                 (44.0MB)
dist/qipai-release-unsigned.hap                        (release HAP)
dist/qipai-debug-unsigned.hap                         (debug HAP)
```

### UI 真实渲染快照

设计与评审看的是**引擎实际画出来的东西**，不是文字描述。快照由 Flutter 真实
渲染管线落成 PNG（1080×2340 @3x，等效 360×780 逻辑像素）：

```bash
cd apps/client && flutter test test/ui_snapshot_test.dart
# 产物：docs/ui/lobby.png、table_doudizhu.png、table_doudizhu_selected.png、table_sandaha.png
```

| 场景 | 文件 |
|---|---|
| 大厅 | `docs/ui/lobby.png` |
| 斗地主牌桌 | `docs/ui/table_doudizhu.png` |
| 斗地主选牌态 | `docs/ui/table_doudizhu_selected.png` |
| 三打哈牌桌（4 人） | `docs/ui/table_sandaha.png` |

> 仓库里存的是 **600px 降采样版**（`assets/ui_b64/*.b64`，PNG 无法直连 GitHub
> 文本接口），跑 `python tools/restore_binaries.py` 可还原。

### 鸿蒙构建（一次性环境准备）

鸿蒙侧有 **三条硬约束**，踩一条就编不过，详见 DESIGN.md「附二」的坑 10–14：

1. **工程路径必须是纯 ASCII 的真实路径** —— 不能是 `subst` 盘符，也**不能含中文**。
   hvigor 既有 `realpathSync.native(p) === p` 的严格相等校验，又有路径字符集白名单。
2. **`DEVECO_SDK_HOME` 必须指向 SDK 根目录**（含 `default\` 的那一层）。
3. **HarmonyOS 6.x (API 24) 砍掉了 autoFill API**，而 flutter_flutter 自带的引擎 HAR
   按 API 17/18 编译 → 需要给 SDK 补回类型声明（纯类型层，运行时无影响）。

一键脚本：

```bash
# 1) 把 Flutter(鸿蒙) SDK 与工程复制到纯 ASCII 真实路径
python tools/ascii_stage.py

# 2) 把 DevEco 自带 SDK 复制到可写路径（Program Files 没有写权限）
python tools/copy_ohos_sdk.py

# 3) 给 SDK 补回被 API 24 删掉的 autoFill 类型声明
python tools/patch_ohos_sdk_autofill.py

# 4) 构建（debug / profile / release）
tools\build_ohos_ascii.bat release
```

> HAP 默认 **免签名**（`--no-codesign`）。HarmonyOS 真机安装需要 `.p7b` 设备证书，
> 只能由开发者在 DevEco Studio 里勾选
> `File → Project Structure → Signing Configs → Automatically generate signature` 生成。

## 环境

- Flutter **3.50.1**（鸿蒙需换用 OpenHarmony-SIG 的 `flutter_flutter` 分支，见 DESIGN.md §1.1）
- Android SDK 35 + Build-Tools 35.0.0 + JDK 17
- 鸿蒙侧：DevEco Studio 6.1.1 + OpenHarmony SDK **API 24**（`flutter_flutter` 的 `oh-3.50.0-preview` 分支）

> ⚠️ **Gradle 无法处理中文路径**（用 `subst` 映射可绕过）；
> ⚠️ **hvigor 连 subst 都不接受，且要求路径纯 ASCII**（详见上面「鸿蒙构建」）。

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

# 客户端全量测试（含 UI 快照出图）
cd apps/client && flutter test
```

### 测试都在守什么

| 测试 | 守住的东西 |
|---|---|
| `test/fan_hand_test.dart` | 扇形手牌**不溢出屏幕** + 每张牌**点数完整露出**（差 0.5px 就会把数字切掉半个） |
| `test/card_suit_test.dart` | 四种花色的**像素级**断言：黑桃/梅花的花柄不能被 nonZero 填充规则挖空 |
| `test/widget_test.dart` | 大厅入口、牌桌渲染、牌面数据正确性 |
| `test/ui_snapshot_test.dart` | 出真实渲染 PNG（不是断言像素，是给人看的） |

## 美术

UI 资源由 AI 生成。仓库里以 **base64 文本** 存储（二进制文件无法通过 GitHub MCP
的文本接口提交），还原方式：

```bash
python tools/restore_binaries.py        # 一次性还原全部二进制（图标/jar/美术/UI 快照）
```

| 文件 | 用途 |
|---|---|
| `lobby_bg.jpg` | 大厅背景（江南园林 + 翡翠绒面） |
| `table_bg.jpg` | 牌桌背景（绿绒 + 暗金回纹桌沿） |
| `card_back.jpg` | 牌背（暗红丝绸 + 烫金团花） |
| `app_logo.jpg` | 应用图标（祥云龙纹徽章） |

牌面本身用 Flutter `CustomPainter` 程序绘制 —— 54 种组合的点数花色必须绝对准确，
AI 出图无法保证，且放大后模糊。

**花色符号（♠♥♦♣）也是矢量路径**，不是 Unicode 字符：引擎默认字体（Roboto）
根本不含这些码位，靠系统字体 fallback 随时可能掉成豆腐块。

**字体兜底链**在 `AppTheme.fontFamilyFallback`：Flutter 的 `Material(textStyle:)`
会**整体替换** bodyMedium，按钮样式一旦自带 textStyle，字体族就丢了，
中文会掉回不含汉字的默认字体。详见 DESIGN.md「附二·二」坑 15–19。
