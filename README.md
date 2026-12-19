<h1>hammerspoon个人配置</h1>

## 配置结构

- `init.lua` 加载模块并注册简单快捷键；窗口和 Word 快捷键分别在 `windows.lua`、`word.lua`。
- `src/` 存放共用模块：快捷键映射、修饰键标志判断及 Bundle ID。

## Apps

- 单按左 Option 打开 Apps（1 秒内松开）；组合键不变，排除 Windows App。
- 使用 Hammerspoon 监听系统事件，支持 RustDesk 远程输入；Karabiner 不再处理此功能。
- `rustdesk.lua`：RustDesk 在会话层松键后，若 HID 仍保留鼠标事件带入的同侧 ⌘、Ctrl、Option 或 Shift，且本地未按住该组键，则补发松键。旧版无侧别的左 Ctrl / ⌘ 残留仍单独检查。
- [RustDesk 源码补丁](patches/rustdesk-macos-modifiers.patch)：在被控 Mac 的 RustDesk 中将键盘与鼠标事件统一投递到 HID 层。需在 RustDesk 源码目录应用并重新构建，重载 Hammerspoon 不会修改 RustDesk。

## 键盘映射（所有键盘）

- 右 Command / Option → Home / End。Windows App 中左 Command / Option 互换（Alt / Win），左 Ctrl 不变；其他应用（含 Chrome、TailRemote 和 RustDesk）互换左 Command / Ctrl。
- VS Code / Zed：Ctrl+Home/End 等同 Cmd+Home/End，保留 Shift 选区；按住左 Ctrl（映射后是 Cmd）再按右 Ctrl 也到文档末尾。
- Excel：Ctrl+Enter 补上 Option。Word：Cmd/Ctrl+方向键翻页或跳转文档首尾。

## 窗口

- Option + E 在 Explorer 中打开主目录 `~`。
- Finder 中单按 Del 移到废纸篓，按 F2 重命名。
- RustDesk 或 Chrome 中的 TailRemote 会话（网页标题以 ` · TailRemote` 结尾）只保留 F11 切换本地全屏。单按 F1、F4 直接发给 TailRemote 或使用输入源 2 的 RustDesk，避免触发本地 MSnip；输入源 1 由 RustDesk 原生捕获。定向投递期间切换窗口或标签页，不向新会话转发连发和松键。其余快捷键放行。切回普通标签页或本地应用后自动恢复。键盘硬件映射不变。
- 远程 Mac 也需加载同一套配置才能使用自定义快捷键。建议 RustDesk 使用 Map 模式；系统快捷键和 Fn 能否送达仍取决于 macOS 与 RustDesk。
- `src/keymapping.lua` 的 `options` 支持 `bundleID`、`bundleID_excluded` 列表和单按超时 `timeout`。
- Option+H：隐藏当前应用的所有窗口，再按一次恢复并激活该应用。保留编辑器的 Cmd+H 替换快捷键。
- Cmd+M / Home+M / Fn+Esc：最小化当前窗口；再按一次恢复并聚焦该窗口。单按 Home 或 Esc 保留原功能。
- 触控板：快速四指下滑只最小化当前窗口；用 ⌘M 恢复最近最小化的窗口。三指滑动仍暂停。若与系统「应用程序 Exposé」冲突，可在触控板设置中关闭该系统手势。
- TailRemote：点击远程桌面，用 F11 进入或退出 Chrome 原生全屏。长按 Esc 只发送一次短按，无需额外授权。请勿使用网页的全屏按钮，Chrome 会优先截获 Esc。
- Chrome 中按 F5：映射为 Cmd+R，刷新页面。
- Chrome 中按 Cmd+J：映射为 Cmd+Shift+J，打开下载内容。
- Chrome 中选中文本后按 Option+G：用 Google 搜索（会覆盖剪贴板）。
- F11：最大化窗口，保留菜单栏和 Dock，再按一次恢复原位置和大小；Chrome、Windows App 和 RustDesk 切换原生全屏（隐藏菜单栏和 Dock）。
- option + d：显示系统桌面，再按一次恢复之前的窗口。
- option + left/right：将当前窗口放置于屏幕左半/右半；远程会话中放行。
- option + enter：最大化当前窗口，保留菜单栏和 Dock。
- shift + option + left/right：将当前窗口移到左侧/右侧屏幕。

## PowerPoint

- ctrl + up/down/left/right: 选择多对象，上下左右对齐
- ctrl + e/m               : 垂直/水平 居中对齐
- option + c               : 选中image, crop

## 测试

每次推送和提交 PR 时，GitHub Actions 都会在 Ubuntu 上运行 `./tests/run.sh`。本地安装 LuaJIT 后可运行同一脚本。每个模块使用独立的 LuaJIT 进程，测试模拟 Hammerspoon 接口。
PowerPoint 实机测试需在 Hammerspoon 控制台运行 `dofile(hs.configdir .. "/tests/powerpoint-ui.lua")`。
