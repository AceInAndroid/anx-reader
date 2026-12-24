# 选词就近工具栏与结果互斥显示

用户追加要求：工具栏贴在选中文字上/下方，按剩余空间选择；点击工具栏操作后隐藏工具栏，再进入查词或其他操作。

## 实现
- 墨水屏不再走固定屏幕边缘的工具栏分支。有效选区下方优先、下方不足向上，间距10 logical px；无有效选区才保留旧边缘回退。
- 小阅读区不再强制最小240px工具栏宽度。
- LookupResultOverlay 增加 toolbarVisible，打开查词结果时不绘制工具栏、不占避让空间；返回/关闭结果后恢复工具栏。
- 其他主操作先设置隐藏工具栏，再交给原操作处理器；保持选区与操作目标。新选区可恢复菜单。

## 验证
- flutter test --no-pub --reporter expanded test/widgets/context_menu/：61项通过。
- 相关flutter analyze无问题；git diff --check通过。
- AOC 8R1 墨水屏保留数据覆盖安装新版release测试包。
- 真机：上方选词“当”后工具栏紧靠选词下方；点击查词后工具栏消失，仅显示结果框；返回后恢复就近工具栏。
- 真机：页面底部选词（叹号）后工具栏翻到选词上方，不固定屏幕顶部。
- 截图：/tmp/anx-toolbar-upper-near.png、/tmp/anx-toolbar-hidden-result.png、/tmp/anx-toolbar-returned.png、/tmp/anx-toolbar-bottom-flip.png。
- 查词之外的主操作已接线，但尚未逐项真机验证其完成/返回交互；超大字号、展开样式工具栏的实际高度边缘定位仍需进一步验证。
- 未提交/推送。
