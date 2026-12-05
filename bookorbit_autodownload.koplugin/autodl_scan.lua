local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")
local Select = require("autodl_select")

local M = {}

local CACHE_FILE = DataStorage:getSettingsDir() .. "/bookorbit_autodownload_hashes.lua"

-- An unreadable folder must stop the check: its books would otherwise count as missing and download a second time.
local function walk(dir, on_file)
    local ok, iter, state = pcall(lfs.dir, dir)
    if not ok then return false, dir end
    for name in iter, state do
        if name ~= "." and name ~= ".." then
            local path = dir .. "/" .. name
            local attr = lfs.attributes(path)
            if attr and attr.mode == "directory" then
                if not Select.skipDir(name) then
                    local sub_ok, bad = walk(path, on_file)
                    if not sub_ok then return false, bad end
                end
            elseif attr and attr.mode == "file" then
                on_file(path, name, attr)
            end
        end
    end
    return true
end

function M.localHashes(root)
    local cache = LuaSettings:open(CACHE_FILE)
    local old = cache:readSetting("files", {})
    local fresh, hashes = {}, {}
    local changed = false
    local ok, bad = walk(root, function(path, name, attr)
        if Select.isOwnTempFile(name) or not Select.isBookFile(name) then return end
        local entry = old[path]
        if not (entry and entry.size == attr.size and entry.mtime == attr.modification) then
            entry = { size = attr.size, mtime = attr.modification, hash = util.partialMD5(path) }
            changed = true
        end
        if entry.hash then
            fresh[path] = entry
            hashes[entry.hash] = true
        else
            logger.warn("bookorbit_autodownload: could not hash", path)
        end
        if old[path] == nil then changed = true end
    end)
    if not ok then return nil, bad end
    if not changed then
        for path in pairs(old) do
            if fresh[path] == nil then changed = true break end
        end
    end
    if changed then
        cache:saveSetting("files", fresh)
        cache:flush()
    end
    return hashes
end

function M.removeOwnTempFiles(root)
    local count = 0
    walk(root, function(path, name)
        if Select.isOwnTempFile(name) and os.remove(path) then
            count = count + 1
            logger.info("bookorbit_autodownload: removed stale temp file", path)
        end
    end)
    return count
end

return M
