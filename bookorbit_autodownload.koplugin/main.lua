local InfoMessage = require("ui/widget/infomessage")
local NetworkMgr = require("ui/network/manager")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")
local Select = require("autodl_select")
local Scan = require("autodl_scan")
local T = require("autodl_l10n").forLang(require("gettext").current_lang)

local SETTINGS_KEY = "bookorbit_autodownload"
local AUTO_INTERVAL = 600
local AUTO_LIMIT = 10
local PAGE_SIZE = 50
local POLL_STEP = 5
local POLL_TRIES = 12

-- Reader and file manager each get their own instance, the guard must span both.
local running = false

local AutoDownload = WidgetContainer:extend{
    name = "bookorbit_autodownload",
    is_doc_only = false,
}

local function notify(text)
    UIManager:show(InfoMessage:new{ text = text, timeout = 4 })
end

local function exists(path)
    return lfs.attributes(path, "mode") ~= nil
end

local function settings()
    local s = G_reader_settings:readSetting(SETTINGS_KEY)
    if type(s) ~= "table" then
        s = { enabled = false }
        G_reader_settings:saveSetting(SETTINGS_KEY, s)
    end
    s.failed = s.failed or {}
    return s
end

local function saveSettings(s)
    G_reader_settings:saveSetting(SETTINGS_KEY, s)
end

function AutoDownload:init()
    self.ui.menu:registerToMainMenu(self)
    self.auto_task = function() self:autoTick() end
    self:armAuto(20)
end

function AutoDownload:bookorbit()
    local bo = self.ui and self.ui.bookorbit
    if not (bo and Select.compatible(bo.PLUGIN_VERSION)) then return nil end
    for _, method in ipairs({ "isLoggedIn", "newClient", "runInSyncCoroutine", "getSyncCoordinator" }) do
        if type(bo[method]) ~= "function" then return nil end
    end
    return bo
end

-- Some devices (Android, for one) bring Wi-Fi back on their own after wake and KOReader broadcasts nothing then, so wait for the link here.
function AutoDownload:armAuto(delay)
    self.auto_tries = 0
    UIManager:unschedule(self.auto_task)
    UIManager:scheduleIn(delay, self.auto_task)
end

function AutoDownload:autoTick()
    local bo = self:bookorbit()
    local waiting = not NetworkMgr:isConnected()
        or (bo and (bo:getSyncCoordinator():isBusy() or bo.catalog_browser ~= nil))
    if waiting then
        self.auto_tries = self.auto_tries + 1
        if self.auto_tries < POLL_TRIES then UIManager:scheduleIn(POLL_STEP, self.auto_task) end
        return
    end
    self:run(false)
end

function AutoDownload:onResume()
    self:armAuto(POLL_STEP)
end

function AutoDownload:onNetworkConnected()
    self:armAuto(3)
end

function AutoDownload:onSuspend()
    UIManager:unschedule(self.auto_task)
end

function AutoDownload:onCloseWidget()
    UIManager:unschedule(self.auto_task)
end

function AutoDownload:run(manual)
    local s = settings()
    if not manual and not s.enabled then return end
    if running then
        if manual then notify(T("A check is already running.")) end
        return
    end
    local bo = self:bookorbit()
    if not bo then
        if manual then notify(T("BookOrbit plugin missing or unsupported.")) end
        return
    end
    if not bo:isLoggedIn() then
        if manual then notify(T("Not signed in to BookOrbit.")) end
        return
    end
    if not manual and not Select.shouldAutoRun(os.time(), s.last_check, AUTO_INTERVAL) then return end
    if manual and not NetworkMgr:isConnected() then
        notify(T("No network connection."))
        return
    end

    local ok_setup, client, root = pcall(function()
        return bo:newClient(), require("bookorbit_download_root").get()
    end)
    if not ok_setup or not client or not root then
        logger.err("bookorbit_autodownload: setup failed, client or download root missing", tostring(ok_setup))
        if manual then notify(T("Check failed, see the log.")) end
        return
    end

    s.last_check = os.time()
    saveSettings(s)
    running = true
    local opts = { limit = not manual and AUTO_LIMIT or nil, failed = not manual and s.failed or nil }
    logger.info("bookorbit_autodownload: check started", manual and "manual" or "auto", root)
    bo:runInSyncCoroutine(function()
        local ok, titles, failed, problem = pcall(self.check, self, client, root, opts, s)
        running = false
        saveSettings(s)
        if not ok then
            logger.err("bookorbit_autodownload: check crashed", titles)
            if manual then notify(T("Check failed, see the log.")) end
            return
        end
        logger.info("bookorbit_autodownload: check finished, downloaded", #titles, "failed", failed, "problem", problem)
        local text = Select.summary(T, titles, failed, manual, problem)
        if text then notify(text) end
        if #titles > 0 then self:refreshFileManager() end
    end)
end

function AutoDownload:fetchManifest(client)
    local items, cursor, restarted = {}, nil, false
    while true do
        local body, err = client:catalogManifest({ size = PAGE_SIZE, cursor = cursor })
        if not body then return nil, err end
        -- The server rejects a cursor it no longer honours; one fresh walk is enough.
        if body.restartRequired == true then
            -- One fresh walk is enough; a second rejection means the server will not serve this listing.
            if restarted then return nil, "cursor_rejected" end
            restarted, items, cursor = true, {}, nil
        else
            for _, item in ipairs(body.items or {}) do items[#items + 1] = item end
            if body.hasNext ~= true or body.nextCursor == nil then return items end
            cursor = body.nextCursor
        end
    end
end

local function recordFailure(s, file)
    local key = tostring(file.id)
    local entry = s.failed[key]
    if not entry or entry.hash ~= file.fileHash then entry = { hash = file.fileHash, count = 0 } end
    entry.count = entry.count + 1
    s.failed[key] = entry
end

function AutoDownload:check(client, root, opts, s)
    Scan.removeOwnTempFiles(root)
    local hashes, bad_dir = Scan.localHashes(root)
    if not hashes then
        logger.warn("bookorbit_autodownload: cannot list", bad_dir)
        return {}, 0, "storage"
    end
    local items, err = self:fetchManifest(client)
    if not items then
        logger.warn("bookorbit_autodownload: manifest failed", err)
        return {}, 0, "server"
    end
    local plan, skipped = Select.planDownloads(items, hashes, root, exists, opts)
    for _, skip in ipairs(skipped) do
        logger.info("bookorbit_autodownload: skipped", skip.book_id, skip.reason, skip.title)
    end
    local titles, failed = {}, 0
    for _, entry in ipairs(plan) do
        local file = entry.file
        local dir = (util.splitFilePathName(entry.dest))
        util.makePath(dir)
        local temp_path = dir .. "/" .. Select.tempName(file.id)
        local result, derr = client:downloadCatalogFile(file.id, entry.dest, {
            publish = "parent",
            hash = "partial_md5",
            expected_bytes = file.sizeBytes,
            temp_path = temp_path,
        })
        -- Something may have appeared at the destination meanwhile, and shared storage compares names without case.
        local dest = Select.uniqueDest(entry.dest, exists)
        if type(result) ~= "table" or not result.temp_path then
            failed = failed + 1
            logger.warn("bookorbit_autodownload: download failed", entry.book_id, derr)
            -- A dropped network would fail every remaining book and must not count as a broken file.
            if Select.isContentFailure(derr) then
                recordFailure(s, file)
            elseif not NetworkMgr:isConnected() then
                logger.info("bookorbit_autodownload: connection lost, stopping the run")
                break
            end
        elseif result.hash ~= file.fileHash then
            failed = failed + 1
            recordFailure(s, file)
            os.remove(result.temp_path)
            logger.warn("bookorbit_autodownload: hash mismatch", entry.book_id, result.hash, file.fileHash)
        elseif not os.rename(result.temp_path, dest) then
            failed = failed + 1
            recordFailure(s, file)
            os.remove(result.temp_path)
            logger.warn("bookorbit_autodownload: rename failed", dest)
        else
            s.failed[tostring(file.id)] = nil
            titles[#titles + 1] = entry.title or dest
            logger.info("bookorbit_autodownload: downloaded", entry.book_id, dest)
        end
    end
    return titles, failed, nil
end

function AutoDownload:refreshFileManager()
    local FileManager = require("apps/filemanager/filemanager")
    if FileManager.instance then FileManager.instance:onRefresh() end
end

function AutoDownload:addToMainMenu(menu_items)
    menu_items.bookorbit_autodownload = {
        text = T("BookOrbit auto-download"),
        sorting_hint = "tools",
        sub_item_table = {
            {
                text = T("Enabled"),
                checked_func = function() return settings().enabled == true end,
                callback = function()
                    local s = settings()
                    s.enabled = not s.enabled
                    saveSettings(s)
                end,
            },
            {
                text = T("Check now"),
                keep_menu_open = true,
                callback = function(touchmenu_instance)
                    self:run(true)
                    touchmenu_instance:updateItems()
                end,
            },
            {
                text_func = function()
                    if not self:bookorbit() then return T("BookOrbit plugin missing or unsupported") end
                    local last = settings().last_check
                    if not last then return T("Last check: never") end
                    local fmt = os.date("%Y%m%d", last) == os.date("%Y%m%d") and T("%H:%M") or T("%b %d, %H:%M")
                    return string.format(T("Last check: %s"), os.date(fmt, last))
                end,
                enabled_func = function() return false end,
            },
        },
    }
end

return AutoDownload
