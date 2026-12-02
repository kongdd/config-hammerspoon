-- HID 用法码：左 Command / Control 互换，右 Command / Option 改为 Home / End。
local mappings = {
    { 0x7000000e3, 0x7000000e0 },
    { 0x7000000e0, 0x7000000e3 },
    { 0x7000000e7, 0x70000004a },
    { 0x7000000e6, 0x70000004d },
}

local entries = {}
for _, mapping in ipairs(mappings) do
    entries[#entries + 1] = string.format(
        '{"HIDKeyboardModifierMappingSrc":%d,"HIDKeyboardModifierMappingDst":%d}',
        mapping[1], mapping[2]
    )
end
local _, ok = hs.execute("/usr/bin/hidutil property --set '{\"UserKeyMapping\":[" .. table.concat(entries, ",") .. "]}'")
if not ok then hs.showError("键盘映射设置失败") end
