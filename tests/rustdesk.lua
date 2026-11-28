-- RustDesk 的左 Ctrl / Command 松键检查：不吞键、不释放实体键、各自独立取消。
local observe, timers, scripts = nil, {}, {}
local rustdeskPID, localPID = 1, 2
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
    osascript = { javascript = function(script)
        scripts[#scripts + 1] = script
        return true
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

local function flush()
    local queued = timers
    timers = {}
    for _, timer in ipairs(queued) do
        if not timer.stopped then timer.callback() end
    end
end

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
    scripts = {}
end

send(rustdeskPID, 59, "ctrl", false)
send(rustdeskPID, 55, "cmd", false)
send(rustdeskPID, 59, "ctrl", true)
flush()
assert(#scripts == 1 and scripts[1]:find("left = 55", 1, true), "两个修饰键的检查必须独立")
print("rustdesk: Ctrl / Command 松键检查通过")
