# 全局缺陷审计清单（Defect Audit）

- 项目：anx-reader v1.16.0+6328
- 审计日期：2026-05-22
- 状态标记：🔴 待修复（高危）｜🟡 待修复（中危）｜🟢 待修复（低危/卫生）｜✅ 已核实无缺陷
- 修复后请将状态改为 `✅ 已修复 (日期)` 并保留条目作为审计记录。

## 基线检查结果

| 检查项 | 结果 |
|---|---|
| `flutter analyze` | 0 error / 0 warning / 38 info |
| `flutter test` | 612 全部通过 |
| `cloudfunctions/anx-reading-sync` 测试 | 5/5 通过 |
| `self_hosted/progress_sync` 测试 | 8/8 通过（需先 `npm install`） |

---

## 🔴 高危缺陷（崩溃 / 功能失效 / 安全）

### DEF-001 `lib/utils/check_update.dart` — 版本解析多处崩溃路径
- **位置**：L37、L44–46、L26、L29、L24；调用方 `lib/page/home_page.dart:140`（fire-and-forget）
- **问题**：
  1. L37 `response.data['version'].toString().substring(1)`：API 版本号若无 `v` 前缀 → 砍掉首字符（`1.16.0`→`16.0`）→ **误报有新版本**；`version` 字段缺失 → 得到 `"null"`。
  2. L44–46 `int.parse(newVersionList[i])`：版本带后缀（`v1.16.0-beta1`、`-ohos`）→ **FormatException**；远端段数多于本地 → `currentVersionList[i]` **RangeError**。
  3. L26 `navigatorKey.currentContext!` 强解包，teardown 期间 null → 崩溃。
  4. L29 `Dio()` 无超时，网络挂起永不返回。
  5. L24 `lastShowUpdate` 在检查前写入 → 失败后一整天不重试（逻辑缺陷）。
- **影响**：检查更新为 fire-and-forget 调用，异常成为未处理异步异常；解析段无 try/catch。
- **建议**：版本段用 `int.tryParse` + 段数对齐（取 min 长度）；整段包裹 try/catch；Dio 加超时；成功后再写 `lastShowUpdate`；context 判空。
- **状态**：🔴 待修复

### DEF-002 翻译服务无网络超时 → fallback 链失效
- **位置**：`lib/service/translate/google_api.dart:66`、`microsoft_api.dart:70`、`deepl.dart:84`（均为裸 `Dio()`）；链路 `lib/service/translate/index.dart:307 translateTextOnlyWithFallback`
- **问题**：三家 HTTP 翻译 provider 无 connect/receive 超时。主 provider 挂起时永不失败，fallback 永远不触发 → 翻译 UI 永久卡住。
- **对比**：同步/TTS/词典服务均已设置超时（`cloudbase_reading_sync_transport.dart:21`、`english_dictionary.dart:65-66` 等）。
- **建议**：统一 `Dio(BaseOptions(connectTimeout: 10s, receiveTimeout: 20s))`。
- **状态**：✅ 已修复（2026-12-23）

### DEF-003 `lib/service/book.dart` 导入流程 — 重复 pop + deleteSync 未防护
- **位置**：L105（pop）、L132（catch 中再 pop）、L155（`file.deleteSync()`）；函数 `_checkDuplicatesAndShowDialog` 为 `void ... async`
- **问题**：
  1. L105 关闭 MD5 弹窗后，try 内后续代码抛异常（如 L155 deleteSync 遇文件锁/权限）→ catch L132 **再 pop 一次 → 弹掉底层路由**（用户可见错误）。
  2. `deleteSync()` 无逐个 try/catch：一个坏文件中断整个导入流程；catch 内重试 `_showImportDialog` 再次失败 → 未处理异常。
  3. L105 为 analyzer 确认的 `use_build_context_synchronously`。
- **建议**：pop 用标志位防重复；deleteSync 逐个 try/catch；异步函数改 `Future<void>` 并整体兜底。
- **状态**：✅ 已修复（2026-12-23）

### DEF-004 `Prefs` 多个 getter 解析持久化 JSON 无保护 → 数据损坏即崩溃循环
- **位置**：`lib/config/shared_preference_provider.dart`：
  - `bookStyle` L303（→ `lib/models/book_style.dart:191 fromJson`，`(data['fontSize'] as num)` 遇 null/坏字符串直接抛）
  - `getSyncInfo` L371、`windowInfo` L1286、`getAiConfig` L1311、`readingInfo` L1712、`getTranslateServiceConfig` ~L1971、`bgimg` L2016、`bookTranslationModes` L2109
- **问题**：存储值损坏（写盘中断、迁移 bug）时，getter 在 build/初始化路径抛 FormatException/TypeError（如 `settings_page/sync.dart:1042` 打开 WebDAV 对话框、阅读器读 `bookStyle`）→ **进入页面即崩溃，且崩溃循环**。
- **对比**：`getAiProviders`（L1376）、`userPrompts`（L1472）、`getBookTtsProfile`（L850）已有 try/catch —— 防护不一致。
- **建议**：统一 try/catch 回落默认值模式；`BookStyle.fromJson` 内部改用 `tryParse`/null 安全转换。
- **状态**：✅ 已修复（2026-12-23）

### DEF-022 `epub_player.dart` — JS 注入：goToHref/goToCfi/addBookmark 未转义（安全）
- **位置**：`lib/page/book_player/epub_player.dart:748-752`（`"goToHref('$href')"`、`"goToCfi('$cfi')"` 直接插值）、L776-786（`addBookmark` 的 `value: '${bookmark.cfi}'`）
- **问题**：href 来自书籍 TOC（书内数据），cfi 可经同步/损坏 DB 污染。含 `'` 的恶意值可注入任意 JS 到阅读器 WebView（与本地服务器同源）。**即使 `enableJsForEpub=false`（书内脚本被 foliate-js 拦截）仍可被利用**——注入代码来自应用自身 `evaluateJavascript`，突破脚本禁用边界；配合 DEF-012 路径穿越可读取任意文件并外传。
- **对比**：同文件 `addAnnotation`（L755-773）、`ttsStartFromCfiDetail`（L868）、`ttsHighlightByCfi`（L1035）均正确使用 `jsonEncode` ✓。
- **建议**：所有插值统一 `jsonEncode`（生成带引号的安全字面量）。
- **状态**：✅ 已修复（2026-12-23）

## 阅读与 EPUB 解析专项扫描（5 轮，2026-05-22）

### DEF-030 🔴 `_getChapterContentByHref` JS 注入：仅转义引号、未转义反斜杠（安全）
- **位置**：`lib/page/book_player/epub_player.dart` `_getChapterContentByHref`：`'return await getChapterContentByHref("${href.replaceAll('"', '\\"')}")'`
- **问题**：href 仅将 `"` 转义为 `\"`，**原始反斜杠直通**。构造 href 如 `a\" + alert(1)) // x`（含字面反斜杠）→ 替换后产生 `a\\" + alert(1)) // x` → JS 解析为字符串 `a\` 提前闭合 → `+ alert(1)` 执行 → `//` 注释掉尾部。**已逐步推演验证可注入任意 JS** 到同源阅读器 WebView。
- **攻击路径**：href 来自书籍 TOC（书内数据），经 AI 书籍内容搜索工具 / 阅读代理导航（`chapter_content_repository.fetchByHref`）传入；恶意 EPUB 的 TOC 条目可携带恶意 href → 注入 → 配合 DEF-012 路径穿越读取任意文件并外传。
- **建议**：改用 `jsonEncode(href)`（生成完整转义的 JS 字符串字面量），与同文件 `addAnnotation`/`ttsHighlightByCfi` 的正确做法对齐。
- **状态**：✅ 已修复（2026-12-23）

### DEF-027 🟡 JS 桥 handler 对书内数据缺乏防御性解析
- **位置**：`lib/page/book_player/epub_player.dart`：
  - `onRelocated`（L1377）：`Map<String, dynamic> location = args[0]` 无越界/类型防护（翻页最热路径）
  - `handleBookmark`（L1739）：`double.parse(detail['percentage'].toString())` 无保护（对比 L1420 已用 `tryParse`，不一致）；`args[0]['detail']` 无防护
  - L1429：`location['bookmark']['exists']` — bookmark 缺失时 null 索引 TypeError
  - `onSearch`（L1679）：`args[0]` + `search['process'].toDouble()` 无保护强转
- **影响**：handler 异常被 webview 插件吞掉 → 功能静默失效（书签不保存、位置追踪中断、搜索中断），非硬崩溃但用户可感知。
- **建议**：统一 `args.isNotEmpty && args.first is Map` 校验（同文件 `onBookSectionError` L1361 已有正确范式）+ `tryParse`。
- **状态**：🟡 待修复

### DEF-029 🟡 `onWebViewCreated` 尾部 `Future.delayed(300ms)` 无 mounted 防护（竞态）
- **位置**：`lib/page/book_player/epub_player.dart:2061-2080`（loadUrl 后 300ms 延迟执行翻译缓存初始化/`setTranslationMode`/`configureSelection`）
- **问题**：快速打开后立即关闭（或慢设备加载期间退出）时，延迟回调在已 dispose 的 State 上执行：`webViewController.evaluateJavascript` 对已销毁 WebView 调用 → 未处理平台通道异常。对比：`setTranslationMode` 自身的 delay 有 `!mounted` 检查 ✓，此处遗漏。
- **建议**：回调首部加 `if (!mounted || !_webViewReady) return;`。
- **状态**：🟡 待修复

### DEF-031 🟡 foliate-js `addAnnotation` 对畸形 CFI 无防护
- **位置**：`assets/foliate-js/src/book.js` `addAnnotation`：`const spineCode = (value.split('/')[2].split('!')[0] - 2) / 2`
- **问题**：CFI 来自注解数据（可经同步/损坏 DB 传入）。畸形 CFI（无足够 `/` 分段）→ `split('/')[2]` 为 undefined → `.split` TypeError → 注解渲染中断。
- **建议**：加防御（分段数校验 + 回退值）。
- **状态**：🟡 待修复

### DEF-032 🟡 目录搜索逐结果 O(n²) 状态更新
- **位置**：`lib/providers/toc_search.dart` `addResult`（每次 `List.from + add + unmodifiable` 全量拷贝 + provider 通知）；驱动源 `epub_player.dart` `onSearch` handler 逐条 JS 回调 + 每次 `setState`
- **问题**：大书籍搜索命中数千条时：O(n²) 拷贝 + n 次 provider 通知 + n 次 setState → 搜索期间明显卡顿。
- **建议**：批量聚合（JS 侧攒批发送或 Dart 侧微任务合并）、限制结果上限、避免逐条 setState。
- **状态**：🟡 待修复（性能）

### DEF-033 🟡 `saveReadingProgress` 无异常防护 + 直接修改 widget.book
- **位置**：`lib/page/book_player/epub_player.dart:2198-2229`
- **问题**：① 无 try/catch：`bookDao.updateBook`/`readingAgentSyncDao.savePosition` 失败（DB 锁/损坏）时，经 Timer `unawaited` 或 dispose 的 `Future.wait` 抛出 → 未处理异步异常；② 直接变更 `widget.book.lastReadPosition/readingPercentage`（共享模型副作用，与 bookListProvider 数据源交叉）。
- **建议**：整体 try/catch + 日志；变更经 notifier 走单一数据源。
- **状态**：✅ 已修复（2026-12-23）

### DEF-028 🟡 `reading_page.dart` 书签按钮 `currentState!` 强解包
- **位置**：`lib/page/reading_page.dart:4376-4380`（`epubPlayerKey.currentState!.removeAnnotation/addBookmarkHere`）
- **问题**：播放器状态为 null（WebView 未就绪/退出过渡期）时点击书签按钮 → 崩溃。同文件其余处均用 `?.`。
- **建议**：改 `?.` 或前置判空。
- **状态**：🟡 待修复

### DEF-034 🟡 `chapterContentBridgeProvider` 阅读器退出后未重置
- **位置**：`lib/providers/chapter_content_bridge.dart`；注册于 `epub_player.dart:1151`，dispose 未清空
- **问题**：闭包持有已 dispose 的 State。主要消费者（`chapter_content_repository`）先检查 `currentReadingProvider.isReading`（`finish()` 置 false）→ 已大部分缓解；残余风险：退出过渡期竞态、`book.dart:559` 直接使用。属卫生项。
- **建议**：阅读器 dispose 时将 bridge 置回 null。
- **状态**：🟡 待修复（低概率）

### DEF-035 🟢 翻译文本缓存键使用 32 位 FNV-1a 哈希（碰撞风险）
- **位置**：`lib/page/book_player/epub_player.dart` `_stableTranslationTextKey`（8 位 hex = 32 位）
- **问题**：不同原文哈希碰撞时缓存键冲突 → 显示错误译文。单书缓存数千条时碰撞概率约 0.1%/书（生日悖论），低但真实。
- **建议**：改用 64 位哈希或直接以原文为键（内存可控时）。
- **状态**：🟢 待修复（低概率正确性问题）

### DEF-036 🟢 epub_player 大量 fire-and-forget `evaluateJavascript` 无错误处理
- **位置**：`epub_player.dart` 约 15+ 处（prevPage/nextPage/changeStyle/goToCfi 等 UI 操作）
- **问题**：WebView 销毁瞬间的调用 → 平台通道 Future 报错且无处理器 → 未处理异步异常（模式级问题，非单点）。
- **建议**：封装统一的 `safeEvaluateJavascript`（catch + 日志，或 `_webViewReady` + mounted 双检）。
- **状态**：🟢 待修复

---

## 🟡 中危缺陷

### DEF-005 `navigatorKey.currentContext!` 系统性强制解包（约 60 处）
- **位置**：`lib/providers/sync.dart` ×14、`lib/widgets/ai/ai_chat_stream.dart` ×12、`lib/page/settings_page/sync.dart` ×7、`lib/utils/save_img.dart` ×5、`lib/service/sync/sync_connection_tester.dart` ×5、`lib/service/book.dart` ×4 等
- **问题**：启动早期或 teardown 时 `currentContext` 为 null → 崩溃。
- **建议**：封装 null-safe context 获取（判空后静默跳过 UI 操作）。
- **状态**：🟡 待修复

### DEF-006 WebDAV 凭据明文存储
- **位置**：`lib/config/shared_preference_provider.dart` `getSyncInfo/setSyncInfo`（url/username/password 明文 JSON 存 shared_preferences）
- **问题**：Android 磁盘明文，root/备份可读。自托管同步已强制 HTTPS（有测试），WebDAV 未校验协议。
- **建议**：`flutter_secure_storage` 或至少校验 URL 为 https（用户自选 http 时给出警告）。
- **状态**：🟡 待修复（安全加固项）

### DEF-007 `lib/service/receive_file/receive_share.dart` 订阅泄漏 + 强解包
- **位置**：L54 `handler.sharedMediaStream.listen(...)` 订阅未保存/取消；L47 `navigatorKey.currentContext!`
- **问题**：`receiveShareIntent` 多次调用会累积订阅；share intent 到达时 context 为 null → 崩溃。
- **状态**：🟡 待修复

### DEF-008 `lib/main.dart:107` windowManager 监听未移除
- **位置**：L107 `windowManager.addListener(this)`，dispose（L111）未 `removeListener`
- **问题**：MyApp 实际不会 dispose，影响小，但不规范。
- **状态**：🟡 待修复（低概率触发）

### DEF-012 `book_player_server.dart` — `/bgimg/local/` 路径穿越（安全）
- **位置**：`lib/service/book_player/book_player_server.dart:294-305` `_handleBgimgRequest`
- **问题**：`Uri.decodeComponent(request.url.path.substring(6))` 后直接 `path.join(getBgimgDir().path, ...)`，**不校验 `..`、不 normalize、不用 basename**（已验证 `path.join` 不阻断 `..`，OS 会解析父目录）。仅 `/book/` 路由有 token 校验，`/bgimg/` 无鉴权。
- **影响**：服务器绑定 127.0.0.1（风险受限），但阅读器 WebView 与服务器同源（`http://127.0.0.1:port/foliate-js/index.html`）；当用户开启 `enableJsForEpub`（默认 false）时，恶意 EPUB 内 JS 可同源 fetch `/bgimg/local/../../...` 读取任意文件（其他书籍、应用数据）并可外传。本机其他进程同样可利用。
- **建议**：对 bgimg 路径做 basename 或规范化后校验必须位于 `getBgimgDir()` 内；`/foliate-js/` 路由（L172-182，`substring(12)` 无 basename）同样加固。
- **状态**：✅ 已修复（2026-12-23）

### DEF-013 TTS 单例持有阅读器 State 闭包 — 后台播放失效 + 陈旧回调风险
- **位置**：`lib/service/tts/tts_handler.dart:39-41,239-241`（`_getCurrentText/_getNextText/_getPrevText` 永不清理）；`lib/service/tts/online_tts.dart:67-69,142-144`；`lib/service/tts/system_tts.dart:257-259`（`getHereFunction!()` 无防护调用）；`lib/page/reading_page.dart:408-409`（`ttsContinueInBackground` 为 true 时 dispose 不停止音频）；配置默认 **true**（`shared_preference_provider.dart:792-793`）
- **问题**：闭包绑定已 dispose 的 epub_player State（WebView 已销毁、`window.disposeReader()` 已执行）。离开阅读器后 TTS 继续播放但文本源已死：OnlineTts 路径经 `epubPlayerKey.currentState?` 优雅降级（播放中断），system TTS 路径经陈旧闭包 `getHereFunction!()` 在 disposed State 上调用 `callAsyncJavaScript` → 平台通道异常。**"后台继续播放"功能实际不可用**，且 disposed State 被单例引用无法回收（内存泄漏）。
- **建议**：阅读器 dispose 时清空 TTS 回调（或统一改为经 `epubPlayerKey.currentState?` 空安全路径）；`ttsContinueInBackground` 语义需与页面销毁协调。
- **状态**：🟡 部分修复（2026-12-23）：退出后可继续朗读已缓存的当前章节；跨章节后台续播仍需独立章节数据源。
- **本次处理**：阅读器关闭时解绑 TTS 闭包；播放时缓存本章节句子供系统/在线 TTS 在后台继续取句；在线预取在章节末尾停止等待。跨章节仍依赖阅读器 WebView，且整章接口最多缓存 2000 句。

### DEF-014 日志系统：每条日志同步写盘 + 无轮转上限
- **位置**：`lib/utils/log/common.dart:74-76`（`logFile!.writeAsStringSync(..., mode: FileMode.append)` 在 `onRecord.listen` 内）；无大小/天数轮转（仅 `clearLogWhenStart` 手动清空）
- **问题**：① 每条日志在主 isolate 做阻塞磁盘 IO，日志量大时造成卡顿，E-ink/慢存储设备尤甚；② 日志文件无限增长占用存储；③ `clear()` 中 `logFile!` 若在 init 前调用会崩溃。
- **建议**：改为异步批量写入（队列 + 定时 flush）或 `File.openWrite` 流式追加；增加大小上限轮转；`logFile` 判空。
- **状态**：🟡 待修复（性能）

### DEF-015 `_selectionTranslationCache` 无界缓存
- **位置**：`lib/service/translate/index.dart:19`（顶层 `Map`，仅失败结果会移除，无容量上限/驱逐）
- **问题**：每次选词翻译都累积条目，长会话内存持续增长（每条目为原文+译文文本）。
- **建议**：加 LRU/FIFO 上限（参照 `english_dictionary.dart:185` 模式）。
- **状态**：🟡 待修复（内存）

### DEF-016 `book_cover.dart` build 内同步磁盘 IO
- **位置**：`lib/widgets/bookshelf/book_cover.dart:36`（`build()` 内 `file.existsSync()`）
- **问题**：书shelf 每个封面每次 build（滚动、setState）都做一次 stat 系统调用；封面多/存储慢时掉帧。
- **建议**：缓存存在性结果（如 FileImage 错误回调降级）或异步检查。
- **状态**：🟡 待修复（性能）

### DEF-024 `home_page.dart` 启动初始化无错误隔离
- **位置**：`lib/page/home_page.dart:80`（`addPostFrameCallback((_) => initAnx())` fire-and-forget）、L135-160 `initAnx`
- **问题**：`Sync().init()` / `Sync().syncData()` 抛异常（凭据损坏、网络错误）时：① 成为未处理异步异常；② 后续步骤（`loadDefaultFont`、`receiveShareIntent`、`_checkWindowsWebview`、`_showDbUpdatedDialog`）全部被跳过 —— 同步失败连带拖垮启动流程。`checkUpdate(false)`（DEF-001）同样未隔离。
- **建议**：每个初始化步骤独立 try/catch（错误日志 + 继续后续步骤）。
- **状态**：✅ 已修复（2026-12-23）

---

## 🟢 低危 / 代码卫生 / 性能优化

### DEF-009 废弃 API 使用（analyzer info）
- Radio `groupValue/onChanged`：`lib/page/settings_page/subpage/chapter_split_rules_page.dart:170-171`、`lib/widgets/settings/service_config_form.dart:250-251`
- `withOpacity`：`lib/widgets/statistic/statistic_chart.dart:27`
- Slider `year2023`：`lib/utils/color_scheme.dart:223/229/249/253`
- WebView `onLoadError/onLoadHttpError`：`lib/utils/webView/anx_headless_webview.dart:63-64/95-96`
- Matrix4 `translate/scale`：`lib/widgets/ai/tool_tiles/mindmap_step_tile.dart:227-229`
- TextField `value`：`lib/widgets/settings/service_config_form.dart:210`
- **状态**：🟢 待修复

### DEF-010 控制流大括号缺失（analyzer info）
- `lib/page/book_reading_notes_page.dart:847`、`lib/page/reading_note_ai_review_page.dart:204/346`、`lib/service/ai/reading_skills.dart:39/94`、`lib/widgets/reading_note/apple_notes_ui.dart:693`
- **状态**：🟢 待修复

### DEF-011 死代码 / 残留
- `android/app/src/main/kotlin/com/example/anx_reader/MainActivity.kt`（模板残留；manifest 用 `com.anxcye` 包，无害但混淆）
- `lib/config/shared_preference_provider.dart` L344–354 注释掉的旧 webdavInfo 代码
- `lib/service/ai/langchain_runner.dart:7` unnecessary_import
- `lib/widgets/common/async_skeleton_wrapper.dart:119` doc comment 未转义尖括号
- `normalize_arb_files.dart` avoid_print（开发脚本，可接受）
- **状态**：🟢 待修复

### DEF-017 `storege.dart` 排序比较器内 `lengthSync()`
- **位置**：`lib/page/settings_page/storege.dart:529`（`files.sort((a,b) => b.lengthSync().compareTo(a.lengthSync()))`，且位于 FutureBuilder builder 内每次重建执行）；`fileSizeWidget` 亦逐项 lengthSync
- **问题**：O(n log n) 次磁盘 IO；文件多时卡顿。
- **建议**：一次性预取大小（Future 并发获取后排序）。
- **状态**：🟢 待修复（性能）

### DEF-018 `save_file_to_download.dart` 整文件读入内存
- **位置**：`lib/utils/save_file_to_download.dart:30,46`（macOS/Windows 路径 `readAsBytes()` 后 `writeAsBytes()`）
- **问题**：大书籍（>100MB）导出时内存峰值 ≈ 2× 文件大小。
- **建议**：改用流式复制（`openRead().pipe(openWrite())`）。
- **状态**：🟢 待修复（性能/内存）

### DEF-019 `style_widget.dart fonts()` 每次构建列目录
- **位置**：`lib/widgets/reading_page/style_widget.dart:123,148-149`（`fontSelectorRow` 每次 build 执行 `existsSync + listSync`）
- **问题**：阅读器样式面板每次重建做磁盘 IO。
- **建议**：缓存字体列表（安装/卸载字体时失效）。
- **状态**：🟢 待修复（性能）

### DEF-020 N+1 数据库查询（循环内逐条 await）
- **位置**：`lib/providers/notes_statistics.dart:33-35`（逐书查询，统计页书籍多时慢）、`lib/providers/sync.dart:948-950`、`lib/providers/book_notes.dart:233-235`（逐条删除）、`lib/widgets/ai/tool_tiles/apply_book_tags_step_tile.dart:267-274`
- **建议**：批量化（`WHERE id IN (...)`、单事务多语句）。
- **状态**：🟢 待修复（性能）

### DEF-021 `AiCache` 每次写入全量重写 JSON 文件
- **位置**：`lib/service/ai/ai_cache.dart:84-103`（`setAiCache` 读全文件→加条目→写全文件）
- **问题**：缓存条目多时 O(n) 每次写入；有 `maxAiCacheCount` 上限（已核实有界），但写放大明显。
- **建议**：增量写或 SQLite 存储。
- **状态**：🟢 待修复（性能）

### DEF-023 `lib/utils/webView/webview_initial_variable.dart` 死代码
- **问题**：全库无 import；其 `replaceSingleQuote` 转义不完整（仅 `'`，不处理反斜杠/`</script>`）。建议删除。
- **状态**：🟢 待修复

### DEF-025 `online_tts.dart` 写后不读的 `late Function` 字段
- **位置**：`lib/service/tts/online_tts.dart:67-69,142-144`（`getHereFunction/getNextTextFunction/getPrevTextFunction` 仅赋值，全库无读取点；OnlineTts 实际经 `epubPlayerKey.currentState?` 取文本）
- **问题**：死代码；若未来误用且未先 `init()`，`late` 字段会抛 LateInitializationError。与 DEF-013 相关（陈旧闭包仍被存入这些字段）。
- **建议**：删除字段或改为可空 + 判空；与 DEF-013 一并处理。
- **状态**：🟢 待修复

### DEF-026 i18n 欠账：大量未翻译消息
- **位置**：`docs/untranslated_messages.txt`（约 10524 行，按 locale 列出未翻译 key）
- **问题**：非代码缺陷，但多语言用户会看到回退文本。建议纳入翻译计划。
- **状态**：🟢 待跟踪（非阻断）

---

## ✅ 已核实无缺陷（审计记录）

| 项 | 结论 |
|---|---|
| 云函数 `cloudfunctions/anx-reading-sync/index.js` | scrypt + timingSafeEqual + 会话 token 存哈希 + PostgREST 参数 encodeURIComponent + 2MB body 上限 + RLS/REVOKE，无缺陷 |
| 自托管 `self_hosted/progress_sync` | scrypt + timing-safe + 严格哈希格式校验 + 参数化 SQLite + HTTPS 强制，无缺陷 |
| SQL 注入面 | 用户数据全部参数化 `whereArgs`；字符串拼接仅内部常量表名（`reading_memory.dart:128`、`database.dart:1092` 调用方传常量） |
| 同步并发控制 | `SyncRequestGate`、`ReadingActivityCoordinator` 设计严谨且有测试；`Sync` provider standalone 逻辑正确 |
| `epub_player.dart` 资源清理 | dispose 取消全部 9 个 Timer；`_translationTextCacheFlushTimer` 经 `_flushTranslationTextCacheNow` 取消；connectivity 订阅已取消 |
| 全部 `Timer.periodic`（6 处） | 均在 dispose/停止路径取消（wireless_transfer、reading_page、minute_clock、epub_player、online_tts、tts_handler） |
| 缓存上限 | `tts_disk_cache`（200MB + 驱逐）、`english_dictionary`（maxCacheSize）、`chinese_dictionary`（LRU 8 桶）、`AiCache`（maxAiCacheCount）、`vocabulary_capture`（FIFO 驱逐）、`ai_history`（有条数限制，有测试）—— 均有界 |
| 监听器配对 | `Prefs().addListener` 3 处均配对移除；`readingAgentRuntime`、TTS `_attachTtsListeners`（有 `_attachedTts` 防重入守卫）均正确（windowManager 见 DEF-008） |
| `TtsFactory.switchTtsType` | 旧实例 stop + dispose ✓ |
| WebDAV 客户端 | 三段超时齐备（connect 8s / send·receive 120s） |
| AI 网络层 | `timeout_http_client.dart` 统一超时；langchain_runner 有 cancel/close 清理；`book_content_search_repository` dispose 定时器管理正确 |
| 数据库迁移 | 顺序 `continue case` 链完整，`database_migration_test.dart` 覆盖 |
| 无线传输服务器 | 文件名 `_sanitizeFileName` 防路径穿越；上传大小 `_maxFileSize` 限制；绑定 anyIPv4 为 LAN 传输功能所需 |
| `generateUrl` JS 注入面 | 已改用 `jsonEncode + Uri.encodeComponent`，参数全部转义 ✓（旧 `replaceSingleQuote` 路径已注释/死代码） |
| `book.dart` headless webview | finally 中 dispose + revoke + identical 检查 ✓；元数据获取有 30s 超时 ✓ |
| `.first/.last` 访问 | 抽查 `reading_agent_sync_service`（10+ 处）、`vocabulary`、`reading_time`、`book_note`、`database_sync_manager` 均有 isEmpty 守卫 |
| `split('/')[1]`/MIME 解析 | `import_book`、`image_viewer`、`save_image_to_path`、`webview_console_message` 均在 try/catch 内 |
| `map[key]!` 强解包 | 抽查 `dashboardTileRegistry`（provider 有 containsKey 消毒）、`cloudPreviewContent`（null 检查）、BFS `distance`（算法保证）、`domains`（固定模式集）—— 安全 |
| `md5` 进度除零 | `batchCalculateMd5` 仅在非空列表回调 onProgress，total>0 ✓；`storege.dart:672` 有 `total <= 0` 守卫 ✓ |
| 测试跳过 | 无 `skip:` 测试 |
| iOS ATS | 未配置 NSAppTransportSecurity（默认 ATS）；阅读器走 127.0.0.1（ATS 豁免 loopback），无问题 |
| Android 原生 | `EInkRefreshHelper` 反射探测有 synchronized 双检锁 + runCatching 兜底；MainActivity 有 onNewIntent setIntent 修正 |
| 云函数/自托管测试 | 均通过（self_hosted 需先 `npm install`，仓库未带 node_modules 属环境而非代码问题） |

---

## 修复优先级

1. **P0**：DEF-001（版本解析加固）、DEF-002（翻译超时）
2. **P1**：DEF-003（导入流程 pop/deleteSync）、DEF-004（Prefs getter 防护）
3. **P2**：DEF-005～008、DEF-013（TTS 陈旧闭包）、DEF-014（日志同步写盘）、DEF-015（无界翻译缓存）、DEF-016（封面同步 IO）、DEF-024（启动初始化隔离）、DEF-027（JS 桥防御解析）、DEF-028（书签按钮强解包）、DEF-029（300ms 竞态）、DEF-031（CFI 防护）、DEF-032（搜索 O(n²)）、DEF-033（进度保存防护）、DEF-034（bridge 重置）
4. **P3**：DEF-009～011、DEF-017～021、DEF-023、DEF-025～026、DEF-035～036（卫生/低概率项）

已修复：DEF-012、DEF-022、DEF-030（2026-12-23）。

## 扫描覆盖说明

- 静态：`flutter analyze` 全库；679 个 Dart 文件 / 约 25.4 万行。
- 动态：612 个 Dart 测试、云函数 5 测试、自托管 8 测试全通过。
- 人工深查模块：check_update、书籍导入（book.dart）、翻译链路、同步（provider/transport/gate/coordinator）、DAO/数据库迁移、TTS（handler/factory/online/system/sherpa/磁盘缓存）、book_player_server（路由/鉴权/路径）、无线传输服务器、云函数、自托管服务器、Prefs 持久化、缓存层（6 个缓存全部核实有界）、日志系统、AI 运行时/工具、eink、原生 Android/iOS/ohos 入口。
- 模式扫描：空 catch、SQL 拼接、硬编码密钥、Timer/订阅/监听器配对、无界缓存、同步 IO、N+1 查询、除零/越界、JS 注入、late 字段、强解包、fire-and-forget 异常。
- **阅读/EPUB 专项 5 轮扫描**（2026-05-22 第二轮）：
  1. 第 1 轮 `reading_page.dart`（4863 行）：dispose 完整性、build 路径、进度保存、强解包/越界扫描 → DEF-028、DEF-033；
  2. 第 2 轮 `epub_player.dart`（2780 行）：WebView 生命周期、25+ JS handler、书籍资源令牌、加载超时、翻译 DOM 缓存 → DEF-027、DEF-029、DEF-035、DEF-036；
  3. 第 3 轮 foliate-js（15636 行，含应用定制 translator.js/book.js 钩子/epubcfi.js）：翻译队列与缓存（有界 5000 + 完整错误处理 ✓）、CFI 解析、allowScript 门控 → DEF-031；
  4. 第 4 轮 章节内容桥/目录搜索/任务调度/打开策略：bridge 生命周期、搜索性能、AI 工具路径 → DEF-030（注入验证）、DEF-032、DEF-034；
  5. 第 5 轮 横切面：EInkSoftRefreshRunner、minute_clock、image_viewer、eink_refresh_controller、reading_task_scheduler、TTS 词高亮 E-ink 门控 → 均无缺陷。

### 阅读/EPUB 专项已核实无缺陷

| 项 | 结论 |
|---|---|
| reading_page dispose | Timer/订阅/监听器/Observer/Wakelock 全部清理 ✓；退出同步经 3 分钟冷却 + 单飞 gate + 方向合并 ✓ |
| epub_player dispose | 9 个 Timer、connectivity 订阅、EInk runner、书籍资源 revoke 全部清理 ✓ |
| 书籍加载 | 慢加载 30s / 超时 120s 双 Timer，均带 mounted 守卫；失败状态机完整 ✓ |
| 书籍资源 | 符号链接规范化（resolveSymbolicLinks）+ 令牌鉴权 + 幂等 revoke ✓ |
| translator.js | 缓存有界（5000 + 驱逐）、队列全错误处理（批处理失败自动回退逐段）、持久化防抖 ✓ |
| foliate-js 脚本门控 | allowScript=false 时 manifest JS 不加载 ✓；DOM 插入的内联脚本本就不执行 ✓ |
| `generateUrl` | 全参数 jsonEncode + Uri.encodeComponent ✓ |
| `_normalizeChapterContent` | null/空/maxCharacters 守卫完整 ✓ |
| E-ink 相关 | 词高亮 70ms 定时器在 E-ink 模式直接跳过 ✓；EInkRefreshController 纯状态机有测试 ✓；EInkSoftRefreshRunner dispose 守卫 ✓ |
| minute_clock | 初始延迟带 mounted 检查，周期定时器 dispose 取消 ✓ |
| image_viewer | MemoryImage 随 State 回收，无泄漏 ✓ |
| reading_task_scheduler | StreamController 在 dispose 关闭 ✓ |
| BookOpenPolicy | 仅警告阈值，无风险逻辑 ✓ |
| toc_search 状态对象 | 不可变拷贝语义正确（仅性能问题见 DEF-032） ✓ |
