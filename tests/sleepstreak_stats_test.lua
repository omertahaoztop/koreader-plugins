package.path = "sleepstreak.koplugin/?.lua;" .. package.path

local St = require("sleepstreak_stats")

local today = St.noonOf(os.time({ year = 2026, month = 12, day = 10, hour = 21 }))
local function key(days_back) return St.dayKey(today - days_back * 86400) end

assert(St.dayKey(today) == "2026-12-10")
assert(os.date("*t", today).hour == 12)

local MIN = 300
assert(St.streak({}, today, MIN) == 0)
assert(St.streak({ [key(0)] = 600, [key(1)] = 600, [key(2)] = 600 }, today, MIN) == 3)
-- Today not read yet keeps yesterday's streak alive.
assert(St.streak({ [key(1)] = 600, [key(2)] = 600 }, today, MIN) == 2)
assert(St.streak({ [key(0)] = 100, [key(1)] = 600 }, today, MIN) == 1)
assert(St.streak({ [key(0)] = 600, [key(2)] = 600 }, today, MIN) == 1)

-- 2026-12-10 is a Thursday, so the week starts on Monday the 7th.
local week = St.weekDays(today)
assert(#week == 7)
assert(St.dayKey(week[1]) == "2026-12-07")
assert(St.dayKey(week[7]) == "2026-12-13")
local sunday = St.noonOf(os.time({ year = 2026, month = 12, day = 13, hour = 9 }))
assert(St.dayKey(St.weekDays(sunday)[1]) == "2026-12-07")

-- Crossing the end of daylight saving time must not skip or repeat a day.
local dst = St.noonOf(os.time({ year = 2026, month = 11, day = 2, hour = 12 }))
local keys = {}
for i = 0, 3 do keys[#keys + 1] = St.dayKey(dst - i * 86400) end
assert(keys[1] ~= keys[2] and keys[2] ~= keys[3] and keys[3] ~= keys[4])

print("ok")
