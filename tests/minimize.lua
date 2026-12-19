-- 窗口最小化与恢复；不操作真实应用。
local focused, callback, onGesture, onKey, toggleHide
local types = { keyDown = 10, keyUp = 11, gesture = 29 }
local keys = { home = 115, m = 46, escape = 53 }
package.loaded["src.keymapping"] = function(key, fn)
    if key == "alt+h" then toggleHide = fn; return end
    assert(key == "cmd+m")
    callback = fn
end
local onApp
local watcher = { activated = 5, unhidden = 6, terminated = 2 }
function watcher.new(fn)
    return { start = function(self) onApp = fn; return self end }
end

hs = {
    application = { watcher = watcher },
    keycodes = { map = keys },
    window = { focusedWindow = function() return focused end },
    eventtap = {
        event = { types = types, properties = { keyboardEventAutorepeat = 8 } },
        new = function(watched, fn)
            if watched[1] == types.gesture then
                assert(#watched == 1)
                return { start = function(self) onGesture = fn; return self end }
            else
                assert(#watched == 2 and watched[1] == types.keyDown and watched[2] == types.keyUp)
                onKey = fn
            end
            return { start = function(self) return self end }
        end,
    },
}
local function window()
    local w = { minimized = false, canMinimize = true }
    function w:isMinimized() return not self.closed and self.minimized end
    function w:minimize()
        if self.async then
            self.pending = true
        else
            self.minimized = self.canMinimize
        end
        focused = nil
    end
    function w:unminimize() self.minimized = false end
    function w:focus() focused = self end
    return w
end

dofile("minimize.lua")

local app = { id = 1 }
function app:pid() return self.id end
function app:isRunning() return true end
-- 隐藏已发起，但返回值和可见状态尚未同步。
function app:isHidden() return false end
function app:hide() self.hidden = true; return false end
function app:unhide() self.hidden = false end
function app:activate() self.active = true end
hs.application.frontmostApplication = function() return app end
toggleHide()
assert(app.hidden)
hs.application.frontmostApplication = function() error("应恢复原应用") end
toggleHide()
assert(not app.hidden and app.active)

-- 手动恢复或退出后，下一次应隐藏当前应用；其他应用的事件不影响切换。
local other = setmetatable({ id = 2 }, { __index = app })
for _, event in ipairs({ watcher.unhidden, watcher.terminated }) do
    hs.application.frontmostApplication = function() return app end
    toggleHide()
    assert(app.hidden)
    app.hidden = false
    onApp(nil, event, app)
    hs.application.frontmostApplication = function() return other end
    toggleHide()
    assert(other.hidden)
    onApp(nil, watcher.unhidden, app)
    toggleHide()
    assert(not other.hidden)
end

local front, fullscreen = "com.apple.finder", false
local chromeWindow = {
    title = function() return "Mac · TailRemote" end,
    isFullScreen = function() return fullscreen end,
}
hs.application.frontmostApplication = function()
    return {
        bundleID = function() return front end,
        focusedWindow = function() return chromeWindow end,
    }
end
local a, b = window(), window()
focused = a
callback()
assert(a.minimized)

-- 焦点已切换，仍恢复原窗口。
focused = b
callback()
assert(not a.minimized and focused == a and not b.minimized)

-- 最小化后没有焦点，仍能恢复。
callback()
assert(a.minimized and focused == nil)
callback()
assert(not a.minimized and focused == a)

-- 手动恢复后，下次按键重新最小化当前窗口。
callback()
a:unminimize()
focused = b
callback()
assert(b.minimized)
callback()
assert(not b.minimized and focused == b)

-- 已关闭的窗口不应妨碍操作其他窗口。
focused = a
callback()
a.closed = true
focused = b
callback()
assert(b.minimized)
callback()
assert(not b.minimized and focused == b)

-- 无窗口或无法最小化时安全返回，不记录错误目标。
focused = nil
callback()
b.canMinimize = false
focused = b
callback()
assert(not b.minimized)
local c = window()
focused = c
callback()
assert(focused == nil and c.minimized)
callback()
assert(focused == c and not c.minimized)

-- 最小化异步完成：调用后尚未更新状态，也必须记住窗口。
c.async = true
callback()
assert(c.pending and not c.minimized)
c.minimized = true
focused = b
callback()
assert(not c.minimized and focused == c)
local function input(kind, key, flags, repeatCount)
    local eventType = types[kind]
    return {
        copy = function() return input(kind, key, flags, repeatCount) end,
        setType = function(self, value) eventType = value; return self end,
        getType = function() return eventType end,
        getKeyCode = function() return keys[key] end,
        getFlags = function() return flags or {} end,
        getProperty = function(_, property) assert(property == 8); return repeatCount or 0 end,
    }
end

a = window()
focused = a
local homeDown, homeUp = input("keyDown", "home"), input("keyUp", "home")
local mDown, mUp = input("keyDown", "m"), input("keyUp", "m")
assert(not onKey(mDown) and not onKey(mUp))
assert(not onKey(input("keyDown", "home", { ctrl = true })))
assert(not onKey(input("keyUp", "home", { ctrl = true })))
assert(onKey(homeDown))
local blocked, replay = onKey(homeUp)
assert(blocked and #replay == 2 and replay[1] == homeDown and replay[2] == homeUp)

assert(onKey(homeDown))
blocked, replay = onKey(input("keyDown", "m", { shift = true }))
assert(blocked and #replay == 2 and replay[1] == homeDown and not a.minimized)
assert(not onKey(mUp) and not onKey(homeUp))

assert(onKey(homeDown))
blocked, replay = onKey(mDown)
assert(blocked and not replay and a.minimized)
assert(onKey(input("keyDown", "m", {}, 1)) and a.minimized)
blocked, replay = onKey(homeUp)
assert(blocked and not replay and onKey(mUp))
callback()
assert(not a.minimized and focused == a) -- 两个快捷键共用状态。

local escUp = input("keyUp", "escape")
local fnEscDown = input("keyDown", "escape", { fn = true })
-- Chrome 全屏时，长按 Esc 只向页面发送一次完整按键。
local escDown = input("keyDown", "escape")
front = "com.google.Chrome"
assert(not onKey(escDown) and not onKey(escUp))
fullscreen = true
assert(not onKey(input("keyDown", "escape", { shift = true })) and not onKey(escUp))
blocked, replay = onKey(escDown)
assert(blocked and #replay == 2 and replay[1] == escDown and escDown:getType() == types.keyDown)
assert(replay[2]:getType() == types.keyUp and replay[2]:getKeyCode() == keys.escape)
blocked, replay = onKey(input("keyDown", "escape", {}, 1))
assert(blocked and not replay)
front = "com.apple.finder"
assert(onKey(escUp) and not onKey(escDown) and not onKey(escUp))
fullscreen = false

-- 本地按下 Home 后切入 RustDesk：不重放、不最小化，松键仍配对。
assert(onKey(homeDown))
front = "com.carriez.rustdesk"
assert(not onKey(mDown) and not onKey(mUp))
front = "com.apple.finder"
assert(not onKey(mDown) and not onKey(mUp) and not a.minimized)
blocked, replay = onKey(homeUp)
assert(blocked and not replay)

-- 按住 Home 离开再返回，中途即使收不到远端键盘事件也要取消组合。
assert(onKey(homeDown))
onApp(nil, watcher.activated)
assert(not onKey(mDown) and not onKey(mUp) and not a.minimized)
blocked, replay = onKey(homeUp)
assert(blocked and not replay)
for _, id in ipairs({ "com.carriez.rustdesk", "com.google.Chrome" }) do
    front = id
    assert(not onKey(homeDown) and not onKey(input("keyDown", "home", {}, 1)))
    assert(not onKey(mDown) and not onKey(mUp) and not onKey(homeUp))
    assert(not onKey(fnEscDown) and not onKey(escUp) and not a.minimized)
end
front = "com.apple.finder"
assert(onKey(homeDown))
assert(onKey(mDown) and onKey(mUp) and a.minimized)
assert(onKey(mDown) and onKey(mUp) and not a.minimized)
assert(onKey(homeUp))
assert(not onKey(input("keyDown", "escape")) and not onKey(escUp))
assert(not onKey(input("keyDown", "escape", { fn = true, shift = true })))
assert(not onKey(escUp) and not a.minimized)
assert(onKey(fnEscDown) and a.minimized)
assert(onKey(input("keyDown", "escape", { fn = true }, 1)) and a.minimized)
assert(onKey(escUp)) -- 先松 Fn 也要吞掉 Esc 松键。
callback()
assert(not a.minimized and focused == a)
callback()
assert(onKey(fnEscDown) and not a.minimized and focused == a)
assert(onKey(escUp))

local function touchFrame(t, dx, dy, count)
    local touches = {}
    for i = 1, count or 4 do
        touches[#touches + 1] = {
            identity = tostring(i), touching = true, timestamp = t,
            normalizedPosition = { x = i * 0.1 + dx, y = 0.5 + dy },
        }
    end
    assert(not onGesture({
        getType = function(_, specific) assert(specific); return 29 end,
        getTouches = function() return touches end,
    }))
end

local function swipe(dy)
    touchFrame(0, 0, 0)
    touchFrame(0.1, 0, dy)
    touchFrame(0.2, 0, 0, 0)
end

a, b = window(), window()
focused = a
swipe(0.25)
assert(not a.minimized) -- 上滑不会最小化。
touchFrame(0, 0, 0)
touchFrame(0.1, 0, -0.25)
assert(a.minimized)
focused = b
touchFrame(0.2, 0, -0.35)
assert(a.minimized and not b.minimized) -- 同一次手势只触发一次。
touchFrame(0.3, 0, 0, 0)
swipe(0.25)
assert(a.minimized and not b.minimized) -- 上滑不会操作窗口。
swipe(-0.25)
assert(a.minimized and b.minimized) -- 下滑只最小化当前窗口，不恢复 A。
swipe(-0.25)
assert(a.minimized and b.minimized) -- 没有焦点时不会恢复窗口。
callback()
assert(a.minimized and not b.minimized and focused == b) -- 键盘恢复最近最小化的 B。

for _, move in ipairs({
    { 0.1, 0, -0.3, 3 }, { 0.1, 0, -0.3, 5 },
    { 0.1, 0.3, -0.2, 4 }, { 0.1, 0, -0.1, 4 },
    { 0.3, 0, -0.3, 4 },
}) do
    touchFrame(0, 0, 0, move[4])
    touchFrame(unpack(move))
    touchFrame(1, 0, 0, 0)
    assert(not b.minimized)
end
print("minimize: 全部测试通过")
