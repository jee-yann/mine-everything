-- Studio RunScript: field supplies. The catalogue and its tabs, crafting and carrying, the treatments
-- on the pick, charges in a real mine, the seismic ping, using supplies, brews and the counter's
-- card. Prints SUPPLIES_TESTS_PASSED.
local Shared = game.ReplicatedStorage.Shared
-- These checks dig a plain mine: the big caves (Shared.Caves) stay shut.
game:GetService("ReplicatedStorage"):SetAttribute("TestCaves", false)
local Server = game.ServerScriptService.Server
local Client = game.StarterPlayer.StarterPlayerScripts.Client
local Config, Ores, Materials = require(Shared.GameConfig), require(Shared.Ores), require(Shared.Materials)
local Enchants, Upgrades, Bonuses, C = require(Shared.Enchants), require(Shared.Upgrades), require(Shared.Bonuses), require(Shared.Collectibles)
local Profile, World, Supplies = require(Server.Profile), require(Server.MineWorld), require(Server.FieldSupplies)

local always = {}
function always:NextNumber() return 0 end
function always:NextInteger(low) return low end

-- The catalogue: every supply sits in one tab, is made of real ore and says what it does.
do
	local tabs, listed = {}, {}
	for _, tab in Materials.tabs do
		assert(#tab.about > 0, tab.id)
		tabs[tab.id] = 0
	end
	local used = {}
	for _, key in Materials.supplyOrder do
		local item = Materials.supplies[key]
		assert(item and not listed[key], key .. " is listed once")
		listed[key] = true
		assert(tabs[item.tab], key .. " has no tab")
		tabs[item.tab] += 1
		assert(#item.name > 0 and (item.detail or key == "Flare" or key == "Temper"), key .. " says what it does")
		assert(next(item.recipe), key .. " costs something")
		for name, count in item.recipe do
			assert(Ores.byName[name] and count >= 1 and count % 1 == 0, key .. ": " .. name)
			used[name] = true
		end
		if item.use then
			assert(item.max and Supplies.uses[item.use] and Materials.useCaptions[item.use], key .. " can be carried and used")
		end
		assert(not (item.max and item.charges), key)
	end
	local count = 0
	for key in Materials.supplies do
		assert(listed[key], key .. " is missing from the order")
		count += 1
	end
	assert(count == 27 and #Materials.tabs == 5, count .. " supplies")
	for id, n in tabs do assert(n >= 3, id .. " has too few supplies") end
	-- Between them they use every ore that isn't kept for the altar or for rebirths.
	for _, ore in Ores.list do
		if not ore.host and ore.name ~= "Starfall" then
			if Enchants.essence[ore.name] and ore.name ~= "Duskiron" then
				assert(not used[ore.name], ore.name .. " is kept for the Enchanting Altar")
			else
				assert(used[ore.name], ore.name .. " has no use at Field Supplies")
			end
		end
	end
	assert(not used.Starfall, "Starfall is for rebirths")
	-- Charges: a bigger blast costs more ore, and the shapes are the right size.
	local function cost(key)
		local total = 0
		for _, n in Materials.supplies[key].recipe do total += n end
		return total
	end
	local sizes = { PowderCharge = 19, Dynamite = 33, BrimstoneBomb = 81, MeteorCharge = 123, CoreBreaker = 257 }
	local before, cells = 0, 0
	for _, key in { "PowderCharge", "Dynamite", "BrimstoneBomb", "MeteorCharge", "CoreBreaker" } do
		local shape = Materials.blastCells(Materials.supplies[key], Vector3.zAxis)
		assert(#shape == sizes[key], key .. " breaks " .. #shape)
		assert(cost(key) > before and #shape > cells, key .. " is a bigger, dearer charge than the last")
		before, cells = cost(key), #shape
	end
	local shaft = Materials.blastCells(Materials.supplies.ShaftCharge, Vector3.zAxis)
	assert(#shaft == 11 and shaft[11] == Vector3.new(0, -10, 0))
	local tunnel = Materials.blastCells(Materials.supplies.TunnelCharge, Vector3.xAxis)
	assert(#tunnel == 22 and table.find(tunnel, Vector3.new(10, 1, 0)) and not table.find(tunnel, Vector3.new(0, -1, 0)))
	-- Each brew is a timed boost the game knows.
	for _, key in { "EmberTea", "ScholarDraught", "DowserDraught", "GildingWash", "FrostSalve" } do
		assert(C.boosts[Materials.supplies[key].boost], key)
	end
end
print("PASS the catalogue: 27 supplies in five tabs, every spare ore used, charges by size")

-- Crafting and carrying.
do
	local p = Profile.new()
	assert(not next(p.supplies) and not next(p.charges) and Profile.valid(p))
	p.levels.Capacity = #Upgrades.items.Capacity.values
	p.bag = { Coal = 40, Pyrite = 12 }
	local no, why = Profile.buySupply(p, "Dynamite")
	assert(not no and string.find(why, "Copper") and p.bag.Coal == 40, "missing ore: nothing is taken")
	for n = 1, 5 do
		assert(Profile.buySupply(p, "PowderCharge") and p.supplies.PowderCharge == n)
	end
	assert(p.bag.Coal == 10 and p.bag.Pyrite == 2)
	local full, limit = Profile.buySupply(p, "PowderCharge")
	assert(not full and string.find(limit, "5") and p.bag.Coal == 10, "five at most")
	-- A treatment can't be crafted again until it runs out.
	p.bag.Quartz, p.bag.Silver = 8, 4
	assert(Profile.buySupply(p, "Lens") and p.charges.Lens == 20 and p.bag.Quartz == 4)
	assert(not Profile.buySupply(p, "Lens") and p.bag.Quartz == 4)
	assert(Profile.valid(p))
	-- Saves: unknown or overfull supplies are refused; an old save gets empty tables.
	local bad = Profile.new()
	bad.supplies.Nonsense = 1
	assert(not Profile.valid(bad))
	bad.supplies = { PowderCharge = 6 }
	assert(not Profile.valid(bad))
	bad.supplies, bad.charges = {}, { PowderCharge = 1 }
	assert(not Profile.valid(bad), "a charge isn't a treatment")
	bad.charges = { Lens = 21 }
	assert(not Profile.valid(bad))
	local old = Profile.new()
	old.supplies, old.charges = nil, nil
	local loaded = assert(require(Server.DataService).claim({ profile = old }, "new session", 1000)).profile
	assert(type(loaded.supplies) == "table" and type(loaded.charges) == "table")
	-- A rebirth empties them with the rest of the run's gear.
	p.runStarfalls = 99
	Profile.rebirth(p)
	assert(not next(p.supplies) and not next(p.charges))
end
print("PASS crafting, carry limits, treatments, saves, rebirth")

-- Treatments on the pick, a charge an ore.
do
	local p = Profile.new()
	p.levels.Capacity = 10
	p.charges = { Loupe = 2, Sieve = 2, Lens = 1 }
	-- Plain stone uses nothing.
	Profile.recordCut(p, "Stone", 5, always)
	assert(p.charges.Loupe == 2 and p.charges.Sieve == 2 and p.charges.Lens == 1)
	-- A gem: the loupe lifts its purity to 80, the sieve adds a piece, the lens rolls again.
	local _, grade, units = Profile.recordCut(p, "Garnet", 60, always)
	assert(grade == 80 and units == 2 and p.bag.Garnet == 2, "loupe and sieve on a gem")
	assert(p.charges.Loupe == 1 and p.charges.Sieve == 1 and p.charges.Lens == nil)
	-- An ore that isn't a gem leaves the loupe alone.
	local _, plain = Profile.recordCut(p, "Iron", 60, always)
	assert(plain < 80 and p.charges.Loupe == 1 and p.charges.Sieve == nil and p.bag.Iron == 2)
	-- No room, no extra piece.
	local tight = Profile.new()
	tight.charges = { Sieve = 1 }
	tight.bag.Stone = Profile.stat(tight, "Capacity") - 1
	local _, _, one = Profile.recordCut(tight, "Coal", 5, always)
	assert(one == 1 and tight.charges.Sieve == nil)
end
print("PASS lens, loupe and sieve")

-- In the mine.
local world = World.new(9191)
world:generate()
local grid = world.grid
local function quietCell(row, reach)
	for x = 60, 600, 11 do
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
	-- A charge breaks the plain rock in its shape and leaves every ore standing.
	local item = Materials.supplies.Dynamite
	local cell = quietCell(40, 3)
	local shape = Materials.blastCells(item, Vector3.zAxis)
	local rock, ores = 0, {}
	for _, offset in shape do
		local ore = grid:oreAt(cell + offset)
		if ore.host then rock += 1 else table.insert(ores, cell + offset) end
	end
	local top = #Upgrades.items.Power.values
	assert(Supplies.blast(world, cell, shape, top, 10) == rock, "every block of plain rock in the blast")
	for _, offset in shape do
		local ore = grid:oreAt(cell + offset)
		assert(ore == nil or not ore.host, "rock is gone")
	end
	for _, at in ores do assert(grid:oreAt(at), "ore is left standing") end
	assert(grid:oreAt(cell + Vector3.new(3, 0, 0)), "and nothing beyond its reach")
	-- A weak pick's charge breaks nothing it couldn't cut; a sealed layer stays sealed.
	local deep = quietCell(200, 2)
	assert(Supplies.blast(world, deep, Materials.blastCells(Materials.supplies.PowderCharge, Vector3.zAxis), 1, 0) == 0)
	local sealed = quietCell(Config.Crater.depthBlocks + 110, 2)
	assert(Supplies.blast(world, sealed, Materials.blastCells(Materials.supplies.PowderCharge, Vector3.zAxis), top, 0) == 0, "no rebirths, no blast")
	assert(Supplies.blast(world, sealed, Materials.blastCells(Materials.supplies.PowderCharge, Vector3.zAxis), top, 2) > 0)
	-- A shaft charge goes straight down.
	local head = quietCell(48, 2)
	Supplies.blast(world, head, Materials.blastCells(Materials.supplies.ShaftCharge, Vector3.zAxis), top, 10)
	local open = 0
	for depth = 0, 10 do
		local ore = grid:oreAt(head - Vector3.yAxis * depth)
		if not ore then open += 1 else assert(not ore.host) end
	end
	assert(open >= 6 and grid:oreAt(head + Vector3.xAxis), open .. " of the shaft is open")

	-- The ping: the nearest rare ore the pick could cut, never Starfall.
	local spot = quietCell(70, 2)
	local reach = Materials.supplies.Ping.reach
	local found = Supplies.nearestRare(world, spot, reach, top, 10)
	-- Rustroot holds nothing Epic by nature, so anything found here was planted.
	assert(found == nil, "nothing rare by nature at row 70")
	grid:plant(spot + Vector3.new(4, 1, -2), Ores.byName.Ruby, false)
	grid:plant(spot + Vector3.new(1, 0, 0), Ores.byName.Starfall, false)
	grid:plant(spot + Vector3.new(0, 2, 0), Ores.byName.Gold, false)
	local at, ore = Supplies.nearestRare(world, spot, reach, top, 10)
	assert(at == spot + Vector3.new(4, 1, -2) and ore == Ores.byName.Ruby, "past the Starfall and the Rare gold, to the ruby")
	assert(Supplies.nearestRare(world, spot, reach, Ores.byName.Ruby.hardness - 1, 10) == nil, "too hard for this pick")
	assert(Supplies.nearestRare(world, spot, 3, top, 10) == nil, "out of a shorter reach")
end
print("PASS charges leave ore standing, respect the pick and sealed layers; the ping finds rare ore")

-- Using supplies: a stand-in miner in the real mine.
do
	local sent = {}
	local feedback = {}
	function feedback:FireAllClients(...) table.insert(sent, { ... }) end
	function feedback:FireClient(_, ...) table.insert(sent, { ... }) end
	local moved, fitted
	local entrance = world.origin + Vector3.new(0, 30, 20)
	local ctx = { world = world, net = { Feedback = feedback }, entrance = entrance,
		mineFit = function(_, inside) fitted = inside end, moveCharacter = function(_, at) moved = at end }
	local character = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name, root.Anchored, root.Parent = "HumanoidRootPart", true, character
	Instance.new("Humanoid").Parent = character
	character.Parent = workspace
	local attributes = {}
	local player = { Character = character, DisplayName = "Tester" }
	function player:GetAttribute(key) return attributes[key] end
	function player:SetAttribute(key, value) attributes[key] = value end
	local p = Profile.new()
	p.levels.Power, p.rebirths = #Upgrades.items.Power.values, 10
	local s = { profile = p }
	-- Rustroot Caverns hold nothing Epic by nature, so the ping below finds what is planted.
	local spot = quietCell(76, 3)
	grid:hollow(spot)
	root.CFrame = CFrame.new(grid:center(spot))
	assert(Config.inMine(root.Position - world.origin))

	-- None packed: nothing happens.
	local ok, why = Supplies.use(ctx, player, s, "Rope")
	assert(not ok and string.find(why, "none packed"))
	assert(not Supplies.use(ctx, player, s, "Lens") and not Supplies.use(ctx, player, s, "Nonsense"), "only carried supplies are used")
	-- A brew is a timed boost.
	p.supplies = { EmberTea = 2, Rope = 1, Anchor = 1, Flag = 1, Lantern = 4, Ping = 1, Firework = 1, PowderCharge = 1 }
	assert(Supplies.use(ctx, player, s, "EmberTea") and p.supplies.EmberTea == 1)
	assert((p.col.boosts.emberTea or 0) > os.time() + Materials.brewMinutes * 60 - 5)
	-- The anchor is spent when set; going back to it is free, from the surface, once.
	assert(Supplies.use(ctx, player, s, "Anchor") and p.supplies.Anchor == nil and attributes.AnchorSet == true)
	assert(not Supplies.use(ctx, player, s, "Anchor"), "already set")
	-- The rope hauls the miner to the doorway.
	assert(Supplies.use(ctx, player, s, "Rope") and p.supplies.Rope == nil and fitted == false)
	assert((moved.Position - entrance).Magnitude < 0.01)
	root.CFrame = CFrame.new(world.origin + Vector3.new(0, 40, 60))
	assert(not Config.inMine(root.Position - world.origin))
	assert(not Supplies.use(ctx, player, s, "Rope") and not Supplies.use(ctx, player, s, "Flag") and not Supplies.use(ctx, player, s, "PowderCharge"),
		"these need the mine")
	assert(Supplies.use(ctx, player, s, "Anchor") and fitted == true and attributes.AnchorSet == nil and s.anchor == nil)
	assert((moved.Position - grid:center(spot)).Magnitude < 0.01, "back at the anchor")
	local gone, reason = Supplies.use(ctx, player, s, "Anchor")
	assert(not gone and string.find(reason, "none packed"))
	-- Back in the mine: a flag (one at a time), lanterns (three at a time), a ping and a firework.
	root.CFrame = CFrame.new(grid:center(spot))
	assert(Supplies.use(ctx, player, s, "Flag") and s.flag.Parent == world.flares)
	assert(s.flag:FindFirstChildWhichIsA("TextLabel", true).Text == "Tester's claim")
	for _ = 1, 4 do assert(Supplies.use(ctx, player, s, "Lantern")) end
	local lamps = 0
	for _, child in world.flares:GetChildren() do
		if child.Name == "Opal lantern" then lamps += 1 end
	end
	assert(lamps == 3 and #s.lanterns == 3 and p.supplies.Lantern == nil, lamps .. " lanterns")
	table.clear(sent)
	grid:plant(spot + Vector3.new(2, 0, 0), Ores.byName.Diamond, false)
	assert(Supplies.use(ctx, player, s, "Ping") and sent[1][1] == "ping" and sent[1][3] == "Diamond")
	assert((sent[1][2] - grid:center(spot + Vector3.new(2, 0, 0))).Magnitude < 0.01)
	assert(Supplies.use(ctx, player, s, "Firework") and sent[2][1] == "firework" and sent[2][4] == "Tester")
	-- A charge: a fuse, then the rock around it goes and everyone is told.
	table.clear(sent)
	assert(Supplies.use(ctx, player, s, "PowderCharge") and p.supplies.PowderCharge == nil and s.fuse)
	assert(world.flares:FindFirstChild("Lit charge"), "the charge sits where it was set")
	p.supplies.PowderCharge = 1
	local twice, wait = Supplies.use(ctx, player, s, "PowderCharge")
	assert(not twice and string.find(wait, "One fuse") and p.supplies.PowderCharge == 1)
	task.wait(Materials.fuseSeconds + 0.4)
	assert(not s.fuse and not world.flares:FindFirstChild("Lit charge"))
	assert(sent[1] and sent[1][1] == "blast" and sent[1][4] >= 1, "the blast is announced")
	for _, offset in Materials.blastCells(Materials.supplies.PowderCharge, Vector3.zAxis) do
		local ore = grid:oreAt(spot + offset)
		assert(ore == nil or not ore.host, "the rock round the charge is gone")
	end
	character:Destroy()
end
print("PASS using supplies: brew, anchor, rope, flag, lanterns, ping, firework, a lit charge")

-- Brews in the sums.
do
	local now = 1000
	local function state(boosts)
		return Bonuses.make({}, { boosts = boosts }, 0, 0, now, {}, false)
	end
	local plain = state({})
	assert(Bonuses.speed(state({ emberTea = now + 60 })) == Bonuses.speed(plain) + 0.1)
	assert(Bonuses.xp(state({ scholar = now + 60 })) == Bonuses.xp(plain) * 1.25)
	assert(Bonuses.gold(state({ gilding = now + 60 })) == Bonuses.gold(plain) * 1.2)
	assert(Bonuses.luck(state({ dowser = now + 60 })) == 1.5 and Bonuses.luck(state({ dowser = now + 60, luck2 = now + 60 })) == 2,
		"the draught doesn't add to a bigger luck boost")
	assert(Bonuses.luck(state({ dowser = now - 1 })) == 1 and Bonuses.left(state({ salve = now + 30 }), "salve") == 30)
end
print("PASS brews: speed, XP, gold, luck and lava")

-- The counter's card: a tab for each kind, a row for every supply.
do
	local Panel = require(Client.SuppliesPanel)
	local attributes = { HeldCoal = 6, HeldPyrite = 1, SupplyDynamite = 5, ChargeLens = 7, TemperCharges = 3, Flares = 2 }
	local player = {}
	function player:GetAttribute(key) return attributes[key] end
	local sent = {}
	local net = { Action = {} }
	function net:GetAttribute() return nil end
	function net.Action:FireServer(...) table.insert(sent, { ... }) end
	local overlay = Instance.new("Frame")
	local panel = Panel.new({ player = player, net = net, overlay = overlay, closeMap = function() end, preferences = { values = { MenuMotion = false } } })
	panel:open()
	local rows = 0
	for key in panel.rows do
		assert(Materials.supplies[key], key)
		rows += 1
	end
	assert(rows == 27 and panel.tab == "Blasting" and panel.lists.Blasting.Visible and not panel.lists.Brews.Visible)
	-- Short of pyrite: the button says what is missing. A full stack says so.
	local powder, dynamite = panel.rows.PowderCharge, panel.rows.Dynamite
	assert(powder.button.Text == "Need 1 Pyrite" and not powder.button.Interactable and powder.stock.Text == "0 / 5 packed")
	assert(string.find(powder.needs.Text, "Coal 6/6", 1, true) and string.find(powder.needs.Text, "Pyrite 1/2", 1, true))
	assert(dynamite.button.Text == "Full" and dynamite.stock.Text == "5 / 5 packed")
	attributes.HeldPyrite = 2
	panel:refresh()
	assert(powder.button.Text == "Craft" and powder.button.Interactable)
	-- The other tabs.
	panel.tab = "Pick"
	panel:refresh()
	assert(panel.lists.Pick.Visible and not panel.lists.Blasting.Visible)
	assert(panel.rows.Lens.button.Text == "In use" and panel.rows.Lens.stock.Text == "7 ores left")
	assert(panel.rows.Temper.button.Text == "Tempered" and string.find(panel.rows.Temper.effect.Text, "25 hard cuts"))
	panel.tab = "Survey"
	panel:refresh()
	assert(panel.rows.Flare.stock.Text == "2 packed" and string.find(panel.rows.Flare.effect.Text, "30s of light"))
	assert(panel.lists.Survey.Supplies:FindFirstChild("Seismic ping") and panel.lists.Curios.Supplies:FindFirstChild("Firework"))
	overlay:Destroy()
end
print("PASS the Field Supplies card: tabs, stock, what is missing")
print("SUPPLIES_TESTS_PASSED")
