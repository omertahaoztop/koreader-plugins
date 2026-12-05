local M = {}

-- The KOReader sleep screen settings the toggle takes over, saved so unticking puts the user's own setup back.
local KEYS = { "screensaver_type", "screensaver_document_cover", "screensaver_show_message" }
local SAVED_KEY = "sleepstreak_saved_screensaver"

function M.isOn(settings, image)
    return settings:readSetting("screensaver_type") == "document_cover"
        and settings:readSetting("screensaver_document_cover") == image
end

function M.toggle(settings, image)
    if M.isOn(settings, image) then
        local saved = settings:readSetting(SAVED_KEY) or {}
        for _, key in ipairs(KEYS) do
            if saved[key] == nil then settings:delSetting(key) else settings:saveSetting(key, saved[key]) end
        end
        if settings:readSetting("screensaver_type") == nil then settings:saveSetting("screensaver_type", "disable") end
        settings:delSetting(SAVED_KEY)
    else
        local saved = {}
        for _, key in ipairs(KEYS) do saved[key] = settings:readSetting(key) end
        settings:saveSetting(SAVED_KEY, saved)
        settings:saveSetting("screensaver_type", "document_cover")
        settings:saveSetting("screensaver_document_cover", image)
        -- The default "Sleeping" message box would sit across the lower half of the image.
        settings:saveSetting("screensaver_show_message", false)
    end
end

return M
