-- F1/F4 直接投递给客户端，绕过 MSnip 的全局热键。
local apps = require("src.app_ids")
local config = os.getenv("HOME") .. "/Library/Preferences/com.carriez.RustDesk/RustDesk_local.toml"
local modified, flutter

-- 输入源 1 由 RustDesk 原生捕获；输入源 2 才需要定向投递。
local function usesFlutter()
    local stamp = hs.fs.attributes(config, "modification")
    if not stamp then modified = nil; return false end
    if stamp == modified then return flutter end
    local file = io.open(config)
    if not file then return false end
    local text = file:read("*a")
    file:close()
    local source = text and text:match("\n%s*input%-source%s*=%s*['\"]([^'\"]+)")
    flutter = source == "Input source 2"
    modified = stamp < os.time() and stamp -- 同一秒内可能多次改写。
    return flutter
end

-- 同名标签页按网页区分，网页内切换控件不影响投递。
local function webArea(app)
    local element = hs.axuielement.applicationElement(app):attributeValue("AXFocusedUIElement")
    for _ = 1, 16 do
        if not element then return end
        local role = element:attributeValue("AXRole")
        if role == "AXWebArea" then return element end
        if role == "AXWindow" then return end
        element = element:attributeValue("AXParent")
    end
end

local function session(app, first)
    local remote, id, window = apps.inRemote(app)
    if not remote then return end
    if id == apps.rustdesk then
        if first and not usesFlutter() then return end
        window = app:focusedWindow()
        return window and window:id()
    end
    return window:id(), webArea(app) or window:title()
end

-- 每次按下锁定一个会话，切换后取消本次投递，直到松键。
return function(flags)
    if flags.cmd or flags.ctrl or flags.alt or flags.shift then return end
    local app = hs.application.frontmostApplication()
    local window, page = session(app, true)
    if not window then return end

    return function(first, down)
        if first then return app end
        if not window or not app:isRunning() or (down and not app:isFrontmost()) then return end
        local current, tab = session(app)
        if current == window and tab == page then return app end
        window = nil
    end
end
