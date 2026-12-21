-- require("hs.ipc") -- 临时诊断接口。
require("keyboard_remap")
require("editor_navigation")
require("rustdesk")
powerpoint = require("powerpoint")
minimize = require("minimize")
require("chrome")

local keymapping = require("src.keymapping")
local appIDs = require("src.app_ids")
local windows = require("windows")

-- Command + Shift + ←/→：光标一次移动 10 个字符，不扩展选区。
for _, key in ipairs({ "left", "right" }) do
    keymapping("cmd+shift+" .. key, key, { repeatable = true, count = 10 })
end

-- 全局与编辑器
-- Command + L：发送 Control + L 清屏；Chrome 和 PdfCraft 保留原生快捷键。
local pdfcraft = "ai.storyteller.pdfcraft"
-- keymapping("cmd+l", "ctrl+l", { bundleID_excluded = { pdfcraft, appIDs.chrome } })
-- 左 Command 已与左 Control 互换；在 PdfCraft 中补偿这组按键。
keymapping("ctrl+l", "cmd+l", pdfcraft)

-- Command + H：VS Code / Zed 中替换，其他应用不触发隐藏。
for _, id in ipairs(appIDs.editors) do
    keymapping("cmd+h", "cmd+alt+f", id)
    -- 物理 Ctrl 经左键互换后是 Cmd；在应用处理窗口切换前转回终端快捷键。
    keymapping("cmd+`", "ctrl+`", id)
end
keymapping("cmd+h", function() end, { bundleID_excluded = appIDs.editors })

-- 系统与窗口布局
-- Option + E：在 Explorer 中打开主目录。
keymapping("alt+e", hs.execute, { args = { "/usr/bin/open -a Explorer ~" } })

-- Option + D：显示桌面，再按一次恢复窗口。
keymapping("alt+d", hs.spaces.toggleShowDesktop)

-- 单按 Option：打开 Apps，排除 Windows App。
keymapping("alt", hs.application.launchOrFocus, {
    args = { "/System/Applications/Apps.app" },
    bundleID_excluded = { appIDs.windows },
})
windows.bindLayout()

-- 文件管理
-- Finder：Del 移到废纸篓，F2 重命名。
keymapping("del", "cmd+backspace", "com.apple.finder")
keymapping("f2", "return", "com.apple.finder")

-- DirDeck：Del 移到废纸篓。
keymapping("del", "cmd+backspace", "com.dirdeck.DirDeck.AppStore")
keymapping("del", "cmd+backspace", "com.dirdeck.DirDeck")

-- Office
-- Excel：Ctrl + Enter 补上 Option，也支持数字键盘 Enter。
for _, enter in ipairs({ "return", "padenter" }) do
    keymapping("ctrl+" .. enter, "ctrl+alt+" .. enter, "com.microsoft.Excel")
end
require("word")

-- 功能键（Windows App 除外）
keymapping("f1", "alt+a", { bundleID_excluded = { appIDs.windows } })
keymapping("f7", "alt+s", { bundleID_excluded = { appIDs.windows } })
windows.bindFullscreen()
