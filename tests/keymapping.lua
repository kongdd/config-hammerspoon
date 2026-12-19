-- luajit tests/keymapping.lua；不操作真实应用。
local setup = require("tests.helpers.keymapping")

local function stroke(test, code, flags, expected)
    assert(test.send("keyDown", code, flags) == expected)
    assert(test.send("keyUp", code, flags) == expected)
end

-- Shift 只按一次；合成裸方向键后，后续点按、连发和换向可能不再携带 Shift。
for _, shift in ipairs({ 56, 60 }) do
    local test = setup()
    for key, code in pairs({ left = 123, right = 124 }) do
        hs.keycodes.map[key] = code
        test.bind("shift+" .. key, key, { repeatable = true, count = 10 })
    end
    test.send("flagsChanged", shift, { shift = true })
    local flags = { shift = true, fn = true }
    for _, code in ipairs({ 123, 123, 124 }) do
        for _, kind in ipairs({ "keyDown", "keyDown", "keyUp" }) do
            local before = #test.posted
            assert(test.send(kind, code, flags))
            assert(#test.posted - before == (kind == "keyDown" and 20 or 0))
            for i = before + 1, #test.posted do
                local input = test.posted[i]
                assert(input:getKeyCode() == code and not input:getFlags().shift)
            end
            test.flush()
            flags = { fn = true }
        end
    end
    test.send("flagsChanged", shift)
    stroke(test, 124, flags, false)
end

-- 通用解析、别名、全局范围及输入校验，不依赖 Finder 配置。
do
    local test = setup()
    test.front = nil
    test.bind(" Ctrl + Shift + E ", "cmd+backspace")
    stroke(test, 14, { ctrl = true, shift = true }, true)
    stroke(test, 14, { ctrl = true }, false)
    stroke(test, 14, { ctrl = true, shift = true, alt = true }, false)
    stroke(test, 14, {}, false)
    test.front = "com.carriez.rustdesk"
    stroke(test, 14, { ctrl = true, shift = true }, false)
    test.bind("backspace", "cmd+delete")
    stroke(test, 51, {}, false)
    test.front = "com.apple.finder"
    stroke(test, 51, {}, true)
    test.flush()
    assert(#test.posted == 6 and #test.errors == 0)
    assert(not pcall(test.bind, "invalid+e", "cmd+delete"))
    assert(not pcall(test.bind, "unknown", "cmd+delete"))
    assert(not pcall(test.bind, "e", "cmd+unknown"))
end

-- F1/F4 绕过全局热键；连发和松键只能发给按下时的会话。
do
    local test, rustdesk, chrome = setup(), "com.carriez.rustdesk", "com.google.Chrome"
    test.windowID, test.title = 1, "Mac · TailRemote"
    test.window = { id = function() return test.windowID end, title = function() return test.title end }
    test.bind("f1", "alt+a")

    -- 模拟输入源切换，不读本机配置。文件未变时只读一次。
    local open, reads = io.open, 0
    io.open = function(path)
        assert(path:match("/RustDesk_local%.toml$"))
        reads = reads + 1
        local text = "[options]\ninput-source = 'Input source " .. test.modified .. "'"
        return { read = function() return text end, close = function() end }
    end
    test.front = rustdesk
    for _, stamp in ipairs({ false, 1, 2 }) do
        test.modified = stamp
        for _, code in ipairs({ 122, 118 }) do stroke(test, code, {}, stamp == 2) end
    end
    assert(reads == 2 and #test.posted == 4)
    test.posted = {}

    -- 换窗口、换标签后即使切回，也不恢复这次按键的转发。
    local function switch(code, field, value)
        local previous = test[field]
        assert(test.send("keyDown", code))
        test[field] = value
        assert(test.send("keyDown", code))
        test[field] = previous
        assert(test.send("keyUp", code))
        assert(#test.posted == 1)
        test.posted = {}
    end

    for _, id in ipairs({ rustdesk, chrome }) do
        test.front = id
        for _, code in ipairs({ 122, 118 }) do
            stroke(test, code, { alt = true }, false)
            for _, kind in ipairs({ "keyDown", "keyDown", "keyUp" }) do
                if kind == "keyUp" then test.front = "com.apple.finder" end
                assert(test.send(kind, code, { fn = true }))
                local event = table.remove(test.posted)
                assert(event.target:bundleID() == id and event:getKeyCode() == code)
                assert(event:getType() == hs.eventtap.event.types[kind] and event:getFlags().fn)
                test.flush()
            end
            test.front = id
        end
        switch(118, "windowID", 2)
    end
    io.open = open
    assert(reads == 2)

    -- 同一 Chrome 窗口：普通标签、同名远程标签和下一次独立按键。
    local function page() return { attributeValue = function() return "AXWebArea" end } end
    test.page = page()
    switch(122, "title", "普通标签")
    switch(118, "page", page())
    stroke(test, 118, {}, true)
    assert(#test.posted == 2)
    test.posted, test.window = {}, nil
    stroke(test, 118, {}, false)
    stroke(test, 122, {}, true)
    assert(#test.posted == 3 and not test.posted[1].target and test.posted[1]:getFlags().alt)
end

-- RustDesk 放行其余单键、组合键及连发，F11 仍在本地执行。
do
    local test, calls = setup(), 0
    local remote = "com.carriez.rustdesk"
    local function unexpected() error("不应执行本地映射") end
    for key, code in pairs({ f7 = 98, f11 = 103, h = 4 }) do
        hs.keycodes.map[key] = code
    end
    test.bind("f7", unexpected)
    test.bind("alt+h", unexpected)
    test.bind("f11", function() calls = calls + 1 end, remote)
    test.front = remote
    stroke(test, 4, { alt = true }, false)
    assert(not test.send("keyDown", 98))
    test.front = "com.apple.finder"
    assert(not test.send("keyDown", 98) and not test.send("keyUp", 98))
    test.front = remote
    stroke(test, 103, {}, true)
    assert(calls == 1 and #test.errors == 0)
end

-- Chrome 的 TailRemote 会话仅保留 F11；切回普通标签后恢复本地映射。
do
    local test, calls = setup(), 0
    local title = "Mac · Display 1 · TailRemote - Google Chrome"
    test.front = "com.google.Chrome"
    test.window = { title = function() return title end }
    hs.keycodes.map.right, hs.keycodes.map.f11 = 124, 103
    local function count() calls = calls + 1 end
    test.bind("alt", count)
    test.bind("alt+right", count)
    test.bind("ctrl+e", count, test.front)
    test.bind("shift+right", count, { repeatable = true })
    test.bind("f5", count, test.front)
    test.bind("f11", count, test.front)

    for _, session in ipairs({ title, "Mac · TailRemote" }) do
        title = session
        assert(not test.send("flagsChanged", 58, { alt = true }))
        assert(not test.send("flagsChanged", 58))
        stroke(test, 124, { alt = true }, false)
        stroke(test, 14, { ctrl = true }, false)
        stroke(test, 124, { shift = true }, false)
        stroke(test, 96, {}, false)
    end
    assert(calls == 0)
    stroke(test, 103, {}, true)
    title = "Issue #3 · TailRemote Docs - Google Chrome"
    stroke(test, 124, { alt = true }, true)
    stroke(test, 96, {}, true)
    assert(calls == 3 and #test.errors == 0)
end

-- 排除列表、无前台应用、成对吞键、重复及孤立松键。
do
    local test, calls = setup(), 0
    test.bind("e", function() calls = calls + 1 end, {
        bundleID_excluded = { "com.microsoft.rdc.macos", "com.apple.Safari" },
    })
    for _, id in ipairs({ "com.microsoft.rdc.macos", "com.apple.Safari" }) do
        test.front = id
        stroke(test, 14, {}, false)
    end
    test.front = "com.apple.finder"
    stroke(test, 14, {}, true)
    stroke(test, 14, { ctrl = true }, false)
    test.front = nil
    stroke(test, 14, {}, true)
    assert(calls == 2)

    assert(test.send("keyDown", 14))
    assert(test.send("keyDown", 14))
    assert(not test.send("keyUp", 51)) -- 其他键松开不得清除捕获状态。
    assert(calls == 2, "按下及自动重复均不得执行动作")
    assert(test.send("keyUp", 14))
    assert(not test.send("keyUp", 14)) -- 孤立松键不触发。
    assert(calls == 3)

    -- 修饰键、应用均改变时，仍吞掉已捕获的松键，但不在排除应用中执行。
    assert(test.send("keyDown", 14))
    test.front = "com.apple.Safari"
    assert(test.send("keyUp", 14, { ctrl = true }))
    assert(calls == 3)
    assert(not test.send("keyDown", 14))
    test.front = nil
    assert(not test.send("keyUp", 14)) -- 未捕获按下，不能因应用改变而接管松键。
    assert(test.send("keyDown", 14))
    assert(test.send("keyUp", 14, { ctrl = true }))
    assert(calls == 4 and #test.errors == 0)
end

-- 回调参数延迟传入；生产模块必须自行持有监听器，模拟器不能代为持有。
do
    local test, calls = setup(), 0
    test.bind("e", function(command, enabled)
        assert(command == "/usr/bin/open ~" and enabled == false)
        calls = calls + 1
    end, { args = { "/usr/bin/open ~", false } })
    assert(calls == 0, "注册时不得执行动作")
    assert(test.send("keyDown", 14))
    assert(calls == 0, "按下时不得执行动作")
    assert(test.send("keyUp", 14))
    assert(calls == 1 and #test.errors == 0)
    local weak = setmetatable({ test.bind("e", function() end) }, { __mode = "v" })
    collectgarbage("collect")
    assert(weak[1], "keymapping 须在内部持有监听器")
end

-- 不同按键及应用共用一个监听器；同键后注册优先，应用切换时不误触发。
do
    local test, calls = setup(), {}
    local tap = test.bind("alt", function() end)
    assert(tap == test.bind("e", function() calls[#calls + 1] = "global" end))
    assert(tap == test.bind("e", function() calls[#calls + 1] = "app" end, "com.apple.finder"))
    stroke(test, 14, {}, true)
    assert(test.send("keyDown", 14))
    test.front = "com.apple.Safari"
    assert(test.send("keyUp", 14))
    stroke(test, 14, {}, true)
    assert(table.concat(calls, ",") == "app,global")
end

-- 自身映射与循环映射：只发送一对目标事件，不触发其他映射。
for _, cycle in ipairs({ false, true }) do
    local test = setup()
    test.bind("a", cycle and "b" or "a")
    if cycle then test.bind("b", "a") end
    assert(test.send("keyDown", 0))
    assert(test.send("keyUp", 0))
    test.flush()
    assert(#test.posted == 2)
end

-- 无论先松主键还是修饰键，组合键都只触发一次。
for _, modifierFirst in ipairs({ true, false }) do
    local test, calls = setup(), 0
    test.bind("alt+e", function() calls = calls + 1 end)
    assert(test.send("keyDown", 14, { alt = true }))
    if modifierFirst then test.send("flagsChanged", 58) end
    assert(test.send("keyUp", 14, modifierFirst and {} or { alt = true }))
    if not modifierFirst then test.send("flagsChanged", 58) end
    assert(calls == 1)
end

-- 普通映射吞掉组合键时，单按监听仍须取消，不受注册顺序影响。
for _, modifierFirst in ipairs({ true, false }) do
    local test, apps, shortcuts = setup(), 0, 0
    local function bindModifier() test.bind("alt", function() apps = apps + 1 end) end
    local function bindShortcut() test.bind("alt+e", function() shortcuts = shortcuts + 1 end) end
    if modifierFirst then bindModifier() else bindShortcut() end
    if modifierFirst then bindShortcut() else bindModifier() end
    test.send("flagsChanged", 58, { alt = true })
    assert(test.send("keyDown", 14, { alt = true }))
    assert(test.send("keyUp", 14, { alt = true }))
    test.send("flagsChanged", 58)
    assert(apps == 0 and shortcuts == 1)

    -- 远程修饰键的 keyDown 与 flagsChanged 重复通知，不得误取消。
    test.send("keyDown", 58)
    test.send("flagsChanged", 58, { alt = true })
    test.send("keyUp", 58)
    test.send("flagsChanged", 58)
    assert(apps == 1)
end

-- 首次按下未匹配时，自动重复不得因修饰键变化而接管按键。
do
    local test, calls = setup(), 0
    test.bind("e", function() calls = calls + 1 end)
    assert(not test.send("keyDown", 14, { ctrl = true }))
    assert(not test.send("keyDown", 14))
    assert(not test.send("keyUp", 14))
    assert(calls == 0)
end
-- 单按取消后，重复按下通知不得重新激活；真正松开后才能开始下一次单按。
for _, kind in ipairs({ "flagsChanged", "keyDown" }) do
    for _, reason in ipairs({ "key", "modifier", "mouse", "application" }) do
        local test, calls = setup(), 0
        local release = kind == "keyDown" and "keyUp" or "flagsChanged"
        test.bind("alt", function() calls = calls + 1 end, {
            bundleID_excluded = { "com.apple.Safari" },
        })
        test.send(kind, 58, { alt = true })
        if reason == "key" then
            test.send("keyDown", 14, { alt = true })
            test.send("keyUp", 14, { alt = true })
        elseif reason == "modifier" then
            test.send("flagsChanged", 55, { alt = true, ctrl = true })
            test.send("flagsChanged", 55, { alt = true })
        elseif reason == "mouse" then
            test.send("leftMouseDown", 0, { alt = true })
        else
            test.front = "com.apple.Safari"
            test.send(kind, 58, { alt = true })
            test.front = "com.apple.finder"
        end
        test.send(kind, 58, { alt = true })
        test.send(release, 58)
        assert(calls == 0, kind .. "/" .. reason .. "：取消后不得重新激活")
        test.send(kind, 58, { alt = true })
        test.send(release, 58)
        assert(calls == 1, "松开后必须恢复正常单按")
    end
end
-- 混合输入不依赖按下、松开通知的先后顺序；四种修饰键均须去重。
local modifiers = {
    { "cmd", 55, 54, "Command" }, { "shift", 56, 60, "Shift" },
    { "alt", 58, 61, "Alternate" }, { "ctrl", 59, 62, "Control" },
}
local masks = require("tests.helpers.keyflags")
for _, modifier in ipairs(modifiers) do
    local name, left, right, suffix = unpack(modifier)
    local leftMask, rightMask = masks["deviceLeft" .. suffix], masks["deviceRight" .. suffix]
    for _, flagsFirst in ipairs({ true, false }) do
        for _, flagsUpFirst in ipairs({ true, false }) do
            local test, calls = setup(), 0
            test.bind(name, function() calls = calls + 1 end)
            local function send(first, a, b, flags, raw)
                test.send(first and a or b, left, flags, raw)
                test.send(first and b or a, left, flags, raw)
            end
            send(flagsFirst, "flagsChanged", "keyDown", { [name] = true }, leftMask)
            send(flagsUpFirst, "flagsChanged", "keyUp", {}, 0)
            assert(calls == 1, "混合通知只能触发一次：" .. name)
        end
    end

    -- 左右交叠后不能遗留锁定；按住右键时的左键也不算单按。
    for _, remote in ipairs({ false, true }) do
        local test, calls = setup(), 0
        test.bind(name, function() calls = calls + 1 end)
        local flags = { [name] = true }
        if remote then
            test.send("flagsChanged", right, flags, rightMask)
            test.send("keyDown", left, flags, leftMask + rightMask)
            test.send("keyUp", left, flags, rightMask)
        else
            test.send("flagsChanged", left, flags, leftMask)
            test.send("flagsChanged", right, flags, leftMask + rightMask)
            test.send("flagsChanged", left, flags, rightMask)
        end
        test.send("flagsChanged", right, {}, 0)
        assert(calls == 0, "左右同时使用不能触发单按：" .. name)
        test.send("flagsChanged", left, flags, leftMask)
        test.send("flagsChanged", left, {}, 0)
        assert(calls == 1, "左右交叠后必须恢复单按：" .. name)
    end
end

-- 回调异常必须上报，但不能逸出监听器、吞掉修饰键松开或污染下一次触发。
for _, source in ipairs({ "alt", "e" }) do
    local test, calls = setup(), 0
    test.bind(source, function()
        calls = calls + 1
        if calls == 1 then error("模拟动作失败") end
    end)
    local single = source == "alt"
    for _ = 1, 2 do
        assert(test.send(single and "flagsChanged" or "keyDown", single and 58 or 14,
            single and { alt = true } or {}, single and masks.deviceLeftAlternate or 0) == not single)
        assert(test.send(single and "flagsChanged" or "keyUp", single and 58 or 14) == not single)
    end
    assert(calls == 2 and #test.errors == 1)
    assert(test.errors[1]:find("模拟动作失败", 1, true), "必须保留错误信息及堆栈")
end

-- 会话中断时丢失 E 松键：恢复后 Option 可单按，但旧映射不能补触发。
do
    local test, calls = setup(), 0
    test.bind("alt", function() calls = calls + 1 end)
    test.bind("e", function() error("不应触发旧映射") end)
    local w = hs.caffeinate.watcher
    for _, event in ipairs({ w.screensDidLock, w.screensDidUnlock, w.systemWillSleep,
        w.systemDidWake, w.sessionDidResignActive, w.sessionDidBecomeActive }) do
        assert(test.send("keyDown", 14))
        test.sessionEvent(event)
        local before = calls
        test.send("flagsChanged", 58, { alt = true })
        test.send("flagsChanged", 58)
        assert(calls == before + 1)
        assert(not test.send("keyUp", 14))
        test.send("flagsChanged", 58, { alt = true })
        test.sessionEvent(event)
        test.send("flagsChanged", 58)
        assert(calls == before + 1 and #test.errors == 0)
    end
end

print("keymapping: 边界回归测试通过")
