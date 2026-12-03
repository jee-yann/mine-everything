local rgb = Color3.fromRGB
local Ores = require(script.Parent.Ores)
local Config = require(script.Parent.GameConfig)
-- Power level N mines stone grade N (GameConfig.StoneGrades) and any ore with hardness N or less.
-- The Starcaller (level 14) mines everything down to the Starfall Crater, Starfall included. The
-- five levels above it are the deep picks, one for each rebirth layer's stone grade (15 to 19):
-- each needs that layer's rebirths (api.rebirthsFor) and a great deal of gold. They are the late
-- game's use for gold, and like the rest of the workshop they start again with every rebirth.
-- Power prices are listed one by one: each was tuned so a normal player spends a set time in
-- each region (minutes near the top, an hour or two at the bottom).
-- The workshop sells two things: the Pickaxe (this Power track) and the Backpack. Mining speed
-- comes with the pick (`swing`): there is no Speed upgrade to buy any more. Every pick cuts about
-- 11% faster than the one before, from 0.90 s per plain stone with the Field Pick to 0.20 s with
-- the Starcaller (the old top Speed level, which used to cost millions on its own), and the deep
-- picks go on getting faster at the same rate, down to 0.11 s with the Eternal Pick.
-- Capacity has a long curve so the workshop keeps paying out for months: early levels are cheap
-- and frequent, mid levels slow down, and the last levels are a long grind. Prices grow
-- geometrically from `base` by `growth`.
local swing = {}
local picks, slowest, starcallerSwing, starcallerLevel = 19, 0.9, 0.2, 14
for level = 1, picks do
	swing[level] = math.round(1000 * slowest * (starcallerSwing / slowest) ^ ((level - 1) / (starcallerLevel - 1))) / 1000
end
-- The retired Speed upgrade's curve (30 levels, 0.90 s to 0.20 s, prices 30 x 1.45^(L-1)): kept only
-- so old saves can be moved onto it and then refunded (Profile, progression 6).
local speedValues = {}
local speedLevels, fastest = 30, 0.2
for level = 1, speedLevels do
	speedValues[level] = math.round(1000 * slowest * (fastest / slowest) ^ ((level - 1) / (speedLevels - 1))) / 1000
end
-- Capacity: quadratic growth, 8 + 6(L-1) + 2(L-1)^2 slots (8, 16, 28, 44, 64 ... 3,284 at 40).
-- Capacity: 8 + 8(L-1) + 0.35(L-1)^2 slots, rounded: 8, 16, 25, 35, 46 ... 108 at 10, 286 at 20,
-- 852 at 40. Packs used to reach 3,284, so big that trips stopped mattering.
local capacityValues = {}
for level = 1, 40 do
	capacityValues[level] = math.round(8 + 8 * (level - 1) + 0.35 * (level - 1) ^ 2)
end
local upgrades = {
	Power = {
		label = "Pickaxe",
		values = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19 },
		-- Tuned with the crater's Starfall odds so a focused free player reaches the Starcaller Pick in
		-- about an hour and a half and finds their first Starfall in about two (a casual one in about
		-- three). The top pick was 6.8M before Starfall moved to the crater.
		-- Since Speed came with the pick and the early picks cost about a haul each, it comes sooner.
		-- The last five are the deep picks. A layer can't be mined without its pick, so each is priced
		-- at about what the layer above pays in half an hour to a few hours with no boosts (roughly 5M
		-- G an hour in the crater at Rebirth 2, up to 25M in the Astral Wastes at Rebirth 10): 201M
		-- for all five, a little over half of what the rest of the workshop asks of a run.
		-- The first is the first expedition's upgrade, 8 G: the starter pack's first sale pays for it.
		-- Hard Stone stops a new miner 27 blocks down, and that wall is where too many gave up.
		-- Each early pick costs about one haul with the pick before it (a pack that grows along the way;
		-- the haul model averages each pick's depths with ores it can't cut left in the wall): 8 G
		-- (the starter pack's first sale), then ~57 G a 16-slot haul in Iron Shelf, ~184 G a 25-slot
		-- one in Rustroot, ~500 G, ~1,000 G... From the Platinum Pick on, one or two hauls each.
		prices = { 8, 50, 160, 400, 900, 1950, 3300, 5700, 9000, 20000, 40000, 60000, 150000,
			3000000, 8000000, 20000000, 50000000, 120000000 },
		icon = "◆",
		color = rgb(255, 147, 100),
	},
	Capacity = {
		values = capacityValues,
		firstPrice = 8,
		base = 24,
		growth = 1.5,
		icon = "▣",
		color = rgb(137, 231, 142),
	},
}
-- Saves from before the long curves (progression 1) stored levels on the old, shorter tables.
-- They are moved to the first new level that is at least as good.
local legacy = {
	Speed = { 0.80, 0.64, 0.51, 0.40, 0.32, 0.25, 0.20, 0.16, 0.13, 0.11 },
	Capacity = { 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128 },
}
local api = {
	pickNames = {
		"Field Pick",
		"Copper Pick",
		"Iron Pick",
		"Gilded Pick",
		"Starfrost Pick",
		"Prismheart Pick",
		"Platinum Pick",
		"Obsidian Edge",
		"Rubyfang Pick",
		"Rimecrest Pick",
		"Cinderforged Pick",
		"Moonsilver Pick",
		"Adamant Pick",
		"Starcaller Pick",
		"Mantlebreaker Pick",
		"Crystalcleaver Pick",
		"Eclipse Edge",
		"Astral Pick",
		"Eternal Pick",
	},
	items = upgrades,
	order = { "Power", "Capacity" },
	-- Seconds per plain stone for each pick (Power level), before passes, skills and rebirths.
	swing = swing,
	-- The retired Speed upgrade: its levels' cut times, and what each level cost.
	retiredSpeed = speedValues,
}
function api.retiredSpeedPrice(level)
	return math.floor(30 * 1.45 ^ (level - 1) + 0.5)
end
-- The Starcaller's Power: the pick that cuts Starfall, and the last one every miner can buy.
api.starcaller = Ores.byName.Starfall.hardness
assert(
	#api.pickNames == #upgrades.Power.values and #upgrades.Power.values == #Config.StoneGrades,
	"one pick per stone grade"
)
assert(#upgrades.Power.prices == #upgrades.Power.values - 1, "one price per Power upgrade")

-- Saves from before the 30-level Speed curve (progression 2) held a level on the old 100-level one,
-- 0.8 * level^-0.301 seconds. They move to the first new level at least as fast.
function api.migrateSpeed(level)
	local old = 0.8 * math.clamp(level, 1, 100) ^ (-math.log(4) / math.log(100))
	for newLevel, value in speedValues do
		if value <= old + 1e-9 then return newLevel end
	end
	return #speedValues
end

-- The 100-level Speed curve and the bigger Capacity curve that progression 2 and 3 saves were on.
local oldSpeed, oldCapacity = {}, {}
for level = 1, 100 do
	oldSpeed[level] = 0.8 * level ^ (-math.log(4) / math.log(100))
end
for level = 1, 40 do
	oldCapacity[level] = 8 + 6 * (level - 1) + 2 * (level - 1) ^ 2
end

-- A save's Capacity level on the old curve moves to the first new level at least as roomy, or the top.
function api.migrateCapacity(level)
	local old = oldCapacity[math.clamp(level, 1, 40)]
	for newLevel, value in capacityValues do
		if value >= old then return newLevel end
	end
	return #capacityValues
end

function api.migrateLevel(key, level)
	local old = legacy[key] and legacy[key][level]
	if not old then
		return level
	end
	-- They moved onto the old long curves then (migrateSpeed and migrateCapacity take them on to today's).
	local values = if key == "Speed" then oldSpeed else oldCapacity
	for newLevel, value in values do
		if (key == "Speed" and value <= old) or (key == "Capacity" and value >= old) then
			return newLevel
		end
	end
	return #values
end

function api.price(key, level)
	local item = upgrades[key]
	if level >= #item.values then
		return nil
	end
	if item.prices then
		return item.prices[level]
	end
	if level == 1 and item.firstPrice then
		return item.firstPrice
	end
	return math.floor(item.base * item.growth ^ (level - 1) + 0.5)
end

-- Rebirths a miner needs to own level `level` of an upgrade: a pick for a rebirth layer's stone
-- grade asks for that layer's rebirths, so nobody buys a pick for rock they may not mine.
function api.rebirthsFor(key, level)
	local grade = key == "Power" and Config.StoneGrades[level]
	return if grade then Config.rebirthsAt(grade.depth) else 0
end

-- The first expedition's upgrade: the Copper Pick (Power 2), which the first sale pays for. `gold`
-- is kept for callers that pass it.
function api.onboardingPick(_gold)
	return "Power", api.price("Power", 1)
end

-- What a Power level opens up: its stone grade and the ores that first need it. Mystery ores
-- are counted, not named.
function api.unlocks(level)
	local names, secrets = {}, 0
	for _, ore in Ores.list do
		if not ore.host and ore.hardness == level then
			if ore.secret then
				secrets += 1
			else
				table.insert(names, ore.name)
			end
		end
	end
	if secrets > 0 then
		table.insert(names, if secrets == 1 then "a mystery ore" else secrets .. " mystery ores")
	end
	return Config.StoneGrades[level].name, names
end

-- Ways to say what a Power level opens up, longest first, so a narrow label can use the first
-- that fits: "Ruby, Mithril, Sapphire · Faultsteel Rock", then the ores alone, then "Ruby, Mithril +1".
function api.unlockTexts(level)
	local grade, names = api.unlocks(level)
	if #names == 0 then
		return { grade }
	end
	local texts = { table.concat(names, ", ") .. " · " .. grade, table.concat(names, ", ") }
	for keep = #names - 1, 1, -1 do
		table.insert(texts, table.concat(names, ", ", 1, keep) .. " +" .. #names - keep)
	end
	return texts
end
-- The same, as whole sentences for the Workshop: "Mines Copper · Hard Stone".
function api.benefitTexts(level)
	local texts = api.unlockTexts(level)
	local whole = {}
	for i, text in texts do whole[i] = "Mines " .. text end
	return whole
end

-- How much faster pick `level` swings than the pick before it, in percent (0 for the first).
function api.speedGain(level)
	if level <= 1 then return 0 end
	return math.round((swing[level - 1] / swing[level] - 1) * 100)
end

function api.describe(key, level)
	local v = upgrades[key].values[level]
	if key == "Capacity" then
		return v .. " block limit"
	end
	return string.format("%.2fs / stone · %s", swing[level], api.unlockTexts(level)[1])
end
-- How big the pack on a miner's back is drawn at a Capacity level. It grows with every level, a
-- little less each time, and never past packScaleTop: there the pack (1.62 studs wide and tall at
-- scale 1) is exactly as wide and tall as the default Roblox torso, 2 studs. It used to grow by the
-- same step every level and ended up bigger than the miner.
api.packScaleTop = 2 / 1.62
function api.packScale(level)
	local first = 0.785
	return api.packScaleTop - (api.packScaleTop - first) * 0.9 ^ (math.max(1, level) - 1)
end
return api
