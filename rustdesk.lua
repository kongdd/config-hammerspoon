-- RustDesk 键盘事件走会话层，鼠标事件却把修饰键（含左右标志）写入 HID。
local hasFlag = require("src.has_flag")
local rustdesk = require("src.app_ids").rustdesk
local eventtap = hs.eventtap
local event = eventtap.event
local sourcePID = event.properties.eventSourceUnixProcessID
local keys, held = {}, {}
local initial = eventtap.checkKeyboardModifiers(true)._raw

local function register(name, flag, left, right, leftMask, rightMask)
    local key = {
        name = name, flag = flag, left = left, right = right,
        leftMask = leftMask, rightMask = rightMask,
        localHeld = hasFlag(initial, leftMask) or hasFlag(initial, rightMask),
    }
    keys[left], keys[right] = key, key
end

register("cmd",   0x100000, 55, 54, 0x08, 0x10)
register("ctrl",  0x040000, 59, 62, 0x01, 0x2000)
register("alt",   0x080000, 58, 61, 0x20, 0x40)
register("shift", 0x020000, 56, 60, 0x02, 0x04)

local function repair(key, code, paired)
    key.pending = nil
    -- hs.eventtap:post() 只到会话层。仅清除本轮远程按过、会话已松开的 HID 残留。
    local ok, _, err = hs.osascript.javascript(([[
        ObjC.import('CoreGraphics');
        (() => {
            const hid = $.kCGEventSourceStateHIDSystemState;
            const session = $.kCGEventSourceStateCombinedSessionState;
            const flag = %d, sides = %d, left = %d, right = %d;
            const code = %d, paired = %d;
            const leftMask = %d, rightMask = %d;
            const flags = $.CGEventSourceFlagsState(session);
            const hidFlags = $.CGEventSourceFlagsState(hid);
            if (!(hidFlags & flag) || (flags & (flag | sides)) ||
                $.CGEventSourceKeyState(session, left) || $.CGEventSourceKeyState(session, right)) return;

            const stuck = hidFlags & sides;
            if (stuck) {
                if ((stuck & paired) !== stuck) return;
            } else if (code !== left || !$.CGEventSourceKeyState(hid, left) ||
                       $.CGEventSourceKeyState(hid, right)) return;

            function release(key) {
                const up = $.CGEventCreateKeyboardEvent(null, key, false);
                $.CGEventSetType(up, $.kCGEventFlagsChanged);
                $.CGEventSetFlags(up, flags);
                $.CGEventPost($.kCGHIDEventTap, up);
            }
            if (!stuck || (stuck & leftMask)) release(left);
            if (stuck & rightMask) release(right);
        })();
    ]]):format(key.flag, key.leftMask + key.rightMask, key.left, key.right,
        code, paired, key.leftMask, key.rightMask))
    if not ok then hs.showError(hs.inspect(err)) end
end

return eventtap.new({ event.types.flagsChanged }, function(input)
    local code = input:getKeyCode()
    local key = keys[code]
    if not key then return false end
    local pid = input:getProperty(sourcePID)
    local app = pid > 0 and hs.application.applicationForPID(pid)
    local remote = app and app:bundleID() == rustdesk
    local down = input:getFlags()[key.name]
    if key.pending then
        if remote and not down then return false end -- 重复松键保留原检查。
        key.pending:stop()
        key.pending = nil
    end

    local raw = input:rawFlags()
    local sided = hasFlag(raw, key.leftMask) or hasFlag(raw, key.rightMask)
    if remote then
        -- nil 未按过，true 按住，false 已配对松开。等整组松开后再检查两侧。
        local mask = code == key.left and key.leftMask or key.rightMask
        local pressed = down and (not sided or hasFlag(raw, mask)) or false
        if pressed or held[code] then held[code] = pressed end
        if down then return false end
    end

    local paired = (held[key.left] == false and key.leftMask or 0)
                 + (held[key.right] == false and key.rightMask or 0)
    held[key.left], held[key.right] = nil, nil
    if not remote then
        key.localHeld = sided
    elseif not key.localHeld and (paired ~= 0 or code == 59 or code == 55) then
        -- 旧版无侧别的左 Ctrl / Cmd 仍可单独检查。
        key.pending = hs.timer.doAfter(0.08, function() repair(key, code, paired) end)
    end
    return false
end):start()
