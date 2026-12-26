-- RustDesk 修饰键：不吞键、不释放实体键、各组独立取消。
local observe, timers, scripts = nil, {}, {}
local rustdeskPID, localPID = 1, 2
local tasks = {}
hs = {
    eventtap = {
        event = {
            types = { flagsChanged = 12 },
            properties = { eventSourceUnixProcessID = 41 },
        },
        checkKeyboardModifiers = function(raw)
            assert(raw)
            return { _raw = 0 }
        end,
        new = function(events, callback)
            assert(#events == 1 and events[1] == 12)
            observe = callback
            return { start = function(self) return self end }
        end,
    },
    application = { applicationForPID = function(pid)
        return { bundleID = function() return pid == rustdeskPID and "com.carriez.rustdesk" end }
    end },
    timer = { doAfter = function(delay, callback)
        assert(delay == 0.08)
        local timer = { callback = callback }
        function timer:stop() self.stopped = true end
        timers[#timers + 1] = timer
        return timer
    end },
    task = { new = function(path, callback, args)
        assert(path == "/usr/bin/osascript")
        assert(args[1] == "-l" and args[2] == "JavaScript" and args[3] == "-e")
        local task = { finish = callback }
        function task:start()
            scripts[#scripts + 1] = args[4]
            tasks[#tasks + 1] = self
            return self
        end
        function task:terminate() self.cancelled = true end
        return task
    end },
}
require("rustdesk")

local function send(pid, code, name, down, raw)
    assert(not observe({
        getKeyCode = function() return code end,
        getProperty = function(_, property)
            assert(property == 41)
            return pid
        end,
        getFlags = function() return { [name] = down } end,
        rawFlags = function() return raw or 0 end,
    }))
end

local function fireTimers()
    local queued = timers
    timers = {}
    for _, timer in ipairs(queued) do
        if not timer.stopped then timer.callback() end
    end
end

local function flush()
    fireTimers()
    for _, task in ipairs(tasks) do task.finish(0) end
    tasks = {}
end

-- 已启动的检查也能取消，旧回调不能清掉新任务。
send(rustdeskPID, 59, "ctrl", false)
fireTimers()
send(rustdeskPID, 59, "ctrl", false)
assert(not tasks[1].cancelled)
send(rustdeskPID, 59, "ctrl", true)
assert(tasks[1].cancelled)
send(rustdeskPID, 59, "ctrl", false)
fireTimers()
tasks[1].finish(15)
send(localPID, 62, "ctrl", true, 0x2000)
assert(tasks[2].cancelled)
tasks[2].finish(15)
send(localPID, 62, "ctrl", false)
tasks, scripts = {}, {}

for _, key in ipairs({
    { code = 59, name = "ctrl", mask = 0x01, expected = "flag = 262144, sides = 8193, left = 59, right = 62" },
    { code = 55, name = "cmd", mask = 0x08, expected = "flag = 1048576, sides = 24, left = 55, right = 54" },
}) do
    send(rustdeskPID, key.code, key.name, true)
    send(localPID, key.code, key.name, false)
    send(rustdeskPID, key.code == 59 and 62 or 54, key.name, false)
    flush()
    assert(#scripts == 0)

    send(rustdeskPID, key.code, key.name, false)
    send(rustdeskPID, key.code, key.name, true)
    flush()
    assert(#scripts == 0, "再次按下必须取消待处理检查")

    send(localPID, key.code, key.name, true, key.mask)
    send(rustdeskPID, key.code, key.name, false)
    flush()
    assert(#scripts == 0, "不能释放实体键盘上仍按住的左修饰键")
    send(localPID, key.code, key.name, false)

    send(rustdeskPID, key.code, key.name, false)
    send(rustdeskPID, key.code, key.name, false)
    flush()
    assert(#scripts == 1 and scripts[1]:find(key.expected, 1, true))
    assert(scripts[1]:find("paired = 0;", 1, true), "孤立松键不能清除有侧别的 HID 状态")
    scripts = {}
end

send(rustdeskPID, 59, "ctrl", false)
send(rustdeskPID, 55, "cmd", false)
send(rustdeskPID, 59, "ctrl", true)
flush()
assert(#scripts == 1 and scripts[1]:find("left = 55", 1, true), "两个修饰键的检查必须独立")
scripts = {}

for _, pair in ipairs({
    { "cmd",   55, 54, 0x08, 0x10 },
    { "ctrl",  59, 62, 0x01, 0x2000 },
    { "alt",   58, 61, 0x20, 0x40 },
    { "shift", 56, 60, 0x02, 0x04 },
}) do
    local name, left, right, leftMask, rightMask = unpack(pair)
    for code, mask in pairs({ [left] = leftMask, [right] = rightMask }) do
        send(rustdeskPID, code, name, true, mask)
        send(rustdeskPID, code, name, false)
        send(rustdeskPID, code, name, false) -- 重复松键不应取消或降级原检查。
        flush()
        local expected = ("code = %d, paired = %d;"):format(code, mask)
        assert(#scripts == 1 and scripts[1]:find(expected, 1, true), "只检查成对松开的那一侧")
        scripts = {}

        -- 先松开另一侧时，合并标志仍为按下。
        local other = code == left and right or left
        send(rustdeskPID, other, name, true, leftMask + rightMask - mask)
        send(rustdeskPID, code, name, true, leftMask + rightMask)
        send(rustdeskPID, other, name, true, mask)
        flush()
        assert(#scripts == 0)
        send(rustdeskPID, code, name, false)
        flush()
        local both = ("code = %d, paired = %d;"):format(code, leftMask + rightMask)
        assert(#scripts == 1 and scripts[1]:find(both, 1, true), "先松开的那一侧也可能残留")
        scripts = {}

        send(rustdeskPID, code, name, true, mask)
        send(rustdeskPID, code, name, false)
        flush()
        assert(#scripts == 1 and scripts[1]:find(expected, 1, true), "不能沿用上一组的侧别")
        scripts = {}
    end

    -- 只有按下记录、没有对应松键时，不能把这一侧纳入修复。
    send(rustdeskPID, left, name, true, leftMask)
    send(rustdeskPID, right, name, true, rightMask)
    send(rustdeskPID, right, name, false)
    flush()
    assert(#scripts == 1 and scripts[1]:find("paired = " .. rightMask .. ";", 1, true))
    scripts = {}

    send(rustdeskPID, left, name, true, leftMask)
    send(rustdeskPID, left, name, false)
    send(localPID, right, name, true, rightMask)
    flush()
    assert(#scripts == 0, "另一侧按下也须取消检查")
    send(rustdeskPID, left, name, true, leftMask)
    send(rustdeskPID, left, name, false)
    flush()
    assert(#scripts == 0, "不能释放本地仍按住的另一侧")
    send(localPID, right, name, false)
end
print("rustdesk: 左右修饰键松键检查通过")
