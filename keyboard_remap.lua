-- 右 Command / Option 始终映射为 Home / End；左 Command / Control 仅在 Windows App 外互换。
local watcher = hs.application.watcher
local lastSwap -- 上次成功应用的互换状态，避免每次切换应用都调用 hidutil。

local function apply(app)
    local swap = not (app and app:bundleID() == "com.microsoft.rdc.macos")
    if swap == lastSwap then return end

    -- hidutil 每次覆写整张映射表，因此关闭互换时也要保留右侧映射。
    local mappings = {
        { 0x7000000e7, 0x70000004a }, -- 右 Command → Home
        { 0x7000000e6, 0x70000004d }, -- 右 Option → End
    }
    if swap then
        mappings[#mappings + 1] = { 0x7000000e3, 0x7000000e0 } -- 左 Command → 左 Control
        mappings[#mappings + 1] = { 0x7000000e0, 0x7000000e3 } -- 左 Control → 左 Command
    end

    local entries = {}
    for _, mapping in ipairs(mappings) do
        entries[#entries + 1] = string.format(
            '{"HIDKeyboardModifierMappingSrc":%d,"HIDKeyboardModifierMappingDst":%d}',
            mapping[1], mapping[2]
        )
    end
    local _, ok = hs.execute("/usr/bin/hidutil property --set '{\"UserKeyMapping\":[" .. table.concat(entries, ",") .. "]}'")
    if ok then
        lastSwap = swap
    else
        hs.showError("键盘映射设置失败")
    end
end

-- 重载时按当前前台应用初始化；之后只在新应用进入前台时更新。
apply(hs.application.frontmostApplication())
return watcher.new(function(_, event, app)
    if event == watcher.activated then apply(app) end
end):start()
