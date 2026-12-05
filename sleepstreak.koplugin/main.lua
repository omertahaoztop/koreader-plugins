local Blitbuffer = require("ffi/blitbuffer")
local DataStorage = require("datastorage")
local Device = require("device")
local FileManagerBookInfo = require("apps/filemanager/filemanagerbookinfo")
local Font = require("ui/font")
local RenderImage = require("ui/renderimage")
local RenderText = require("ui/rendertext")
local SQ3 = require("lua-ljsqlite3/init")
local SpinWidget = require("ui/widget/spinwidget")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")
local St = require("sleepstreak_stats")
local T = require("sleepstreak_l10n").forLang(require("gettext").current_lang)
local Screen = Device.screen

local INK = Blitbuffer.ColorRGB32(20, 20, 20, 0xFF)
local MUTED = Blitbuffer.ColorRGB32(110, 110, 110, 0xFF)
local LINE = Blitbuffer.ColorRGB32(215, 215, 215, 0xFF)
local SHADOW = Blitbuffer.ColorRGB32(232, 232, 232, 0xFF)
local DEFAULT_ACCENT = { 196, 92, 40 }
local DAY_NAMES = { T("Mo"), T("Tu"), T("We"), T("Th"), T("Fr"), T("Sa"), T("Su") }
local DEBOUNCE_S = 3
local MIN_INTERVAL_S = 60
local MIN_DAY_SEC = 5 * 60
local GOAL_KEY = "sleepstreak_goal_min"
local Toggle = require("sleepstreak_toggle")
local DB_PATH = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
-- The layout is drawn for a 1264x1680 canvas and scaled to the screen.
local BASE_W, BASE_H = 1264, 1680

local function outputPath()
    -- On Android the system draws the sleep screen, so the image goes where gallery pickers can see it.
    if Device:isAndroid() then
        return require("android").getExternalStoragePath() .. "/Pictures/KOReader/sleepstreak.png"
    end
    return DataStorage:getDataDir() .. "/sleepstreak.png"
end

local function canvas()
    local w, h = Screen:getWidth(), Screen:getHeight()
    if w > h then w, h = h, w end
    return w, h, math.min(w / BASE_W, h / BASE_H)
end

local function face(name, px)
    -- getFace scales by DPI; dividing it back out gives exact pixel sizes on the canvas.
    return Font:getFace(name, px * 1000 / Screen:scaleBySize(1000))
end

local function textWidth(f, text)
    return RenderText:sizeUtf8Text(0, false, f, text, true, false).x
end

local function drawText(bb, x, baseline, f, text, color)
    RenderText:renderUtf8Text(bb, math.floor(x), math.floor(baseline), f, text, true, false, color)
end

local function drawCentered(bb, w, baseline, f, text, color, max_w)
    if textWidth(f, text) > max_w then
        text = RenderText:truncateTextByWidth(text, f, max_w, true, false)
    end
    drawText(bb, (w - textWidth(f, text)) / 2, baseline, f, text, color)
end

local function accentFrom(cover)
    local w, h = cover:getWidth(), cover:getHeight()
    local bins = {}
    local best
    for j = 0, 59 do
        for i = 0, 39 do
            local c = cover:getPixel(math.floor((i + 0.5) * w / 40), math.floor((j + 0.5) * h / 60)):getColorRGB32()
            local key = math.floor(c.r / 16) * 256 + math.floor(c.g / 16) * 16 + math.floor(c.b / 16)
            local bin = bins[key]
            if not bin then
                bin = { n = 0, r = 0, g = 0, b = 0 }
                bins[key] = bin
            end
            bin.n, bin.r, bin.g, bin.b = bin.n + 1, bin.r + c.r, bin.g + c.g, bin.b + c.b
            if not best or bin.n > best.n then best = bin end
        end
    end
    local r, g, b = best.r / best.n, best.g / best.n, best.b / best.n
    if math.max(r, g, b) - math.min(r, g, b) < 40 then
        r, g, b = DEFAULT_ACCENT[1], DEFAULT_ACCENT[2], DEFAULT_ACCENT[3]
    end
    -- Color e-ink washes colors out, so the accent is darkened a little.
    return { math.floor(r * 0.85), math.floor(g * 0.75), math.floor(b * 0.7) }
end

local function rgb(c, mix_white)
    local m = mix_white or 0
    return Blitbuffer.ColorRGB32(
        math.floor(c[1] + (255 - c[1]) * m),
        math.floor(c[2] + (255 - c[2]) * m),
        math.floor(c[3] + (255 - c[3]) * m), 0xFF)
end

local SleepStreak = WidgetContainer:extend{
    name = "sleepstreak",
    is_doc_only = true,
}

function SleepStreak:init()
    self.goal_min = G_reader_settings:readSetting(GOAL_KEY, 15)
    self.last_render = 0
    self.render_task = function() self:render() end
    self.ui.menu:registerToMainMenu(self)
end

local function usedBySleepScreen()
    return Toggle.isOn(G_reader_settings, outputPath())
end

local function toggleSleepScreen()
    Toggle.toggle(G_reader_settings, outputPath())
end

function SleepStreak:addToMainMenu(menu_items)
    local items = {
        {
            text_func = function() return string.format(T("Daily goal: %d min"), self.goal_min) end,
            keep_menu_open = true,
            callback = function(touchmenu_instance)
                UIManager:show(SpinWidget:new{
                    title_text = T("Daily reading goal"),
                    value = self.goal_min,
                    value_min = 5,
                    value_max = 120,
                    value_step = 5,
                    unit = T("min"),
                    default_value = 15,
                    callback = function(spin)
                        self.goal_min = spin.value
                        G_reader_settings:saveSetting(GOAL_KEY, self.goal_min)
                        touchmenu_instance:updateItems()
                        self:render()
                    end,
                })
            end,
        },
        {
            text = T("Update now"),
            callback = function() self:render() end,
        },
    }
    if not Device:supportsScreensaver() then
        items[#items + 1] = {
            text = T("Where is the image?"),
            keep_menu_open = true,
            callback = function()
                UIManager:show(require("ui/widget/infomessage"):new{
                    text = outputPath() .. "\n\n" .. T("Set this file as your device's sleep or lock screen image."),
                })
            end,
        }
    else
        items[#items + 1] = {
            text = T("Use as KOReader sleep screen"),
            checked_func = usedBySleepScreen,
            callback = function()
                toggleSleepScreen()
                self:render()
            end,
        }
    end
    menu_items.sleepstreak = {
        text = T("Sleep streak"),
        sorting_hint = "tools",
        sub_item_table = items,
    }
end

function SleepStreak:onReaderReady()
    -- Background cleanup wipes a color cover to white; the sleep screen needs the original.
    local conf = self.ui.document.configurable
    local cleanup = conf and conf.background_cleanup
    if cleanup then conf.background_cleanup = 0 end
    local cover = FileManagerBookInfo:getCoverImage(self.ui.document)
    if cleanup then conf.background_cleanup = cleanup end
    if cover then
        self.accent = accentFrom(cover)
        local _, _, k = canvas()
        local s = math.min(560 * k / cover:getWidth(), 760 * k / cover:getHeight())
        self.cover = RenderImage:scaleBlitBuffer(cover, math.floor(cover:getWidth() * s), math.floor(cover:getHeight() * s), true)
    else
        self.accent = DEFAULT_ACCENT
    end
    self:schedule()
end

function SleepStreak:onPageUpdate()
    self:schedule()
end

function SleepStreak:onCloseDocument()
    UIManager:unschedule(self.render_task)
    self:render()
    if self.cover then
        self.cover:free()
        self.cover = nil
    end
end

-- The sleep screen is drawn the moment the device starts to sleep, so the image must already be fresh by then.
function SleepStreak:schedule()
    UIManager:unschedule(self.render_task)
    local wait = math.max(DEBOUNCE_S, self.last_render + MIN_INTERVAL_S - os.time())
    UIManager:scheduleIn(wait, self.render_task)
end

function SleepStreak:dailySeconds()
    if self.ui.statistics and self.ui.statistics.insertDB then
        self.ui.statistics:insertDB()
    end
    local days = {}
    if lfs.attributes(DB_PATH, "mode") ~= "file" then return days end
    local conn = SQ3.open(DB_PATH)
    local ok, res = pcall(conn.exec, conn, string.format([[
        SELECT date(start_time, 'unixepoch', 'localtime'), sum(duration)
        FROM page_stat_data WHERE start_time >= %d GROUP BY 1;]], os.time() - 400 * 86400))
    conn:close()
    if ok and res then
        for i = 1, #res[1] do
            days[res[1][i]] = tonumber(res[2][i])
        end
    elseif not ok then
        logger.warn("sleepstreak: statistics query failed", res)
    end
    return days
end

function SleepStreak:bookInfo()
    local props = self.ui.doc_props or {}
    local title = props.display_title or ""
    local author = props.authors
    if not author or author == "" then
        local a, t = title:match("^(.-)%s+%-%s+(.+)$")
        if a then author, title = a, t end
    end
    if author then author = author:gsub("\n", ", ") end
    return title, author
end

function SleepStreak:render()
    if not self.ui.document then return end
    self.last_render = os.time()

    local W, H, k = canvas()
    local function px(v) return math.floor(v * k + 0.5) end

    local days = self:dailySeconds()
    local today = St.noonOf(os.time())
    local today_sec = days[St.dayKey(today)] or 0
    local goal_sec = self.goal_min * 60
    local accent = self.accent or DEFAULT_ACCENT

    local bb = Blitbuffer.new(W, H, Blitbuffer.TYPE_BBRGB24)
    bb:fill(Blitbuffer.COLOR_WHITE)

    local y = px(150)
    if self.cover then
        local cw, ch = self.cover:getWidth(), self.cover:getHeight()
        local cx = math.floor((W - cw) / 2)
        bb:paintRectRGB32(cx + px(14), y + px(14), cw, ch, SHADOW)
        bb:blitFrom(self.cover, cx, y, 0, 0, cw, ch)
        bb:paintBorder(cx - 2, y - 2, cw + 4, ch + 4, 2, INK)
        y = y + ch
    end

    local title, author = self:bookInfo()
    local max_w = W - px(160)
    y = y + px(70)
    drawCentered(bb, W, y + px(70), face("NotoSerif-Bold.ttf", px(66)), title, INK, max_w)
    y = y + px(92)
    if author then
        drawCentered(bb, W, y + px(38), face("NotoSans-Regular.ttf", px(36)), author, MUTED, max_w)
    end

    y = y + px(110)
    local bar_w, bar_h = px(820), px(16)
    local bx = math.floor((W - bar_w) / 2)
    local page, pages = self.ui:getCurrentPage(), self.ui.document:getPageCount()
    local pct = pages > 0 and page / pages or 0
    bb:paintRoundedRectRGB32(bx, y, bar_w, bar_h, LINE, math.floor(bar_h / 2))
    bb:paintRoundedRectRGB32(bx, y, math.max(bar_h, math.floor(bar_w * pct)), bar_h, rgb(accent), math.floor(bar_h / 2))
    y = y + px(40)
    local small = face("NotoSans-Regular.ttf", px(32))
    drawText(bb, bx, y + px(34), small, string.format(T("Page %d / %d"), page, pages), INK)
    local pct_text = string.format(T("%d%%"), math.max(1, math.floor(pct * 100 + 0.5)))
    drawText(bb, bx + bar_w - textWidth(small, pct_text), y + px(34), small, pct_text, INK)

    y = y + px(120)
    local gap = bar_w / 6
    local r = px(30)
    local label = face("NotoSans-Regular.ttf", px(28))
    for i, t in ipairs(St.weekDays(today)) do
        local sec = days[St.dayKey(t)] or 0
        local x = math.floor(bx + (i - 1) * gap)
        if sec >= goal_sec then
            bb:paintCircle(x, y, r, rgb(accent))
        elseif sec >= MIN_DAY_SEC then
            bb:paintCircle(x, y, r, rgb(accent, 0.55))
        else
            bb:paintCircle(x, y, r, LINE, px(4))
        end
        if St.dayKey(t) == St.dayKey(today) then
            bb:paintCircle(x, y, r + px(10), INK, px(3))
        end
        local name = DAY_NAMES[i]
        drawText(bb, x - textWidth(label, name) / 2, y + r + px(48), label, name, MUTED)
    end

    y = y + px(150)
    local stat = face("NotoSans-Bold.ttf", px(38))
    local today_min = math.floor(today_sec / 60)
    local right = today_sec >= goal_sec
        and string.format(T("Today %d min, goal reached"), today_min)
        or string.format(T("Today %d / %d min"), today_min, self.goal_min)
    drawText(bb, bx, y + px(40), stat, string.format(T("%d-day streak"), St.streak(days, today, MIN_DAY_SEC)), INK)
    drawText(bb, bx + bar_w - textWidth(stat, right), y + px(40), stat, right, INK)

    local path = outputPath()
    util.makePath(path:match("^(.*)/"))
    local ok, err = bb:writeToFile(path, "png")
    bb:free()
    if not ok then
        logger.warn("sleepstreak: cannot write", path, err)
    end
end

return SleepStreak
