# 棋牌游戏 App 技术方案（斗地主 / 三打哈）

> 目标：Android + HarmonyOS 双端可用，AI 生成 UI 美术，人机对战 + 联网对战，体验丝滑。
> 状态：待拍板。本文档是开工前的方案，标注 ✅ 的为已定，标注 ❓ 的为需你决策。

---

## 0. 一句话结论

用 **Flutter（客户端） + Dart（服务端） + 共享 `game_core` 规则引擎包**，
一套 Dart 代码同时编译出 Android APK、鸿蒙 HAP 和服务端，
规则判定逻辑只写一遍、客户端服务端零分叉，联网对战从根上杜绝作弊与规则不一致。

---

## 1. 诊断出的真问题（先说清楚难在哪）

这个需求看着是"做两个棋牌游戏 + 个 App"，但真正的难点有四处，绕开它们做，后面一定返工：

### 1.1 鸿蒙不是"多一个平台"，是换一套运行时

HarmonyOS NEXT 已经**不兼容 Android APK**。所以「先做安卓、鸿蒙以后再说」这条路不成立。

实测可行的唯一主流路径是 **OpenHarmony-SIG 的 `flutter_flutter` 分支**：
它是一个完整 fork，把 `ohos` 加进了 flutter_tools，加密引擎产物、Dart 运行时，
最终用 DevEco Studio 的 hvigor 打出 `.hap`。

已核实的关键事实：

| 项 | 结论 |
|---|---|
| 官方 Flutter stable | **不认识 `ohos`**，不能出 HAP |
| 社区分支 | `gitcode.com/openharmony-sig/flutter_flutter`（Gitee 已归档） |
| 分支版本 | `oh-3.50.0-preview`（与官方 3.50 对齐，Dart 3.14.0） |
| 工具链要求 | OpenHarmony SDK **API 12+** + DevEco Studio 5.0+ + **JDK 17** + ohpm + hvigor |
| 本机环境 | ✅ DevEco Studio 6.1.1 + HarmonyOS SDK **API 24** + ohpm 6.1.2 + hvigor + hdc 全部就绪 |
| 插件生态 | `sqflite` / `audioplayers` / `path_provider` 等**有** ohos 实现；但需逐个核对，不能默认可用 |

**本机 `flutter doctor -v` 实测结果**：

```
[√] HarmonyOS toolchain - develop for HarmonyOS devices
    • OpenHarmony Sdk at D:\Program Files\Huawei\DevEco Studio\sdk, available api versions has [24:default]
    • Ohpm version 6.1.2.268
    • Node version v18.20.1
    • Hvigorw binary at ...\tools\hvigor\bin\hvigorw
    • hdc - HarmonyOS device connector
```

> **硬约束（已解决）**：本机 JDK 17 ✅、DevEco Studio 6.1.1 ✅、OpenHarmony SDK API 24 ✅
> —— 鸿蒙构建链路的环境障碍已全部清除。

### 1.2 规则引擎写两遍 = 必然出 bug

棋牌游戏最容易出的三类 bug 全部来自"客户端服务端各写一份规则"：

1. **规则不一致**：客户端算「这手牌能压」，服务端算「不能压」→ 玩家看到能出的牌点了却被判非法
2. **作弊**：客户端传「我要出这手牌」，服务端只校验牌在不在手里，不校验牌型 → 玩家构造任意牌型
3. **牌型判定歧义**：三打哈的「拖拉机」「甩牌」「毙牌」规则极复杂，同一手牌两个人写两个判定结果

**解法**：把规则引擎做成**纯 Dart 包 `game_core`**（零 Flutter 依赖、零 IO、纯函数式状态机），
客户端和服务器引用**同一个包**（monorepo 内 path 依赖，锁同一个 commit）。
这是本方案最重要的一个决定。

### 1.3 三打哈的规则复杂度被严重低估

查证的规则要点（多来源交叉验证）：

- **两副牌去掉 3、4 → 92 张**，留 8 张底牌，四人各 21 张
- **王、2、7 是常主**（大小王、2、7 六个点数共 12 张都是主牌）
- **叫分抢庄**：最高 80 分起叫，每次至少降 5 分，不叫则失去叫分权
- **亮主**：庄家抓底后可宣布任意花色为主，也可不亮主（四色皆副）
- **拖拉机**：同花色相邻的两对，如 `5566`、`JJQQ`、`6688`
- **致命细节**：副牌**不能**连出（`AAK`/`AKK` 不行）；副牌**不准甩牌**；
  打有主时 `6677` **不算**拖拉机（主副 7 不相邻）
- **计分档位**：清光(0分)/小光(<30)/保庄/跨庄/小倒/大倒
- **抠底**：闲家用主牌赢了最后一轮可翻底牌分，一对 ×2、拖拉机 ×4

> **❓ 需要你决策**：三打哈各地方（湖南/江西/江浙沪）规则差异很大，
> 上表是"经典版"。是否按经典版实现，还是你有本地玩法规则（尤其是叫分档位、底牌倍数、甩牌罚分）？

### 1.4 "丝滑"是工程指标，不是形容词

需要在方案里定死可度量的目标，否则做完无法验收：

| 指标 | 目标 |
|---|---|
| 帧率 | 稳定 60 FPS，出牌动画不掉帧 |
| 出牌反馈延迟 | 点击到动画开始 < 50ms |
| 手牌滚动 | 20 张手牌，滑动/选中零卡顿 |
| 首屏启动 | < 2s（冷启动含 Flutter 引擎） |
| 包体 | < 30MB（AI 美术资源压缩后） |

---

## 2. 技术选型

### 2.1 总览

```
┌─────────────────────────────────────────────────────┐
│                  monorepo: qipai-game                │
├─────────────────────────────────────────────────────┤
│                                                     │
│  packages/game_core/     ← 纯 Dart，无依赖          │
│    ├─ 牌模型 / 牌型识别                                │
│    ├─ 斗地主规则引擎                                    │
│    ├─ 三打哈规则引擎                                    │
│    ├─ AI 对手                                          │
│    └─ 单元测试（这是质量的根）                          │
│         ▲                        ▲                   │
│         │ path 依赖              │ path 依赖         │
│  ┌──────┴───────┐      ┌─────────┴────────┐         │
│  │  apps/client/ │      │  apps/server/     │         │
│  │  Flutter UI  │      │  Dart WebSocket   │         │
│  │  → Android   │      │  房间/匹配/鉴权    │         │
│  │  → HarmonyOS │      │  权威裁决 = core  │         │
│  └──────────────┘      └──────────────────┘         │
└─────────────────────────────────────────────────────┘
```

### 2.2 为什么是 Dart 而非 TypeScript/Java 做服务端

| 方案 | 评价 |
|---|---|
| **Dart 服务端** ✅ | 与客户端**共用同一份 `game_core`**，规则零分叉；单文件编译成 exe 部署；`shelf` + `web_socket_channel` 生态成熟；AOT 启动快、内存低 |
| Node/TypeScript | 规则引擎得用 TS 再写一遍 → 回到问题 1.2 |
| Java/Spring | 同上，且本项目没有 Java 生态依赖 |

**选 Dart 服务端。**

### 2.3 Flutter 版本策略（关键）

**用 `oh-3.50.1` 分支同时产出 Android 和鸿蒙包**，而不是用官方 stable 做安卓、另开分支做鸿蒙。

理由：两个 SDK 的 Dart 语言版本不同会导致 pub 依赖解析行为差异，切换分支时反复踩坑。
单一分支 = 单一 lockfile = 单一构建验证。

- 官方 stable 仅作为**降级备份**（若 ohos 分支遇到阻塞性 bug）
- Android 构建使用同一分支的 android target

---

## 3. 规则引擎设计（`game_core`）

### 3.1 核心抽象

```dart
/// 牌的统一表示 —— 两款游戏共用底层，点数/花色语义由各游戏解释
class Card {
  final int rank;    // 0=3, 1=4, ... 12=A, 13=2, 14=小王, 15=大王
  final int suit;    // 0♠ 1♥ 2♣ 3♦
  final int copy;    // 第几副牌（0/1），三打哈需要，斗地主不用
}

/// 牌型 —— 每款游戏有自己的牌型枚举，但接口一致
sealed class Combo {
  int get length;        // 张数
  int get strength;      // 强度（可比较）
}

/// 引擎接口 —— 客户端和服务器都实现它
abstract class GameEngine {
  GameState get state;
  List<Combo> legalMoves(Hand hand, Combo? lead);  // 合法出牌枚举
  bool canBeat(Combo a, Combo b, Combo? lead);
  PlayResult apply(Play play);
}
```

### 3.2 斗地主规则引擎

- 54 张，底牌 3 张
- 叫地主（叫分 0/1/2/3 分制 or 抢地主 → ❓ 采用哪种）
- 牌型：单张、对子、三张、三带一、三带二、顺子（5+）、连对（3+）、飞机（连续三张带翅膀）、四带二、炸弹、火箭
- 炸弹压一切非火箭，火箭压一切
- 春天 / 反春天 加倍

### 3.3 三打哈规则引擎

- 92 张（两副去 3、4），8 张底牌
- 阶段机：`发牌 → 叫分 → 亮主/抠底 → 出牌 → 计分`
- 主牌体系：`大王 > 小王 > 主7 > 副7 > 主2 > 副2 > A > K > ... > 5`
- **拖拉机识别**：需处理主副 7 的相邻性陷阱（有主时 `6677` 不算）
- **跟牌约束**：有该花色必须跟该花色；对/拖拉机必须同类型；主牌毙牌时对数/拖拉机数必须匹配
- **甩牌**：仅主牌可甩；甩牌失败自动出最小牌并扣分
- 计分：清光/小光/保庄/跨庄/小倒/大倒 + 抠底倍数

### 3.4 AI 对手

| 难度 | 斗地主 | 三打哈 |
|---|---|---|
| 简单 | 贪心出最小牌 | 同左 |
| 普通 | 牌型拆分 + 控牌意识 | 记分意识 + 抠底时机 |
| 困难 | 记牌器 + 剩余手牌推演 + 队友配合（斗地主农民） | 拖拉机组合规划 + 主牌控制 |

AI 是**规则引擎的消费者**，共用同一套合法性判定 → AI 永远不会打出非法牌。

---

## 4. 联网对战架构

### 4.1 通信协议

WebSocket + JSON（牌类游戏消息量小，JSON 足够；后续要性能再换 protobuf）。

```
客户端 → 服务端
  { "t":"login", "userId":..., "token":... }
  { "t":"match", "game":"doudizhu|sandaha", "mode":"rank|casual" }
  { "t":"play", "roomId":..., "cards":[...] }
  { "t":"ready" } / { "t":"chat", "msg":... }

服务端 → 客户端
  { "t":"matchFound", "roomId":..., "players":[...], "countdown":... }
  { "t":"deal", "yourHand":[...], ... }     // 只发自己的手牌
  { "t":"state", ... }                      // 公共状态
  { "t":"playResult", "winner":..., "trick":{...} }
  { "t":"gameOver", "settlement":{...} }
```

### 4.2 服务端职责

- 房间管理、匹配队列、断线重连（60s 保留座位）
- **权威裁决**：所有出牌合法性用 `game_core` 判定
- 反作弊：服务端保存每家真实手牌，客户端只收到自己的
- 房间状态持久化（Redis 或内存 + 快照）

### 4.3 部署形态

单机 Docker 即可起步：一个 `server` 容器 + 一个 `nginx`（TLS + WebSocket 反代）。
后续可水平扩展（房间路由到不同进程）。

---

## 5. AI 生成 UI 美术方案

### 5.1 已生成的方向稿（本次已出图，见 `assets/art/`）

| 文件 | 用途 | 说明 |
|---|---|---|
| `lobby_bg.jpg` | 大厅背景 | 江南园林 + 翡翠绒面 + 暗金回纹，竖屏 9:16 |
| `table_bg.jpg` | 牌桌背景 | 绿绒桌面 + 金色回纹桌沿，横屏 16:9 |
| `card_back.jpg` | 牌背 | 暗红丝绸 + 烫金团花，竖屏 3:4 |
| `app_logo.jpg` | 应用图标 | 祥云龙纹 + 扑克牌圆徽 |

**风格定位**：国潮古典 · 翡翠绿 + 暗金 · VIP 包厢质感。
不是走"卡通可爱"路线（棋牌用户群体偏成熟，古典质感更耐看、显档次）。

### 5.2 美术资产清单（需批量生成）

| 类别 | 数量 | 用途 |
|---|---|---|
| 大厅背景 | 1（已出） | 主界面 |
| 牌桌背景 | 2（已出1） | 斗地主桌 / 三打哈桌 |
| 牌背 | 1（已出） | 手牌背面 |
| 按钮九宫格 | 4 态 × 2 套 | 主按钮 / 次按钮 |
| 面板底框 | 3 | 玩家信息框 / 底牌框 / 弹窗 |
| 头像框 | 4 套（地主/农民/庄家/闲家） | 角色标识 |
| 牌面 | 54 张（或用程序绘制） | 牌面本体 |
| 结算特效 | 4 | 胜负动画背景 |
| 加载页 | 1 | 启动图 |

> **❓ 需要你决策**：**牌面用 AI 生成还是程序绘制？**
> - AI 生成：风格统一、质感高级，但 54 张牌的点数/花色必须绝对准确，AI 出图**无法保证**数字和花色不出错
> - 程序绘制（Flutter `CustomPainter`）：点数花色 100% 准确、任意分辨率清晰、可做动态效果
> - **推荐方案**：牌面用程序绘制（保证正确性）+ 牌背/牌桌/按钮用 AI 生成（保证质感）
>
> 这是"AI 生成 UI"和"UI 不能出错的硬约束"之间的平衡点，需要你拍板。

### 5.3 UI 交互设计

- **大厅**：游戏选择卡片（斗地主 / 三打哈），模式选择（人机 / 联网 / 快速）
- **牌桌**：
  - 斗地主：三人布局（上下左右），底牌区，地主标识
  - 三打哈：四人布局（四方），主牌标识，庄家标识，底牌扣着
- **操作**：点牌选牌 → 上滑/点击出牌 → 提示按钮可高亮可出牌型
- **动效**：出牌飞行动画、翻牌动画、炸弹特效、结算弹窗

---

## 6. 里程碑

| 阶段 | 交付物 | 验收标准 |
|---|---|---|
| **M0 环境** | Flutter(ohos 分支) + Android SDK + DevEco + OpenHarmony SDK | `flutter doctor` 全绿；空工程能出 APK 和 HAP |
| **M1 规则引擎** | `game_core` + 单元测试 | 斗地主/三打哈牌型识别与比大小 **单测覆盖 ≥90%**，含边界用例 |
| **M2 AI 对手** | 三档难度 AI | AI 能完整打完一局不产生非法牌（自动化测试跑 10000 局） |
| **M3 客户端 UI** | 大厅 + 牌桌 + 交互 + AI 素材接入 | 真机运行，60FPS，出牌延迟 <50ms |
| **M4 服务端** | 房间/匹配/裁决/断线重连 | 两台设备联机对局跑通 |
| **M5 打包发布** | APK + HAP + 服务端部署 | 双端安装包可运行，联网对战实测通过 |

---

## 7. 风险与对策

| 风险 | 影响 | 对策 |
|---|---|---|
| DevEco/OpenHarmony SDK 安装受阻 | 鸿蒙端延期 | 先用官方 stable 做 Android + 服务端，鸿蒙后接；两套 SDK 可共存（用绝对路径隔离） |
| ohos 分支插件缺失 | 音效/存储等能力要自己写 | 早期只依赖最少插件；缺则写 ohos 平台通道 |
| 三打哈规则与本地玩法不符 | 玩家不适应 | ❓ 需你确认规则版本，可后续做成可配置 |
| AI 出图含文字/水印 | 素材不可用 | prompt 一律禁止文字；出图后人工筛 |
| 规则引擎边界 bug | 牌局错乱 | 规则先写测试再写实现；属性测试（随机牌局不变量校验） |

---

## 8. ❓ 待你拍板的决策点

1. **三打哈规则版本**：按经典版（80 分起叫 / 抠底 ×2 ×4 / 甩牌扣分）实现？还是你的本地玩法另有规则？
2. **牌面绘制方式**：AI 生成 vs 程序绘制（推荐程序绘制 + AI 质感配件）
3. **美术风格**：已出"国潮翡翠金"方向稿，是否认可？还是要换方向（如现代科技风 / 卡通写实）？
4. **斗地主叫牌机制**：叫分制（0-3 分）还是抢地主（叫地主/不叫）？
5. **联网服务部署**：先用本机/内网跑通，还是直接上服务器（你有 192.168.3.85 / 3.90 等生产机）？
6. **鸿蒙真机签名**：HAP 已构建成功（debug 97.6MB / release 22.2MB），但 HarmonyOS 真机安装
   需要 `.p7b` 设备证书，只能由开发者在 DevEco Studio 里勾选
   `File → Project Structure → Signing Configs → Automatically generate signature`
   （需要华为开发者账号 + 把这台手机登记进设备列表）。**能否配合签一次名？**

---

## 附：环境现状（2026-12-01 实测）

- Flutter SDK **3.50.1** ✅ 已安装（`tools/flutter-sdk/flutter`）
- Android SDK 35 + Build-Tools 35.0.0 + Platform-Tools ✅ 已安装（`tools/android-sdk`）
- JDK 17 ✅、Node 24 ✅、Git 2.53 ✅、Python ✅
- 磁盘剩余 63 GB
- GitHub 账号：`zhaojianlan`，仓库：https://github.com/zhaojianlan/qipai-game

---

## 附二：实施过程中的实测坑（重要）

### 坑 1：Gradle 无法处理中文路径 ⚠️ 致命

工程路径 `D:\newpro\game\棋牌游戏` 含中文，Gradle 报错：

```
Included build 'D:\newpro\game\????????????\tools\flutter-sdk\flutter\packages\flutter_tools/gradle' does not exist.
```

路径里的中文变成 `????`。**解法**：用 `subst` 把工具链与工程映射到纯 ASCII 盘符：

```powershell
subst Q: 'D:\newpro\game\棋牌游戏\tools'   # 工具链
subst R: 'D:\newpro\game\棋牌游戏'          # 整个工程
```

之后 `local.properties` 写 `flutter.sdk=Q:\\flutter-sdk\\flutter`、`sdk.dir=Q:\\android-sdk`。

> **建议**：长期项目直接放在纯 ASCII 路径下，不要用中文目录。

### 坑 2：Gradle 依赖下载被 DNS 拦

`services.gradle.org` 解析失败。**解法**：换国内镜像
- Gradle 发行版：`https://mirrors.cloud.tencent.com/gradle/gradle-9.5.0-all.zip`
- Maven 仓库：`maven.aliyun.com/repository/{google,public,gradle-plugin}`

### 坑 3：AGP 版本必须 ≥ 9.1.1

Flutter 3.50 要求 `com.android.application` ≥ 9.1.1，用 8.7.3 会报：

```
Your project's Android Gradle Plugin version (8.7.3) is lower than Flutter's minimum supported version of 9.1.1
```

### 坑 4：纯 Dart 项目不要声明 NDK

`ndkVersion = flutter.ndkVersion` 会触发 2GB+ 的 NDK 下载。本项目零原生插件，**删掉这行**即可。

### 坑 5：shelf 的 `request.url.path` 不可靠

`request.url.path` 在该 shelf 版本下与实际请求路径不一致，导致 `/health` 返回 404。
**解法**：一律用 `request.requestedUri.path`。

### 坑 6：Dart enum 不能声明 `index` 成员

```dart
enum Rank { r3(0, '3'); final int index; }   // ❌ 编译失败：enum 自带 index
enum Rank { r3(0, '3'); final int rankIndex; } // ✅
```

同理 enum 不能用 `++` 迭代遍历（用 `for (var i = a; i <= b; i++)` 遍历 index）。

### 坑 7：Flutter 的 `Card` 与扑克牌 `Card` 撞名

`package:flutter/material.dart` 有 `Card`（卡片 widget）。
**解法**：客户端统一 `typedef PlayingCard = Card;`，并用 `show` 精确导出 game_core 的类型。

### 坑 8：flutter_flutter 浅克隆后卡在 git fetch

克隆 `oh-3.50.0-preview` 分支（`--depth 1`）后，Flutter 启动时会尝试 `git fetch`
更新版本信息，gitcode 网络慢会导致命令长时间挂起（表现为 `flutter --version` 卡住不动）。

**解法**（三步）：

```powershell
# 1. 给 fork 打本地 tag，让版本解析不必访问远端
cd flutter_flutter_ohos
git tag -f 3.50.0

# 2. 修正 bin/cache/flutter.version.json（浅克隆会写成 0.0.0-unknown）
#    frameworkVersion / flutterVersion → "3.50.0"，channel → "stable"
#    否则 pub 解析会因 flutter_test 版本检查失败

# 3. 关闭 tag 拉取
git config --local remote.origin.tagOpt --no-tags
```

### 坑 9：GitHub MCP 无法提交二进制文件

`create_or_update_file` / `push_files` 都只接受文本内容，且有 payload 上限（约 512KB）。

**解法**：美术资源以 **base64 文本**存进仓库（`assets/art_b64/*.b64`），
配 `tools/restore_art.py` 还原成真实 JPG。
同时用 `tools/compress_art.py` 把原图压到 415KB（-94%），
既满足 payload 限制，也符合移动端资源体积要求。

### 坑 10：hvigor 不接受 subst 盘符（`realpathSync.native` 严格相等）⚠️ 致命

用 `subst` 把中文目录映射成 `R:` 后跑鸿蒙构建，hvigor 报：

```
hvigor ERROR: 00303149 Configuration Error
Error Message: Path not found. At file: R:\apps\client\ohos\entry
Please check field: modules in file: R:\apps\client\ohos\build-profile.json5
```

`entry` 目录**明明存在**，`fs.existsSync()` 也返回 true。根因在 hvigor 的判定函数
（`tools/hvigor/hvigor/src/base/util/file-util.js`）：

```js
function exitIfNotExists(e, t, i, r) {
  fs.existsSync(t) && fs.realpathSync.native(t) === t || e.printErrorExit("PATH_NOT_FOUND", [t], [[i, r]])
}
```

它要求 `fs.realpathSync.native(p) === p` **字符串完全相等**。而 Windows 下
`realpathSync.native` 会把 SUBST 盘符展开成底层真实路径：

```
realpathSync.native('R:\\apps\\client\\ohos\\entry')
  → 'D:\\newpro\\game\\棋牌游戏\\apps\\client\\ohos\\entry'   // 不相等 → 报错
```

注意：`fs.realpathSync`（非 native，JS 实现）**不会**展开 subst，所以用它自测会误判为"路径正常"。

**解法**：构建必须在**真实路径**上跑，不能是 SUBST 映射盘。

### 坑 11：hvigor 强制工程路径为纯 ASCII ⚠️ 致命

绕开 subst、直接用真实中文路径 `D:\newpro\game\棋牌游戏\apps\client` 再跑，得到：

```
hvigor ERROR: 00306003 Specification Limit Violation
Error Message: Invalid project path. Current path does not match: D:\newpro\game\濡碥洶鍛婂灆\apps\client\ohos
Please modify the project path to ensure that it only contains letters, digits,
hyphens (-), underscores (_), periods (.), english parentheses (()), spaces, or the @ symbol
```

日志里的 `濡碥洶鍛婂灆` 就是「棋牌游戏」的 UTF-8 字节被按 GBK 解读的乱码（说明 hvigor 内部
按 GBK 处理路径）。**hvigor 硬性要求工程路径只含 `[A-Za-z0-9-_./() @]`。**

> 这和坑 1（Gradle 中文路径）是**两个独立的坑**：Gradle 那次用 `subst` 能绕过，
> hvigor 这次**必须真 ASCII**，绕不过去。

**最终解法**：Flutter(鸿蒙) SDK 与整个工程都搬到纯 ASCII 的真实路径：

| 内容 | 新位置 |
|---|---|
| Flutter ohos SDK | `D:\newpro\game\flutter_ohos` |
| 工程（client + game_core） | `D:\newpro\game\qipai-build` |

- 用 `tools/ascii_stage.py` 复制（19872 文件 / 3.06GB，约 90 秒）
- 构建脚本 `tools/build_ohos_ascii.bat`
- `flutter_tools/.dart_tool/package_config.json` 里全是 Pub 缓存绝对路径 + 相对 URI，
  **不含 SDK 自身绝对路径**，所以整份 SDK 直接复制即可，快照无需重建

### 坑 12：`.bat` 脚本里不能写中文

cmd.exe 按 OEM 代码页（本机 936 / GBK）读取批处理文件，UTF-8 的中文注释会被解读成乱码，
乱码里出现的特殊字符会让 cmd 把注释行当命令执行：

```
文件名、目录名或卷标语法不正确。
'鎵€浠?Flutter' 不是内部或外部命令，也不是可运行的程序
```

**解法**：`.bat` 全部用纯 ASCII 写，注释也用英文。

### 坑 13：`DEVECO_SDK_HOME` 必须指向 SDK 根目录 ⚠️ 致命

`DEVECO_SDK_HOME` 指向 `...\sdk\default\openharmony`（直觉上"更精确"）时构建失败：

```
hvigor ERROR: 00303168 Configuration Error
Error Message: SDK component missing.
```

根因在 `Property.getHosSdkDir()` / `validatePath()`：

```js
getHosSdkDir() {
  this.validatePath(HWSDK_DIR, DEVECO_SDK_HOME);
  return this.getProperty(HWSDK_DIR);
}
_readPath() { this._setPathIfNotExist(HWSDK_DIR, process.env[DEVECO_SDK_HOME]) ... }
_readFile() { return this._isHarmonyOS || !exists(local.properties) ? "" : read(...) }
```

两个要点：

1. 对 HarmonyOS 工程，hvigor **只认环境变量 `DEVECO_SDK_HOME`，不读 `local.properties` 的
   `hwsdk.dir`**（`_readFile()` 在 `_isHarmonyOS` 时直接返回空串）。
2. hvigor 要同时扫到两套组件：
   - `default/openharmony/*/oh-uni-package.json`（OpenHarmony 组件）
   - `default/hms/*/uni-package.json`（HarmonyOS 组件）

指向 `default\openharmony` 会把 HMS 组件藏起来 → HMS 扫描落空 → `SDK_COMPONENT_MISSING`。

**解法**：`DEVECO_SDK_HOME=<SDK 根目录>`（含 `default\` 的那一层）。

### 坑 14：引擎 HAR 与 HarmonyOS 6.x (API 24) 不兼容 ⚠️ 致命

路径问题全部解决后，ArkTS 编译阶段仍报 15 个错，全部集中在
`@ohos/flutter_ohos` 的 `OhosAutoFillHelper.ets`：

```
Namespace 'autoFillManager' has no exported member 'ViewData'.
Namespace 'autoFillManager' has no exported member 'FillRequest'.
Namespace 'autoFillManager' has no exported member 'AutoFillType'.
Property 'requestAutoFill' does not exist on type 'typeof autoFillManager'.
Expected 1-2 arguments, but got 3.
```

原因：**HarmonyOS 6.x / API 24 把 autoFill API 砍到只剩
`requestAutoSave(context, callback)` + `AutoSaveCallback`**，
而 OpenHarmony-SIG 的 `oh-3.50.0-preview`（当前**最新**分支，本地已与远端 HEAD
`9b4e3db89e` 对齐）自带的引擎 HAR 是按 API 17/18 编译的，仍在引用被删掉的成员。
ArkTS 对整个 HAR 做类型检查，不看运行时守卫 → 编译失败。

**解法：补回类型声明（纯类型层 shim）**，把 API 24 里被删的声明再加回
`default/openharmony/ets/api/@ohos.app.ability.autoFillManager.d.ts`：

- `AutoFillType` / `AutoFillTriggerType`（枚举）
- `ViewData` / `FillRequest` / `SaveRequest` / `AutoFillCallback` / `FillFailureResult`
- `requestAutoFill(context, request, callback)`
- `requestAutoSave(context, request, callback)`（3 参版本，API 24 改成了 2 参）

**运行时安全**：引擎每个调用点都有守卫
`if (deviceInfo.sdkApiVersion < AUTOFILL_SUPPORT_API /* == 26 */)`，
API 24 设备上根本不会走进 autofill；且本项目**没有任何输入框**，autofill 是死代码。

> ⚠️ DevEco 装在 `D:\Program Files\` 下，普通用户**没有写权限**，补丁打不进去。
> 所以先用 `tools/copy_ohos_sdk.py` 把整份 SDK（6.32GB / 6.2 万文件）复制到
> `D:\newpro\game\harmony_sdk`，再在副本上用 `tools/patch_ohos_sdk_autofill.py`
> 打补丁，构建时 `DEVECO_SDK_HOME` 指这份副本。

---

## 附二·二：UI 打磨阶段的新坑（2026-12-01）

### 坑 15：Flutter 的 `Material(textStyle:)` 会**整体替换** bodyMedium ⚠️ 真机静默错误

按钮的文字样式最终落到 `Material(textStyle: resolvedTextStyle)`，而 `Material`
是**用它替换** `theme.textTheme.bodyMedium`，不是与之合并。

后果：只要按钮样式自己带了 `textStyle`（本项目为了字号/字重/字距都带了），
**字体族就丢了** —— `TextStyle.fontFamily` 为 null 时落到引擎默认字体，
而 Roboto **不含汉字**，中文直接渲染成豆腐块。

修法（`AppTheme.font()`）：给所有自定义 TextStyle 显式挂
`fontFamilyFallback` 跨平台兜底链：

```
HarmonyOS Sans SC → Noto Sans CJK SC → Source Han Sans SC
→ PingFang SC → Microsoft YaHei → sans-serif
```

安卓 `sans-serif` 必定存在；鸿蒙系统字体本身含汉字，命中前面任一项即可；
桌面/测试环境可用系统已装的中文字体。

### 坑 16：`TextPainter` 里手写的 TextStyle **不走 DefaultTextStyle 继承**

牌面点数是用 `TextPainter` 直接画的，`fontFamily` 为 null 时：
- 真机 → 平台默认字体（安卓 Roboto / 鸿蒙 HarmonyOS Sans），数字字母正常；
- **flutter_tester → 引擎内置的"每个字形一个方块"的测试字体**，数字也变方块。

而且该测试字体**每个字形按 1em 算宽度**，拿它量文字宽度会虚高近一倍
（实测 `'10'` 量出 27.4px，真实 Roboto 只有 15.3px）。

修法两条：
1. `AppTheme.fontFamilyOverride` —— 快照/几何测试里设成 `'Roboto'`，
   1:1 复现真机；真机保持 null 走系统字体。
2. 几何测试量宽度时**必须显式指定 `fontFamily: 'Roboto'`**，
   否则测出来的是测试字体的宽度。

### 坑 17：flutter_tester 不带 MaterialIcons 字体 → 图标全是豆腐块

从 SDK 的 `bin/cache/artifacts/material_fonts/` 手动 `FontLoader` 进来。
另外 `TextPainter` 里的中文靠 `fontFamilyFallback` 也能出字（引擎内置字体
**缺**汉字 → 触发 fallback → 命中已注册的中文字体）。

### 坑 18：`boundary.toImage()` 放在 `runAsync` 外面 → 死锁卡满 3 分钟

`toImage`/`toByteData` 的完成回调要靠**真实事件循环**推进。
widget test 的 fake async 不会泵动它 → 永远不返回 → 3 分钟 `TimeoutException`。

修法：**`toImage` / `toByteData` / 写文件整段放进 `tester.runAsync()` 内部**。

> 另外 widget test 里真实 I/O（素材图片解码）也不会被 fake async 泵动，
> 必须 `await tester.runAsync(() => Future.delayed(...))` 再 `await tester.pump()`，
> 否则背景图/logo 是空的。

### 坑 19：`Path.addPath` 合成花色 → nonZero 填充把花柄挖空 ⚠️ 静默错误

黑桃的花柄与主体**绕行方向相反**。用 `addPath` 合成一条 Path 再 fill 时，
重叠处 winding = 0 → **花柄被挖空**，黑桃渲染成一颗心。看路径代码看不出来，
只能看像素。

修法：花柄**单独 `drawPath`**（两次 fill 自然求并集），并在
`test/card_suit_test.dart` 里做**像素级断言**（底部扫描行必须有暗像素）。

---

## 附三：当前实现状态（2026-12-02 更新）

| 模块 | 状态 | 验证方式 |
|---|---|---|
| `game_core` 牌模型 | ✅ 完成 | 62 个单测全绿 |
| 斗地主牌型识别 | ✅ 完成 | 覆盖顺子/连对/飞机/四带二/炸弹/王炸 |
| 三打哈槽位模型 | ✅ 完成 | 覆盖 6677/7788/7777 三个排除项 |
| 三打哈跟牌约束 | ✅ 完成 | 跟花色/毙牌/垫牌/拖拉机递减 |
| AI（三档难度） | ✅ 完成 | 200 局随机对局属性测试 |
| 斗地主引擎 | ✅ 完成 | 叫地主/出牌/pass/结算 |
| 三打哈引擎 | ✅ 完成 | 叫分/亮主/抠底/出牌/计分 |
| 服务端（公网） | ✅ 完成 | e2e 13 项检查全通过 |
| 客户端大厅/牌桌 | ✅ 完成 | `flutter analyze` 0 error，客户端测试 68/68 |
| 牌面矢量绘制 | ✅ 完成 | 花色不依赖字体，像素级测试守住花柄 |
| **横屏锁定 + 水平直排手牌** | ✅ 完成 | 几何单测守住"不溢出 + 点数完整露出"；快照 2340×1080 |
| `lan_core` 局域网核心 | ✅ 完成 | 46/46 单测（含 3 条**真起服务的端到端**、5 条跨端局注转移） |
| 局域网房间大厅 | ✅ 完成 | 房主建房 / 搜房间 / 加房 / 设为电脑玩家 |
| 局域网对局（服务端权威） | ✅ 完成 | 发牌 / 叫牌 / 出牌裁决 / 电脑玩家自动出牌 |
| 局域网对局客户端牌桌 | ✅ 完成 | 服务端状态驱动的 `LanTablePage` |
| `player_profile` 档案包 | ✅ 完成 | 86/86 单测（钱包 / 购买 / 装备 / 头衔 / 持久化 / **经济系统数值平衡**） |
| **经济系统（局注转移 + 每日签到）** | ✅ 完成 | 见 §4.6；`tool/economy_sim.dart` 可跑 30 天曲线 |
| 商城页 | ✅ 完成 | 8 服装 + 4 角色，分页 + 真实购买/装备 |
| 头衔页 | ✅ 完成 | 王者荣耀式 8 档阶梯，分页 + 进度条 |
| UI 真实渲染快照 | ✅ 完成 | `test/ui_snapshot_test.dart` 出 `docs/ui/*.png`（13 张） |
| Android APK | ✅ 完成 | release |
| 鸿蒙 HAP | ✅ 完成 | debug / release，`flutter build hap` exit=0 |
| 鸿蒙真机安装 | ⏳ 待签名 | 需要开发者账号生成 `.p7b` 设备证书（见 §8.6） |
| **真机两机联机** | ⏳ 未验证 | 协议与逻辑已通，但**没有两台真机跑过一整局** |

---

## 附四：第三轮改造（2026-12-01 ~ 12-02）

这一轮按你的要求做了四件事：横屏 + 直排手牌、局域网联机、
商城 + 积分 + 头衔、人物素材方向稿。

### 4.1 只做横屏 + 手牌水平直排

- `main.dart` 用 `SystemChrome.setPreferredOrientations` 锁定 `landscapeLeft/landscapeRight`。
- 手牌组件从 `fan_hand.dart`（扇形叠压）换成 `hand_row.dart`（**水平直排，不旋转、不弧线**）。
- 牌桌手牌区**横跨全宽**（780 逻辑像素），17 张牌几乎完全展开，点数花色完整可见。
- 旧的 `fan_hand.dart` 与 `fan_hand_test.dart` 已删除。

**为什么不用扇形**：扇形靠旋转错开牌，竖屏 360 宽时每张只露 15px，
点数随时被切掉半个；横屏 + 直排后横向有 600px+，牌可以几乎完全展开。

### 4.2 局域网联机（房主的手机就是服务器）

```
packages/lan_core/            纯 Dart、零依赖（只用 dart:io）
├── lib/src/lan_protocol.dart   协议常量 + 房间/座位数据结构
├── lib/src/lan_room.dart       房间与座位管理（纯逻辑）
├── lib/src/lan_host.dart       房主端：HttpServer + WebSocket + UDP 发现应答
├── lib/src/lan_game_server.dart 牌局裁决：发牌 / 叫牌 / 出牌 / 电脑玩家
└── lib/src/lan_discovery.dart  客户端：广播查询 + 单播查询
```

**关键设计**

1. **房主的手机就是服务器** —— 房主 App 内置 WebSocket 服务，同网段的人连它。
2. **UDP 用「客户端广播问、房主按来源地址单播回」**，不用「房主周期广播」——
   安卓收广播要申请 multicast lock，部分机型 + 省电策略下收不到；**发**广播没这个限制。
3. **全程零原生依赖** —— `HttpServer` + `WebSocketTransformer.upgrade` + `RawDatagramSocket`
   全在 `dart:io` 里，这对「安卓 + 鸿蒙双端零原生代码」是硬要求。
4. **兜底**：企业 WiFi / 访客网络会屏蔽 UDP 广播 → UI 上额外提供
   「手动输入房主 IP」的单播查询入口。
5. **协议常量只放 `packages/lan_core`** —— 客户端与服务端引用同一份定义，杜绝协议漂移。
   （早期在 `apps/server/lib/protocol.dart` 里另抄了一份，已删除。）

**服务端权威**：出牌合法性全部由 `lan_core` 用 `game_core` 判定，
客户端只发「意图」。`stateFor(userId)` 只把**请求者自己**的手牌放进 `myHand`，
别人的手牌绝不出现 —— 这一条由端到端测试守住。

**房间发现**（UDP 单播应答）：房主收到查询后回
`{q:'qipai_lan', v:1, id, name, kind, host, port, players, max}`。

### 4.3 商城 + 积分 + 头衔

新增纯 Dart 包 `packages/player_profile`（零 Flutter 依赖）：

| 模型 | 说明 |
|---|---|
| `Wallet` | 游戏币 `coins` + 积分 `points`，两套独立数值，**永不为负** |
| `ShopItem` / `ShopCatalog` | 8 件服装 + 4 位角色，含币价/积分价/稀有度 |
| `TitleTier` / `TitleLadder` | 王者荣耀式 8 档：青铜 → 白银 → 黄金 → 铂金 → 钻石 → 星耀 → 荣耀王者 → 传说王者 |
| `PlayerProfile` | 钱包 + 段位分 + 已购商品 + 当前装备 + 战绩 |
| `ProfileStore` | 纯 `dart:io` 文件持久化（UTF-8 无 BOM） |

**奖励规则**：早期的固定表（`MatchReward`：胜 +50 币 / +30 积分，负 +20 币 / +10 积分）
已经**被 4.6 节的新经济规则取代**（局注跨玩家转移 + 系统奖励 + 每日签到），
`MatchReward` 保留只是为了兼容旧调用方，新代码一律走 `MatchEconomy`。

客户端新增 `shop_page.dart`（分页商品网格）与 `title_page.dart`（分页段位阶梯），
大厅顶栏的钱包与段位 chip 显示**真实数值**，点头像进商城、点头衔进头衔页。

### 4.4 人物素材：写实真人国潮（已定稿）

方向已定：**真实人物 AI 生成，不要二次元**。

`apps/client/assets/chars/` 下是 12 张正式素材（256×256 透明 PNG 半身像）：
4 位角色（墨衣客 / 青衫书生 / 红衣侠女 / 白发剑客）+ 8 件服装，
全部由 AI 生成，商城和大厅已经在用。

**风格统一的关键做法**：把写实方向稿当**参考图**（`reference_images`）喂给出图模型，
12 张素材共用同一套光线 / 配色 / 渲染质感 —— 比每张单独描述风格可靠得多。

生产链路（三个脚本，可重复执行）：

| 脚本 | 干什么 |
|---|---|
| `tools/make_char_requests.py` | 上传参考图 → 生成 12 条出图请求（拆 2 批，单次上限 10） |
| `tools/build_char_assets.py` | 下载原图 → 抠图 → 缩放到 256 → 落到客户端 assets |
| `tools/wire_char_assets.py` | 把 `assetPath` 写进商城清单（`ShopCatalog`） |

素材是二进制，走 `assets/bin_b64/` 的 base64 文本通道进仓库
（`tools/make_bin_b64.py` 里加了 `CHAR_ASSETS`），
clone 之后跑 `python tools/restore_binaries.py` 就能还原。

`assets/chars/drafts/` 下的 3 个方向稿只是历史对照，游戏里不用它们。

### 4.5 本轮新增的坑

#### 坑 20：`LanHost.dispose()` 在遍历时改表 → 服务没关掉 ⚠️ 致命

关 WebSocket 会触发 `onDone` → `_removeClient` → 从 `_clients` 里删元素。
直接遍历 `_clients.values` 会在遍历中改表 → `ConcurrentModificationError`，
后面的 `_wsServer.close()` **执行不到** → 端口一直被占着，
下一次建房会连到上一个（已销毁的）服务，表现为「房间已满」的诡异错误。

修法：先 `toList()` 拷贝再关连接。

#### 坑 21：`WebSocketTransformer.upgrade` 只接受 `HttpRequest`

不是 `Socket`。所以必须用 `HttpServer.bind` + `WebSocketTransformer.isUpgradeRequest(request)`，
`ServerSocket` 直连不行。

#### 坑 22：`RawDatagramSocket.close()` 返回 void

不是 `Future`，不能 `await`。

#### 坑 23：横屏只有 360 逻辑像素高，固定布局必炸

局域网搜索页的「创建房间」面板最初是固定高度 `Column`，
横屏下溢出 55px。修法：表单区单独 `SingleChildScrollView`，
主按钮固定在底部。**新增横屏页面一律先想高度预算。**

#### 坑 24：数字变长会把 chip 撑破

钱包从写死的 `0` 变成真实的 `1260` 之后，牌桌左栏横向溢出 0.65px。
修法：数字用 `Flexible` + `TextOverflow.ellipsis`。

#### 坑 25：base64 通道把 alpha 通道吃掉，抠图等于没抠

`tools/make_ui_b64.py` 里 `compress()` 原本无条件 `Image.open(src).convert("RGB")`。
人物抠图稿是 RGBA 的，这一转**alpha 直接丢了**，结果：

- 抠图预览和原图**字节完全相同**（12 个 .b64 里 6 个是纯重复，浪费 ~1.3MB）
- 从仓库还原出来的"抠图"**还是那个宝蓝背景**，根本不是抠好的

修法：带 alpha 的源图走 `Image.FASTOCTREE` 量化（支持 RGBA），
普通 RGB 源图照旧走 `MEDIANCUT`。修完抠图预览从 212KB 降到 69KB（透明区压得动），
还原出来也确实是透明底。

> 顺带查出另一件事：仓库里 9 张 UI 预览是**旧快照**生成的（680×340，旧比例），
> 和当前的 2340×1080 横屏快照对不上 —— 重新生成后才对。
> **base64 预览必须和当前源码产物一起重生成，不能只改一边。**

#### 坑 26：批量提交 GitHub 会静默失败，不校验等于没提交

用 MCP 连接器逐文件提交 203 个文件，跑完**没有任何报错**，
但事后逐文件比对远端 blob SHA 发现：**5 个文件远端根本没建**，**16 个内容与本地不一致**。

更糟的是 `submit.py` 和其它脚本共用 `tools/_args.json` 传参，
主提交跑着的时候另开脚本做诊断查询会**把正在提交的参数写坏**。

修法三件套：

1. `tools/verify_remote.py` —— 本地算 git blob SHA（`sha1("blob <len>\0" + 数据)`）
   与远端 SHA 逐文件比对，输出不一致清单，支持 `--fix` 直接重提
2. 各脚本用**各自独立**的 args 临时文件（`_args.json` / `_verify_args.json` / `_gh_args.json`），
   绝不共用
3. `tools/make_manifest.py` 排除 `tmp/`、二进制、构建产物，
   避免把 pid/日志提交进仓库

另外一条权限坑：GitHub App token **没有 `workflows` 权限**，
往 `.github/workflows/` 写文件一律 403
（`create_or_update_file` 和 `push_files` 的 git data API 都试过，全拒）。
CI 工作流文件只能留在本地、由仓库所有者自己 push，
`make_manifest.py` 里把 `.github/` 排除掉（注意只是**连接器清单**排除，
`.gitignore` 没排除，用户自己 `git push` 时会正常带上）。

#### 坑 27：带 `&` 的临时 URL 用 `--args` 传参会被 cmd.exe 切碎

`mcode-tools connector call ... --args '{"image_url":"https://...?a=1&b=2"}'`
在 Windows 上必炸：cmd.exe 把 `&` 当命令分隔符，
报出来的是 `'x-oss-date' is not recognized as an internal or external command`，
真正的错误（JSON 非法）反而被淹没。

修法：**所有带 URL 的参数一律走 `--args-file`**。
另外 `upload_temp_url` 的入参路径如果含中文，`shell=True` 下同样会被 cmd.exe 弄坏 ——
先复制到纯 ASCII 的临时目录再上传。

#### 坑 28：`re.sub` 的替换串里 `\2` 会被当成八进制转义

用正则批量改代码时，替换串写成非 raw 字符串时 `\2` 不是"第 2 个捕获组"，
而是**八进制转义 `\x02`** —— 捕获组的内容被替换成了一个控制字符，
文件看起来"少了个括号"，编译报 `Too many positional arguments: 0 allowed, but 1 found`。

修法：替换串用 raw 字符串（`r"\1...\2"`），或者显式写 `"\\1...\\2"`；
改完**必须** `dart analyze` 过一遍，别靠肉眼。

### 4.6 经济系统：局注跨端转移 + 每日签到

#### 4.6.1 数值（全部集中在 `packages/player_profile/lib/src/economy.dart`）

| 项 | 值 |
|---|---|
| 局注 | 斗地主（3 人）30 币/人，三打哈（4 人）40 币/人 |
| 胜方系统奖励 | 35 币 + 6 积分 + 20 段位分 |
| 败方 | −局注（余额不足扣到 0，不欠账）+ 2 积分 + 3 段位分 |
| 连胜 | 3 连胜 +25，5 连胜 +60（取最高档，断连清零） |
| 每日签到阶梯 | 10 / 12 / 15 / 20 / 25 / 30 / 50 币，**第 7 天额外解锁前 6 天之和 = 112 币 / 19 积分** |
| 每日比例加成 | `min(累计对局收益 × 1.5%, 100) × 头衔系数`（青铜 1.0 → 传说王者 2.5） |

**关键不变量**：局注在赢家与败者之间**零和**，系统奖励是**唯一**的净通胀源。
所以「人机局」和「联网局」的**系统注入速率完全一致**（35/胜局），
但联网局单个玩家还能从对手手里拿钱 —— 风险更高、体感收益也更高。

**平衡目标**：一次典型休闲日（人机 5 局、胜率 50%）净增约 170 币，
一周约 1200 币；商城总币价 15800 → 约 13 周全收集，传说级（5000）约 4 周。
这些数字有单测守着（`packages/player_profile/test/economy_test.dart` 的「数值平衡」组），
也可以直接跑 `packages/player_profile/tool/economy_sim.dart` 看 30 天曲线。

#### 4.6.2 人机局的「系统池」

电脑没有钱包，所以人机局的对手方由**系统池**扮演：

- 玩家输 → 付出 ≤ 一份局注，**进系统池**；
- 玩家赢 → 从系统池**取回 ≤ 一份局注**（翻本），另外拿系统奖励 45 币。

新档案的系统池预置 60 币（`MatchEconomy.starterPool`），
这样第一局赢了就能感觉到「赢钱」，而不是因为池子是空的只拿到 45 币。
池子里的钱**永远只是玩家自己的钱在内部循环**，不创造新币。

#### 4.6.3 联网局：房主端算跨端转移

客户端**不知道别人的余额**，所以转移必须由房主算完再下发：

```
客户端 → 房主：{ type: 'walletReport', data: { coins: <余额> } }   // 加入房间后 + 每局结算后各一次
房主 → 客户端：gameState.data.settlement.economy[userId] = { stakePaid, stakeCollected, stake }
```

房主端（`LanGameServer._computeEconomy`）的规则：

1. 每个**真人**败者付出 `min(余额, 局注)`；
2. 每个**电脑**败者由房主的系统池代付一份局注（池子不够就少付）；
3. 彩池分给**真人**赢家（多个赢家平分，余数给靠前的）；
4. 没有真人赢家（电脑赢了）→ 彩池整个进房主的系统池。

结算明细**只算一次并缓存**（`_economy` 字段）—— 因为 `stateFor()` 每给一个客户端
都要重新序列化一次 settlement，要是不缓存，彩池会被反复扣。

#### 坑 29：`settlement` 每次都被重新序列化 → 经济明细必须缓存

`stateFor(userId)` 里带 `'settlement': _settlementJson()`，而 `_settlementJson()`
**每次调用都会重新构造一份 Map**。如果把「算彩池 + 扣款」写在 `_settlementJson()` 里，
房主每广播一次状态就重算一次 —— 三个客户端就扣三次。
修法：算一次存进 `_economy` 字段，`_settlementJson()` 只负责把它带上。

#### 坑 30：GitHub App 连不上 `github.com:443`

实测：`api.github.com` **通**，`github.com` **超时/连接重置**，
`codeload.github.com` **DNS 都解析不了**（`ghproxy.net` 通，但只能只读代理，推不上去）。

后果：连接器（走服务端网络）能提交代码，但**本机 git push 完全走不通**，
`git fetch` 会在 `curl 28 Recv failure: Connection was reset` 后失败。
所以 CI 工作流只能由用户在自己的网络里 push，或者给 App 补 `workflows` 权限让连接器推。

#### 坑 31：逐文件校验 GitHub 要一个多小时

`get_file_contents` 每次调用都要起一次 `mcode-tools` CLI 进程（约 20 秒/次），
224 个文件 ≈ 75 分钟。改成 **`get_repository_tree(recursive=true)` 一次拿回全仓 blob SHA**，
本地按 git blob 规则算 SHA 对比，几十秒完成。

顺带量出连接器 `push_files` 的 payload 上限：原始内容约 1.2MB 时报
`connector_payload_too_large`（JSON 里 base64 后约 1.33 倍），
分批降到 **350KB** 稳定通过。

#### 坑 32：改协议要改对地方 ——「联网对战」走的是房主进程内的 LanHost

客户端的「联网对战」实际连的是**房主手机里跑的 `LanHost`**（`lan_host.dart`），
不是 `apps/server` 这个独立 Dart 服务。后者的 `gameOver` 是个**死常量**（定义了但没人发），
`_handlePlay` 连「本局是否结束」都不判 —— 那个服务的结算路径根本没接通。

所以新协议（`walletReport`）加在 `packages/lan_core` 才会在真实链路上生效；
`apps/server` 那边要等它自己接通结算后再同步。

---

## 附二·三：鸿蒙调试（DevEco / 模拟器）阶段的新坑（2026-12-02）

### 坑 33：DevEco 打开的**不是** Flutter 工程根，是 `ohos/` 子目录 ⚠️ 致命

DevEco 要的是含 `AppScope/` + `entry/` + `build-profile.json5` 的那层：

```
D:\newpro\game\qipai-build\apps\client\ohos     ← File → Open 选这个
```

选到 `apps/client`（Flutter 工程根）或仓库根，DevEco 认不出是鸿蒙工程。
`ohos/hvigorfile.ts` 挂了 `flutter-hvigor-plugin`，构建时会自动调 Flutter 引擎，
所以**不需要**在 DevEco 里再单独跑一次 flutter build。

### 坑 34：DevEco 只用它**自带**的 SDK，命令行用的补丁 SDK 它看不见 ⚠️ 致命

`hvigor-ohos-plugin` 的 `Property.getHosSdkDir()` 读的是**环境变量 `DEVECO_SDK_HOME`**，
且 HarmonyOS 工程分支下**根本不读** `local.properties` 的 `hwsdk.dir`
（`_readFile()` 在 `_isHarmonyOS=true` 时直接返回空串）。

后果：命令行构建走 `DEVECO_SDK_HOME=D:\newpro\game\harmony_sdk`（已补 autoFill），
DevEco GUI 构建却走 `D:\Program Files\Huawei\DevEco Studio\sdk`（未补）→
`assembleHap` 阶段 15 个 ArkTS 编译错误。

`Program Files` 对普通用户**不可写**（实测 `WriteAllText` 与 `File.Open(ReadWrite)` 均
Access Denied），所以必须**提权**打一次补丁：

```bat
tools\patch_deveco_sdk.bat      # 自带 UAC 提权，跑完重启 DevEco
```

### 坑 35：命令行 hvigor **能**解密 DevEco 写进配置里的加密口令

DevEco 的「自动签名」会把 `storePassword` / `keyPassword` 写成 `0000001A...` 这种
加密串存进 `build-profile.json5`。实测 `flutter build hap`（去掉 `--no-codesign`）
**能直接用这份加密口令完成签名**，产出 `entry-default-signed.hap` —— 不需要解密。

所以命令行也能出可安装包，前提是 `build-profile.json5` 里的 `signingConfig`
指向一个真实存在的签名配置。

### 坑 36：`.p7b` 把包名和设备 UDID 都写死了 ⚠️ 致命

本机现有的调试证书描述文件（`~/.ohos/config/ces_MyApplication2_*.p7b`）里：

```json
"bundle-info": { "bundle-name": "com.mama.tetrisgame" },
"debug-info": { "device-ids": ["8344475168...", "454D5505...EB826A6C57024DB48ECE4BBD2682854E00000000000"] }
```

- `bundle-name` 是**之前那个俄罗斯方块工程**的包名，跟本项目
  `com.example.qipai_client` 对不上 → 这份材料**装不上本项目**。
- 第二个 device-id 去掉尾部 11 个 0 正好是 Mate 602 模拟器的 uuid
  `eb826a6c-5702-4db4-8ece-4bbd2682854e` → 模拟器**在白名单里**。

结论：要让本项目能装上，要么在 DevEco 里给 `com.example.qipai_client` 重新自动签名，
要么临时把 `AppScope/app.json5` 的 `bundleName` 改成 `com.mama.tetrisgame` 借用这份材料。
（后者仅用于打通调试链路，不能作为发布包名。）

另外：**先连设备再点自动签名** —— UDID 是在签名那一刻写进 `.p7b` 的，
顺序反了就得重新签一次。

### 坑 37：模拟器是 x86_64，HAP 默认 arm64 → 装不上 ⚠️ 致命

DevEco 的模拟器镜像 `hw.cpu.arch=x86_64`，而 `flutter build hap` 默认
`--target-platform ohos-arm64`。直接装会报：

```
code:9568347 install parse native so failed.
In the module named entry, the Abi type supported by the device does not
match the Abi type configured in the C++ project.
```

命令行构建必须加 `--target-platform ohos-x64`（`tools\build_ohos_x64.bat`）。
DevEco GUI 构建会按已连接设备自动选 ABI，不用管。

### 坑 38：命令行起模拟器，`instancePath` 要指**父目录**

```bat
:: ❌ 报 "Mate 602" is not found. Please create the device(folder):
::    ".../deployed/Mate 602/Mate 602"
Emulator.exe -start "Mate 602" -instancePath "C:\...\Emulator\deployed\Mate 602"

:: ✅
Emulator.exe -start "Mate 602" -instancePath "C:\...\Emulator\deployed"
```

另外两件事：
- 首次启动前要 `-license accept`（否则直接退出）。
- 父进程会立刻退出、子进程才真正起模拟器，**别用父进程 PID 判断死活**。
- 模拟器 hdc 监听 **5555**，连接用 `hdc tconn 127.0.0.1:5555`（不是 `connect`）。

### 坑 39：模拟器会把主机内存吃干，guest 起不来

日志里出现
`[QemuManager.cpp(HostFreeMemMonitor:797)] The host computer's memory is ： 1452 ,which is less than 3(GB)`
时，guest OS 起不来，hdc 端口不会出现。本机总内存 31.3GB，但 DevEco + Docker(WSL 3.1GB)
+ 其它常驻一起占掉后只剩 3GB 出头。

对策：起模拟器前先腾出 **≥3GB 可用内存**；实在腾不出来可以把实例的
`config.ini` 里 `hw.ramSize` 从 `4096` 改成 `2048` 再启动。

### 坑 40：模拟器首次启动要 3~5 分钟，别急着判死

它会依次校验 `userdata.img` / `sys_prod.img` / `system.img`（日志里
`CheckImage.cpp(CheckSign:127) finish check image`），这一步**不做任何网络通信也不看屏幕**，
看起来像卡死了，实际是在慢慢算镜像签名。校验完才开始真正开机。

### 坑 41：测试环境不溢出，真机会溢出 —— 横屏高度容差只有零点几像素 ⚠️ 静默错误

在 DevEco 模拟器（HarmonyOS 6.1.1 / x86_64 / 1216×2688 @520dpi）上跑牌桌页，
左栏「本地玩家」面板出现：

```
BOTTOM OVERFLOWED BY 0.686 PIXELS
```

底部的「点击手牌选择」提示被顶出可视区，debug 模式下还多一条黄黑溢出条。
**同样的页面在 `flutter test` 的快照（2340×1080 @3x = 780×360 逻辑像素）里完全正常**，
快照 PNG 里连溢出条都没有 —— 因为两边的**字体行高度量不同**，而面板内容几乎顶满可用高度。

修法：把面板内容包进 `LayoutBuilder` + `FittedBox(fit: BoxFit.scaleDown)`，
`Spacer` 换成固定 `SizedBox`（`Spacer` 需要有界高度，`FittedBox` 给的是无界约束），
外层 `SizedBox(width: c.maxWidth)` 保住宽度有界（面板里的 `_WalletChip` 用了 `Expanded`）。
放得下就原尺寸，放不下就等比缩小，**永远不会溢出**。

教训：**快照测试通过 ≠ 真机不溢出。** 横屏逻辑高度只有 ~370，
凡是「固定高度 + 一堆文字」堆起来的侧栏，都要按可用高度自适应，不能写死。

---
