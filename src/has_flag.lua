-- 判断单个位标志，兼容 Lua / LuaJIT。
return function(raw, mask)
    return math.floor(raw / mask) % 2 == 1
end
