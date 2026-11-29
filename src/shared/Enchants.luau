-- Enchanting: powers rolled onto the pick at the Enchanting Altar. This module is the shared
-- rules; the server decides everything (Profile.enchantRoll, server/Enchanting), and the client
-- reads the same tables to show them.
--
-- Essence is the currency. It comes from offering the mine's mystery ores and the rebirth layers'
-- ores at the altar instead of selling them (`essence` below), never from Robux. A roll costs
-- `rollCost` Essence and gives one random power, by rarity (`rarities`). One of the rebirth layers'
-- signature ores can be offered whole instead, for a roll that starts at a higher rarity
-- (`offerings`). The miner then keeps the new power or the one already in the slot.
--
-- Balance. A power's worth is the extra blocks it breaks per cut by hand: about +0.3 for Common,
-- +0.5 Rare, +0.8 Epic, +1.2 Legendary, +2 Mythic and +3 Divine. Plain rock a power breaks
-- crumbles (it gives nothing and takes no pack space); ore goes to the pack while there is room and
-- stays in the wall when there is none. A power never breaks Starfall, a block the pick is too
-- weak for, or rock in a rebirth layer the miner hasn't opened, so rebirths keep their pace.
local Enchants = {}
local rgb = Color3.fromRGB

Enchants.rollCost = 25
-- After this many rolls in a row below Legendary, the next roll is Legendary or better.
Enchants.pityAt = 50
-- Rebirths needed for each slot. A pick never holds two powers of one family.
Enchants.slots = { 0, 2 }

-- Chances are percent and add to 100.
Enchants.rarities = {
	{ name = "Common", chance = 45, color = rgb(214, 220, 235) },
	{ name = "Rare", chance = 30, color = rgb(90, 190, 255) },
	{ name = "Epic", chance = 16, color = rgb(200, 130, 255) },
	{ name = "Legendary", chance = 6.5, color = rgb(255, 196, 60) },
	{ name = "Mythic", chance = 2.2, color = rgb(255, 96, 130) },
	{ name = "Divine", chance = 0.3, color = rgb(255, 226, 120) },
}
Enchants.rank = {}
for i, rarity in Enchants.rarities do
	Enchants.rank[rarity.name] = i
end
Enchants.pityRank = Enchants.rank.Legendary

-- Essence for offering one of each ore. The mystery ores are the mid game's source; the rebirth
-- layers pay far more.
Enchants.essence = {
	Sunstone = 5,
	Amethyst = 3,
	Lumenite = 5,
	Emberglass = 4,
	Resonite = 15,
	Voidshard = 30,
	Duskiron = 2,
	Magmacore = 60,
	Prismheart = 200,
	Eclipsite = 500,
	Astralite = 2500,
	Eternium = 25000,
}
-- Listed in this order at the altar.
Enchants.essenceOrder = { "Sunstone", "Amethyst", "Lumenite", "Emberglass", "Resonite", "Voidshard", "Duskiron",
	"Magmacore", "Prismheart", "Eclipsite", "Astralite", "Eternium" }

-- One of these ores, offered whole, pays for a roll that can't come up below `min`. `chances`
-- replaces the usual odds among the rarities it lists.
Enchants.offerings = {
	Magmacore = { min = "Epic" },
	Prismheart = { min = "Legendary" },
	Eclipsite = { min = "Mythic" },
	Astralite = { min = "Mythic", chances = { Mythic = 75, Divine = 25 } },
	Eternium = { min = "Divine" },
}

-- Families: what a power does. `text` describes one power of the family, `about` the family as a
-- whole and `short` one power's numbers alone, for the list of every power on the Enchanting card.
local families = {
	cleave = {
		name = "Cleave",
		about = "A cut may break a 2×2",
		short = function(e) return e.chance .. "% chance" end,
		text = function(e) return string.format("%d%% chance a cut breaks a 2×2", e.chance) end,
	},
	bore = {
		name = "Bore",
		about = "A cut may also break the blocks behind it",
		short = function(e) return string.format("%d%% · %d deep", e.chance, e.depth) end,
		text = function(e)
			return string.format("%d%% chance a cut also breaks the %s behind it", e.chance,
				if e.depth == 1 then "block" else e.depth .. " blocks")
		end,
	},
	quake = {
		name = "Quake",
		about = "A cut may break a 3×3",
		short = function(e) return e.chance .. "% chance" end,
		text = function(e) return string.format("%d%% chance a cut breaks a 3×3", e.chance) end,
	},
	nova = {
		name = "Nova",
		about = "Every so many cuts, a blast breaks all the rock around",
		short = function(e) return string.format("every %d · reach %g", e.every, e.radius) end,
		text = function(e) return string.format("Every %d cuts, breaks every block within %g blocks", e.every, e.radius) end,
	},
	lodestone = {
		name = "Lodestone",
		about = "Mining an ore pulls in more of it from nearby",
		short = function(e) return string.format("%d more · reach %d", e.count, e.radius) end,
		text = function(e)
			return string.format("Mining an ore pulls in up to %d more of it from %d blocks around", e.count, e.radius)
		end,
	},
	bounty = {
		name = "Bounty",
		about = "An ore you cut may give one more",
		short = function(e) return e.chance .. "% chance" end,
		text = function(e) return string.format("%d%% chance an ore you cut gives one more", e.chance) end,
	},
	swift = {
		name = "Swift",
		about = "The pick cuts faster",
		short = function(e) return "+" .. e.speed .. "% speed" end,
		text = function(e) return string.format("The pick cuts %d%% faster", e.speed) end,
	},
	attune = {
		name = "Attune",
		about = "An ore you cut may also give 1 Essence",
		short = function(e) return e.chance .. "% chance" end,
		text = function(e) return string.format("%d%% chance an ore you cut also gives 1 Essence", e.chance) end,
	},
}
Enchants.families = families
-- Listed in this order on the card.
Enchants.familyOrder = { "cleave", "bore", "quake", "nova", "lodestone", "bounty", "swift", "attune" }

local numerals = { "I", "II", "III", "IV", "V" }
Enchants.list, Enchants.byId, Enchants.byRarity = {}, {}, {}
local function power(family, tier, rarity, fields, name)
	local entry = fields
	entry.family, entry.tier, entry.rarity = family, tier, rarity
	entry.id = family .. tier
	entry.name = name or (families[family].name .. " " .. numerals[tier])
	entry.detail = families[family].text(entry)
	entry.short = families[family].short(entry)
	entry.color = Enchants.rarities[Enchants.rank[rarity]].color
	table.insert(Enchants.list, entry)
	Enchants.byId[entry.id] = entry
	Enchants.byRarity[rarity] = Enchants.byRarity[rarity] or {}
	table.insert(Enchants.byRarity[rarity], entry)
end
power("cleave", 1, "Common", { chance = 10 })
power("cleave", 2, "Rare", { chance = 15 })
power("cleave", 3, "Epic", { chance = 25 })
power("bore", 1, "Common", { chance = 25, depth = 1 })
power("bore", 2, "Rare", { chance = 25, depth = 2 })
power("bore", 3, "Epic", { chance = 30, depth = 3 })
power("bounty", 1, "Common", { chance = 6 })
power("bounty", 2, "Rare", { chance = 10 })
power("bounty", 3, "Epic", { chance = 16 })
power("bounty", 4, "Legendary", { chance = 25 })
power("swift", 1, "Common", { speed = 5 })
power("swift", 2, "Rare", { speed = 8 })
power("swift", 3, "Epic", { speed = 12 })
power("swift", 4, "Legendary", { speed = 18 })
power("swift", 5, "Mythic", { speed = 25 })
power("attune", 1, "Rare", { chance = 3 })
power("attune", 2, "Epic", { chance = 6 })
power("attune", 3, "Legendary", { chance = 10 })
power("lodestone", 1, "Rare", { count = 2, radius = 2 })
power("lodestone", 2, "Epic", { count = 4, radius = 2 })
power("lodestone", 3, "Legendary", { count = 6, radius = 3 })
power("lodestone", 4, "Mythic", { count = 10, radius = 3 })
power("quake", 1, "Epic", { chance = 10 })
power("quake", 2, "Legendary", { chance = 15 })
power("quake", 3, "Mythic", { chance = 25 })
power("quake", 4, "Divine", { chance = 40 }, "Cataclysm")
power("nova", 1, "Epic", { every = 25, radius = 1.5 })
power("nova", 2, "Legendary", { every = 26, radius = 2 })
power("nova", 3, "Mythic", { every = 40, radius = 2.5 })
power("nova", 4, "Divine", { every = 40, radius = 3 }, "Supernova")

function Enchants.rarityColor(name)
	return Enchants.rarities[Enchants.rank[name]].color
end

-- Whether a miner with `rebirths` rebirths may use slot `slot`.
function Enchants.slotOpen(slot, rebirths)
	local need = Enchants.slots[slot]
	return need ~= nil and (rebirths or 0) >= need
end

-- The odds of each rarity for a roll: the usual ones, cut off below `offering.min` (or replaced by
-- `offering.chances`), or below Legendary when `pity` is due. Returns { [rarity] = percent }, adding
-- to 100.
function Enchants.odds(offering, pity)
	local least = if offering then Enchants.rank[offering.min] else 1
	if pity then least = math.max(least, Enchants.pityRank) end
	local odds, total = {}, 0
	for i, rarity in Enchants.rarities do
		if i >= least then
			local chance = if offering and offering.chances then offering.chances[rarity.name] or 0 else rarity.chance
			odds[rarity.name] = chance
			total += chance
		end
	end
	for name, chance in odds do
		odds[name] = chance / total * 100
	end
	return odds
end

-- Rolls a power. `rng` is a Random; `exclude` is a family the other slot already holds. Returns
-- the power.
function Enchants.roll(rng, offering, pity, exclude)
	local odds = Enchants.odds(offering, pity)
	local at, picked = rng:NextNumber() * 100, nil
	for _, rarity in Enchants.rarities do
		local chance = odds[rarity.name]
		if chance then
			picked = rarity.name
			at -= chance
			if at < 0 then break end
		end
	end
	local pool = {}
	for _, entry in Enchants.byRarity[picked] do
		if entry.family ~= exclude then table.insert(pool, entry) end
	end
	return pool[rng:NextInteger(1, #pool)]
end

-- Swift: what a cut's time is multiplied by, for the powers in the two slots (ids or nil).
function Enchants.cutFactor(first, second)
	local factor = 1
	for _, id in { first or false, second or false } do
		local entry = id and Enchants.byId[id]
		if entry and entry.speed then factor /= 1 + entry.speed / 100 end
	end
	return factor
end

-- The cells a shape power breaks besides the one cut, as offsets in whole cells from it. `u` and `v`
-- run along the struck face (BlockPattern.axes) and `normal` points out of it.
function Enchants.cells(entry, normal, u, v)
	local cells = {}
	if entry.family == "cleave" then
		cells = { u, v, u + v }
	elseif entry.family == "quake" then
		for a = -1, 1 do
			for b = -1, 1 do
				if a ~= 0 or b ~= 0 then table.insert(cells, u * a + v * b) end
			end
		end
	elseif entry.family == "bore" then
		for k = 1, entry.depth do
			table.insert(cells, -normal * k)
		end
	elseif entry.family == "nova" then
		local reach = math.floor(entry.radius)
		for x = -reach, reach do
			for y = -reach, reach do
				for z = -reach, reach do
					if (x ~= 0 or y ~= 0 or z ~= 0) and x * x + y * y + z * z <= entry.radius * entry.radius then
						table.insert(cells, Vector3.new(x, y, z))
					end
				end
			end
		end
	end
	return cells
end

-- Extra blocks a power breaks per cut by hand, on average, in solid rock: what `rarity` should buy.
function Enchants.worth(entry)
	if entry.family == "nova" then
		return #Enchants.cells(entry, Vector3.zAxis, Vector3.xAxis, Vector3.yAxis) / entry.every
	elseif entry.chance and (entry.family == "cleave" or entry.family == "quake" or entry.family == "bore") then
		return #Enchants.cells(entry, Vector3.zAxis, Vector3.xAxis, Vector3.yAxis) * entry.chance / 100
	end
	return nil
end

return Enchants
