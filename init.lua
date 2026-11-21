-- require("hs.ipc") -- 临时诊断接口。
powerpoint = require("powerpoint")
minimize = require("minimize")
require("chrome")


local keymapping = require("keymapping")

-- Command + L：发送 Control + L 清屏，不拦截额外修饰键组合。
keymapping("cmd+l", "ctrl+l")

-- Command + H：VS Code / Zed 中替换，其他应用不触发隐藏。
local editors = { "com.microsoft.VSCode", "dev.zed.Zed" }
for _, id in ipairs(editors) do
    keymapping("cmd+h", "cmd+alt+f", id)
end
keymapping("cmd+h", function() end, { bundleID_excluded = editors })

-- !系统设置
-- Option + E：Finder Open Home
hs.hotkey.bind({ "alt" }, "e", function() hs.execute("/usr/bin/open ~") end)

-- Option: open apps，exclude `Windows App`
keymapping("alt", hs.application.launchOrFocus, {
    args = { "/System/Applications/Apps.app" },
    bundleID_excluded = { "com.microsoft.rdc.macos" },
})

-- Option + Left/Right：窗口占据屏幕左半或右半。
for _, direction in ipairs({ "left", "right" }) do
    hs.hotkey.bind({ "alt" }, direction, function()
        local window = hs.window.focusedWindow()
        if not window then return end
        local frame = window:screen():frame()
        frame.w = frame.w / 2
        if direction == "right" then frame.x = frame.x + frame.w end
        window:setFrame(frame)
    end)
end

-- Shift + Option + Left/Right：将窗口移到相邻屏幕并最大化。
for key, method in pairs({ left = "toWest", right = "toEast" }) do
    hs.hotkey.bind({ "shift", "alt" }, key, function()
        local window = hs.window.focusedWindow()
        if not window then return end
        local screen = window:screen()
        local target = screen[method](screen)
        if target then
            window:moveToScreen(target)
            window:setFrame(target:frame())
        end
    end)
end

-- Option + Enter：最大化窗口，保留菜单栏和 Dock。
hs.hotkey.bind({ "alt" }, "return", function()
    local window = hs.window.focusedWindow()
    if window then window:setFrame(window:screen():frame()) end
end)

-- Finder：Del 移到废纸篓，F2 重命名。
keymapping("del", "cmd+backspace", "com.apple.finder")
keymapping("f2", "return", "com.apple.finder")

-- DirDeck：Del 移到废纸篓。
keymapping("del", "cmd+backspace", "com.dirdeck.DirDeck.AppStore")

-- Excel：Ctrl + Enter 补上 Option。
keymapping("ctrl+return", "ctrl+alt+return", "com.microsoft.Excel")

-- Word：Command + 方向键翻页或跳转文档首尾。
for direction, key in pairs({ left = "pageup", right = "pagedown", up = "home", down = "end" }) do
    keymapping("cmd+" .. direction, "cmd+" .. key, "com.microsoft.Word")
end

-- F11：按窗口保存原位置和大小；Windows App 保留原生全屏切换。
local originalFrames = {}
local windowFilter = hs.window.filter
windowFilter.default:subscribe(windowFilter.windowDestroyed, function(window)
    local id = window:id()
    if id then originalFrames[id] = nil end
end)

keymapping("f11", function()
    local window = hs.window.focusedWindow()
    local id = window and window:id()
    if not id then return end

    local original = originalFrames[id]
    if original then
        window:setFrame(original)
        originalFrames[id] = nil
    else
        originalFrames[id] = window:frame()
        window:setFrame(window:screen():frame())
    end
end, { bundleID_excluded = { "com.microsoft.rdc.macos" } })
keymapping("f11", function()
    local window = hs.window.focusedWindow()
    if window then window:setFullScreen(not window:isFullScreen()) end
end, "com.microsoft.rdc.macos")
