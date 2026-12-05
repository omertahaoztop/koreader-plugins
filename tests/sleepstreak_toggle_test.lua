package.path = "sleepstreak.koplugin/?.lua;" .. package.path

local Toggle = require("sleepstreak_toggle")

local function store(init)
    local data = {}
    for k, v in pairs(init) do data[k] = v end
    return {
        data = data,
        readSetting = function(_, k, default) if data[k] == nil then return default end return data[k] end,
        saveSetting = function(_, k, v) data[k] = v end,
        delSetting = function(_, k) data[k] = nil end,
    }
end

local IMG = "/mnt/onboard/.adds/koreader/sleepstreak.png"

-- A user with their own custom image gets it back after unticking.
local s = store({ screensaver_type = "document_cover", screensaver_document_cover = "/mine.png", screensaver_show_message = true })
assert(not Toggle.isOn(s, IMG))
Toggle.toggle(s, IMG)
assert(Toggle.isOn(s, IMG))
assert(s.data.screensaver_document_cover == IMG and s.data.screensaver_show_message == false)
Toggle.toggle(s, IMG)
assert(not Toggle.isOn(s, IMG))
assert(s.data.screensaver_type == "document_cover")
assert(s.data.screensaver_document_cover == "/mine.png")
assert(s.data.screensaver_show_message == true)

-- KOReader's default state comes back exactly, including settings that were unset.
local d = store({ screensaver_type = "disable" })
Toggle.toggle(d, IMG)
assert(d.data.screensaver_type == "document_cover")
Toggle.toggle(d, IMG)
assert(d.data.screensaver_type == "disable")
assert(d.data.screensaver_document_cover == nil and d.data.screensaver_show_message == nil)
for k in pairs(d.data) do assert(k:sub(1, 11) ~= "sleepstreak", k) end

print("ok")
