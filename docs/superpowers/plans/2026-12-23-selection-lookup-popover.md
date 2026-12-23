# Selection Lookup Popover Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在阅读页选词后，以适配手机、双栏和平板的就近浮层显示查词与短翻译，只有显式「问 AI」才打开聊天面板。

**Architecture:** 沿用 foliate-js → `onSelectionEnd` → Dart 的选区坐标与现有服务，并补传可选的实际分栏几何；阅读 Overlay 中将快捷操作条与独立结果卡分层。一个纯布局函数负责卡的锚定/回退布局，结果卡复用现有 `TranslationMenu` 的词典、翻译、发音和生词本能力；不复用 AI 聊天 UI。读书页的生命周期关闭事件继续由 `epub_player.dart` 统一管理。

**Tech Stack:** Flutter/Dart Overlay、shelf WebView bridge、现有词典和翻译服务；`flutter_test`。

**Spec:** `docs/superpowers/specs/2026-12-23-selection-lookup-popover.md`

## Global Constraints

- 本期不改翻译/词典服务层 API，不改 `ReadingPage.showAiChat` 的显示模式偏好。
- 保留 `Prefs().autoTranslateSelection`、发音、加生词本、复制/笔记/分享/朗读/显式问 AI 原行为。
- 只允许一张活动结果卡；新选区、关闭/翻页/退出后旧异步结果不能回写。
- 手机窄屏、竖排、双栏、平板及 AI 侧栏并存时，卡不得盖住选区或超出可见阅读区域。
- 已知当前 `flutter test test/service/wireless_transfer_font_test.dart` 会因 `lib/models/ai_provider.freezed.dart` 现有生成代码不匹配在编译期失败；若本计划测试遇到相同问题，记录阻塞及单独修复建议，不将无关生成文件混入功能提交。

## Review Focus

- 切换选区时较慢的旧查词结果不得覆盖新卡：任务 3 的异步结果测试。
- 选区跨两栏、栏宽不足时不得把卡压在另一栏正文上：任务 1 的布局回退测试。
- AI 翻译服务已选中时短翻译仍在卡内，不能自动打开聊天或增加聊天记录：任务 2 的服务/面板测试。
- 底部键盘、屏幕旋转和 AI 侧栏缩窄阅读视口时卡必须重定位或回退：任务 1、3 的布局测试。
- 新选区/翻页/返回后点卡外不能留下悬空 Overlay 或清掉下一次选区：任务 3 的生命周期测试。

---

### Task 1: 独立布局策略与纯函数测试

**Files:**
- Create: `lib/widgets/context_menu/lookup_placement.dart`
- Create: `test/widgets/context_menu/lookup_placement_test.dart`

**Interfaces:**
- Produces: `LookupPlacement resolveLookupPlacement({required Rect selectionRect, required Rect readerRect, required Rect safeRect, required Size cardSize, required Axis writingAxis, Rect? selectionColumnRect, required Rect? toolbarRect})`；`LookupPlacement` 包含 `Rect rect`、`bool useBottomPreview`。`readerRect` 为当前 WebView 全局可见范围，`selectionColumnRect` 由实际选区所在栏计算（跨栏时 null）。

- [ ] **Step 1: 写失败测试** `test/widgets/context_menu/lookup_placement_test.dart`：覆盖 390×844 单栏选词上下摆放、300dp 可用宽度退化底部预览、两栏中左/右栏各自界内摆放、跨栏退化、竖排靠侧摆放、键盘/右侧 AI 面板压缩 `readerRect` 后重新定位；断言 `rect` 在 `safeRect ∩ readerRect` 内且与选区、工具条无重叠。
- [ ] **Step 2: 运行** `flutter test test/widgets/context_menu/lookup_placement_test.dart`；预期因接口不存在失败（若生成代码全局失败则记录阻塞）。
- [ ] **Step 3: 实现** `resolveLookupPlacement(...)`：先选区栏内，按可用空间优先下/上（竖排侧/对侧），再阅读视口边缘，最后 `useBottomPreview`；仅使用传入的实际矩形，所有 Rect 在安全区裁剪；抽成纯函数以便单测。
- [ ] **Step 4: 重跑上述测试并执行** `flutter analyze lib/widgets/context_menu/lookup_placement.dart`；预期通过。
- [ ] **Step 5: 提交** `git add lib/widgets/context_menu/lookup_placement.dart test/widgets/context_menu/lookup_placement_test.dart && git commit -m "feat: resolve reader lookup card placement"`。

### Task 2: 查词/翻译结果卡与原有能力

**Files:**
- Create: `lib/widgets/context_menu/lookup_preview.dart`
- Modify: `lib/widgets/context_menu/translation_menu.dart`
- Test: `test/widgets/context_menu/lookup_preview_test.dart`

**Interfaces:**
- Consumes: 现有 `EnglishDictionaryService.lookup`、`translateText(...)`、`TranslationMenu` 的发音/生词本行为。
- Produces: `LookupPreview({required String content, String? contextText, String? position, required LookupMode mode, required VoidCallback onExpand, required ValueChanged<LookupMode> onModeChanged})`；`enum LookupMode { dictionary, translation }`。`TranslationMenu` 抽出可复用内容区而非在 Overlay 中叠嵌一个固定高 150dp 的旧容器。

- [ ] **Step 1: 写失败 Widget 测试**：英语单词查词显示词头/发音/释义/生词本入口；无词典结果显示翻译/重试；非英语或整句仅翻译；翻译中加载、失败和重试；切换 `LookupMode` 时保留 `contextText` 与 `position`；选择 AI 翻译服务也只在结果卡内渲染，不调用 `ReadingPage.showAiChat`。
- [ ] **Step 2: 运行** `flutter test test/widgets/context_menu/lookup_preview_test.dart`；预期失败。
- [ ] **Step 3: 实现** `LookupPreview` 并从 `TranslationMenu` 抽取共享结果内容/音标/生词本控制；为测试注入词典/翻译 Future 或 builder，不发真实网络请求；语言切换后重新请求并保持当前卡可见。
- [ ] **Step 4: 重跑测试与** `flutter analyze lib/widgets/context_menu/lookup_preview.dart lib/widgets/context_menu/translation_menu.dart`；预期通过。
- [ ] **Step 5: 提交** `git add lib/widgets/context_menu/{lookup_preview,translation_menu}.dart test/widgets/context_menu/lookup_preview_test.dart && git commit -m "feat: add compact lookup and translation preview"`。

### Task 3: 将浮层接入选择菜单及阅读生命周期

**Files:**
- Create: `assets/foliate-js/src/selection-geometry.js`
- Create: `assets/foliate-js/test/selection-geometry.test.mjs`
- Modify: `assets/foliate-js/src/book.js`
- Modify: `lib/widgets/context_menu/context_menu.dart`
- Modify: `lib/widgets/context_menu/excerpt_menu.dart`
- Modify: `lib/page/book_player/epub_player.dart`
- Test: `test/widgets/context_menu/lookup_overlay_test.dart`

**Interfaces:**
- Consumes: Task 1 `resolveLookupPlacement(...)`、Task 2 `LookupPreview`/`LookupMode`。
- Produces: `context_menu.dart` 管理一个操作条和一个结果卡；`ExcerptMenu` 增加 `onLookup`、`onTranslate` 回调，显式 AI 按钮原调用保持不变。

- [ ] **Step 1: 写失败 Widget/JS 测试**：`lookup_overlay_test.dart` 覆盖操作条点查词/翻译只打开或替换卡、不打开 AI；`autoTranslateSelection` 自动开卡；旧异步结果不得串选区；点外侧/返回/翻页关闭卡；AI 侧栏压缩视口后仍在界内；Overlay 销毁无残留。`assets/foliate-js/test/selection-geometry.test.mjs`（Node 内置 `node:test`）覆盖真实栏界左/右栏归属、跨栏回退、未提供栏信息时返回 null。
- [ ] **Step 2: 运行** `flutter test test/widgets/context_menu/lookup_overlay_test.dart` 和 `cd assets/foliate-js && node --test test/selection-geometry.test.mjs`；预期缺新接口失败。
- [ ] **Step 3: 在** `book.js` 的 `onSelectionEnd` payload 附加可选的当前分栏边界与每行选区矩形（从 foliate-js 渲染器实时布局/DOM 获取，不用屏宽猜测；缺失则标记未知）；`epub_player.dart` 解析可选字段并传给 `context_menu.dart`，后者接入结果卡并复用 Task 1 布局；选区跨栏标记回退；键盘/窗口尺寸变更重新计算；`onSelectionCleared` 在卡交互中按既有锁语义处理，但关闭/新选区必须撤销旧请求；保留 `ExcerptMenu` 其他动作。
- [ ] **Step 4: 重跑 Flutter/Node 两组测试与** `flutter analyze lib/widgets/context_menu lib/page/book_player/epub_player.dart`；预期通过。
- [ ] **Step 5: 执行** `cd assets/foliate-js && npm run build`；重启 Flutter app 后再测试选区行为（不要仅热重载）。
- [ ] **Step 6: 提交** `git add assets/foliate-js/src/book.js assets/foliate-js/src/selection-geometry.js assets/foliate-js/test/selection-geometry.test.mjs lib/widgets/context_menu/context_menu.dart lib/widgets/context_menu/excerpt_menu.dart lib/page/book_player/epub_player.dart test/widgets/context_menu/lookup_overlay_test.dart && git commit -m "feat: show selected-text results beside reader selection"`。

### Task 4: 真实设备交互验收与修整

**Files:**
- Modify only files from Tasks 1–3 if acceptance exposes regressions.

**Interfaces:** Consumes Tasks 1–3；产出用户可接受的查词/翻译交互。

- [ ] **Step 1: 手动跑用例**：手机竖/横屏、单栏/双栏、平板、竖排、AI 侧栏已打开、键盘已弹出、英语有/无释义、句子翻译/AI 翻译、快速多次选词、朗读/笔记/分享/返回；记录截屏与异常。
- [ ] **Step 2: 对不符规格的场景补失败用例**到任务 1/2/3 所属测试，再修到通过；不要顺手改其他工具的交互层级。
- [ ] **Step 3: 执行** `flutter test test/widgets/context_menu/`、`flutter analyze lib/widgets/context_menu lib/page/book_player/epub_player.dart`；若全局生成代码阻塞，明确列出未验证项和复现命令。
- [ ] **Step 4: 若有修整，提交**对应改动（不提交无关 `android/**/build`）。
