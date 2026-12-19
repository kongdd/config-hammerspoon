local M = {
    windows = "com.microsoft.rdc.macos",
    rustdesk = "com.carriez.rustdesk",
    editors = { "com.microsoft.VSCode", "dev.zed.Zed" },
}

-- 同时返回前台应用 ID，供快捷键匹配使用。
function M.inRemote()
    local app = hs.application.frontmostApplication()
    local id = app and app:bundleID()
    if id ~= "com.google.Chrome" then return id == M.rustdesk, id end

    -- 会话标题为「主机名 [· 显示器] · TailRemote」，Chrome 可能追加应用名。
    local window = app:focusedWindow()
    local title = window and window:title() or ""
    title = title:gsub(" %- Google Chrome$", "")
    return title:find(" · TailRemote$") ~= nil, id
end

return M
