-- init.lua 的注册和快捷键行为；不操作真实应用。
local setupKeymapping = require("tests.helpers.keymapping")
local config = require("tests.helpers.config")
local mappings, scopedKey = config.mappings, config.scopedKey
assert(config.calls == 0 and config.launches == 0)
local pdfcraft = "ai.storyteller.pdfcraft"
assert(not mappings["cmd+l"])
assert(mappings[scopedKey("ctrl+l", pdfcraft)].action == "cmd+l")
assert(mappings["alt+d"].action == hs.spaces.toggleShowDesktop)
for _, key in ipairs({ "left", "right" }) do
    local move = mappings["cmd+shift+" .. key]
    assert(move.action == key and move.options.count == 10 and move.options.repeatable)
    assert(not mappings["shift+" .. key])
end
for _, key in ipairs({ "alt+left", "alt+right", "shift+alt+left", "shift+alt+right", "alt+return" }) do
    assert(mappings[key] and not config.hotkeys[key])
end
local apps = mappings.alt
assert(apps.action == hs.application.launchOrFocus)
assert(apps.options.args[1] == "/System/Applications/Apps.app")
assert(apps.options.bundleID_excluded[1] == "com.microsoft.rdc.macos")
assert(mappings[scopedKey("f5", "com.google.Chrome")].action == "cmd+r")
assert(mappings[scopedKey("cmd+j", "com.google.Chrome")].action == "cmd+shift+j")
assert(not mappings[scopedKey("ctrl+v", "com.google.Chrome")])
assert(type(mappings[scopedKey("alt+g", "com.google.Chrome")].action) == "function")
assert(not mappings[scopedKey("ctrl+alt+g", "com.google.Chrome")])
assert(not mappings[scopedKey("ctrl+g", "com.google.Chrome")])
assert(mappings[scopedKey("del", "com.dirdeck.DirDeck.AppStore")].action == "cmd+backspace")
assert(mappings[scopedKey("del", "com.dirdeck.DirDeck")].action == "cmd+backspace")
for _, enter in ipairs({ "return", "padenter" }) do
    assert(mappings[scopedKey("ctrl+" .. enter, "com.microsoft.Excel")].action == "ctrl+alt+" .. enter)
end
assert(mappings.f1.action == "alt+a")
assert(mappings.f1.options.bundleID_excluded[1] == "com.microsoft.rdc.macos")
assert(mappings.f7.action == "alt+s")
assert(mappings.f7.options.bundleID_excluded[1] == "com.microsoft.rdc.macos")
assert(type(mappings[scopedKey("ctrl+s", "com.microsoft.Word")].action) == "function")
assert(type(mappings[scopedKey("ctrl+d", "com.microsoft.Word")].action) == "function")
for direction, target in pairs({ left = "pageup", right = "pagedown", up = "home", down = "end" }) do
    for _, modifier in ipairs({ "cmd", "ctrl" }) do
        assert(mappings[scopedKey(modifier .. "+" .. direction, "com.microsoft.Word")].action == "cmd+" .. target)
    end
end

local function checkWindowToggle()
    -- 原生全屏应用不走窗口最大化逻辑。
    local fullscreenApps = { "com.microsoft.rdc.macos", "com.google.Chrome", "com.carriez.rustdesk" }
    for _, id in ipairs(fullscreenApps) do
        local app = { bundleID = function() return id end }
        local before = config.tap.restarts
        config.onApp(nil, hs.application.watcher.activated, app)
        config.onCreate({ application = function() return app end })
        local expected = id == "com.carriez.rustdesk" and 2 or 0
        assert(config.tap.running and config.tap.restarts == before + expected)
    end
    local toggle = mappings.f11
    assert(#toggle.options.bundleID_excluded == #fullscreenApps)
    for i, bundleID in ipairs(fullscreenApps) do
        assert(toggle.options.bundleID_excluded[i] == bundleID)
    end
    local available = { x = 0, y = 24, w = 1440, h = 820 }
    local first = { x = 80, y = 100, w = 640, h = 480 }
    local second = { x = 600, y = 180, w = 750, h = 500 }
    local function mockWindow(id, frame)
        return {
            id = function() return id end,
            frame = function() return frame end,
            screen = function() return { frame = function() return available end } end,
            setFrame = function(_, value) frame = value end,
        }
    end
    local a, b = mockWindow(1, first), mockWindow(2, second)
    for _, window in ipairs({ a, b }) do
        config.focused = window
        toggle.action()
        assert(window:frame() == available)
    end
    config.focused = a
    toggle.action()
    assert(a:frame() == first and b:frame() == available)
    config.focused = b
    toggle.action()
    assert(b:frame() == second)

    toggle.action()
    config.onDestroy(b)
    config.focused = mockWindow(2, second)
    toggle.action()
    assert(config.focused:frame() == available)

    local fullscreen, toggles = true, 0
    config.focused = {
        isFullScreen = function() return fullscreen end,
        setFullScreen = function(_, value)
            assert(value == not fullscreen)
            fullscreen, toggles = value, toggles + 1
        end,
    }
    for _, bundleID in ipairs(fullscreenApps) do
        local scoped = mappings[scopedKey("f11", bundleID)]
        local before = toggles
        scoped.action()
        assert(not fullscreen and toggles == before + 1)
        scoped.action()
        assert(fullscreen and toggles == before + 2)
        config.focused = nil
        toggle.action()
        scoped.action()
        assert(toggles == before + 2)
        config.focused = {
            isFullScreen = function() return fullscreen end,
            setFullScreen = function(_, value) fullscreen, toggles = value, toggles + 1 end,
        }
    end
end

local function checkTerminalShortcut()
    local test = setupKeymapping()
    local types = hs.eventtap.event.types
    hs.keycodes.map["`"] = 50
    for key, mapping in pairs(mappings) do
        local shortcut = key:match("^[^@]+")
        if shortcut == "cmd+`" or shortcut == "ctrl+`" then
            test.bind(shortcut, mapping.action, mapping.options)
        end
    end

    -- 本地物理 Ctrl 经 hidutil 互换，远程注入的 Cmd 可能没有左右标志。
    local cmd, ctrl = { cmd = true }, { ctrl = true }
    for _, id in ipairs({ "com.microsoft.VSCode", "dev.zed.Zed" }) do
        test.front = id
        for _, raw in ipairs({ 0x100008, 0x100000 }) do
            assert(test.send("keyDown", 50, cmd, raw), id)
            assert(test.send("keyUp", 50, cmd, raw), id)
            test.flush()
            local events = test.posted
            assert(#events == 3, "只发送一次 Ctrl+`，随后释放合成的 Ctrl")
            for i, kind in ipairs({ types.keyDown, types.keyUp }) do
                assert(events[i]:getType() == kind and events[i]:getKeyCode() == 50)
                assert(events[i]:getFlags():containExactly({ "ctrl" }))
            end
            assert(events[3]:getType() == types.keyUp and events[3]:getKeyCode() == 59)
            assert(events[3]:getFlags():containExactly({ "cmd" }))
            test.posted = {}
        end
        assert(not test.send("keyDown", 50, ctrl) and not test.send("keyUp", 50, ctrl))
    end

    -- 主控端不得提前改写；普通应用也不受影响。
    test.window = { title = function() return "Mac · TailRemote" end }
    for _, id in ipairs({ "com.google.Chrome", "com.carriez.rustdesk", "com.apple.finder" }) do
        test.front = id
        assert(not test.send("keyDown", 50, cmd) and not test.send("keyUp", 50, cmd), id)
    end
    assert(#test.posted == 0 and #test.errors == 0)
end

local function checkAppsShortcut()
    local test = setupKeymapping()
    test.bind("alt", apps.action, apps.options)
    assert(config.launches == 0, "注册时不得执行动作")

    local function send(kind, code, flags)
        assert(not test.send(kind, code or 58, flags), "所有事件必须放行")
    end
    local function press(flags) send("flagsChanged", 58, flags or { alt = true }) end
    local function release(flags) send("flagsChanged", 58, flags) end

    press()
    release()
    assert(config.launches == 1)

    -- Windows App 排除；切换至 Windows App 时也不得触发。
    test.front = "com.microsoft.rdc.macos"
    press()
    release()
    assert(config.launches == 1)
    test.front = "com.apple.finder"
    press()
    test.front = "com.microsoft.rdc.macos"
    release()
    assert(config.launches == 1)
    test.front = "com.apple.finder"

    -- 在 RustDesk 单按，或按住 Option 切换窗口，均不启动本地 Apps。
    press()
    test.front = "com.carriez.rustdesk"
    release()
    press()
    release()
    press()
    test.front = "com.apple.finder"
    release()
    assert(config.launches == 1)

    -- Option+C 等组合键，以及其他修饰键先后按下，均不触发。
    press()
    send("keyDown", 8, { alt = true })
    send("keyUp", 8, { alt = true })
    release()
    assert(config.launches == 1)
    for _, modifier in ipairs({ "cmd", "ctrl", "shift", "fn" }) do
        local flags = { alt = true, [modifier] = true }
        press(flags)
        release()
        press()
        send("flagsChanged", 55, flags)
        send("flagsChanged", 55, { alt = true })
        release()
        assert(config.launches == 1)
    end

    -- 鼠标点击或滚动取消单按。
    for _, kind in ipairs({ "leftMouseDown", "rightMouseDown", "otherMouseDown", "scrollWheel" }) do
        press()
        send(kind, 0, { alt = true })
        release()
        assert(config.launches == 1)
    end

    -- 长按、孤立松键、右 Option 均不触发。
    press()
    test.advance(1.1)
    release()
    release()
    send("flagsChanged", 61, { alt = true })
    send("flagsChanged", 61)
    assert(config.launches == 1)

    -- Caps Lock 不影响单按。
    press({ alt = true, capslock = true })
    release({ capslock = true })
    assert(config.launches == 2)

    -- 兼容远程注入的 keyDown/keyUp，不依赖 keyDown 中的 Option 标志。
    send("keyDown", 58)
    send("keyUp", 58)
    assert(config.launches == 3)

    -- 重复事件不会多次启动；远程组合键仍不触发。
    send("keyDown", 58, { alt = true })
    press()
    release()
    send("keyUp", 58)
    assert(config.launches == 4)
    send("keyDown", 58, { alt = true })
    send("keyDown", 8, { alt = true })
    send("keyUp", 8, { alt = true })
    send("keyUp", 58)
    assert(config.launches == 4)

    -- 无前台应用时仍可使用。
    test.front = nil
    press()
    release()
    assert(config.launches == 5)
    -- 其他键先按住，再按 Option；无论谁先松开，都不是单按。
    send("keyDown", 14)
    press()
    release()
    send("keyUp", 14)
    send("keyDown", 14)
    press()
    send("keyUp", 14)
    release()
    assert(config.launches == 5)
    press()
    release()
    assert(config.launches == 6)
    assert(#test.errors == 0)
end

checkWindowToggle()
checkTerminalShortcut()
checkAppsShortcut()
print("config: 快捷键注册与行为测试通过")
