-- ⌘M：最小化当前窗口；再次按下时恢复上次最小化的窗口。
local minimizedWindow

return hs.hotkey.bind({ "cmd" }, "m", function()
    local window = minimizedWindow
    minimizedWindow = nil
    if window and window:isMinimized() then
        window:unminimize()
        window:focus()
        return
    end

    window = hs.window.focusedWindow()
    if not window then return end
    -- 保留窗口对象，恢复时不扫描所有应用。
    minimizedWindow = window
    window:minimize()
end)
