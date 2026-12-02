local commands, callback = {}, nil
local function app(id)
    return { bundleID = function() return id end }
end
local finder = app("com.apple.finder")
local windows = app("com.microsoft.rdc.macos")
local front = finder
hs = {
    application = {
        frontmostApplication = function() return front end,
        watcher = {
            activated = 1,
            new = function(fn)
                callback = fn
                return { start = function(self) return self end }
            end,
        },
    },
    execute = function(command)
        assert(command:find("/usr/bin/hidutil property --set ", 1, true) == 1)
        commands[#commands + 1] = command
        return "", true
    end,
}

local function check(count, swap)
    assert(#commands == count)
    local mappings = {}
    for source, target in commands[count]:gmatch('"HIDKeyboardModifierMappingSrc":(%d+),"HIDKeyboardModifierMappingDst":(%d+)') do
        mappings[tonumber(source)] = tonumber(target)
    end
    assert(mappings[0x7000000e7] == 0x70000004a and mappings[0x7000000e6] == 0x70000004d)
    assert(mappings[0x7000000e3] == (swap and 0x7000000e0 or nil))
    assert(mappings[0x7000000e0] == (swap and 0x7000000e3 or nil))
end

assert(dofile("keyboard_remap.lua"))
check(1, true)
callback(nil, 2, windows)
callback(nil, 1, finder)
check(1, true)
callback(nil, 1, windows)
check(2, false)
callback(nil, 1, finder)
check(3, true)
front = windows
assert(dofile("keyboard_remap.lua"))
check(4, false)
print("keyboard_remap: Windows App 前后台切换测试通过")
