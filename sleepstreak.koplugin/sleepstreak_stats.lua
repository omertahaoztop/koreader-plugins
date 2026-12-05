local M = {}

local DAY = 86400

-- Stepping back whole days from noon stays inside the right date across daylight saving changes.
function M.noonOf(t)
    local d = os.date("*t", t)
    return os.time({ year = d.year, month = d.month, day = d.day, hour = 12 })
end

function M.dayKey(t)
    return os.date("%Y-%m-%d", t)
end

-- days maps dayKey to seconds read; a day counts once it reaches min_sec.
function M.streak(days, today, min_sec)
    local count, t = 0, today
    if (days[M.dayKey(t)] or 0) < min_sec then t = t - DAY end
    while (days[M.dayKey(t)] or 0) >= min_sec do
        count = count + 1
        t = t - DAY
    end
    return count
end

-- Monday to Sunday of the week holding today, each at noon.
function M.weekDays(today)
    local wday = os.date("*t", today).wday
    local monday = today - ((wday + 5) % 7) * DAY
    local week = {}
    for i = 0, 6 do week[#week + 1] = M.noonOf(monday + i * DAY) end
    return week
end

return M
