-- Every string a plugin passes to T() must have a Turkish entry, and every entry must still be used.
local plugins = {
    { dir = "bookorbit_autodownload.koplugin", l10n = "autodl_l10n" },
    { dir = "sleepstreak.koplugin", l10n = "sleepstreak_l10n" },
}

local function read(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local missing, unused = {}, {}
for _, p in ipairs(plugins) do
    package.path = p.dir .. "/?.lua;" .. package.path
    local TR = require(p.l10n).TR
    local used = {}
    local p_ls = io.popen("ls " .. p.dir .. "/*.lua")
    for file in p_ls:lines() do
        for s in read(file):gmatch('T%("(.-)"%)') do
            used[s] = true
            if not TR[s] then missing[#missing + 1] = p.dir .. ": " .. s end
        end
    end
    p_ls:close()
    for key in pairs(TR) do
        if not used[key] then unused[#unused + 1] = p.dir .. ": " .. key end
    end
end

for _, m in ipairs(missing) do print("missing tr: " .. m) end
for _, u in ipairs(unused) do print("unused tr: " .. u) end
assert(#missing == 0 and #unused == 0)
print("ok")
