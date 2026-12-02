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
packages/game_core/        纯 Dart 规则引擎（零 Flutter 依赖）
packages/lan_core/         纯 Dart 局域网核心（零依赖，只用 dart:io）
packages/player_profile/   纯 Dart 玩家档案（钱包 / 商城 / 头衔，零 Flutter 依赖）
apps/client/               Flutter 客户端 → Android APK / 鸿蒙 HAP
apps/server/               Dart WebSocket 服务端 → 公网权威裁决
assets/art_b64/            AI 生成的 UI 美术（base64 存储）
apps/client/assets/chars/ AI 生成的写实国潮人物立绘（透明 PNG，直接进客户端包）
assets/chars/drafts/       早期人物方向稿（历史对照）
```

**关键设计**：客户端与服务端**共用同一份 `game_core`**，
规则判定逻辑只写一遍，从根上杜绝「客户端能出、服务端判非法」这类 bug，
同时堵死伪造牌型/伪造手牌的作弊路径。

## 功能

| 功能 | 说明 |
|---|---|
| **只做横屏** | 锁定 landscape，手牌**水平整齐直排**（不扇形），17 张几乎完全展开 |
| 人机对战 | 本地演示牌桌（AI 出牌提示），打完一局结算金币 / 积分 |
| **局域网联机** | 房主手机即服务器；同 WiFi / 热点下搜房加入；房主可把空位设为电脑玩家 |
| **商城** | 游戏币 + 积分双货币；8 件服装 + 4 位角色（**AI 生成的写实国潮立绘**），可购买、穿戴、换角色 |
| **头衔** | 王者荣耀式 8 档段位（青铜 → 传说王者），按段位分自动晋升 |
| **经济系统** | 局注跨玩家转移 + 系统对局奖励 + 连胜奖励 + 每日签到（含 7 天解锁） |

### 经济系统怎么算的

两种货币，各管一件事：**游戏币**买服装 / 角色，**积分**买积分专属的稀有外观。

规则全部集中在 `packages/player_profile/lib/src/economy.dart` 一个文件里（客户端和房主端引用同一份，数值不会漂移）：

| | 胜方 | 败方 |
|---|---|---|
| **人机局** | 系统奖励 **35 币** + 从系统池取回 ≤ 一份局注（30） | 付出 ≤ 一份局注（30），进系统池可翻本 |
| **联网真人局** | 系统奖励 **35 币** + **收走所有真人败者实付的局注** | 付出 ≤ 一份局注（30），直接转给赢家 |

- **局注**：斗地主（3 人）30 币/人，三打哈（4 人）40 币/人。余额不足只扣到 0，**不欠账**。
- **连胜**：3 连胜 +25 币，5 连胜 +60 币（取最高档，断连清零）。
- **每日签到**：连续登录阶梯 10 → 50 币，**第 7 天额外解锁前 6 天之和（112 币 / 19 积分）**；
  每天另有「累计对局收益 × 1.5%（封顶 100）× 头衔系数」的比例加成。断一天连续天数归零。

**为什么要这么定**（数值平衡）：

- 局注在赢家与败者之间**零和**，不创造也不销毁币 —— 系统奖励是**唯一**的净通胀源；
- 一次典型的休闲日（人机 5 局、胜率 50%）净增约 **170 币**，一周约 **1200 币**；
- 对照商城总币价 15,800 币 → 约 **13 周全收集**，传说级外观（5000 币）约 **4 周**；
- 人机局与联网局的**系统注入速率一致**（都是 35/胜局），联网还能从对手手里拿钱，
  风险更高、收益也更高。

> 这些数字是 `packages/player_profile/tool/economy_sim.dart` 跑出来的，
> `packages/player_profile/test/economy_test.dart` 的「数值平衡」组会守住上下界。
> 想调平衡性改 `packages/player_profile/lib/src/economy.dart` 一个文件即可。

### 局域网联机怎么玩

1. 同一 WiFi / 手机热点下，其中一人在大厅点「联网对战」→「创建房间」；
2. 其他人在同一网络点「联网对战」，房间会出现在「附近的房间」里 → 点「加入」；
3. 房主点任意座位可把它切换成**电脑玩家**（凑不齐人也能开局）；
4. 房主点「开始游戏」→ 服务端发牌、裁决出牌，电脑玩家自动出牌。

> 搜不到房间？部分企业 WiFi / 访客网络会屏蔽 UDP 广播 ——
> 在搜索页底部**手动输入房主 IP**（如 `192.168.1.5`）用单播查询即可。

## 当前进度

| 模块 | 状态 | 验证 |
|---|---|---|
| 规则引擎（斗地主 + 三打哈 + AI） | ✅ | 62 个单测全绿，`dart analyze --fatal-infos` 无 issue |
| 局域网核心（房间 / 房主服务 / 牌局裁决） | ✅ | 46 个单测（含 3 条真起服务的端到端、5 条跨端局注转移） |
| 玩家档案（钱包 / 商城 / 头衔 / **经济系统**） | ✅ | 86 个单测全绿（含「数值平衡」组） |
| 服务端协议层 | ✅ | 11 个单测（畸形 JSON 不许变成合法指令、牌编码越界要拒） |
| 端到端联机（3 客户端，公网服务端） | ✅ | 13 项检查全通过 |
| 客户端 UI（大厅/牌桌/局域网/商城/头衔/**签到**） | ✅ | 68 个测试全绿（含几何 + 像素级） |
| 人物立绘（4 角色 + 8 服装） | ✅ | 12 张 AI 写实国潮半身像，抠图透明底，商城 / 大厅已接真实头像 |
| UI 真实渲染快照 | ✅ | 13 张 2340×1080 PNG，跑一次测试即重新生成 |
| 源码托管（GitHub） | ✅ | `zhaojianlan/qipai-game`（public），逐文件 SHA 校验一致 |
| GitHub Actions CI | ⚠️ | 工作流已写好（`.github/workflows/ci.yml`），但**连接器推不上去**（见下） |
| Android APK | ✅ | release |
| 鸿蒙 HAP | ✅ | debug / release，免签名（签名需华为开发者账号） |
| **鸿蒙模拟器实跑** | ✅ | x64 debug HAP → 签名 → 装进 DevEco 模拟器（Mate 602 / API 24）→ 大厅 + 斗地主牌桌实测渲染正常 |
| **真机两机联机** | ⏳ | 协议与逻辑已通，**还没在两台真机上跑过一整局** |

### 构建产物

```
dist/qipai-release.apk                                 (51.5MB, 2026-12-02)
dist/qipai-release-unsigned.hap                        (25.3MB, release 免签名, 2026-12-02)
dist/qipai-debug-unsigned.hap                          (97.6MB, 上一轮 debug 产物)
```

SHA256：

```
qipai-release.apk           758A8D82A04F0E321370AE269CED568C6106C9A796FA6406EFD718CAD5C0DF14
qipai-release-unsigned.hap  8E32DBBC221BFADB43E65CB1038DD5628A8CCC35193B47C7F5DBF8F209FDFD67
```

### UI 真实渲染快照

设计与评审看的是**引擎实际画出来的东西**，不是文字描述。快照由 Flutter 真实
渲染管线落成 PNG（**横屏** 2340×1080 @3x，等效 780×360 逻辑像素）：

```bash
cd apps/client && flutter test test/ui_snapshot_test.dart
```

| 场景 | 文件 |
|---|---|
| 大厅 | `docs/ui/lobby.png` |
| 大厅（已装备角色，头像显示真人立绘） | `docs/ui/lobby_equipped.png` |
| 斗地主牌桌 | `docs/ui/table_doudizhu.png` |
| 斗地主选牌态 | `docs/ui/table_doudizhu_selected.png` |
| 三打哈牌桌（4 人） | `docs/ui/table_sandaha.png` |
| 局域网搜索页 | `docs/ui/lan_search.png` |
| 局域网房间座位板 | `docs/ui/lan_room.png` |
| 局域网对局牌桌 | `docs/ui/lan_table.png` |
| 商城（服装页） | `docs/ui/shop.png` |
| 商城（角色页） | `docs/ui/shop_chars.png` |
| 头衔页 | `docs/ui/titles.png` |
| **每日签到面板（7 天阶梯）** | `docs/ui/daily_login.png` |
| **结算明细面板** | `docs/ui/settlement.png` |

> 仓库里存的是 **600px 降采样版**（`assets/ui_b64/*.b64`，PNG 无法直连 GitHub
> 文本接口），跑 `python tools/restore_binaries.py` 可还原。
>
> ⚠️ 快照变了要**连着 base64 一起重生成**，否则仓库里存的是旧图：
> ```bash
> python tools/make_ui_b64.py      # 重新生成降采样预览
> python tools/verify_ui_b64.py    # 校验预览与当前 PNG 逐字节一致
> ```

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

### 在 DevEco Studio 里打开并调试

DevEco 要打开的是 **DevEco 工程根**，不是 Flutter 工程根：

```
D:\newpro\game\qipai-build\apps\client\ohos      ← File → Open 选这个
```

里面是 `AppScope/` + `entry/` + `build-profile.json5` 这套 DevEco 结构，
`ohos/hvigorfile.ts` 挂了 `flutter-hvigor-plugin`，构建时会自动调 Flutter 引擎。

**打开前必须先做两件事**，否则 Build 一定失败：

| # | 动作 | 不做的后果 |
|---|---|---|
| 1 | 管理员运行 `tools\patch_deveco_sdk.bat` | DevEco 只用它**自带**的 SDK（`Program Files` 下不可写），autoFill 类型声明没补 → `assembleHap` 阶段 15 个 ArkTS 编译错误 |
| 2 | `File → Project Structure → Signing Configs → 勾「自动签名」` | 装不上（缺 `.p7b`）。**顺序：先让设备连上，再点自动签名**，设备 UDID 才会写进 `.p7b` 白名单 |

调试顺序：

```
1. Device Manager 起模拟器（Mate 602，API 24，x86_64）
2. 顶部设备下拉选中它
3. ▶ Run  →  DevEco 自动出 x64 变体并安装
```

> ⚠️ **起模拟器前先腾出 ≥3GB 可用内存。** 内存不够时 guest OS 起不来
> （日志：`The host computer's memory is ： 1452 ,which is less than 3(GB)`），
> 表现是 hdc 端口一直不出现。首次启动还要 3~5 分钟做镜像签名校验，别急着判死。

命令行等价物（模拟器 x86_64，务必加 `--target-platform ohos-x64`）：

```bash
# 起模拟器（注意 instancePath 要指“父目录”，指到实例目录会报 not found）
"D:\Program Files\Huawei\DevEco Studio\tools\emulator\Emulator.exe" -start "Mate 602" \
  -instancePath "C:\Users\27930\AppData\Local\Huawei\Emulator\deployed" \
  -imageRoot "C:\Users\27930\AppData\Local\Huawei\Sdk"

# 连上（模拟器监听 5555，用 tconn 不是 connect）
hdc tconn 127.0.0.1:5555

# 构建 x64 调试包并安装
tools\build_ohos_x64.bat debug
hdc install -r D:\newpro\game\qipai-build\apps\client\build\ohos\hap\entry-default-unsigned.hap
```

> ✅ **已实测跑通**：x64 debug HAP 构建 → 签名 → 装进 Mate 602 模拟器 →
> 拉起 → 大厅界面完整渲染（斗地主 / 三打哈 两张卡 + 余额、积分、头衔、签到入口）。
>
> ⚠️ **本机现有的 `.p7b` 绑的是 `com.mama.tetrisgame`**（之前那个俄罗斯方块工程），
> 跟本项目 `com.example.qipai_client` 对不上 → 要么在 DevEco 里给本包名重新自动签名，
> 要么临时改 `AppScope/app.json5` 的 `bundleName` 借用这份材料打通链路。
> 详见 DESIGN.md 坑 36。
>
> ⚠️ **`qipai-build` 是副本，不是源码。** DevEco 里改的东西不会回到仓库；
> Dart 代码要改 `D:\newpro\game\棋牌游戏\apps\client\lib\`，改完跑
> `python tools/sync_ohos_ascii.py` 再回 DevEco 构建。
>
> ⚠️ **DevEco 只能断 ArkTS 断点**（`EntryAbility.ets` / `Index.ets`），
> 业务逻辑全在 Dart 侧 → Dart 断点用 VS Code + Flutter 扩展
> （SDK 指 `D:\newpro\game\flutter_ohos`），`flutter run -d 127.0.0.1:5555`。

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

# 局域网核心（含真起服务的端到端）
cd packages/lan_core && dart test

# 玩家档案（钱包 / 商城 / 头衔）
cd packages/player_profile && dart test

# 客户端
cd apps/client && flutter run

# 服务端
cd apps/server && dart run lib/server.dart

# 端到端联机测试（需先启动服务端）
cd apps/server && dart run tool/e2e_test.dart

# 客户端全量测试（含 UI 快照出图）
cd apps/client && flutter test
```

### 源码同步与校验

仓库 `zhaojianlan/qipai-game`（public）通过 GitHub MCP 连接器逐文件提交，
所以本地和远端可能悄悄不一致（提交静默失败、并发写参数被抢）。
配套三个工具用来收敛：

```bash
python tools/make_manifest.py tools/manifest_full.json   # 扫描全工程（自动排除构建产物/二进制/tmp）
python tools/submit.py        tools/manifest_full.json   # 提交（逐文件 create_or_update_file）
python tools/verify_remote.py tools/manifest_full.json   # 逐文件比对远端 blob SHA vs 本地 blob SHA
```

`verify_remote.py` 用**独立的** `_verify_args.json`，
不与 `submit.py` 的 `_args.json` 共用 —— 共用会在并发时写坏参数。
加 `--fix` 可把不一致的文件直接重提。

> ⚠️ 提交前**必须**跑一遍校验：批量提交时出现过 5 个文件远端根本没建、16 个内容与本地不一致，
> 而提交过程**没有任何报错**。

#### GitHub Actions CI（需要手动加一次）

工作流文件已经在仓库里：**`.github/workflows/ci.yml`** —— 三个 job：

| job | 做什么 |
|---|---|
| `dart` | 纯 Dart 四包（game_core / lan_core / player_profile / apps/server）跑 `dart analyze --fatal-infos` + `dart test` |
| `server-e2e` | 真起一个服务端（`ws://127.0.0.1:8080/ws`），3 个客户端连上去跑一整局（匹配→发牌→出牌→非法出牌被拒→不泄露他人手牌） |
| `flutter` | Flutter 客户端跑 `flutter analyze --no-fatal-infos` + `flutter test` |

但**连接器推不上去**：当前 GitHub App token 没有 `workflows` 权限，往
`.github/workflows/` 写文件会被 GitHub 拒（Contents API 和 git data API 都是
`403 Resource not accessible by integration`）。所以这份文件**不在**远端仓库里。

三个办法任选一个：

1. 用自己的 git 凭据 push（`.gitignore` 没排除 `.github/`，会正常带上）
2. 在 GitHub 网页上直接新建 `.github/workflows/ci.yml`，内容照抄本地那份
3. 给这个 GitHub App 补上 `workflows` 权限，之后连接器就能推了

> 客户端用 `--no-fatal-infos`：Flutter 3.47+ 起 `package:flutter/material.dart`
> 整体被标记 deprecated（建议改用 `package:material_ui`），这是 **SDK 级**弃用，
> 而且鸿蒙 fork（`oh-3.50.0-preview`）还没提供 `material_ui`，迁移要另开一条线。
> error / warning 仍然会让 CI 失败。

本地按同一套命令演练过，全绿（273 个单测 + 13 项端到端检查）。

### 测试都在守什么

| 测试 | 守住的东西 |
|---|---|
| `packages/game_core/test/` | 两款游戏的牌型识别、跟牌约束、AI 对局不变量 |
| `packages/lan_core/test/lan_room_test.dart` | 房间 / 座位 / 电脑玩家切换的纯逻辑 |
| `packages/lan_core/test/lan_game_server_test.dart` | 发牌 / 叫牌 / 非法出牌被拒 / **手牌不泄露** / 全电脑对局能跑完 |
| `packages/lan_core/test/lan_host_e2e_test.dart` | **真起房主服务 + 真连 WebSocket**：建房→加入→设电脑→开局→叫地主→非法出牌被拒 |
| `packages/player_profile/test/` | 钱包永不为负、余额不足不扣款、重复购买不重复扣、头衔阈值边界、JSON 与文件往返 |
| `apps/server/test/protocol_test.dart` | 服务端协议层：畸形 JSON 不许变成合法指令、牌编码越界要拒、协议常量与 lan_core 一致 |
| `apps/client/test/lan_client_e2e_test.dart` | 客户端 `GameClient` ↔ **真起的局域网服务端**：建房→加入→叫地主→出牌→非法出牌被拒 |
| `apps/client/test/hand_row_test.dart` | 水平直排手牌**不溢出屏幕** + 每张牌**点数完整露出**（差 0.5px 就会把数字切掉半个） |
| `apps/client/test/card_suit_test.dart` | 四种花色的**像素级**断言：黑桃/梅花的花柄不能被 nonZero 填充规则挖空 |
| `apps/client/test/shop_page_test.dart` | 商城：分类切换、分页、购买后余额变化 |
| `apps/client/test/title_page_test.dart` | 头衔：当前档位、进度、分页 |
| `apps/client/test/widget_test.dart` | 大厅入口、牌桌渲染、牌面数据正确性 |
| `apps/client/test/ui_snapshot_test.dart` | 出真实渲染 PNG（不是断言像素，是给人看的）；含大厅已装备角色、商城角色页两个新场景 |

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

> ⚠️ 人物抠图稿是 RGBA 的，base64 导出时**不能** `convert("RGB")`，
> 否则 alpha 被丢掉、抠图预览和原图字节完全一样（还原出来还是宝蓝背景）。
> 带 alpha 的走 `FASTOCTREE` 量化。详见 DESIGN.md 坑 25。

### 人物素材（写实真人 · 国潮古风）

方向已定：**真实人物 AI 生成，不要二次元**。

`apps/client/assets/chars/` 下是 **12 张正式素材**（256×256 透明 PNG 半身像），
对应商城里的 8 件服装 + 4 位角色，全部由 AI 生成：

| 类别 | 素材 |
|---|---|
| 角色（4） | `char_moyi_ke` 墨衣客 · `char_qingshan_shusheng` 青衫书生 · `char_hongyi_xianv` 红衣侠女 · `char_baima_jianke` 白发剑客 |
| 服装（8） | `outfit_yunwen_jinpao` 云纹锦袍 · `outfit_liuyun_jian` 流云肩 · `outfit_anwen_xuanjia` 暗纹玄甲 · `outfit_cuijin_xiapei` 翠金霞帔 · `outfit_zijin_xiaoyi` 紫绛绡金衣 · `outfit_baiyun_dieyi` 白云叠影氅 · `outfit_xingchen_daopao` 星辰袍 · `outfit_longwen_jinyi` 龙纹金缕衣 |

风格统一的做法：把两张写实方向稿当**参考图**（`reference_images`）喂给出图模型，
12 张素材共用同一套光线 / 配色 / 渲染质感。

生产链路（`tools/` 下三个脚本，可重复执行）：

```bash
python tools/make_char_requests.py    # 上传参考图 + 生成 12 条出图请求
#   → mcode-tools connector call connector__matrix__generate_image --args-file tools/char_batch1.json
python tools/build_char_assets.py     # 下载 → 抠图 → 缩放到 256 → 落到客户端 assets
python tools/wire_char_assets.py      # 把 assetPath 写进商城清单
```

> 商城与大厅的圆形头像用 `ClipOval` + 稀有度描边，和程序化占位头像同一套视觉规格；
> 素材缺失时自动回落占位，页面不会报错。
>
> `assets/chars/drafts/` 下还留着最初的 3 个方向稿（A 写实 / B 二次元 / C 扁平 Q 版），
> 只是历史对照，实际游戏里用的是上面那 12 张。
