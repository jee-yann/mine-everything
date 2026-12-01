-- Studio RunScript: enchanting. The rules and their balance, Essence and rolls in the save, what
-- each power breaks in a real mine, the altar and the menu card. Prints ENCHANT_TESTS_PASSED.
local Shared = game.ReplicatedStorage.Shared
-- These checks dig a plain mine: the big caves (Shared.Caves) stay shut.
game:GetService("ReplicatedStorage"):SetAttribute("TestCaves", false)
local Server = game.ServerScriptService.Server
local Client = game.StarterPlayer.StarterPlayerScripts.Client
local Config, Ores, Enchants = require(Shared.GameConfig), require(Shared.Ores), require(Shared.Enchants)
local Upgrades = require(Shared.Upgrades)
local Profile, Data = require(Server.Profile), require(Server.DataService)
local World, Enchanting, Altar = require(Server.MineWorld), require(Server.Enchanting), require(Server.EnchantAltar)

local function near(a, b, tolerance)
	return math.abs(a - b) <= (tolerance or 1e-9)
end
-- A Random that always comes up lowest: every chance passes.
local always = {}
function always:NextNumber() return 0 end
function always:NextInteger(low) return low end
-- One that always comes up highest: no chance passes.
local never = {}
function never:NextNumber() return 0.999999 end
function never:NextInteger(_, high) return high end

-- The rules: odds add to 100, every rarity has two families to roll (so the second slot always has
-- one left), and a rarer power is worth more blocks.
do
	local total = 0
	for i, rarity in Enchants.rarities do
		total += rarity.chance
		assert(Enchants.rank[rarity.name] == i and #Enchants.byRarity[rarity.name] >= 2, rarity.name)
		local families = {}
		for _, power in Enchants.byRarity[rarity.name] do families[power.family] = true end
		local count = 0
		for _ in families do count += 1 end
		assert(count >= 2, rarity.name .. " needs two families")
	end
	assert(near(total, 100), "rarity chances add to " .. total)
	local seen = {}
	for _, power in Enchants.list do
		assert(not seen[power.id] and Enchants.byId[power.id] == power and #power.detail > 0, power.id)
		assert(Enchants.families[power.family] and power.color == Enchants.rarityColor(power.rarity), power.id)
		seen[power.id] = true
	end
	-- Blocks a shape power breaks per cut: within its rarity's band, and more for a rarer one.
	local bands = { Common = { 0.2, 0.35 }, Rare = { 0.4, 0.6 }, Epic = { 0.7, 0.95 }, Legendary = { 1.1, 1.3 },
		Mythic = { 1.9, 2.1 }, Divine = { 3, 3.3 } }
	local checked = 0
	for _, power in Enchants.list do
		local worth = Enchants.worth(power)
		if worth then
			local band = bands[power.rarity]
			assert(worth >= band[1] and worth <= band[2], string.format("%s breaks %.2f a cut", power.name, worth))
			checked += 1
		end
	end
	assert(checked >= 12, "the shape powers are checked")
	assert(#Enchants.cells(Enchants.byId.cleave1, Vector3.zAxis, Vector3.xAxis, Vector3.yAxis) == 3)
	assert(#Enchants.cells(Enchants.byId.quake1, Vector3.zAxis, Vector3.xAxis, Vector3.yAxis) == 8)
	assert(#Enchants.cells(Enchants.byId.bore3, Vector3.zAxis, Vector3.xAxis, Vector3.yAxis) == 3)
	assert(#Enchants.cells(Enchants.byId.nova4, Vector3.zAxis, Vector3.xAxis, Vector3.yAxis) == 122)
	-- Every ore that gives Essence is real, and every ore that pays for a roll gives Essence too.
	for name, each in Enchants.essence do
		assert(Ores.byName[name] and not Ores.byName[name].host and each >= 1 and table.find(Enchants.essenceOrder, name), name)
	end
	assert(#Enchants.essenceOrder == 12)
	-- Enchanting is the end game: an Eternium is worth 100 rolls, and the rest is counted from it.
	assert(Enchants.offerings == nil, "no ore pays for a roll by itself")
	assert(Enchants.essence.Eternium == 100 * Enchants.rollCost and Enchants.essence.Astralite == 10 * Enchants.rollCost)
	for name, each in Enchants.essence do
		assert(name == "Eternium" or name == "Astralite" or each <= 2 * Enchants.rollCost, name .. " is worth too many rolls")
		assert(Ores.byName[name].deep or each * 8 < Enchants.rollCost, name .. ": a mystery ore is a small part of a roll")
	end
	-- Odds: the usual ones, and the guarantee.
	local usual = Enchants.odds()
	assert(usual.Common == 45 and near(usual.Divine, 0.3))
	local due = Enchants.odds(true)
	assert(not due.Epic and near(due.Legendary + due.Mythic + due.Divine, 100))
	assert(Enchants.roll(always).rarity == "Common" and Enchants.roll(never).rarity == "Divine")
	assert(Enchants.roll(never, false, "nova").family == "quake", "the other slot's family is left out")
	assert(Enchants.roll(always, true).rarity == "Legendary")
	-- Sampled, the rarities land near their odds.
	local rng, counts = Random.new(7), {}
	for _ = 1, 20000 do
		local rarity = Enchants.roll(rng).rarity
		counts[rarity] = (counts[rarity] or 0) + 1
	end
	assert(math.abs(counts.Common / 200 - 45) < 2 and math.abs(counts.Legendary / 200 - 6.5) < 1 and (counts.Divine or 0) < 140)
	-- Slots and Swift.
	assert(Enchants.slotOpen(1, 0) and not Enchants.slotOpen(2, 1) and Enchants.slotOpen(2, 2) and not Enchants.slotOpen(3, 99))
	assert(Enchants.cutFactor() == 1 and near(Enchants.cutFactor("swift5"), 0.8) and near(Enchants.cutFactor("swift1", "quake1"), 1 / 1.05))
end
print("PASS enchant rules: odds, an Eternium is 100 rolls, guarantee, balance bands")

-- The save: Essence from ore, rolls, keeping and letting go, the second slot and old saves.
do
	local p = Profile.new()
	assert(p.essence == 0 and Profile.valid(p))
	p.bag = { Amethyst = 4, Voidshard = 1, Magmacore = 2, Coal = 5 }
	local gained, offered = Profile.infuse(p, "All")
	assert(gained == 4 * 3 + 30 + 2 * 60 and offered == 7 and p.essence == 162, "All takes every ore that gives Essence")
	assert(p.bag.Coal == 5 and not p.bag.Amethyst and not p.bag.Magmacore)
	assert(Profile.infuse(p, "Coal") == 0 and Profile.infuse(p, "All") == 0 and p.essence == 162)
	p.bag.Eternium = 1
	assert(Profile.infuse(p, "Eternium") == 100 * Enchants.rollCost and not p.bag.Eternium)
	local cost = Enchants.rollCost
	p.essence = 5 * cost
	-- A roll into an empty slot is equipped at once.
	local power, equipped = Profile.enchantRoll(p, 1, always)
	assert(power and equipped and p.enchants.s1 == power.id and p.essence == 4 * cost and p.enchants.rolls == 1)
	-- The next one waits to be kept or let go, and nothing else can be rolled meanwhile.
	local second, now = Profile.enchantRoll(p, 1, never)
	assert(second.rarity == "Divine" and now == false and p.enchants.pending == second.id and p.enchants.s1 == power.id)
	assert(not Profile.enchantRoll(p, 1, always) and p.essence == 3 * cost, "one roll at a time")
	assert(Profile.valid(p), "a save with a waiting roll loads")
	assert(Profile.enchantResolve(p, false) == second and p.enchants.s1 == power.id and not p.enchants.pending)
	assert(Profile.enchantResolve(p, true) == nil)
	Profile.enchantRoll(p, 1, never)
	assert(Profile.enchantResolve(p, true) == second and p.enchants.s1 == second.id)
	-- The second slot opens at Rebirth 2 and never takes the first slot's family.
	local refused, why = Profile.enchantRoll(p, 2, always)
	assert(not refused and string.find(why, "Rebirth 2") and p.essence == 2 * cost)
	assert(not Profile.enchantRoll(p, 3, always) and not Profile.enchantRoll(p, "1", always))
	p.rebirths = 2
	local other = Profile.enchantRoll(p, 2, never)
	assert(other.rarity == "Divine" and other.family ~= second.family and p.enchants.s2 == other.id)
	-- Out of Essence, and no ore pays for a roll by itself.
	p.essence = cost - 1
	p.bag.Prismheart = 1
	local none, short = Profile.enchantRoll(p, 1, always)
	assert(not none and string.find(short, "1 more Essence") and p.essence == cost - 1 and p.bag.Prismheart == 1)
	p.bag.Prismheart = nil
	-- The guarantee: after pityAt - 1 rolls below Legendary, the next is Legendary or better.
	p.essence, p.enchants.pity = cost * 2, Enchants.pityAt - 2
	assert(Profile.enchantRoll(p, 1, always).rarity == "Common" and p.enchants.pity == Enchants.pityAt - 1)
	Profile.enchantResolve(p, false)
	assert(Profile.enchantRoll(p, 1, always).rarity == "Legendary" and p.enchants.pity == 0)
	Profile.enchantResolve(p, false)
	-- A rebirth keeps Essence and powers.
	p.essence, p.runStarfalls = 77, 99
	local s1, s2 = p.enchants.s1, p.enchants.s2
	assert(Profile.rebirth(p) == 3 and p.essence == 77 and p.enchants.s1 == s1 and p.enchants.s2 == s2)
	-- ...and so does the save: leave after the rebirth and come back.
	p.supplies.PowderCharge = 2
	local back = assert(Data.claim({ profile = Data.snapshot(p) }, "next visit", 5000)).profile
	assert(back.rebirths == 3 and back.essence == 77 and back.enchants.s1 == s1 and back.enchants.s2 == s2,
		"Essence and powers come back after leaving")
	assert(back.enchants.pity == p.enchants.pity and back.enchants.rolls == p.enchants.rolls and back.supplies.PowderCharge == 2)
	back.enchants.s1 = nil
	assert(p.enchants.s1 == s1, "the save is a copy")
	-- Every field a new profile has is in the save.
	local saved = Data.snapshot(Profile.new())
	for key in Profile.new() do
		assert(saved[key] ~= nil, "the save leaves out " .. key)
	end
	-- Saves: bad powers are refused, and a save from before enchanting gets its fields.
	assert(Profile.valid(p))
	local bad = Profile.new()
	bad.enchants.s1 = "nonsense"
	assert(not Profile.valid(bad))
	bad.enchants = { pending = "quake1" }
	assert(not Profile.valid(bad), "a waiting roll needs its slot")
	bad.enchants, bad.essence = { pity = 0, rolls = 0 }, -1
	assert(not Profile.valid(bad))
	local legacy = Profile.new()
	legacy.essence, legacy.enchants = nil, nil
	local loaded = assert(Data.claim({ profile = legacy }, "new session", 1000)).profile
	assert(loaded.essence == 0 and loaded.enchants.pity == 0 and loaded.enchants.rolls == 0)
	-- Ore offered by mistake comes back as it was, purities and all, while the Essence is unspent
	-- and the pack has room.
	local giver = Profile.new()
	Profile.recordCut(giver, "Amethyst", 240, Random.new(3))
	Profile.recordCut(giver, "Amethyst", 240, Random.new(4))
	Profile.recordCut(giver, "Voidshard", 560, Random.new(5))
	local before = { Amethyst = table.clone(giver.grades.Amethyst), Voidshard = table.clone(giver.grades.Voidshard) }
	local worth = Profile.value(giver.bag, giver.grades)
	local gave, count, record = Profile.infuse(giver, "All")
	assert(gave == 36 and count == 3 and record.Amethyst.count == 2 and not giver.bag.Amethyst and not giver.grades.Amethyst)
	local offered = { essence = gave, ores = record }
	giver.bag.Stone = Profile.stat(giver, "Capacity") - 2
	local no, why = Profile.takeBack(giver, offered)
	assert(not no and string.find(why, "room") and giver.essence == 36, "no room: nothing changes")
	giver.bag.Stone = nil
	assert(Profile.takeBack(giver, offered) == 3 and giver.essence == 0 and giver.bag.Amethyst == 2 and giver.bag.Voidshard == 1)
	for name, grades in before do
		for key, n in grades do assert(giver.grades[name][key] == n, name .. " keeps its purity") end
	end
	assert(Profile.value(giver.bag, giver.grades) == worth and Profile.valid(giver))
	-- Spent Essence can't be taken back.
	gave, count, record = Profile.infuse(giver, "All")
	giver.essence -= 1
	local spent, reason = Profile.takeBack(giver, { essence = gave, ores = record })
	assert(not spent and string.find(reason, "spent") and not giver.bag.Amethyst)
	assert(not Profile.takeBack(giver, { essence = 0, ores = {} }))
	-- Selling the whole pack can leave the altar's ores; one sold by name always goes.
	local seller = Profile.new()
	seller.bag = { Coal = 3, Amethyst = 2 }
	local gold, _, sold, kept = Profile.sell(seller, 1, nil, nil, true)
	assert(gold > 0 and sold == 3 and kept == 2 and seller.bag.Amethyst == 2 and not seller.bag.Coal)
	local _, _, chosen, left = Profile.sell(seller, 1, "Amethyst", "Stack", true)
	assert(chosen == 2 and left == 0 and not seller.bag.Amethyst)
	seller.bag = { Amethyst = 1 }
	local _, _, all = Profile.sell(seller, 1)
	assert(all == 1, "without the switch everything sells")
	assert(require(Shared.Preferences).defaults.KeepAltarOres == true and require(Shared.Preferences).valid("KeepAltarOres", false))
	-- Bounty's extra piece keeps its purity.
	local q = Profile.new()
	Profile.recordCut(q, "Coal", 5, always)
	local key = next(q.grades.Coal)
	Profile.addUnit(q, "Coal", tonumber(key))
	assert(q.bag.Coal == 2 and q.grades.Coal[key] == 2)
end
print("PASS Essence, rolls, keep or let go, second slot, guarantee, saves")

-- In the mine. A stand-in miner; the world is real.
local world = World.new(4242)
world:generate()
local grid = world.grid
local function miner()
	local attributes = {}
	local player = {}
	function player:GetAttribute(key) return attributes[key] end
	function player:SetAttribute(key, value) attributes[key] = value end
	return player
end
local function strong(rebirths)
	local p = Profile.new()
	p.levels.Power, p.levels.Capacity = #Upgrades.items.Power.values, #Upgrades.items.Capacity.values
	p.rebirths = rebirths or 0
	return p
end
-- Cuts `cell` by hand (it is opened, as MiningService leaves it) and lets the powers act.
local function strike(player, p, cell, normal, name, rng)
	grid:hollow(cell)
	return Enchanting.strike(world, player, p, grid:center(cell), normal, name or "Stone", nil, 1, rng or always)
end
local function solid(cell)
	return grid:oreAt(cell) ~= nil
end
-- A cell with solid rock all round it, away from caves, at about `row` blocks down.
local function quietCell(row, reach)
	for x = 60, 400, 9 do
		local cell = Vector3.new(x, -row - 1, 60)
		local clear = true
		for dx = -reach, reach do
			for dy = -reach, reach do
				for dz = -reach, reach do
					local ore = grid:oreAt(cell + Vector3.new(dx, dy, dz))
					if not ore or ore.name == "Starfall" then clear = false end
				end
			end
		end
		if clear then return cell end
	end
	error("no quiet rock at row " .. row)
end
do
	-- Quake: the eight blocks round the cut one, on the struck face. Ore goes to the pack; rock crumbles.
	local player, p = miner(), strong()
	p.enchants.s1 = "quake4"
	local cell = quietCell(40, 2)
	local expected, ores = {}, 0
	for a = -1, 1 do
		for b = -1, 1 do
			local ore = grid:oreAt(cell + Vector3.new(0, a, b))
			if (a ~= 0 or b ~= 0) and not ore.host then
				expected[ore.name] = (expected[ore.name] or 0) + 1
				ores += 1
			end
		end
	end
	local result = strike(player, p, cell, Vector3.xAxis)
	for a = -1, 1 do
		for b = -1, 1 do
			assert(not solid(cell + Vector3.new(0, a, b)), "Quake breaks the 3x3")
		end
	end
	assert(solid(cell + Vector3.xAxis) and solid(cell - Vector3.xAxis), "and nothing in front or behind")
	for name, count in expected do
		assert(result.loot[name] == count and p.bag[name] == count and result.finds[name], name)
	end
	assert(Profile.used(p) == ores and not p.bag.Stone, "crumbled rock takes no room")
	assert(#result.procs == 1 and result.procs[1].id == "quake4" and result.procs[1].blocks == 8)
	-- No luck, no blocks.
	local still = quietCell(44, 2)
	assert(#strike(player, p, still, Vector3.xAxis, "Stone", never).procs == 0 and solid(still + Vector3.yAxis))

	-- Cleave takes three more; Bore the blocks behind the face.
	p.enchants.s1 = "cleave1"
	local c = quietCell(48, 2)
	assert(strike(player, p, c, Vector3.zAxis).procs[1].blocks == 3)
	assert(not solid(c + Vector3.xAxis) and not solid(c + Vector3.yAxis) and not solid(c + Vector3.new(1, 1, 0)) and solid(c - Vector3.zAxis))
	assert(solid(c - Vector3.xAxis) and solid(c - Vector3.yAxis), "a 2x2, not a 3x3")
	p.enchants.s1 = "bore3"
	local b = quietCell(52, 4)
	strike(player, p, b, Vector3.zAxis)
	assert(not solid(b - Vector3.zAxis) and not solid(b - Vector3.zAxis * 3) and solid(b - Vector3.zAxis * 4) and solid(b + Vector3.zAxis))

	-- Starfall is never broken by a power, nor a block the pick is too weak for.
	p.enchants.s1 = "quake4"
	local s = quietCell(56, 2)
	grid:plant(s + Vector3.yAxis, Ores.byName.Starfall, false)
	strike(player, p, s, Vector3.xAxis)
	assert(grid:oreAt(s + Vector3.yAxis) == Ores.byName.Starfall and not p.bag.Starfall and not solid(s - Vector3.yAxis))
	local weak = strong()
	weak.levels.Power, weak.enchants.s1 = 1, "quake4"
	local deep = quietCell(200, 2)
	assert(#strike(player, weak, deep, Vector3.xAxis).procs == 0 and solid(deep + Vector3.yAxis), "too hard for the pick")

	-- A rebirth layer stays sealed to a power as it is to the pick.
	local sealed = quietCell(Config.Crater.depthBlocks + 105, 2)
	assert(Config.rebirthsAt(-sealed.Y - 1) == 2)
	assert(#strike(player, p, sealed, Vector3.xAxis).procs == 0 and solid(sealed + Vector3.yAxis))
	local reborn = strong(2)
	reborn.enchants.s1 = "quake4"
	local opened = quietCell(Config.Crater.depthBlocks + 110, 2)
	assert(strike(player, reborn, opened, Vector3.xAxis).procs[1].blocks == 8 and not solid(opened + Vector3.yAxis))

	-- A full pack: ore stays in the wall, rock still crumbles.
	local full = strong()
	full.enchants.s1 = "quake4"
	full.bag.Stone = Profile.stat(full, "Capacity")
	local f = quietCell(60, 2)
	grid:plant(f + Vector3.yAxis, Ores.byName.Gold, false)
	strike(player, full, f, Vector3.xAxis)
	assert(grid:oreAt(f + Vector3.yAxis) == Ores.byName.Gold and not full.bag.Gold, "no room: the gold stays")

	-- Nova: nothing until its count is up, then everything within reach, and the count starts again.
	local np, nova = miner(), strong()
	nova.enchants.s1 = "nova1"
	local n = quietCell(64, 3)
	for i = 1, Enchants.byId.nova1.every - 1 do
		assert(#Enchanting.strike(world, np, nova, grid:center(n), Vector3.xAxis, "Stone", nil, 1, always).procs == 0)
		assert(np:GetAttribute("NovaCharge") == i)
	end
	local blast = strike(np, nova, n, Vector3.xAxis)
	assert(blast.procs[1].id == "nova1" and blast.procs[1].blocks == 18 and np:GetAttribute("NovaCharge") == 0)
	assert(not solid(n + Vector3.new(1, 1, 0)) and not solid(n - Vector3.zAxis) and solid(n + Vector3.new(1, 1, 1)) and solid(n + Vector3.xAxis * 2))

	-- Lodestone: buried blocks of the cut ore come too, nearest first, up to its count.
	local lode = strong()
	lode.enchants.s1 = "lodestone1"
	local l = quietCell(68, 3)
	for _, offset in { Vector3.new(2, 0, 0), Vector3.new(0, -2, 1), Vector3.new(-2, 2, 2) } do
		grid:plant(l + offset, Ores.byName.Ruby, false)
	end
	local pulled = strike(player, lode, l, Vector3.xAxis, "Ruby")
	assert(pulled.loot.Ruby == 2 and lode.bag.Ruby == 2, "two more rubies")
	assert(not solid(l + Vector3.new(2, 0, 0)) and not solid(l + Vector3.new(0, -2, 1)) and solid(l + Vector3.new(-2, 2, 2)), "the nearest two")
	assert(#strike(player, lode, quietCell(72, 3), Vector3.xAxis, "Stone").procs == 0, "plain rock pulls nothing")

	-- Bounty and Attune act on an ore cut by hand.
	local lucky = strong()
	lucky.enchants.s1, lucky.enchants.s2 = "bounty1", "attune1"
	local _, grade = Profile.recordCut(lucky, "Gold", 70, always)
	local won = Enchanting.strike(world, player, lucky, grid:center(quietCell(76, 1)), Vector3.xAxis, "Gold", grade, 1, always)
	assert(won.loot.Gold == 1 and lucky.bag.Gold == 2 and lucky.essence == 1 and #won.procs == 2)
	local plain = Enchanting.strike(world, player, lucky, grid:center(quietCell(76, 1)), Vector3.xAxis, "Stone", nil, 1, always)
	assert(#plain.procs == 0 and lucky.essence == 1 and not lucky.bag.Stone)
	-- No powers, nothing happens.
	assert(#Enchanting.strike(world, player, strong(), grid:center(quietCell(80, 1)), Vector3.xAxis, "Stone", nil, 1, always).procs == 0)
end
print("PASS powers in the mine: shapes, Starfall, sealed layers, full pack, Nova, Lodestone, Bounty, Attune")

-- The altar: the island's own, between the Jobs and Supplies stalls. Every piece is anchored and on
-- its plinth, the crystals are tagged to turn, and the prompt reaches a miner beside it but not one at
-- either stall's counter or on the spawn pad. Across the square a building site mirrors it.
do
	local island = workspace:FindFirstChild("CitrineCove")
	assert(island, "the built place holds the island")
	local plaza = island["Harbor Plaza"]:Clone()
	local model = plaza["Enchanting Altar"]
	local prompt = Altar.bind(model, plaza.Jobs["Name tag"])
	assert(prompt:IsA("ProximityPrompt") and prompt.Parent == model.PrimaryPart and prompt.Parent.Name == "Pedestal")
	local centre = model.PrimaryPart.Position
	local flat = Vector3.new(1, 0, 1)
	local crystals, parts, low = 0, 0, math.huge
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			parts += 1
			assert(part.Anchored, part.Name .. " is loose")
			assert(((part.Position - centre) * flat).Magnitude <= 7.2, part.Name .. " leaves the altar's plinth")
			if part:HasTag("EnchantCrystal") then
				crystals += 1
				assert(typeof(part:GetAttribute("Rest")) == "CFrame" and not part.CanCollide)
			end
			if part.Name == "Dais step" then low = math.min(low, part.Position.Y + part.Size.Y / 2) end
		end
	end
	assert(parts >= 60 and crystals == 6, parts .. " parts, " .. crystals .. " crystals")
	assert(model:FindFirstChild("Title", true).Text == "Enchanting" and model["Altar crystal"]:FindFirstChildOfClass("ParticleEmitter"))
	-- Between the two stalls on the west: north of Supplies, west of Jobs, out of reach of both counters.
	local supplies, jobs = plaza.Supplies.Counter.Position, plaza.Jobs.Counter.Position
	local fromSupplies, fromJobs = (centre - supplies) * flat, (centre - jobs) * flat
	assert(fromSupplies.Z < -10 and fromSupplies.Magnitude < 26, "north of Supplies, and near it")
	assert(fromJobs.X < -10 and fromJobs.Magnitude < 26, "west of Jobs, and near it")
	assert(centre.Z > jobs.Z and centre.Z < supplies.Z, "between the two stalls")
	assert(fromSupplies.Magnitude > prompt.MaxActivationDistance + 1 and fromJobs.Magnitude > prompt.MaxActivationDistance + 1,
		"both counters are out of the altar's reach")
	local landing = island["Sand path and bridge"].Landing
	assert(((landing.Position - centre) * flat).Magnitude > 30, "and so is spawn")
	-- The lowest step is low enough to walk onto from the paving round it.
	local paving = landing.Position.Y - 0.11 - 0.6
	assert(low - paving < 1 and low - paving > 0.2, "the dais is a step, not a wall: " .. low - paving)

	-- The building site: the same base, mirrored across the square between Outfitters and the Ore Index.
	local building = plaza["Building site"]
	for _, name in { "Plinth", "Plinth rim", "Dais step", "Dais band" } do
		local west, east = model[name], building[name]
		assert(west.Size == east.Size and math.abs(west.Position.X + east.Position.X) < 0.01
			and math.abs(west.Position.Y - east.Position.Y) < 0.01 and math.abs(west.Position.Z - east.Position.Z) < 0.01,
			name .. " is mirrored across the square")
	end
	local middle = building.Plinth.Position
	local book, store = plaza.Book.Counter.Position, plaza.Store.Counter.Position
	assert(middle.Z > store.Z and middle.Z < book.Z and ((middle - store) * flat).X > 10, "between Outfitters and the Ore Index")
	assert(math.abs(((middle - book) * flat).Magnitude - fromSupplies.Magnitude) < 0.5, "as far from the Ore Index as the altar is from Supplies")
	assert(building["Site sign"].Lettering:FindFirstChildOfClass("TextLabel").Text == "COMING SOON")
	assert(not building:FindFirstChildWhichIsA("ProximityPrompt", true), "nothing to use there yet")
	-- Its outline answers the altar's: four posts for the obelisks, a capstone hanging where the crystal floats.
	local posts, obelisks = 0, 0
	for _, part in building:GetChildren() do
		if part.Name == "Scaffold post" then posts += 1 end
	end
	for _, part in model:GetChildren() do
		if part.Name == "Obelisk" then obelisks += 1 end
	end
	assert(posts == 4 and obelisks == 4)
	assert(math.abs(building.Capstone.Position.Y - model["Altar crystal"]:GetAttribute("Rest").Position.Y) < 1.5, "the capstone hangs where the crystal floats")

	-- The square round them. The south corners keep their planters, benches and lamps; the north pair of
	-- planters made way; and nothing stands in front of either base from the middle of the square.
	local court = plaza["Arrival court"]
	local planters, benches, lamps = { 0, 0 }, { 0, 0 }, { 0, 0 }
	for _, part in court:GetChildren() do
		local side = if part.Position.X < 0 then 1 else 2
		if part.Name == "Planter turf" then
			assert(part.Position.Z > 90, "a planter still stands between the corner stalls")
			planters[side] += 1
		elseif part.Name == "Bench seat" then
			benches[side] += 1
		elseif part.Name == "Lamp foot" and part.Position.Z > 100 then
			lamps[side] += 1
		end
		if part.Name == "Banner pole" or part.Name == "Planter turf" or part.Name == "Bench seat" or part.Name == "Lamp post" then
			for _, base in { centre, middle } do
				assert(((part.Position - base) * flat).Magnitude > 12, part.Name .. " stands in the way of a base")
			end
		end
	end
	assert(planters[1] > 0 and planters[1] == planters[2], "a planter in each south corner")
	assert(benches[1] == 1 and benches[2] == 1 and lamps[1] == 1 and lamps[2] == 1, "a bench and a lamp in each south corner")
	plaza:Destroy()
end
print("PASS the altar stands between Jobs and Supplies, and the building site mirrors it across the square")

-- The card: builds, and shows the right thing for an empty pick, a waiting roll and a locked slot.
do
	local Panel = require(Client.EnchantPanel)
	local attributes = { Rebirths = 0, Essence = 10, MenuMotion = false }
	local player = { Character = nil }
	function player:GetAttribute(key) return attributes[key] end
	local sent = {}
	local net = { Action = {} }
	function net:GetAttribute() return nil end
	function net.Action:FireServer(...) table.insert(sent, { ... }) end
	local overlay = Instance.new("Frame")
	local menu = { player = player, net = net, overlay = overlay, closeMap = function() end, preferences = { values = { MenuMotion = false } } }
	local panel = Panel.new(menu)
	panel:open()
	assert(panel.slots[1].name.Text == "Empty" and panel.slots[2].name.Text == "Locked")
	assert(panel.essence.Text == "10" and panel.odds.Visible and not panel.keep.Visible)
	assert(string.find(panel.rollLabel.Text, tostring(Enchants.rollCost)))
	-- Away from the altar nothing is sent.
	panel:press()
	panel:offer("All")
	assert(#sent == 0 and string.find(panel.note.Text, "Altar"))
	-- A waiting roll: keep or let go, and the slot it is for is selected.
	attributes.Enchant1, attributes.EnchantPending, attributes.EnchantPendingSlot = "cleave1", "nova4", 1
	panel:refresh()
	assert(panel.keep.Visible and panel.letGo.Visible and not panel.odds.Visible)
	assert(panel.stageName.Text == "Supernova" and panel.slots[1].name.Text == "Cleave I")
	panel:resolve(true)
	assert(#sent == 1 and sent[1][1] == "EnchantKeep" and sent[1][2] == true)
	-- The second slot opens with rebirths; ores held light their chips.
	attributes.EnchantPending, attributes.EnchantPendingSlot, attributes.Rebirths, attributes.HeldAmethyst = nil, nil, 2, 3
	panel:refresh()
	assert(panel.slots[2].name.Text == "Empty" and panel.offerAll.Visible)
	assert(panel.chips[2].ore.name == "Amethyst" and panel.chips[2].held.Text == "×3" and panel.chips[2].gain.Text == "+9")
	assert(#panel.chips == 12 and panel.wholes == nil and panel.keepOres.Text == "On", "every Essence ore has a chip, and no ore rolls by itself")
	attributes.KeepAltarOres = false
	panel:refresh()
	assert(panel.keepOres.Text == "Off")
	-- A roll that comes back while the card is shut is shown when it opens.
	panel.card.modal.Visible = false
	panel:rolled("quake2", 2, true)
	panel:refresh()
	assert(panel.stageName.Text == "Quake II")
	panel:message("Need 15 more Essence")
	assert(panel.note.Text == "Need 15 more Essence")
	-- Take back shows while what was offered is still unspent.
	assert(not panel.takeBack.Visible)
	attributes.Essence, attributes.EssenceOffered = 40, 30
	panel:refresh()
	assert(panel.takeBack.Visible)
	attributes.Essence = 20
	panel:refresh()
	assert(not panel.takeBack.Visible, "some of it is spent")
	-- The other tab lists every power with its numbers and marks the ones on the pick.
	local listed = 0
	for id, chip in panel.powerChips do
		listed += 1
		assert(Enchants.byId[id] and chip.chip.Parent, id)
	end
	assert(listed == #Enchants.list and panel.powersHeight <= 408, "every power, and the list fits the card")
	assert(panel.page.Visible and not panel.powersPage.Visible)
	panel.tab = "Powers"
	attributes.Enchant2 = "swift5"
	panel:refresh()
	assert(panel.powersPage.Visible and not panel.page.Visible)
	assert(panel.powerChips.cleave1.edge.Thickness == 4 and panel.powerChips.swift5.edge.Thickness == 4 and panel.powerChips.nova4.edge.Thickness == 2)
	local quake = panel.powersPage.Quake.quake4
	local texts = {}
	for _, label in quake:GetChildren() do
		if label:IsA("TextLabel") then texts[label.Text] = true end
	end
	assert(texts.Cataclysm and texts["40% chance"], "Cataclysm shows its numbers")
	for _, power in Enchants.list do assert(#power.short > 0 and Enchants.families[power.family].about, power.id) end
	overlay:Destroy()
end
print("PASS the Enchanting card: empty, waiting roll, locked slot, offerings")
-- The Studio /test commands: each does what it says, and bad input changes nothing.
do
	local Test = require(Server.StudioTest)
	local player, p = miner(), Profile.new()
	local moved
	local ctx = { world = world, mineFit = function() end, moveCharacter = function(_, at) moved = at end }
	Test.run(ctx, player, p, { "all" })
	assert(p.rebirths == 10 and p.essence == 100 * Enchants.rollCost and p.levels.Power == #Upgrades.items.Power.values and p.bag.Eternium == 2 and p.bag.Amethyst == 5)
	assert(Profile.valid(p), "the test miner's save still loads")
	Test.run(ctx, player, p, { "rebirths", "3" })
	Test.run(ctx, player, p, { "essence", "40" })
	Test.run(ctx, player, p, { "starfall", "4" })
	assert(p.rebirths == 3 and p.essence == 100 * Enchants.rollCost + 40 and p.runStarfalls == 4)
	Test.run(ctx, player, p, { "power", "Nova4" })
	Test.run(ctx, player, p, { "power2", "nova1" })
	Test.run(ctx, player, p, { "power2", "swift5" })
	Test.run(ctx, player, p, { "power", "nonsense" })
	assert(p.enchants.s1 == "nova4" and p.enchants.s2 == "swift5", "one kind of power a slot")
	player.Character = Instance.new("Model")
	local reply = Test.run(ctx, player, p, { "depth", "700" })
	assert(string.find(reply, "Shattered Mantle") and string.find(reply, "Rebirth 2"), reply)
	assert(moved and not grid:oreAt(Vector3.new(0, -701, -6)), "a pocket 700 blocks down")
	assert(string.find(Test.run(ctx, player, p, {}), "/test all") and string.find(Test.run(ctx, player, p, { "powers" }), "quake4"))
	-- The pick it gives is the best the miner's rebirths allow, and gold is for trying the workshop.
	local fresh = Profile.new()
	Test.run(ctx, player, fresh, { "pick" })
	assert(fresh.levels.Power == Upgrades.starcaller and fresh.levels.Speed == #Upgrades.items.Speed.values, "no deep pick without rebirths")
	Test.run(ctx, player, fresh, { "rebirths", "5" })
	Test.run(ctx, player, fresh, { "pick" })
	assert(fresh.levels.Power == Upgrades.starcaller + 2, "Rebirth 5 allows the second deep pick")
	Test.run(ctx, player, fresh, { "gold", "5000000" })
	Test.run(ctx, player, fresh, { "gold" })
	assert(fresh.gold == 5000000 + 1e9 and Profile.valid(fresh))
	Test.run(ctx, player, fresh, { "supplies" })
	local Materials = require(Shared.Materials)
	assert(fresh.supplies.CoreBreaker == Materials.supplies.CoreBreaker.max and fresh.charges.Lens == 20 and Profile.valid(fresh),
		"every field supply, as many as can be carried")
	player.Character:Destroy()
end
print("PASS Studio /test commands")
print("ENCHANT_TESTS_PASSED")
