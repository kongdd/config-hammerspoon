local commands, callback = {}, nil
local function app(id)
    return { bundleID = function() return id end }
end
local finder = app("com.apple.finder")
local chrome = app("com.google.Chrome")
local rustdesk = app("com.carriez.rustdesk")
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

local function check(count, cmd, ctrl, alt)
    assert(#commands == count)
    local mappings = {}
    for source, target in commands[count]:gmatch('"HIDKeyboardModifierMappingSrc":(%d+),"HIDKeyboardModifierMappingDst":(%d+)') do
        mappings[tonumber(source)] = tonumber(target)
    end
    assert(mappings[0x7000000e7] == 0x70000004a and mappings[0x7000000e6] == 0x70000004d)
    assert(mappings[0x7000000e3] == cmd)
    assert(mappings[0x7000000e0] == ctrl)
    assert(mappings[0x7000000e2] == alt)
    assert(not commands[count]:find("--matching", 1, true))
end

local cmd, ctrl, alt = 0x7000000e3, 0x7000000e0, 0x7000000e2
assert(dofile("keyboard_remap.lua"))
check(1, ctrl, cmd)
callback(nil, 2, chrome)
callback(nil, 1, finder)
check(1, ctrl, cmd)
callback(nil, 1, chrome)
check(1, ctrl, cmd)
callback(nil, 1, windows)
check(2, alt, nil, cmd)
callback(nil, 1, chrome)
check(3, ctrl, cmd)
callback(nil, 1, finder)
check(3, ctrl, cmd)
front = chrome
assert(dofile("keyboard_remap.lua"))
check(4, ctrl, cmd)
front = windows
assert(dofile("keyboard_remap.lua"))
check(5, alt, nil, cmd)
callback(nil, 1, rustdesk)
check(6, ctrl, cmd)
callback(nil, 1, chrome)
check(6, ctrl, cmd)
callback(nil, 1, finder)
check(6, ctrl, cmd)
print("keyboard_remap: Chrome / RustDesk / Windows App 前后台切换测试通过")
