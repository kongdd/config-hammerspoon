-- 窗口最小化与恢复；不操作真实应用。
local focused, callback
hs = {
    hotkey = { bind = function(mods, key, fn)
        assert(#mods == 1 and mods[1] == "cmd" and key == "m")
        callback = fn
        return {}
    end },
    window = { focusedWindow = function() return focused end },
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
print("minimize: 全部测试通过")
