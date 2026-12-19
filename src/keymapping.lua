-- 快捷键写作 "ctrl+shift+a"；目标可为快捷键或函数，松键时触发。
local hasFlag = require("src.has_flag")
local inRemote = require("src.app_ids").inRemote
local remoteTarget = require("src.remote_keys")
local aliases = { del = "forwarddelete", backspace = "delete" }
local modifiers = { cmd = true, ctrl = true, alt = true, shift = true }
local byCode, singles = {}, {}
local tap, sessionWatcher -- 所有映射共用一个按键监听器。
local heldKeys, pressedAt = {}, {} -- 按住的键码、各映射等待松键的状态。
local forwarded = {} -- 远程会话变化后，吞掉本次按键余下的连发和松键。
local synthetic = 0x4B4D4150 -- 标记合成事件，防止循环映射。
local unpack = table.unpack or unpack
local eventAPI = hs.eventtap.event
local types, sourceProperty = eventAPI.types, eventAPI.properties.eventSourceUserData
local masks = eventAPI.rawFlagMasks
local modifierKeys = {
    [55] = { name = "cmd", mask = masks.deviceLeftCommand, other = 54 },
    [54] = { name = "cmd", mask = masks.deviceRightCommand, other = 55 },
    [56] = { name = "shift", mask = masks.deviceLeftShift, other = 60 },
    [60] = { name = "shift", mask = masks.deviceRightShift, other = 56 },
    [58] = { name = "alt", mask = masks.deviceLeftAlternate, other = 61 },
    [61] = { name = "alt", mask = masks.deviceRightAlternate, other = 58 },
    [59] = { name = "ctrl", mask = masks.deviceLeftControl, other = 62 },
    [62] = { name = "ctrl", mask = masks.deviceRightControl, other = 59 },
}
local events = {
    types.flagsChanged, types.keyDown, types.keyUp,
    types.leftMouseDown, types.rightMouseDown, types.otherMouseDown, types.scrollWheel,
}

-- 最后一项是主键；兼容大小写、空格和别名。
local function parse(shortcut)
    local parts = {}
    for part in shortcut:lower():gsub("%s+", ""):gmatch("[^+]+") do
        parts[#parts + 1] = part
    end
    local key = table.remove(parts)
    key = aliases[key] or key
    assert(key and hs.keycodes.map[key], "未知按键：" .. shortcut)
    for _, modifier in ipairs(parts) do
        assert(modifiers[modifier], "未知修饰键：" .. modifier)
    end
    return { key = key, code = hs.keycodes.map[key], modifiers = parts, single = modifiers[key] }
end

-- 将函数及参数、目标快捷键统一为可执行动作。
local function makeAction(to, args)
    if type(to) == "function" then
        return function() to(unpack(args or {})) end
    end
    assert(type(to) == "string", "目标必须是快捷键或函数")
    local target = parse(to)
    return function(flags)
        local restore = {}
        for modifier in pairs(modifiers) do
            if flags[modifier] then restore[#restore + 1] = modifier end
        end
        for _, down in ipairs({ true, false }) do
            eventAPI.newKeyEvent(target.modifiers, target.key, down)
                :setProperty(sourceProperty, synthetic):post()
        end
        -- 主键松开仍带目标修饰标志；显式释放合成修饰键，保留真实按住的键。
        for i = #target.modifiers, 1, -1 do
            local modifier = target.modifiers[i]
            if not flags[modifier] then
                eventAPI.newKeyEvent(restore, modifier, false)
                    :setProperty(sourceProperty, synthetic):post()
            end
        end
    end
end

local function inApp(options, key)
    local remote, id = inRemote()
    if remote and key ~= "f11" then return false end
    if options.bundleID and id ~= options.bundleID then return false end
    for _, excluded in ipairs(options.bundleID_excluded or {}) do
        if id == excluded then return false end
    end
    return true
end

-- 实体键按设备级标志区分左右；远程事件可能只有合并后的修饰键标志。
local function modifierState(event, modifier, kind)
    local flags = event:getFlags()
    local raw = event:rawFlags()
    local down = hasFlag(raw, modifier.mask)
    local other = hasFlag(raw, modifierKeys[modifier.other].mask)
    if down or other then return down, other end
    if kind == types.flagsChanged and not flags[modifier.name] then return false, false end
    return not not flags[modifier.name] -- 未提供左右标志时，不猜测另一侧的状态。
end

local function readInput(event)
    if event:getProperty(sourceProperty) == synthetic then return end
    local kind = event:getType()
    if kind ~= types.keyDown and kind ~= types.keyUp and kind ~= types.flagsChanged then
        return kind -- 鼠标事件只取消单按，没有键码。
    end
    local code, down = event:getKeyCode(), kind == types.keyDown
    local modifier = modifierKeys[code]
    if modifier then
        local physical, other = modifierState(event, modifier, kind)
        if kind == types.flagsChanged then down = physical end
        if other ~= nil then heldKeys[modifier.other] = other or nil end
    end
    local first = down and not heldKeys[code]
    heldKeys[code] = down or nil
    return kind, code, down, first
end

local function modifiersMatch(source, flags)
    flags.capslock = nil -- Caps Lock 不参与匹配；普通映射也忽略 Fn。
    if source.single then
        flags[source.key] = nil
        for held in pairs(heldKeys) do
            if held ~= source.code then return false end
        end
    else
        flags.fn = nil
    end
    return flags:containExactly(source.modifiers)
end

-- 动作异常须保留堆栈并上报，不能逸出原生监听器而吞掉松键事件。
local function perform(action, flags)
    local ok, err = xpcall(function() action(flags) end, debug.traceback)
    if not ok then hs.showError(err) end
end

-- 管理一次按下到松开的状态，普通键拦截，修饰键放行。
local function makeHandler(source, action, options)
    return function(event, code, down)
        local allowed = code == source.code and inApp(options, source.key)
        local flags = allowed and event:getFlags()
        -- 合成按键可能清除事件的修饰标志；连发时补回仍按住的实体修饰键。
        if allowed and options.repeatable then
            for held in pairs(heldKeys) do
                local modifier = modifierKeys[held]
                if modifier then flags[modifier.name] = true end
            end
        end
        local valid = allowed and modifiersMatch(source, flags)
        if source.single and not valid then
            pressedAt[source] = nil
            if heldKeys[source.code] then pressedAt[source] = false end
            return false
        end
        if down then
            if pressedAt[source] == nil then pressedAt[source] = valid and hs.timer.secondsSinceEpoch() end
            if options.repeatable and valid and pressedAt[source] then
                for _ = 1, options.count or 1 do perform(action, flags) end
            end
            return not source.single and pressedAt[source] ~= false
        end

        local start = pressedAt[source]
        pressedAt[source] = nil
        if not start then return false end
        if options.repeatable then return true end
        if allowed and (not source.single or hs.timer.secondsSinceEpoch() - start <= (options.timeout or 1)) then
            perform(action, flags)
        end
        return not source.single
    end
end

local function dispatch(event)
    local kind, code, down, first = readInput(event)
    if not kind then return false end

    -- 单按须看到组合键和鼠标事件，即使随后有映射吞键。
    for _, handle in ipairs(singles) do handle(event, code, down) end
    if first and (code == hs.keycodes.map.f1 or code == hs.keycodes.map.f4) then
        forwarded[code] = remoteTarget(event:getFlags())
    end
    local target = forwarded[code]
    if target then
        if not down then forwarded[code] = nil end
        local app = target(first, down)
        if app then event:setProperty(sourceProperty, synthetic):post(app) end
        return true
    end
    local handlers = byCode[code]
    if handlers and kind ~= types.flagsChanged then
        for _, handle in ipairs(handlers) do
            if handle(event, code, down) then return true end
        end
    end
    return false
end

-- options：args、bundleID、bundleID_excluded、timeout（单按默认 1 秒）。
-- repeatable：按下及系统连发时各执行 count 次，松开不再触发。
return function(from, to, options)
    if type(options) == "string" then options = { bundleID = options } end
    options = options or {}
    local source = parse(from)
    assert(not source.single or #source.modifiers == 0, "修饰键单按不能附带其他修饰键")
    assert(not (source.single and options.repeatable), "修饰键单按不支持连发")
    local handlers = singles
    if not source.single then
        handlers = byCode[source.code] or {}
        byCode[source.code] = handlers
    end
    -- 新映射放在队首，保留后注册优先的顺序。
    table.insert(handlers, 1, makeHandler(source, makeAction(to, options.args), options))
    if not sessionWatcher then
        tap = hs.eventtap.new(events, dispatch):start()
        local w = hs.caffeinate.watcher
        sessionWatcher = w.new(function(event)
            -- 跨锁屏、睡眠或用户切换可能丢失松键，旧按键不能继续触发。
            if event == w.screensDidLock or event == w.screensDidUnlock
                or event == w.systemWillSleep or event == w.systemDidWake
                or event == w.sessionDidResignActive or event == w.sessionDidBecomeActive then
                heldKeys, pressedAt, forwarded = {}, {}, {}
            end
        end):start()
    end
    return tap
end
