--!strict
-- Server-wide events. The weekend event doubles mining XP and luck from Friday 20:00 to Monday 04:00
-- UTC, which covers Friday afternoon to Sunday evening in the Americas and Saturday to Monday in
-- Australia and New Zealand, when most players are free. It stacks with passes, potions and Server
-- Luck (still under Bonuses.maxLuck). Set the ReplicatedStorage attribute "EventOverride" to "on" or
-- "off" to force it (for a launch, a promo or testing); nil follows the calendar.
local E = {}

E.weekend = { name = "Weekend Rush", xp = 2, luck = 2, from = { day = 6, hour = 20 }, to = { day = 2, hour = 4 } }

-- Hours into the week (Sunday 00:00 UTC = 0) for os.date's wday (1 = Sunday) and hour.
local function weekHour(day: number, hour: number): number
	return (day - 1) * 24 + hour
end

-- Whether the weekend event is on at server time `now` (seconds).
function E.weekendOn(now: number): boolean
	local override = game:GetService("ReplicatedStorage"):GetAttribute("EventOverride")
	if override == "on" then return true elseif override == "off" then return false end
	-- The automated play tests (tests/run_play.py) need the same numbers whatever day they run.
	if game:GetService("ReplicatedStorage"):GetAttribute("MiningTestMode") then return false end
	local t = os.date("!*t", math.floor(now)) :: any
	local h = weekHour(t.wday, t.hour) + t.min / 60
	local from, to = weekHour(E.weekend.from.day, E.weekend.from.hour), weekHour(E.weekend.to.day, E.weekend.to.hour)
	-- The window wraps past Sunday midnight.
	return h >= from or h < to
end

function E.xp(now: number): number
	return if E.weekendOn(now) then E.weekend.xp else 1
end

function E.luck(now: number): number
	return if E.weekendOn(now) then E.weekend.luck else 1
end

return E
