local Ores = require(script.Parent.Ores)
local Materials = {}

-- Field supplies: things crafted from ore at the Supplies counter. They are sorted into tabs, and
-- between them they use every ore a miner would otherwise only sell (the mystery ores and the
-- rebirth layers' own ores are kept for the Enchanting Altar, apart from Duskiron in the last charge).
--
-- How a supply is kept and used:
--   the first six (Flare, Temper, Haste, Chips, Pulse, Compass) have their own save fields, from
--     before the catalogue grew;
--   `max` marks one that is carried (Profile `supplies`), up to that many, and used from the
--     Inventory: `use` says what it does (server/FieldSupplies);
--   `charges` marks a treatment for the pick (Profile `charges`): it works by itself for that many
--     ores and can't be crafted again until it runs out.
-- A rebirth empties the lot, like the rest of the run's gear.
Materials.tabs = {
	{ id = "Blasting", name = "Blasting", icon = "Power", about = "Charges that clear rock. Ore is left standing for your pick." },
	{ id = "Pick", name = "Pick care", icon = "Speed", about = "Treatments that last a number of cuts." },
	{ id = "Survey", name = "Survey", icon = "Crystal", about = "Finding ore, and getting about the mine." },
	{ id = "Brews", name = "Brews", icon = "Boosts", about = "Ten minutes each. Drink them from your Inventory." },
	{ id = "Curios", name = "Curios", icon = "Achievements", about = "Not strictly mining." },
}
Materials.brewMinutes = 10
-- Seconds from lighting a charge to the blast, so there is time to step back.
Materials.fuseSeconds = 2.5

Materials.supplies = {
	Flare = { name = "Survey flare", tab = "Survey", recipe = { Copper = 2, Coal = 3 } },
	Temper = { name = "Pickaxe temper", tab = "Pick", recipe = { Coal = 4 } },
	Haste = { name = "Quick-cut wax", tab = "Pick", recipe = { Coal = 3, Stone = 2 }, detail = "Mine twice as fast for 12 cuts", stock = "HasteCuts" },
	Chips = { name = "Diamond teeth", tab = "Pick", recipe = { Iron = 2 }, detail = "Break 6 plain stone blocks in a blink", stock = "StoneChips" },
	Pulse = { name = "Cave pulse", tab = "Survey", recipe = { Copper = 2 }, detail = "Clear nearby plain stone; leave ore to mine" },
	Compass = { name = "Ore compass", tab = "Survey", recipe = { Copper = 3, Iron = 1 }, detail = "A marker over your head points to nearby exposed ore" },

	-- Blasting. A charge is set where the miner stands and goes off after the fuse. It breaks the plain
	-- rock its pick could cut and leaves every ore standing, so it clears the way without mining for you.
	PowderCharge = { name = "Powder charge", tab = "Blasting", recipe = { Coal = 6, Pyrite = 2 }, max = 5,
		use = "blast", radius = 1.5, detail = "Blasts the rock within 1.5 blocks" },
	Dynamite = { name = "Dynamite", tab = "Blasting", recipe = { Coal = 8, Selenite = 2, Copper = 2 }, max = 5,
		use = "blast", radius = 2, detail = "Blasts the rock within 2 blocks" },
	BrimstoneBomb = { name = "Brimstone bomb", tab = "Blasting", recipe = { Brimstone = 5, Coal = 10, Iron = 3 }, max = 5,
		use = "blast", radius = 2.5, detail = "Blasts the rock within 2.5 blocks" },
	ShaftCharge = { name = "Shaft charge", tab = "Blasting", recipe = { Obsidian = 4, Brimstone = 4, Mithril = 1 }, max = 5,
		use = "blast", shaft = 10, detail = "Blasts a shaft 10 blocks straight down" },
	TunnelCharge = { name = "Tunnel charge", tab = "Blasting", recipe = { Obsidian = 3, Brimstone = 4, Silver = 2 }, max = 5,
		use = "blast", tunnel = 10, detail = "Blasts a tunnel 10 blocks ahead, two high" },
	MeteorCharge = { name = "Meteor charge", tab = "Blasting", recipe = { Meteorite = 8, Brimstone = 10, Adamantite = 2 }, max = 3,
		use = "blast", radius = 3, detail = "Blasts the rock within 3 blocks" },
	CoreBreaker = { name = "Core breaker", tab = "Blasting", recipe = { Duskiron = 6, Meteorite = 6, Brimstone = 12 }, max = 3,
		use = "blast", radius = 4, detail = "Blasts the rock within 4 blocks" },

	-- Pick care.
	Lens = { name = "Assayer's lens", tab = "Pick", recipe = { Quartz = 4, Silver = 2 }, charges = 20,
		detail = "Your next 20 ores roll their purity twice and keep the better" },
	Loupe = { name = "Jeweller's loupe", tab = "Pick", recipe = { Diamond = 2, Gold = 2 }, charges = 15,
		detail = "Your next 15 gems are at least 80% pure" },
	Sieve = { name = "Prospector's sieve", tab = "Pick", recipe = { Platinum = 2, Iron = 4 }, charges = 30,
		detail = "15% chance of one more piece from each of your next 30 ores" },

	-- Survey.
	Rope = { name = "Rescue rope", tab = "Survey", recipe = { Silver = 2, Iron = 3 }, max = 3,
		use = "rope", detail = "Back to the mine's doorway at once, from any depth" },
	Anchor = { name = "Shaft anchor", tab = "Survey", recipe = { Mithril = 2, Gold = 2 }, max = 2,
		use = "anchor", detail = "Marks your spot. From the surface, it takes you back there until the mine renews" },
	Ping = { name = "Seismic ping", tab = "Survey", recipe = { Moonstone = 1, Quartz = 3 }, max = 5,
		use = "ping", reach = 8, detail = "Marks the nearest rare ore within 8 blocks, through rock (never Starfall)" },

	-- Brews.
	EmberTea = { name = "Ember tea", tab = "Brews", recipe = { Ruby = 1, Coal = 4 }, max = 5,
		use = "brew", boost = "emberTea", detail = "+10% mining speed for 10 minutes" },
	ScholarDraught = { name = "Scholar's draught", tab = "Brews", recipe = { Sapphire = 1, Quartz = 3 }, max = 5,
		use = "brew", boost = "scholar", detail = "+25% XP for 10 minutes" },
	DowserDraught = { name = "Dowser's draught", tab = "Brews", recipe = { Emerald = 2, Jade = 2 }, max = 5,
		use = "brew", boost = "dowser", detail = "Rare ore 1.5× as likely for 10 minutes (not on top of other luck boosts)" },
	GildingWash = { name = "Gilding wash", tab = "Brews", recipe = { Gold = 3, Opal = 1 }, max = 5,
		use = "brew", boost = "gilding", detail = "+20% gold from sales for 10 minutes" },
	FrostSalve = { name = "Frost salve", tab = "Brews", recipe = { Aquamarine = 2, Selenite = 2 }, max = 5,
		use = "brew", boost = "salve", detail = "Lava can't burn you for 10 minutes" },

	-- Curios.
	Firework = { name = "Firework", tab = "Curios", recipe = { Brimstone = 2, Pyrite = 2, Quartz = 1 }, max = 10,
		use = "firework", detail = "A rocket the whole server can see" },
	Flag = { name = "Claim flag", tab = "Curios", recipe = { Iron = 1, Garnet = 2 }, max = 3,
		use = "flag", detail = "Plants a flag with your name in the mine, until it renews" },
	Lantern = { name = "Opal lantern", tab = "Curios", recipe = { Opal = 2, Copper = 2 }, max = 5,
		use = "lantern", detail = "A lamp that lights a wide cave until the mine renews" },
}
-- The order within each tab.
Materials.supplyOrder = {
	"PowderCharge", "Dynamite", "BrimstoneBomb", "ShaftCharge", "TunnelCharge", "MeteorCharge", "CoreBreaker",
	"Temper", "Haste", "Chips", "Lens", "Loupe", "Sieve",
	"Flare", "Pulse", "Compass", "Rope", "Anchor", "Ping",
	"EmberTea", "ScholarDraught", "DowserDraught", "GildingWash", "FrostSalve",
	"Firework", "Flag", "Lantern",
}
Materials.temperCharges = 25
-- What the Inventory's button says for each kind of use.
Materials.useCaptions = { blast = "Light fuse", rope = "Climb out", anchor = "Set here", ping = "Ping", brew = "Drink",
	firework = "Launch", flag = "Plant", lantern = "Place" }

-- The cells a charge breaks, as offsets in whole cells from where it was set. `forward` is the way
-- the miner faced, along one axis (for a tunnel).
function Materials.blastCells(item, forward)
	local cells = {}
	if item.shaft then
		for depth = 0, item.shaft do
			table.insert(cells, Vector3.new(0, -depth, 0))
		end
	elseif item.tunnel then
		for along = 0, item.tunnel do
			table.insert(cells, forward * along)
			table.insert(cells, forward * along + Vector3.yAxis)
		end
	else
		local reach = math.floor(item.radius)
		for x = -reach, reach do
			for y = -reach, reach do
				for z = -reach, reach do
					if x * x + y * y + z * z <= item.radius * item.radius then
						table.insert(cells, Vector3.new(x, y, z))
					end
				end
			end
		end
	end
	return cells
end

local orders = {
	{ name = "Lantern refills", recipe = { Coal = 5, Stone = 3 }, gold = 52 },
	{ name = "Signal wire", recipe = { Copper = 3, Coal = 2 }, gold = 74 },
	{ name = "Brace the shaft", recipe = { Stone = 8, Copper = 2 }, gold = 64 },
	{ name = "Kiln crew", recipe = { Dirt = 8, Coal = 4 }, gold = 48 },
	{ name = "Spare fittings", recipe = { Iron = 2, Copper = 2 }, gold = 108 },
}
function Materials.daily(day)
	return orders[day % #orders + 1]
end
function Materials.missing(recipe, bag)
	for _, ore in Ores.list do
		local need = recipe[ore.name]
		if need and (bag[ore.name] or 0) < need then
			return ore.name, need - (bag[ore.name] or 0)
		end
	end
end
function Materials.consume(recipe, bag)
	for name, need in recipe do
		local remaining = (bag[name] or 0) - need
		bag[name] = if remaining > 0 then remaining else nil
	end
end
return Materials
