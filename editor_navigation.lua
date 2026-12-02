local event = hs.eventtap.event
local types, masks = event.types, event.rawFlagMasks
local keys = hs.keycodes.map
local editors = {}
for _, id in ipairs(require("app_ids").editors) do editors[id] = true end
local controlMasks = { masks.control, masks.deviceLeftControl, masks.deviceRightControl }
local held = {}

local function hasFlag(raw, mask)
    return math.floor(raw / mask) % 2 == 1
end

-- hidutil 已将右 Command / Option 转为 Home / End；Cmd 组合原样通过。
-- Ctrl 转成 Cmd，保留 Shift 选区、Caps Lock 和原生连发。
return hs.eventtap.new({ types.keyDown, types.keyUp, types.flagsChanged }, function(input)
    local kind, code = input:getType(), input:getKeyCode()
    local rightCtrl = code == keys.rightctrl
    if not rightCtrl and (kind == types.flagsChanged or (code ~= keys.home and code ~= keys["end"])) then
        return false
    end
    local raw = input:rawFlags()
    local down = kind == types.keyDown or (kind == types.flagsChanged and hasFlag(raw, masks.deviceRightControl))

    if down and not held[code] then
        if input:getProperty(event.properties.keyboardEventAutorepeat) ~= 0 then return false end
        local flags = input:getFlags()
        -- 右 Ctrl 单独使用时仍是修饰键；须先按住另一侧 Ctrl（它也可能已映射成 Cmd）。
        local chord = flags.ctrl and not flags.cmd
        if rightCtrl then chord = flags.cmd or hasFlag(raw, masks.deviceLeftControl) end
        if not chord or flags.alt then return false end
        local app = hs.application.frontmostApplication()
        if not app or not editors[app:bundleID()] then return false end
        held[code] = true
    elseif not down then
        if not held[code] then return false end
        held[code] = nil
    end

    for _, mask in ipairs(controlMasks) do
        if hasFlag(raw, mask) then raw = raw - mask end
    end
    if not hasFlag(raw, masks.command) then raw = raw + masks.command + masks.deviceLeftCommand end
    if rightCtrl then input:setType(down and types.keyDown or types.keyUp):setKeyCode(keys["end"]) end
    input:rawFlags(raw)
    return false
end):start()
