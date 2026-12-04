-- 捕获 init.lua 的快捷键注册，不操作真实应用。
local config = { mappings = {}, hotkeys = {}, calls = 0, launches = 0 }
hs = {
    spaces = { toggleShowDesktop = function() error("测试不应切换真实桌面") end },
    window = {
        focusedWindow = function() return config.focused end,
        filter = {
            windowDestroyed = "windowDestroyed",
            default = { subscribe = function(_, event, callback)
                assert(event == "windowDestroyed")
                config.onDestroy = callback
            end },
        },
    },
    hotkey = { bind = function(modifiers, key, action)
        config.hotkeys[table.concat(modifiers, "+") .. "+" .. key] = action
    end },
    execute = function(command)
        assert(command == "/usr/bin/open ~")
        config.calls = config.calls + 1
    end,
    application = { launchOrFocus = function(path)
        assert(path == "/System/Applications/Apps.app")
        config.launches = config.launches + 1
    end },
}
package.loaded.keyboard_remap = {}
package.loaded.editor_navigation = {}
package.loaded.rustdesk = {}
package.loaded.powerpoint = {}
package.loaded.minimize = {}
package.loaded["hs.ipc"] = {}
function config.scopedKey(from, bundleID)
    return from .. "@" .. bundleID
end
package.loaded["src.keymapping"] = function(from, to, options)
    local key = type(options) == "string" and config.scopedKey(from, options) or from
    assert(not config.mappings[key])
    config.mappings[key] = { action = to, options = options }
end
dofile("init.lua")
return config
