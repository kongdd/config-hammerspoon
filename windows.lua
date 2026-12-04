local keymapping = require("src.keymapping")
local windowsApp = require("src.app_ids").windows

local M = {}

function M.bindLayout()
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
end

function M.bindFullscreen()
    -- F11：指定应用切换原生全屏，其余应用切换最大化。
    local fullscreenApps = { windowsApp, "com.google.Chrome", "com.carriez.rustdesk" }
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
    end, { bundleID_excluded = fullscreenApps })
    for _, bundleID in ipairs(fullscreenApps) do
        keymapping("f11", function()
            local window = hs.window.focusedWindow()
            if window then window:setFullScreen(not window:isFullScreen()) end
        end, bundleID)
    end
end

return M
