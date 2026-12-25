# 玩趣盒（PocketJoy）全面审核报告与演进路线图

- **审核日期**：2026-12-25
- **仓库基线**：`HEAD = 50a8e6f`（`v1.1.1`）
- **审核范围**：ArkTS 源码、资源与媒体、音频、构建脚本、桌面回归、`entry/src/test/` 单测、历史文档与合规材料

## 一、总体评价与现状快照

| 指标 | 基线数值 |
| --- | --- |
| 源码规模 | 172 个 `.ets` 文件，23,837 行 |
| 公开目录 | 60 款公开入口 / 65 种可玩模式 / 6 大分类（登记 100 个 ID：60 活跃 + 35 下架 + 5 合并子模式） |
| 第三方运行时依赖 | 0 |
| 桌面回归 | 39 个套件，1,482/1,482 通过 |
| Debug HAP 体积 | 11.04 MB（`entry-default-signed.hap`，11,571,060 bytes） |
| ArkTS 编译告警 | 11 条（分布在 5 个文件） |
| 音频资源 | 134 个未压缩 44.1 kHz/16-bit PCM WAV，共 2.67 MB |
| 3D 模型 | `rawfile/toy/` 下 4 个 GLB，共 1.18 MB（深色版完整复制几何体约 589 KB 冗余） |
| 应用图标 | `AppScope/resources/base/media/app_icon.png` 1024×1024，689,622 bytes（673.5 KB） |
| Git 文档体量 | `docs/` 跟踪 5,442 个文件、606.55 MB（`.git/` 242.54 MB），而 `entry/` 仅 7.11 MB |
| CI/CD | 无 `.github/workflows` |

**做得扎实的地方**：严格遵循 ArkTS 语法与 `@ComponentV2`，零第三方依赖，具备 `AppContinuation` 跨端接续快照协议、深浅双色体系、三语资源对齐与较高的桌面回归覆盖基数。

**核心症结**：项目已度过“能跑起来”的阶段，当前真正的短板是“横向堆了 60 款玩法，但纵向深度、工程净度、渲染性能与分发闭环滞后”，并残留一批能直接造成卡死、判错胜负、视觉错乱的隐蔽缺陷。

---

## 二、现存核心缺陷清单

### P0：致命与高危缺陷（影响可玩性、稳定性与正确性）

#### 1. 玩法卡死与核心规则 Bug
- **空当接龙（FreeCell）暂存格死锁 & 蜘蛛纸牌（Spider）发牌锁死**：
  - `entry/src/main/ets/pages/collection/ExpansionCardBoard.ets:85-88`、`entry/src/main/ets/model/game/ExpansionCards.ets:51-52, 78-79`：选中暂存格牌后再次点击会走 `tableMove` 直接返回而不取消选中；点击其他列若不可移动也不会切换选中。4 个暂存格全满且无空列时整盘锁死。
  - `entry/src/main/ets/model/game/ExpansionCards.ets:74`、`ExpansionCardBoard.ets:101`：蜘蛛纸牌在任意一列为空时禁止发牌，未做“场上总牌数 < 10”的例外处理，前期消顺子越快越容易永久锁死牌库。
- **纸牌三作 `ForEach` Key 漏索引导致重开/撤销牌面重叠**：
  - `ExpansionCardBoard.ets:121-126`（Spider/FreeCell）、`entry/src/main/ets/pages/collection/ExpansionExtras.ets:75-77`（Solitaire）：`itemGenerator` 捕获下标 `pos` 计算 `.translate({ y })` 和 `.id(...)`，但 `keyGenerator` 仅返回 `card.toString()`，复用节点时保留过期纵向偏移。
- **反应测试永久冻死 + 节奏类松手触发高延迟**：
  - `entry/src/main/ets/viewmodel/CollectionViewModel.ets:109-112`、`entry/src/main/ets/model/game/CollectionModel.ets:443-448`：`setTimeout` 若提前 1ms 触发，`tick(Date.now())` 判定 `now < signalAt` 后返回且 `timer = -1` 不再重调度，界面永久停在等待态。
  - `entry/src/main/ets/pages/collection/CollectionPage.ets:166-175`（reaction）、`ExpansionExtras.ets:26-29`（rhythm）、`entry/src/main/ets/pages/collection/ExpansionBrainBoard.ets:65`（beatjump）、`entry/src/main/ets/components/ToyDriftStage.ets:66`（drift）均使用 `.onClick()`（手指抬起触发，增加 60–150ms 延迟），未改用 `TouchType.Down`。
- **打砖块拖板缩场、垂直死循环与切关竞态**：
  - `entry/src/main/ets/pages/classic/BrickBreakerPage.ets:197-212`：`brick-field` 绑了 `pressedFeedback`，拖板时整块场地缩至 `0.96x`、透明度 `0.72`。
  - `entry/src/main/ets/model/game/BrickBreakerModel.ets:212-221`：`hitOffset === 0` 产生无限垂直弹跳。
  - `entry/src/main/ets/viewmodel/BrickBreakerViewModel.ets:239-256`：`levelTransitionTimer` 可在退出确认框背后触发；`wallBounced` 信号未触发音效。
- **动作/益智/棋类规则错误**：
  - `entry/src/main/ets/model/game/ExpansionAction.ets:129, 220, 235`（`shooter`/`tanks`/`survival`）：敌人越过 `y >= 430` 远程扣血；撞死/漏掉最后一个敌人反而让 `s.moves++` 触发胜利；`tanks`/`survival` 点按瞬移穿墙穿弹。
  - `ExpansionAction.ets:163-169`（`fruitslice`）：`vy ∈ [-409, -340]`、`g = 500`，最高仅达 `y ∈ [272.7, 324.4]`（总高 460），上半屏 60% 数学上不可达；隐藏 60 秒判负计时无 UI 展示。
  - `entry/src/main/ets/model/game/ExpansionSports.ets:182-183` vs `entry/src/main/ets/pages/collection/ExpansionPage.ets:277`（`hillclimb`）：隐藏油量 `s.data[0]` 归零即判负，UI 全程未展示。
  - `entry/src/main/ets/model/game/ExpansionPuzzle.ets:141-142`（`watersort`）：每次只倒 1 格且分数恒定。
  - `ExpansionPuzzle.ets:188-193`（`parkingjam`）：`errors` 无上限不可失败。
  - `ExpansionPuzzle.ets:13, 32-40`、`ExpansionState.ets:113`（`blockfit`）：十字 `+` 块 `(0,0)` 锚点为空格。
  - `entry/src/main/ets/model/game/CollectionModel.ets:342, 428-431`（数学合集）：0/10 仍判胜；`binary`/`targetsum` 出现负数干扰项。
  - `entry/src/main/ets/model/game/ExpansionChess.ets:83, 89-106`：象棋长将/长捉判和而非判负；20-bit 哈希易碰撞；过吃路兵哈希漏记；黑方不能欠升变且玩家不能执黑后手。
  - `entry/src/main/ets/model/game/ToyLevelRules.ets:85, 92` vs `ToyDriftStage.ets:57`（`drift`）：碰撞半径 20 vs 贴图半宽 15 导致空气撞墙。
  - `ExpansionSports.ets:141-155`（`airhockey`）：AI 追踪 `ball.y - 30` 自摆乌龙。
  - `entry/src/main/ets/model/game/ExpansionTable.ets:80-86`（`solitaire`）：空牌库点击仍累加 `moves` 并压入撤销栈。
  - `entry/src/main/ets/model/game/ExpansionModel.ets:80`：仅切换选中 `state.selected` 也压入 120 步撤销栈。
  - `ExpansionPage.ets:226`：`buscolor` 胜利弹窗将“离开”误替换为“撤销”。
  - `entry/src/main/ets/viewmodel/ExpansionViewModel.ets:136-145`（`sokoban`）：战役通关未更新 `highScore`；`SokobanLevels.ets` 中 `minPushes`/`minMoves` 未启用。
  - `ExpansionBrainBoard.ets:27-38`（`melody`）：`audioReady === false` 时拖音量反复销毁重建 `SoundPool`。

#### 2. 框架、3D、组件与生命周期缺陷
- **`HarmonyMotion` 双倍密度缩放**：`entry/src/main/ets/common/HarmonyMotion.ets:13, 43, 64, 75, 84, 94` 使用 `resourceManager.getNumber()` 读取带 `vp` 单位的 `float.json` 资源，返回值已被换算为物理 `px`，随后又直接作为裸数字（`vp`）传给 `.translate({ y })`，在真机上放大 3–3.5 倍。
- **桌面万能卡片（FormExtension）IPC 图标与状态残留**：
  - `entry/src/main/ets/widgets/GameCardData.ets:13-26`、`entry/src/main/ets/widgets/pages/DailyGameCard.ets:16-24`：将 `Resource` 直接放入 `FormBindingData` 跨进程 JSON 序列化；未判空 `daily.recommendations[0]`。
  - `entry/src/main/ets/widgets/GameFormAbility.ets:12`：`removePreferencesFromCacheSync` 未包 `try/catch`。
  - `entry/src/main/ets/model/GameData.ets:78-156`：`restore()` 重载时未清空内存中的旧 `catalog`/`settings`。
  - `entry/src/main/ets/pages/settings/SettingsPage.ets:80-86`：清空数据未刷新桌面卡片，且确认按钮用了低对比度 `SemanticColors.error`。
  - `entry/src/main/ets/pages/Index.ets:60-68`：`openWidgetGame` 异常路径可将 `AppContinuation.restoring` 卡死在 `true`。
  - `entry/src/main/ets/pages/classic/Game2048Page.ets:86`：无存档时未消费 `widgetLaunch.takeResume('2048')`。
- **3D 玩具舞台泄漏与无降级**：`entry/src/main/ets/common/ToySceneController.ets:17-75` 重载不释放旧 `Scene`、不重置 `fitX/fitY`；`entry/src/main/ets/components/ToyRollingStage.ets:41-64` 重试会重复追加 `walls`/`holes`；深浅色切换不重载材质；初始化失败无 2D 降级；`widthVp === 0` 可除零。
- **生命周期、分享与监听隐患**：
  - `entry/src/main/ets/viewmodel/MemoryCardViewModel.ets:121, 176-196`：`flipTimer` 退后台/返回时未暂停或结算。
  - `entry/src/main/ets/components/GameResultDialog.ets:113-146, 214`：`context.cacheDir` 在 `try` 外读取、`unlinkSync` 与 `showToast` 无保护（异常时锁死分享按钮），`onExit` 分支未判断 `shareGameId`。
  - `entry/src/main/ets/entryability/EntryAbility.ets:85-103`：`avoidAreaChange` / `windowSizeChange` 监听在 `onWindowStageDestroy` 未注销。
  - `entry/src/main/ets/pages/collection/ExpansionChessBoard.ets:51-60`、`entry/src/main/ets/components/ExpansionFeedback.ets:17-22`：在 `aboutToDisappear()` 内调用 `animateTo()`。
  - `entry/src/main/ets/pages/collection/ExpansionWorldBoard.ets:66-71`：`fruitslice` 漏判 `touches.length > 0` 且多点触控泄漏 `bladeTimer`。
  - 10 个游戏页面在 `pathStack.pop()` 前先调 `dismissExitConfirm()`，退出前重启 1 帧计时器；6 个 ViewModel 漏 `confirmExit` 重置与输入拦截。
  - 多处 `build()` 未判空 `pieces[0]` / `piles[...]`；`ExpansionPage.ets:419` 空 `TileStackCell` 出现 `-2vp` 负 margin。

---

### P1：性能、渲染架构、多端适配与玩法深度短板

#### 1. 渲染与性能
- **零 `Canvas`**：60fps 动作/物理/轨道游戏全用 ArkUI 节点树驱动（`bubbleshooter` 常驻 120 `Image`；`survival` 单发子弹 3 节点含 2 根全屏 `Line`；`drift` 每帧 357 次路径点计算与 5 个矢量重建；`picturepuzzle` 26 张整版 SVG 大图裁剪；`untangle` 拖拽 `O(E³)` 交点检测）。
- **违反动画性能规范**：多处 60fps 下直接绑定 `.width()`/`.height()` 布局属性；动态棋盘几乎未使用 `renderGroup(true)`。
- **单一大对象 `@Trace state` 60Hz 全页重绘**：`ExpansionViewModel.sync()` 每帧构造全新 `ExpansionState` 与 `pieces` 数组，并在非棋类游戏里每帧重置 `this.legalTargets = []`。
- **主线程重计算缺少 `taskpool`**：仅 `SudokuViewModel` 使用 `taskpool`；象棋困难 AI、麻将连连看可解性递归、6×6 数织生成、拧螺丝发牌 32 次 `JSON.parse(JSON.stringify)` 全在 UI 主线程执行。
- **热路径同步取资源 & 首页切 Tab 抖动**：`GameArtTile.ets:40`、`SokobanBoard.ets:29-45`、`ExpansionMatchingBoard.ets:98` 在 `build()` 内频繁调 `getStringSync()`；`Index.ets:144-254` 每次切 Tab 均同步 `flushSync()` 并重建 `HomeCatalog`；全仓 0 处 `LazyForEach`。

#### 2. 多端适配与交互
- **横屏/平板/折叠屏问题**：`ExpansionWorldBoard.ets:20, 301` 忽略 `heightLimit`（11/12 游戏在平板下把操作按钮顶出屏幕）；`Index.ets` 平板仍强制 `NavigationMode.Stack` + 底部导航；0 处 `onKeyEvent`；`SafeAreaInsets` 缺 `TYPE_CUTOUT`；`GridRow` 缺 `xs` 断点；`GameSettingsPanel` 漏 `safeArea.bottom` 且缺少局内震动开关。
- **边缘手势冲突与小热区**：全宽拖拽游戏紧贴左右边界易触发侧滑返回；`screwout`（紧凑屏 22.6vp）、`xiangqi`（34.6vp）、`linktiles`（38vp）低于 44vp 触控热区建议。

#### 3. 玩法深度与留存缺口
- **“60 款浅原型”**：39 个活跃扩展模式中有 **20 个模式的通关分数为固定常数或纯随机**，高分榜失真。
- **经典头牌缺品类标配**：数独缺笔记/撤销/冲突高亮/真提示/计时；俄罗斯方块缺 7-bag/虚影/Hold/锁死延迟/软降/DAS/逆时针旋转；扫雷三档锁死 9×9 且无双击展开/踩雷揭全图；三消无交换消除动画/特殊宝石/提示；2048 无 2048 庆祝继续与撤销；纸牌无拖拽/双击收牌/自动收尾且手机端需横滚；象棋/国象无将军提示/上步高亮/吃子栏/执黑后手。
- **存档断层**：全量 60 款已实现 `exportContinuation()`，但仅 `2048` 与 `sudoku` 接入了本地存档续玩。
- **留存缺失**：缺收藏/置顶、成就/全局成绩册、固定种子每日挑战与连胜、拼音/模糊搜索、本地备份导出导入。

---

### P2：包体、死代码、架构债与测试/合规瓶颈

- **音频虚胖**：134 个未压缩 44.1 kHz PCM WAV 占 2.67 MB（`scripts/generate-game-sounds.cjs` 本质只有 9 种基础波形 + 4 个公共音）；`GameSoundPlayer` 用 `Date.now()` 节流会吞掉 60ms 内奖励音且每次进游戏重建池；`ExpansionTonePlayer` 音量偏高 54%、异常漏释放、流 ID 泄漏。
- **资源冗余**：4 个 GLB 共 1.18 MB（深色版重复几何体约 589 KB）；`app_icon.png` 达 673.5 KB；`entry` 存在重复 `background.png`（89.8 KB）及无用 `layered_image.json`。
- **下架玩法死代码**：`GameAvailability.ets` 撤下 35 款玩法，但 ~1,900+ 行死代码仍在编译（`Expansion*` ~1,040 行含 100% 死亡的 `ExpansionPoker.ets` 285 行、`JumpJump*` 631 行、`ExpansionArt`/`CollectionArt`/`ComputerOpponent` 残留）；另有 76 组孤儿字符串、52 组孤儿颜色、11 组孤儿浮点与大量已撤玩法媒体资源。
- **11 条未清编译告警 & 英文品牌分裂**：`AppScope` 与 `entry` 的 `en_US/string.json` 残留中文 `"玩趣盒"`；英文品牌分裂为 `玩趣盒`/`PocketJoy`/`Little Games`/`LittleGames`。
- **模板代码复制**：14 个游戏页与 12 个 ViewModel 重复 1,500+ 行壳层代码，`ExpansionState` 混杂 17 个无语义字段。
- **测试体系盲区**：`entry/src/test/` 下 125 条 Hypium 用例从未由 Hvigor/`ets2abc` 编译执行（仅被 Node `test-performance.cjs` 正则剥注解后运行），存在 `0 >= 0` / `100000 >= 100000` 等无效断言且无 `ohosTest` 与 CI。
- **仓库膨胀与合规天花板**：`docs/` 跟踪 606.55 MB 验收截图；华为应用市场拒收合集形态且受国内游戏软著/版号/APP 备案约束；`Tetris` 与 `Whack-a-Mole` 存在商标/版权风险；隐私与上架文档停留在“89 款”且含个人实名与邮箱。

---

## 三、后续努力方向与分阶段路线图

### 第 0 步：战略抉择（先定方向）
- **路线 A｜极客开源精品合集（GitHub / 轻启 / 社区分发）**：定位为鸿蒙原生零依赖离线游戏盒标杆，重在头部玩法深度、真机性能、平板/键鼠/流转体验与开源代码质量。
- **路线 B｜合集孵化，拆分 1–3 款旗舰独立单游冲击正式商店/出海**：挑选数独、纸牌合集、象棋或原创益智解谜等无版权红线品类独立打包、完善合规资质与品牌。

### 阶段一：止血、减负与高性价比跃升（本轮执行）
1. 清剿全部 P0 Bug 与 11 条编译告警（构建 0 警告）。
2. 复用 `exportContinuation()` 上线 **全 60 款（除瞬时反应测试外）通用本地自动存档与首页继续对局**。
3. 重构音频为 **9 家族 18 个音色 + 4 公共音（22.05 kHz）+ 运行时同族复用/连击升调**，移除 130 个冗余 WAV；清理真孤儿资源与压缩 `app_icon.png`；统一英文品牌名 `PocketJoy` 并清零 `en_US` 残留中文。
4. 补充 `scripts/test-audit-phase1-fixes.cjs` 回归并全量构建验证。

### 阶段二：做深 Top 10–12 旗舰玩法 + 渲染/多端升级（1–2 个月）
- 数独、纸牌三作、象棋/国象、三消、扫雷、2048、方块下落类（脱敏重构自 Tetris）逐款补齐品类标配；修复 20 个扩展模式的恒定胜分公式。
- 60fps 动作/物理游戏迁移 `Canvas`；拆分 `ExpansionViewModel` `@Trace` 粒度；象棋 AI/麻将可解性/数织生成/拧螺丝发牌接入 `taskpool`；抽离 `GamePageShell` 消除壳层复制并清除热路径 `getStringSync`。
- 补齐平板/横屏双栏、`heightLimit`、`onKeyEvent` 键鼠、挖孔屏 `TYPE_CUTOUT`、折叠屏 `xs` 断点与侧滑边缘保护。

### 阶段三：留存体系、工程化与合规护城河（中长期）
- 收藏置顶、拼音/模糊搜索、固定种子每日挑战与连胜、成就与全局成绩册、本地进度备份导出/导入。
- 接入 GitHub Actions CI、让 `entry/src/test/` 通过真实 Hvigor/ArkTS 编译运行并补真机 `ohosTest` 冒烟；将 600+ MB 验收截图剥离出 Git 主仓。
- 完成隐私文档与个人敏感信息脱敏清理，以及 `Tetris` / `Whack-a-Mole` 彻底脱敏整改。
