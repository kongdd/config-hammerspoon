-- Finder 相关快捷键注册，不操作真实文件。
local config = require("tests.helpers.config")
assert(config.calls == 0)
local explorer = config.mappings["alt+e"]
explorer.action(unpack(explorer.options.args))
assert(config.calls == 1)

local finder = "com.apple.finder"
assert(config.mappings[config.scopedKey("del", finder)].action == "cmd+backspace")
assert(config.mappings[config.scopedKey("f2", finder)].action == "return")
print("finder: 快捷键注册测试通过")
