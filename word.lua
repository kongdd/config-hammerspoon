local keymapping = require("src.keymapping")
local word = "com.microsoft.Word"

-- Word：Control + S 切换导航窗格，不切换功能区选项卡。
keymapping("ctrl+s", function()
    local ok, _, err = hs.osascript.applescript([[
        tell application id "com.microsoft.Word"
            if (count of documents) > 0 then
                set document map of active window to not (document map of active window)
            end if
        end tell
    ]])
    if not ok then hs.showError(hs.inspect(err)) end
end, word)

-- Word：Control + D 选中光标所在的词，不含尾随空格。
keymapping("ctrl+d", function()
    local ok, _, err = hs.osascript.applescript([[
        tell application id "com.microsoft.Word"
            if (count of documents) = 0 then return
            set currentSelection to selection
            if (selection start of currentSelection) is not (selection end of currentSelection) then return
            expand currentSelection by a word item
            repeat while (content of text object of currentSelection) ends with space
                set selection end of currentSelection to (selection end of currentSelection) - 1
            end repeat
        end tell
    ]])
    if not ok then hs.showError(hs.inspect(err)) end
end, word)

-- Word：Command / Control + 方向键翻页或跳转文档首尾。
for direction, key in pairs({ left = "pageup", right = "pagedown", up = "home", down = "end" }) do
    for _, modifier in ipairs({ "cmd", "ctrl" }) do
        keymapping(modifier .. "+" .. direction, "cmd+" .. key, word)
    end
end
