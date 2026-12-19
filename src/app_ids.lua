local M = {
    chrome = "com.google.Chrome",
    windows = "com.microsoft.rdc.macos",
    rustdesk = "com.carriez.rustdesk",
    editors = { "com.microsoft.VSCode", "dev.zed.Zed" },
}

-- 默认检查前台应用；松键时可指定按下时的应用。
function M.inRemote(app)
    app = app or hs.application.frontmostApplication()
    local id = app and app:bundleID()
    if id ~= M.chrome then return id == M.rustdesk, id end

    -- 会话标题为「主机名 [· 显示器] · TailRemote」，Chrome 可能追加应用名。
    local window = app:focusedWindow()
    local title = window and window:title() or ""
    title = title:gsub(" %- Google Chrome$", "")
    return title:find(" · TailRemote$") ~= nil, id, window
end

return M
