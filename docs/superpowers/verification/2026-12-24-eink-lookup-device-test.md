# AOC 8R1 查词框真机验证

## 环境
- 真机：AOC 8R1，1440×1920，USB设备 8R12592900044。
- 分支：feature/v2.0.1，fee87579 + 未提交的查词UI改动。
- 使用本地现有发布签名构建 release APK，versionCode=6331，保留数据覆盖安装成功；未卸载/清除应用。
- Flutter 默认选择的 Java 25 构建失败；使用本机 JBR17 执行 android/gradlew assembleRelease 成功。未改全局Java配置或仓库签名文件。
- 场景：用户现有中文书，双栏，墨水屏主题，第118章，6/7页，进度13.04%。

## 实测与修复
1. 上半屏选“当”（约x295,y265）：最初结果框不出现。原因：固定在底部的墨水屏工具栏被当成近端障碍，排除了整个下方空间。
   - 修复 lookup_placement.dart：在选定上下方向内，工具栏切分出的前后空间取较大可用区间，不改变用户要求的上下方向。
   - 新增 docked e-ink toolbar regression test。
   - 重新构建安装后：结果框出现在选词下方，约[x19,y311,x614,y1685]，不遮选词、不越过底部工具栏；另一栏保持可见。
2. 长释义滚动：正文成功从首段滚至后段；头部及关闭按钮固定，外框不移动。未通过音频播放作验证。
3. 下半屏选“正”（约x380,y1380）：结果框出现在选词上方，约[x19,y235,x614,y1345]；避让顶部固定工具栏和选词。
4. 返回键：首次实测清掉整组选词，未按层关闭。原因：reading_page.dart 的 PopScope 先调用 _dismissTopReadingHelp，抢在 LocalHistoryEntry 前。
   - 修复 _dismissTopReadingHelp：优先调用 dismissLookupPreview，成功即返回。
   - 再次构建覆盖安装后验证：第一次返回只关结果框，工具栏和选词保留；第二次返回关闭工具栏/选词，阅读页不退出，页码6/7不变。
5. 点击结果框右上角关闭：结果框消失，工具栏保留，页码不变。
6. 点击阅读区结果框外：结果和选词菜单关闭，仍在6/7页，没有在该点击触发翻页。当前WebView会同时折叠原生选区，因此不宣称此手势保留选区。

## 证据
本机目录 `/tmp/anx-eink-lookup-evidence/`（临时文件，不纳入git）：
- eink-build3-upper-result.png：上半区选词，下方结果。
- eink-upper-scrolled.png：长释义滚动、固定头部。
- eink-build3-lower-result.png：下半区选词，上方结果。
- eink-build3-back-first.png：第一次返回后保留选词工具栏。
- eink-build3-back-second.png：第二次返回清理选词，仍在阅读页。
- eink-build3-close-button.png：关闭按钮只关结果框。
- lower-reopened.png / outside-tap-closed.png：阅读区点击不翻页。

## 自动回归
- flutter test --no-pub --reporter expanded test/widgets/context_menu/：57项通过。
- flutter analyze --no-pub lib/widgets/context_menu lib/page/reading_page.dart test/widgets/context_menu：无问题。
- git diff --check：通过。
- 本轮未重新运行完整Flutter测试；前轮全量结果644通过/6项既有WiFi HTTP失败。

## 未覆盖
手机独立设备、横屏旋转、键盘和AI分屏真机场景尚未执行；此报告仅证明当前AOC墨水屏双栏场景。已安装最新版测试APK，未提交或推送代码。
