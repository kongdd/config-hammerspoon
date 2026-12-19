-- 键盘快捷键切换最小化；四指下滑只最小化当前窗口。
local minimizedWindow

local function restore()
    local window = minimizedWindow
    minimizedWindow = nil
    if not window or not window:isMinimized() then return false end
    window:unminimize()
    window:focus()
    return true
end

local function minimize()
    local window = hs.window.focusedWindow()
    if not window then return end
    minimizedWindow = window
    window:minimize()
end

local function toggle()
    if not restore() then minimize() end
end

local keymapping = require("src.keymapping")
keymapping("cmd+m", toggle)

-- 与 Cmd+H 一样隐藏整个应用，不走 Dock 最小化动画。
local hiddenApp

keymapping("alt+h", function()
    -- 隐藏是异步的，不能用 hide() 返回值或 isHidden() 判断下一次操作。
    if hiddenApp then
        local app = hiddenApp
        hiddenApp = nil
        if app:isRunning() then
            app:unhide()
            app:activate(true)
        end
        return
    end
    hiddenApp = hs.application.frontmostApplication()
    if hiddenApp then hiddenApp:hide() end
end)

local event = hs.eventtap.event
local types, autorepeat = event.types, event.properties.keyboardEventAutorepeat
local keys = hs.keycodes.map
local home, m, escape = keys.home, keys.m, keys.escape
local pendingHome, usedHome
local captured = {}
local inRemote = require("src.app_ids").inRemote

-- 切换应用后只配对吞掉 Home 松键，不再重放或组成快捷键。
local watcher = hs.application.watcher
local appWatcher = watcher.new(function(_, event, app)
    if event == watcher.activated then
        pendingHome, usedHome = nil, nil
    elseif event == watcher.unhidden or event == watcher.terminated then
        if hiddenApp and app and app:pid() == hiddenApp:pid() then hiddenApp = nil end
    end
end):start()

local function plain(flags)
    return not (flags.cmd or flags.ctrl or flags.alt or flags.shift)
end

local function chromeFullscreen()
    local app = hs.application.frontmostApplication()
    if not app or app:bundleID() ~= "com.google.Chrome" then return false end
    local window = app:focusedWindow()
    return window and window:isFullScreen()
end

-- 暂存 Home：组合键不发送 Home，单按则在松开时重放。
local keyTap = hs.eventtap.new({ types.keyDown, types.keyUp }, function(input)
    local code, down = input:getKeyCode(), input:getType() == types.keyDown
    if (pendingHome or usedHome) and inRemote() then pendingHome, usedHome = nil, nil end
    if code == home then
        if not down then
            local pending, blocked = pendingHome, captured[home]
            pendingHome, usedHome, captured[home] = nil, nil, nil
            if pending then return true, { pending, input } end
            return blocked
        end
        if input:getProperty(autorepeat) ~= 0 then return captured[home] end
        captured[home] = plain(input:getFlags()) and not inRemote()
        pendingHome, usedHome = captured[home] and input or nil, nil
        return captured[home]
    end
    if code == m or code == escape then
        if not down then
            local blocked = captured[code]
            captured[code] = nil
            return blocked
        end
        if input:getProperty(autorepeat) ~= 0 then return captured[code] end
        local flags = input:getFlags()
        local homeChord = code == m and (pendingHome or usedHome)
        local fnChord = code == escape and flags.fn
        captured[code] = nil
        -- Chrome 长按 Esc 会退出全屏。立即配对松键，页面仍收到一次 Esc。
        if code == escape and not flags.fn and not pendingHome and plain(flags) and chromeFullscreen() then
            captured[code] = true
            return true, { input, input:copy():setType(types.keyUp) }
        end
        if (homeChord or fnChord) and plain(flags) and not inRemote() then
            if homeChord then pendingHome, usedHome = nil, true end
            captured[code] = true
            toggle()
            return true
        end
    end
    if down and pendingHome then
        local pending = pendingHome
        pendingHome, captured[home] = nil, nil
        return true, { pending, input }
    end
end):start()

-- 手势判定只根据旧状态和触点返回新状态及方向，不操作窗口。
local function swipeStep(state, frame, fingers)
    local touches = {}
    for _, touch in ipairs(frame or {}) do
        if touch.touching and touch.normalizedPosition then touches[#touches + 1] = touch end
    end
    if #touches == 0 then return nil end
    if state and state.handled then return state end
    if #touches ~= fingers then return nil end

    local now = touches[1].timestamp
    local up, down = true, true
    for _, touch in ipairs(touches) do
        local start = state and state.origin[touch.identity]
        if not start then
            local origin = {}
            for _, finger in ipairs(touches) do origin[finger.identity] = finger.normalizedPosition end
            return { origin = origin, startedAt = now }
        end
        local point = touch.normalizedPosition
        local dy = point.y - start.y -- 触控板坐标向上为正。
        local threshold = math.max(0.15, math.abs(point.x - start.x))
        up, down = up and dy > threshold, down and -dy > threshold
    end
    if now - state.startedAt <= 0.25 and (up or down) then
        return { handled = true }, up and "up" or "down"
    end
    return state
end

local function watchSwipe(fingers, action)
    local state
    return hs.eventtap.new({ types.gesture }, function(event)
        if event:getType(true) ~= types.gesture then return end
        local direction
        state, direction = swipeStep(state, event:getTouches(), fingers)
        if direction then action(direction) end
    end):start()
end

local taps = {
    watchSwipe(4, function(direction)
        if direction == "down" then minimize() end
    end),
    -- 三指滑动暂停，避免与三指拖选冲突。
    -- watchSwipe(3, function(direction)
    --     if direction == "down" then minimize() end
    --     if direction == "up" then restore() end
    -- end),
}

return { keyTap = keyTap, taps = taps, appWatcher = appWatcher }
