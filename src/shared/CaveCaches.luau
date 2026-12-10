-- What a lost miner's chest in a cave holds (server/CaveDetails puts them at the ends of the old winding
-- passages and now and then on a big cave's floor). Opening one spins a reel (client/CacheReel) that
-- settles on one reward the server has already rolled: gold, mining XP or a field supply
-- (Shared.Materials), the gold and XP growing with depth and the better supplies only found deeper.
-- The reel's tiles are drawn from the same list by the same weights, so it looks like the odds.
local Materials = require(script.Parent.Materials)
local Caches = {}

-- Each reward: its kind ("gold", "xp" or "supply"), how likely it is (`weight`), and for a supply its
-- id and the first row it can turn up on (`from`); a `big` one is worth several times more.
Caches.pool = {
	{ kind = "gold", weight = 28 },
	{ kind = "gold", big = true, weight = 5 },
	{ kind = "xp", weight = 24 },
	{ kind = "xp", big = true, weight = 5 },
	{ kind = "supply", id = "Flare", weight = 7, from = 0 },
	{ kind = "supply", id = "PowderCharge", weight = 6, from = 0 },
	{ kind = "supply", id = "Firework", weight = 5, from = 0 },
	{ kind = "supply", id = "Lantern", weight = 4, from = 0 },
	{ kind = "supply", id = "Rope", weight = 4, from = 27 },
	{ kind = "supply", id = "Ping", weight = 4, from = 60 },
	{ kind = "supply", id = "EmberTea", weight = 3, from = 90 },
	{ kind = "supply", id = "ScholarDraught", weight = 3, from = 90 },
	{ kind = "supply", id = "Dynamite", weight = 3, from = 140 },
	{ kind = "supply", id = "GildingWash", weight = 2, from = 140 },
	{ kind = "supply", id = "DowserDraught", weight = 2, from = 185 },
	{ kind = "supply", id = "FrostSalve", weight = 2, from = 260 },
}
for i, entry in Caches.pool do
	entry.index = i
	if entry.kind == "supply" then
		assert(Materials.supplies[entry.id], "CaveCaches: unknown supply " .. entry.id)
	end
end

-- The rewards a chest `depth` rows down can hold.
function Caches.choices(depth)
	local list = {}
	for _, entry in Caches.pool do
		if entry.kind ~= "supply" or depth >= entry.from then table.insert(list, entry) end
	end
	return list
end

-- How much of a gold or XP reward a chest `depth` rows down gives (1 for a supply).
function Caches.amount(entry, depth)
	local tier = math.floor(depth / 10)
	if entry.kind == "gold" then
		return (25 + 5 * tier) * (if entry.big then 5 else 1)
	elseif entry.kind == "xp" then
		return (15 + 4 * tier) * (if entry.big then 5 else 1)
	end
	return 1
end

-- Picks a reward for a chest `depth` rows down, by weight. `rng` is a Random.
function Caches.roll(depth, rng)
	local list = Caches.choices(depth)
	local total = 0
	for _, entry in list do total += entry.weight end
	local pick = rng:NextNumber() * total
	for _, entry in list do
		pick -= entry.weight
		if pick <= 0 then return entry end
	end
	return list[#list]
end

-- A reward's name and amount in words.
function Caches.label(entry, amount)
	if entry.kind == "gold" then return "+" .. amount .. " G" end
	if entry.kind == "xp" then return "+" .. amount .. " XP" end
	return Materials.supplies[entry.id].name
end

return Caches
