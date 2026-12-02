local masks = require("tests.helpers.keyflags")
masks.control, masks.command = 0x40000, 0x100000
local ctrl = masks.control + masks.deviceLeftControl
local cmd = masks.command + masks.deviceLeftCommand
local right = masks.control + masks.deviceRightControl
local shiftCaps = 0x30002
local keys = { home = 115, ["end"] = 119, rightctrl = 62 }
local types = { keyDown = 1, keyUp = 2, flagsChanged = 3 }
local front, callback
hs = {
    keycodes = { map = keys },
    application = { frontmostApplication = function()
        return { bundleID = function() return front end }
    end },
    eventtap = {
        event = { types = types, rawFlagMasks = masks, properties = { keyboardEventAutorepeat = 1 } },
        new = function(_, fn)
            callback = fn
            return { start = function(self) return self end }
        end,
    },
}
assert(dofile("editor_navigation.lua"))

local function send(kind, key, raw, flags, repeatKey)
    local input = {
        getType = function() return types[kind] end,
        getKeyCode = function() return keys[key] end,
        getFlags = function() return flags or {} end,
        getProperty = function() return repeatKey and 1 or 0 end,
        rawFlags = function(self, value) if value == nil then return raw end; raw = value; return self end,
        setType = function(self, value) kind = value; return self end,
        setKeyCode = function(self, value) key = value; return self end,
    }
    assert(not callback(input))
    return raw, kind, key
end

for _, id in ipairs({ "com.microsoft.VSCode", "dev.zed.Zed" }) do
    for _, key in ipairs({ "home", "end" }) do
        front = id
        assert(send("keyDown", key, ctrl + shiftCaps, { ctrl = true, shift = true }) == cmd + shiftCaps)
        assert(send("keyDown", key, shiftCaps, {}, true) == cmd + shiftCaps)
        front = "com.apple.finder"
        assert(send("keyUp", key, 0) == cmd) -- 切走应用仍配对松键。
        assert(send("keyDown", key, ctrl, { ctrl = true }) == ctrl)
        assert(send("keyUp", key, ctrl) == ctrl)
        front = id
        assert(send("keyDown", key, ctrl + 0x80000, { ctrl = true, alt = true }) == ctrl + 0x80000)
        assert(send("keyUp", key, 0) == 0)
        assert(send("keyDown", key, cmd + shiftCaps, { cmd = true, shift = true }) == cmd + shiftCaps)
        assert(send("keyUp", key, cmd) == cmd)
    end

    local raw, kind, key = send("flagsChanged", "rightctrl", right, { ctrl = true })
    assert(raw == right and kind == "flagsChanged" and key == "rightctrl")
    assert(send("flagsChanged", "rightctrl", 0) == 0)
    for _, left in ipairs({ ctrl, cmd }) do
        local down = right + left + shiftCaps - (left == ctrl and masks.control or 0)
        raw, kind, key = send("flagsChanged", "rightctrl", down, { ctrl = true, cmd = left == cmd, shift = true })
        assert(raw == cmd + shiftCaps and kind == types.keyDown and key == keys["end"])
        raw, kind, key = send("flagsChanged", "rightctrl", left, { ctrl = left == ctrl, cmd = left == cmd })
        assert(raw == cmd and kind == types.keyUp and key == keys["end"])
    end
end
print("editor_navigation: 编辑器范围、Shift、连发和右 Ctrl 测试通过")
