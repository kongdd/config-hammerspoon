-- RustDesk 已发送松键、但 HID 仍留下无左右标志的左 Ctrl / Command 时，才补发 keyUp。
local eventtap = hs.eventtap
local event = eventtap.event
local sourcePID = event.properties.eventSourceUnixProcessID
local keys = {
    [59] = { name = "ctrl", right = 62, leftMask = 0x01, sideMask = 0x2001, flag = 0x40000 },
    [55] = { name = "cmd", right = 54, leftMask = 0x08, sideMask = 0x18, flag = 0x100000 },
}

local function leftDown(raw, key)
    return math.floor(raw / key.leftMask) % 2 == 1
end
local raw = eventtap.checkKeyboardModifiers(true)._raw
for _, key in pairs(keys) do key.localHeld = leftDown(raw, key) end

local function repair(code, key)
    key.pending = nil
    -- hs.eventtap:post() 只到会话层；清除 HID 键态必须投递到 HID 层。
    local ok, _, err = hs.osascript.javascript(([[
        ObjC.import('CoreGraphics');
        (() => {
            const hid = $.kCGEventSourceStateHIDSystemState;
            const session = $.kCGEventSourceStateCombinedSessionState;
            const flag = %d, sides = %d, left = %d, right = %d;
            const flags = $.CGEventSourceFlagsState(session);
            const hidFlags = $.CGEventSourceFlagsState(hid);
            if (!(hidFlags & flag) || ((flags | hidFlags) & sides) ||
                !$.CGEventSourceKeyState(hid, left) || $.CGEventSourceKeyState(hid, right) ||
                $.CGEventSourceKeyState(session, right)) return;

            const up = $.CGEventCreateKeyboardEvent($.CGEventSourceCreate(hid), left, false);
            $.CGEventSetType(up, $.kCGEventKeyUp);
            $.CGEventSetFlags(up, (flags & ~flag) >>> 0);
            $.CGEventPost($.kCGHIDEventTap, up);
        })();
    ]]):format(key.flag, key.sideMask, code, key.right))
    if not ok then hs.showError(hs.inspect(err)) end
end

return eventtap.new({ event.types.flagsChanged }, function(input)
    local code = input:getKeyCode()
    local key = keys[code]
    if not key then return false end
    if key.pending then key.pending:stop(); key.pending = nil end

    local pid = input:getProperty(sourcePID)
    local app = pid > 0 and hs.application.applicationForPID(pid)
    if not app or app:bundleID() ~= "com.carriez.rustdesk" then
        key.localHeld = leftDown(input:rawFlags(), key)
    elseif not key.localHeld and not input:getFlags()[key.name] then
        -- 先让原始松键更新系统状态；期间若再次按下则取消检查。
        key.pending = hs.timer.doAfter(0.08, function() repair(code, key) end)
    end
    return false
end):start()
