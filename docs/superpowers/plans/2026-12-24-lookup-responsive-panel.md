# Responsive Lookup Panel Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 重整查词框 UI，按选词所在上下半区定位，手机和平板尽量展示更多信息且不超出阅读布局。

**Architecture:** 保留 feature/v2.0.1 的选词控制器、工具栏和服务。纯几何函数给出结果框最大可用区域及上下锚点；独立 LookupResultOverlay 测量工具栏、将最大区域转换为短内容收缩/长内容滚动布局；LookupPreview 负责紧凑结果 UI，现有私有 Overlay 仅接入最新选区、路由历史和关闭回调。

**Tech Stack:** Flutter/Dart、flutter_test；不新增依赖，不修改 JS 几何协议。

**Spec:** `docs/superpowers/specs/2026-12-24-lookup-responsive-panel.md`（待用户审核）

## Global Constraints
- 基线 feature/v2.0.1，当前合并提交 fee87579；工作目录 `/Users/bingzhang/Documents/code/anx-reader-v1.15.0`。执行前检查工作区，保留他人改动。
- 所有几何使用 Overlay logical px；可用区域为 readerRect 与 safeRect 的交集，向内留 12 px。
- 选词中心在可用区域中线或以下时向上展开，其余向下展开；手机、平板、横屏、竖排一致。
- 与选词/阻挡工具栏保持 10 px；方向固定，不翻到另一侧。可用高度不足 96 px 不绘制结果框。
- 取消固定 360×290 和 45% 高度限制；短内容收缩，长内容占用该方向全部可用高度并滚动正文。
- 手机使用可用宽度；已知平板栏位使用该栏；单栏平板使用阅读区；未知分栏且宽度超过 600 px 时限为可用宽度一半。
- 普通主题 1 px 描边、12 px 圆角、elevation 4；墨水屏 1.5 px 黑描边、0 圆角、elevation 0。
- 头部标题最多 2 行，关闭触控区至少 48×48 px；正文边距 12 px、字段间距 6 px、段落间距 10 px。
- 不新增自动请求，不更换服务，不自动打开 AI；关闭/返回只关结果框，不新增全屏透明点击层。
- 审核通过前仅修改文档。执行阶段不自动提交/推送，不触碰 android/**/build，不顺带修已有 WiFi HTTP 测试。

## Review Focus
- 键盘、AI 分屏、旋转后阅读区缩小：结果仍在安全阅读区内，方向按新的可用区域中线判定（Task 1、3）。
- 多行选文跨中线或边缘选文：以选区中心而非首行判断；无空间不画裁切框（Task 1）。
- 工具栏展开、缩放或换行：按真实尺寸避让，不能用估计高度冒充实测值（Task 3）。
- 长释义、大字号、网页翻译：头部可关闭，正文可到达末尾，不重复嵌套装饰/滚动（Task 2、3）。
- 连续选词、异步旧结果、离开页面：旧结果/LocalHistoryEntry 清理，布局变化不重新查询（Task 2、4）。

---

## 文件与职责

| 文件 | 责任 |
|---|---|
| `lib/widgets/context_menu/lookup_placement.dart` | 纯几何函数、方向和最大区域，无服务或 Widget 状态 |
| `lib/widgets/context_menu/lookup_preview.dart` | 固定头部、紧凑释义、关闭和正文滚动 |
| `lib/widgets/context_menu/translation_menu.dart` | 嵌入结果框的紧凑呈现；默认独立面板行为不变 |
| `lib/widgets/context_menu/lookup_result_overlay.dart`（新增） | 测量工具栏、上下锚定、受约束结果布局；可独立 Widget 测试 |
| `lib/widgets/context_menu/context_menu.dart` | 将现有控制器/路由/几何接入新布局，保持工具栏行为 |
| `lib/page/book_player/epub_player.dart` | 原有 dismissLookupPreview/updateLookupGeometry 协议原则上不变，仅在集成测试暴露问题时针对性修正 |
| `test/widgets/context_menu/lookup_placement_test.dart` | 纯几何测试 |
| `test/widgets/context_menu/lookup_preview_test.dart` | 内容密度、主题、滚动和关闭测试 |
| `test/widgets/context_menu/lookup_result_overlay_test.dart`（新增） | 测量、锚点、重布局测试 |
| `test/widgets/context_menu/lookup_overlay_lifecycle_test.dart`（新增） | 控制器生命周期、返回和请求次数回归 |

所有命令在上述 feature/v2.0.1 工作目录运行。

### Task 1: 用半区规则计算最大可用空间

**Files:** 修改 `lib/widgets/context_menu/lookup_placement.dart`；修改 `test/widgets/context_menu/lookup_placement_test.dart`。

**Interfaces:**
- 生产 `enum LookupDirection { above, below }`。
- 生产 `LookupPlacement(Rect rect, {required LookupDirection direction})`，其中 rect 是最大可用区域，不是短内容的强制高度；移除含义过时的 useBottomPreview。
- 生产 `LookupPlacement resolveLookupPlacement({required Rect selectionRect, required Rect readerRect, required Rect safeRect, Rect? selectionColumnRect, bool columnUnknown = false, Rect? toolbarRect})`。
- 移除 cardSize/writingAxis，Task 3/4 同步迁移调用方；以 `rg 'resolveLookupPlacement|useBottomPreview' lib test` 检查所有引用，禁止遗留旧签名。
- 无有效区域返回 Rect.zero，direction 仍按可用区域中线决定（空区域默认 below）。

- [ ] **Step 1: 编写新定位规则失败测试。** 将原有固定尺寸/bottom fallback 断言替换为下面的精确断言，并补齐表中场景：

```dart
test('upper half expands below using all remaining height', () {
  final p = resolveLookupPlacement(
    selectionRect: const Rect.fromLTWH(80, 200, 40, 20),
    readerRect: const Rect.fromLTWH(0, 0, 400, 800),
    safeRect: const Rect.fromLTWH(0, 0, 400, 800),
  );
  expect(p.direction, LookupDirection.below);
  expect(p.rect, const Rect.fromLTRB(12, 230, 388, 788));
});
```

| 测试名/输入 | 关键断言 |
|---|---|
| lower half expands above；400×800，选区 (80,600,40,20) | direction=above；rect=(12,12,388,590) |
| center line chooses above；选区 (80,390,40,20) | above；底部 380 |
| multiline uses center；选区 (80,350,100,120) | above；底部 340，不与选区相交 |
| known right column；800×800，栏 (400,0,400,800) | 左边>=400；右边<=788；宽度利用栏内可用空间 |
| single-column tablet；1024×1000，无栏/unknown=false | 宽度=1000，不保留 360 限制 |
| unknown columns；800×800，unknown=true | 宽度=388；左/右选词分别靠左/右，不猜文字栏 |
| toolbar blocks below；上半区，toolbar=(20,230,360,60) | below；顶部=300；不与 toolbar 相交 |
| toolbar blocks above；下半区，toolbar=(20,520,360,70) | above；底部=510 |
| keyboard intersection；reader=400×800，safe.bottom=500 | bottom<=488，按交集中心判断方向 |
| offset split reader；reader=(100,60,500,700) | 所有边界在交集 deflate(12) 内 |
| insufficient/empty area；整屏选文、空 reader、或方向剩余<96 | rect.isEmpty，尺寸无负数 |

- [ ] **Step 2: 运行失败测试。** `flutter test --no-pub test/widgets/context_menu/lookup_placement_test.dart`；预期缺少新枚举/参数接口或旧定位断言失败。
- [ ] **Step 3: 实现上述纯几何接口。** 对区域先求交；方向只比较选区中心与安全阅读区中心；水平方向限制在栏/阅读区，竖直方向扣除选区及横向有交叠的工具栏。无需遍历上下候选点，不保留 45% 限制。
- [ ] **Step 4: 重跑测试。** 上述几何测试全部通过；Task 3/4 完成前允许尚未迁移的 Widget 调用在编译时失败，不引入永久兼容旧接口。

### Task 2: 重整结果框的信息层级和滚动

**Files:** 修改 `lib/widgets/context_menu/lookup_preview.dart`、`lib/widgets/context_menu/translation_menu.dart`；修改 `test/widgets/context_menu/lookup_preview_test.dart`，复用仓库已有 TranslationMenu 测试的可注入 lookup/translationBuilder。

**Interfaces:**
- `LookupPreview` 保留 content/contextText/position/mode/onModeChanged/onExpand/dictionaryLookup，增加可选 `VoidCallback? onClose`；不把无实际调用的展开交互作为本次必需入口。
- `TranslationMenu` 保留所有原参数，增加 `bool compact = false`。compact=true 时由外层 LookupPreview 提供标题/边框/正文滚动，不重复构建这些层；默认 false 的独立 SelectionPanel 展示与服务行为不变。
- 供测试查找的稳定 Key：`lookup-header`、`lookup-close`、`lookup-body-scroll`、`lookup-shell`。
- 顶部固定区不放入正文滚动容器；外层 maxHeight 下用 Flexible(loose) 包含正文，使短内容自然收缩。

- [ ] **Step 1: 增加失败 Widget 测试。** 测试 mock Prefs 并注入 dictionaryLookup，不访问真实网络：

```dart
// phoneLongDefinitionKeepsHeaderVisible（构建 376×558 约束，长释义末尾有 END）
expect(tester.takeException(), isNull);
await tester.drag(find.byKey(const ValueKey('lookup-body-scroll')),
    const Offset(0, -1800));
await tester.pumpAndSettle();
expect(find.textContaining('END').hitTestable(), findsOneWidget);
expect(find.byKey(const ValueKey('lookup-close')).hitTestable(), findsOneWidget);
```

另加：closeInvokesCallback（点击关闭计数=1）；shortDefinitionShrinks（卡高<最大558）；largeTextDoesNotOverflow（320宽，TextScaler.linear(2.0)，无异常）；darkShellUsesTheme（主题 surface 色、1px边）；eInkShellIsHighContrast（白底、黑1.5px边、无阴影）；compactTranslationOmitsDuplicateHeader（同一选文标题只出现一次，默认非compact仍有原标题）。所有触控区>=48 px，发音、词性和生词本仍可找到。
- [ ] **Step 2: 运行失败测试。** `flutter test --no-pub test/widgets/context_menu/lookup_preview_test.dart`，预期新 Key/关闭回调/紧凑样式断言失败。
- [ ] **Step 3: 实现紧凑 UI。** 使用规格中的描边/间距/圆角；标题与关闭一行，切换独立一行；音标/词性/发音 Wrap，释义优先。TranslationMenu compact 分支复用原结果和操作逻辑，不增加请求；布局变化不替换结果 Widget 的 selection key。
- [ ] **Step 4: 验证。** 重跑上述测试和已有 TranslationMenu/SelectionPanel 测试（用 `rg --files test | rg 'translation_menu|selection_panel|lookup'` 找到实际文件）；所有修改相关测试通过。

### Task 3: 实测工具栏并适配最大区域布局

**Files:** 新增 `lib/widgets/context_menu/lookup_result_overlay.dart`、`test/widgets/context_menu/lookup_result_overlay_test.dart`。

**Interfaces:**
- 生产 `LookupResultOverlay extends StatefulWidget`，参数：`Rect readerRect, Rect selectionRect, Rect? selectionColumnRect, bool columnUnknown=false, Widget toolbar, Widget? result`，以及可选 `Key?`；rect 使用 Overlay 坐标。
- toolbar 是现有 Positioned 工具栏 Widget，保留自己的位置；result 是 LookupPreview 或测试用纯 Widget，null 时不显示结果。
- 组件以全 Overlay 大小的 Stack 排列 toolbar/result，只对实际子组件命中测试；不得添加透明全屏 GestureDetector/ModalBarrier。
- 使用 `GlobalKey` + post-frame 测量 toolbar 的真实 RenderBox；读取全局坐标后转换到当前 Overlay 坐标；首帧未得到尺寸不显示结果，测量变化后才重算，不在 build 中 setState，不形成无限 post-frame 循环。
- 读取 MediaQuery 生成 safeRect，调用 Task 1 函数；以 Align(topCenter/bottomCenter) + ConstrainedBox(maxHeight) 在最大区域内锚定 result，禁止 Positioned.fromRect 强制撑高短结果。

- [ ] **Step 1: 编写失败测试。** `measuredToolbarMovesResultBeyondItsEdge`（可变高度工具栏，48→112，断言结果不交叠且边界跟随变化）；`shortResultAnchorsBelowSelection`/`shortResultAnchorsAboveSelection`（断言短结果紧贴所选侧10 px间距而非靠屏幕远端）；`longResultUsesAvailableHeight`（结果高度可超过290）；`keyboardAndSplitResizeRepositions`（pump 新 MediaQuery/readerRect 后矩形仍在交集内）；`verticalReaderUsesSameHalfRule`（竖排场景仍上下展开）；`emptySpaceHidesOnlyResult`（工具栏仍可点击）；`backgroundIsNotIntercepted`（结果/工具栏之外底层按钮可点击）。
- [ ] **Step 2: 运行失败测试。** `flutter test --no-pub test/widgets/context_menu/lookup_result_overlay_test.dart`，预期组件不存在。
- [ ] **Step 3: 实现组件。** 消费 Task 1 的 rect/direction，分开实测工具栏和定位结果；布局输入变化和工具栏尺寸改变时重新测量。结果不使用设备断点猜高度。
- [ ] **Step 4: 重跑。** 上述测试全部通过，`tester.takeException()` 为空，连续 pump 不产生重复调度死循环。

### Task 4: 接入现有选词生命周期并回归

**Files:** 修改 `lib/widgets/context_menu/context_menu.dart`；新增 `test/widgets/context_menu/lookup_overlay_lifecycle_test.dart`；必要时针对性修改 `lib/page/book_player/epub_player.dart`。

**Interfaces:**
- `_SelectionMenuOverlay` 使用 Task 3 的 LookupResultOverlay；把现有 widget.child 作为 toolbar，把 Task 2 LookupPreview 作为 result，onClose=dismissLookup。
- 原 `dismissLookupPreview: bool Function()?`、`updateLookupGeometry: void Function(Rect?, bool)?` 保持不变；真实 readerRect 从 epubPlayerKey.currentContext 的 RenderBox 取，失效时不展示结果，不退到整屏。
- 保留 `_lookupSelectionKey`、controller listener 和 LocalHistoryEntry；关闭结果不清除 selection、不销毁工具栏。
- 删除旧 `Size(360, 290)`、重复坐标约束代码和对旧 LookupPlacement 字段的引用；媒体/几何变化不得触发查词请求。

- [ ] **Step 1: 写生命周期回归测试。** 复用仓库现有选词 Widget 测试的 Prefs/控制器夹具，增加：`backClosesResultBeforeToolbar`（第一次 pop 结果消失、工具栏仍在，后续返回走旧流程）；`selectionRevisionClosesOldResult`；`disposeRemovesHistoryWithoutSetStateAfterDispose`；`resizeDoesNotRepeatLookup`（注入 lookup 计数，旋转/键盘变化前后次数=1）；`readingTapClosesResultWithoutTurningPage`（关闭一次结果，翻页回调=0）。若夹具无法直接构建私有 Overlay，将该私有组件移入 Task 3 文件并以明确输入暴露，不新增测试专用生产分支。
- [ ] **Step 2: 运行失败测试。** `flutter test --no-pub test/widgets/context_menu/lookup_overlay_lifecycle_test.dart`；预期旧固定布局或未接入关闭回调使断言失败。
- [ ] **Step 3: 完成接口接入。** 保留目标分支选词菜单、路由顺序、连续选词保护和现有联网策略，仅改布局职责；若 EPUB bridge 需要修正，限定在几何/点击关闭相关方法。
- [ ] **Step 4: 自动验证。** 执行：

```bash
flutter test --no-pub test/widgets/context_menu/
flutter analyze --no-pub lib/widgets/context_menu lib/page/book_player/epub_player.dart test/widgets/context_menu
rg 'Size\(360, 290\)|useBottomPreview|cardSize:' lib/widgets/context_menu test/widgets/context_menu
git diff --check
```

预期测试通过、分析无问题、旧布局模式无匹配、无 whitespace errors。再运行 `flutter test --no-pub`；基线已有6项 WiFi 字体上传 HTTP 测试失败，单独列出，不把全量测试报告为通过；任何新失败必须调查。
- [ ] **Step 5: 真机/模拟器验收。** 手机和平板各检查上/下半区、近中线、长释义、横屏、左右栏、AI分屏、键盘、大字体、墨水屏、返回关闭。提供截图及阅读区/结果框尺寸；无设备时记录未验收，不用 Widget 测试冒充真机结果。
- [ ] **Step 6: 汇总待用户验收。** 展示修改文件、测试结果和仍未验证项；不自动提交/推送。用户另行要求后再进行明确文件暂存与提交。

## 自审结果
- 定位、尺寸、UI、服务行为和生命周期分别由 Task 1/2/3/4 覆盖；Review Focus 五类输入均有对应测试。
- 新定位签名、方向字段、Overlay 参数、onClose 和 compact 参数在任务间一致。
- 本计划不承诺修复与结果框无关的既有测试，不新增网络或依赖，不扩大到 AI 工作区改版。
- 待用户确认的设计选择：平板保持当前栏宽；内容短时收缩；不足96px隐藏而不翻侧；墨水屏方角；上述选择已写入规格，可在实施前调整。

## 审核与执行方式
状态：**用户已审核，选择 Native；主体实现已完成，尚未提交/推送，待集成生命周期补充验证及真机验收。**

### 本轮执行记录
- Task 1：几何接口已迁移，10项定位测试通过，固定尺寸与45%限制已删除。
- Task 2：单层外框、固定头部、关闭回调、紧凑模式和滚动已实现；覆盖短内容收缩、大字号、96px小高度、深色/墨水屏、异步旧结果和销毁。
- Task 3：新增 LookupResultOverlay，支持工具栏真实尺寸观测、最大空间锚定与背景点击透传；含外部工具栏尺寸动态更新测试。
- Task 4：已接入既有控制器/路由和关闭回调，保持 EPUB bridge 不变；复用原有返回/连续选词逻辑。尚未新增完整阅读页 LocalHistoryEntry/真实WebView点击翻页集成夹具，不将这部分标为自动化验收通过。
- 相关测试：`flutter test --no-pub --reporter expanded test/widgets/context_menu/`，56项通过；相关 flutter analyze 无问题，git diff --check 通过。
- 全量测试：本轮全量执行时644项通过、6项既有WiFi HTTP测试失败；之后新增3项测试的相关目录回归通过，未再次运行全量。
- 后续重新检测已连接 AOC 8R1 墨水屏真机，构建并保留数据覆盖安装；实测修复底部固定工具栏导致上半区结果消失、PopScope抢先关闭全部选词两项问题。上下定位、滚动、两次返回、关闭按钮及阅读区点击不翻页已验证。报告：`docs/superpowers/verification/2026-12-24-eink-lookup-device-test.md`。
- 真机修复后相关测试57项通过，相关静态分析和git diff --check通过。手机独立设备、横屏、键盘及AI分屏真机场景未覆盖。
- 未执行独立模型审阅，不宣称已完成独立审阅。

建议 Native：四个任务共享几何/Widget 接口，由当前会话顺序实施最便于保持一致；完成后安排独立审阅。如希望更强逐任务检查，可选 Subagent-driven。执行前还需加载实际可用的执行/审阅技能；若相应工具不可用，明确说明，不宣称已执行独立审阅。
