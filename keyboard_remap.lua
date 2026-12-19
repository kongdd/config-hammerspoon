-- 右 Command / Option 始终映射为 Home / End。
local apps = require("src.app_ids")
local watcher = hs.application.watcher
local lastMode -- 上次成功应用的状态，避免每次切换应用都调用 hidutil。

local function apply(app)
    local id = app and app:bundleID()
    local mode = "default"
    if id == apps.windows then
        mode = "windows"
    elseif id == apps.chrome or id == apps.rustdesk then
        mode = "native"
    end
    if mode == lastMode then return end

    -- hidutil 每次覆写整张映射表，因此切换左侧映射时也要保留右侧映射。
    local mappings = {
        { 0x7000000e7, 0x70000004a }, -- 右 Command → Home
        { 0x7000000e6, 0x70000004d }, -- 右 Option → End
    }
    if mode == "windows" then -- Windows App：左 Command → Alt、左 Option → Win，左 Ctrl 不变。
        mappings[#mappings + 1] = { 0x7000000e3, 0x7000000e2 } -- 左 Command → 左 Option
        mappings[#mappings + 1] = { 0x7000000e2, 0x7000000e3 } -- 左 Option → 左 Command
    elseif mode == "default" then -- Chrome（含 TailRemote）和 RustDesk 保留左侧键位。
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
        lastMode = mode
    else
        hs.showError("键盘映射设置失败")
    end
end

-- 重载时按当前前台应用初始化；之后只在新应用进入前台时更新。
apply(hs.application.frontmostApplication())
return watcher.new(function(_, event, app)
    if event == watcher.activated then apply(app) end
end):start()
