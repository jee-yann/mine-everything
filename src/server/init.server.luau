local Players = game:GetService("Players")
local Rep = game:GetService("ReplicatedStorage")
local Config, Upgrades = require(Rep.Shared.GameConfig), require(Rep.Shared.Upgrades)
local World, MineSite = require(script.MineWorld), require(script.MineSite)
local E, Guide = require(Rep.Shared.Expeditions), require(Rep.Shared.FieldGuide)
local Ores = require(Rep.Shared.Ores)
local Purity = require(Rep.Shared.OrePurity)
local Materials = require(Rep.Shared.Materials)
local Field = require(Rep.Shared.FieldRewards)
local Pulse = require(script.MinePulse)
local Skills = require(Rep.Shared.Skills)
local Flare = require(script.SurveyFlare)
-- A live server says out loud when playtest switches are still on or purchases have no IDs yet, so
-- it can't be missed before release (see the PR's "Before release" list).
if not game:GetService("RunService"):IsStudio() then
	local on = {}
	for _, flag in { "AllFxForTesting", "FreeUnconfiguredItems", "AllowProgressReset" } do
		if Config[flag] then table.insert(on, flag) end
	end
	local Shop, missing = require(Rep.Shared.StoreConfig), 0
	for _, list in { Shop.passes, Shop.products } do
		for _, item in list do
			if item.id == 0 and not item.retired then missing += 1 end
		end
	end
	if #on > 0 or missing > 0 then
		warn(string.format("Mine EVERYTHING! playtest build: %s on, %d purchase%s without an ID", if #on > 0 then table.concat(on, ", ") else "no flags",
			missing, if missing == 1 then "" else "s"))
	end
end
local Preferences = require(Rep.Shared.Preferences)
local Store, Collection, Cosmetics = require(script.Store), require(script.Collection), require(script.Cosmetics)
local Analytics = require(script.Analytics)
local Bonuses, C = require(Rep.Shared.Bonuses), require(Rep.Shared.Collectibles)
local Geodes, StoreConfig = require(Rep.Shared.Geodes), require(Rep.Shared.StoreConfig)
local equipKit = require(script.ProspectorKit)
local Pickaxe = require(script.Pickaxe)
local Rebirth = require(Rep.Shared.Rebirth)
local Enchants = require(Rep.Shared.Enchants)
local Enchanting = require(script.Enchanting)
local FieldSupplies = require(script.FieldSupplies)
local enchantRandom = Random.new()
local FriendsHere = require(script.FriendsHere)
local Data, Profile, Mining = require(script.DataService), require(script.Profile), require(script.MiningService)
local PIXELII_USER_ID = 45241447

local surface = workspace:WaitForChild("CitrineCove")
local seeds = Random.new()
local studioSeed = if game:GetService("RunService"):IsStudio() then script:GetAttribute("StudioMineSeed") else nil
local world = World.new(studioSeed or seeds:NextInteger(1, 2147483646), surface)
-- In Studio a Starfall waits in the first layer, so the find and the rebirth can be tried. Set the
-- StudioStarfall attribute on this script to false to turn it off. Tests and live servers never get it.
local function studioStarfall()
	if not game:GetService("RunService"):IsStudio() then return false end
	if Rep:GetAttribute("StudioStarfall") == true then return true end
	return script:GetAttribute("StudioStarfall") ~= false and not Rep:GetAttribute("MiningTestMode")
end
world.practiceStarfall = studioStarfall()
Rep:GetAttributeChangedSignal("StudioStarfall"):Connect(function()
	world.practiceStarfall = studioStarfall()
	if world.practiceStarfall and world.ready then world:plantStarfall() end
end)
local site = MineSite.bind(surface, world)
-- Every place a miner is served: the authored counters, and the Enchanting Altar's prompt.
local prompts = table.clone(site.stations)
prompts.Enchant = site.altar
local landing = site.spawn.Position + Vector3.yAxis * 4
local minePath = surface["Sand path and bridge"]["Portal paving"]
local entrance = minePath.Position + Vector3.yAxis * (minePath.Size.Y / 2 + 3.5)
local net = Instance.new("Folder")
net.Name = "EndlessMiningNet"
net:SetAttribute("Origin", world.origin)
net:SetAttribute("Landing", landing)
net:SetAttribute("Entrance", entrance)
net:SetAttribute("DigFloor", world.origin + Vector3.new(0, Config.FloorY, (Config.HallFront + Config.HallBack) / 2))
net:SetAttribute("DigFloorSize", Vector3.new(2 * Config.HallHalfWidth, Config.Cell, Config.HallFront - Config.HallBack))
net:SetAttribute("Ready", false)
net:SetAttribute("OrderDay", math.floor(os.time() / 86400))
for _, name in { "Mine", "Action", "Feedback", "Dust", "Swing", "Ground", "Peek" } do
	local event = Instance.new(if name == "Dust" then "UnreliableRemoteEvent" else "RemoteEvent")
	event.Name, event.Parent = name, net
end
net.Parent = Rep

local sessions, loading, closing, nextAction = {}, {}, {}, {}
local shuttingDown = false
local geodeRandom = Random.new()
-- What a miner's passes and boosts add up to right now (see Shared.Bonuses).
local function bonusState(player, p)
	return Bonuses.make(Store.benefits(player), p.col, p.rebirths, nil, os.time(), p.skills, player:GetAttribute("NearMiner") == true)
end
-- GiftClock is the moment today's play time counted from. It only moves when the clock is capped or reset.
local function updateGifts(player, session, now)
	Field.trackGifts(session, now)
	local p = session.profile
	local clock, shown = now - p.giftSeconds, player:GetAttribute("GiftClock")
	if p.giftSeconds >= Field.maxGiftTime and shown and shown <= clock then clock = shown end
	if not shown or math.abs(shown - clock) > 1 then player:SetAttribute("GiftClock", clock) end
	if player:GetAttribute("GiftClaims") ~= p.giftClaims then player:SetAttribute("GiftClaims", p.giftClaims) end
	if player:GetAttribute("GiftReset") ~= p.giftStart + Field.cooldown then player:SetAttribute("GiftReset", p.giftStart + Field.cooldown) end
end
local function applySkills(player, p)
	local char = player.Character
	if not char then
		return
	end
	local human = char:FindFirstChildOfClass("Humanoid")
	if not human then
		return
	end
	local owned = p.skills
	char:SetAttribute("PickReach", Config.Reach + Skills.bonus(owned, "reach"))
	-- Worn trails add movement speed (Collectibles.speeds), on top of skills.
	human.WalkSpeed = Skills.walkSpeed(owned, p.bag, Profile.used(p), Profile.stat(p, "Capacity")) * (1 + C.wornSpeed(p.col) / 100)
	local jump = 1 + (Skills.bonus(owned, "jump") + (if owned.Summit then 10 else 0)) / 100
	human.JumpHeight = game.StarterPlayer.CharacterJumpHeight * jump
	human.JumpPower = game.StarterPlayer.CharacterJumpPower * math.sqrt(jump)
	local lamp = char:FindFirstChild("Mining lamp", true)
	if lamp then
		lamp.Range = 25 + Skills.bonus(owned, "lamp")
	end
end
-- Writes an attribute only when its value changed. sync runs after every cut and touches about 150
-- attributes, nearly all unchanged, so this keeps the per-cut replication small.
local function put(player, key, value)
	if player:GetAttribute(key) ~= value then player:SetAttribute(key, value) end
end
-- The title a miner wears: the one they picked while they still hold it, else their rank. An All
-- Passes Bundle owner who has never picked one wears Celestial Miner.
local function shownTitle(player, p)
	local level, benefits = E.level(p.xp), Store.benefits(player)
	if p.title and E.titleOwned(p.title, level, benefits) then return p.title end
	if p.title == nil and benefits.Everything then return E.celestialTitle end
	return (E.rank(level))
end
local function sync(player, p, awardName)
	put(player, "Level", E.level(p.xp))
	put(player, "EquippedTitle", shownTitle(player, p))
	local encoded = Collection.encode(p.col, os.time())
	if player:GetAttribute("Collection") ~= encoded then
		put(player, "Collection", encoded)
	end
	put(player, "Trail", p.col.trail or "")
	put(player, "Ribbon", p.col.ribbon or "")
	put(player, "Aura", p.col.aura or "")
	put(player, "Bag", p.col.bag or "")
	-- What a Gold Bundle would pay right now, for the Shop to show.
	put(player, "GoldBundle", Store.goldCrate(p))
	put(player, "StarterBought", p.store.starter == true)
	put(player, "VipChestAt", p.store.vipAt or 0)
	p.bigPack = Store.benefits(player).BiggerPack == true
	put(player, "SkillPoints", Guide.points(p.xp, p.skills))
	put(player, "Rebirths", p.rebirths)
	put(player, "RunStarfalls", p.runStarfalls)
	-- Enchanting: Essence, the power in each slot, and a roll waiting to be kept or let go.
	-- Field supplies carried, and treatments on the pick.
	for key, item in Materials.supplies do
		if item.max then
			put(player, "Supply" .. key, p.supplies[key] or 0)
		elseif item.charges then
			put(player, "Charge" .. key, p.charges[key] or 0)
		end
	end
	put(player, "Essence", p.essence)
	put(player, "Enchant1", p.enchants.s1)
	put(player, "Enchant2", p.enchants.s2)
	put(player, "EnchantPending", p.enchants.pending)
	put(player, "EnchantPendingSlot", p.enchants.pendingSlot)
	put(player, "EnchantPity", p.enchants.pity)
	player.leaderstats.Level.Value = E.level(p.xp)
	put(player, "Gold", p.gold)
	put(player, "StampDay", p.stampDay)
	put(player, "StampAt", p.stampAt)
	put(player, "StampCount", p.stampCount)
	put(player, "HasteCuts", p.hasteCuts)
	put(player, "StoneChips", p.stoneChips)
	put(player, "CavePulses", p.pulses)
	put(player, "OreCompass", p.oreCompass == true)
	put(player, "Used", Profile.used(p))
	put(player, "PackSlots", Profile.stat(p, "Capacity"))
	local trailSpeed = C.wornSpeed(p.col)
	if p.skills.PackMule or p.skills.Rockhound or player:GetAttribute("TrailSpeed") ~= trailSpeed then
		put(player, "TrailSpeed", trailSpeed)
		applySkills(player, p)
	end
	put(player, "BagValue", Profile.value(p.bag, p.grades, p.skills.Broker))
	put(player, "Flares", p.flares)
	put(player, "TemperCharges", p.temper)
	put(player, "DailyClaim", p.dailyClaim)
	put(player, "Mined", p.mined)
	put(player, "ExpeditionStep", Profile.expeditionStep(p))
	put(player, "MiningXP", p.xp)
	Analytics.progress(player, p, Profile.facts(p))
	put(player, "Jobs", p.jobs)
	put(player, "ClaimedJobs", p.claimedJobs)
	for _, award in Guide.achievements do
		put(player, "Award" .. award.id, Guide.progress(p, award))
	end
	for _, ore in Ores.list do
		put(player, "Lifetime" .. ore.name, p.counts[ore.name] or 0)
		put(player, "Held" .. ore.name, p.bag[ore.name] or 0)
		if not ore.host then
			put(player, "Grades" .. ore.name, Purity.encode(p.grades[ore.name]))
			put(player, "BestPurity" .. ore.name, p.bestPurity[ore.name] or 0)
		end
		put(player, "Found" .. ore.name, p.discoveries[ore.name] == true)
	end
	for _, key in Upgrades.order do
		put(player, key, p.levels[key])
	end
	player.leaderstats.Gold.Value = p.gold
	player.leaderstats.Depth.Value = Profile.depthRecord(p)
	if awardName then
		net.Feedback:FireClient(player, "achievement", awardName)
	end
end
local Ascent = require(script.Ascent)
local function moveCharacter(character, destination)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		local owner = Players:GetPlayerFromCharacter(character)
		local session = owner and sessions[owner]
		if session then
			session.climb = nil
		end
		root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
		character:PivotTo(destination)
	end
end
local function mineFit(char, inside)
	local base = char:GetAttribute("SurfaceScale")
	if inside and not base then
		base = char:GetScale()
		local head = char:FindFirstChild("Head")
		local foot = char:FindFirstChild("LeftFoot") or char:FindFirstChild("Left Leg")
		if head and foot then
			local height = head.Position.Y + head.Size.Y / 2 - foot.Position.Y + foot.Size.Y / 2
			char:SetAttribute("SurfaceScale", base)
			local clearance = Config.Cell - 0.5
			char:ScaleTo(base * math.min(1, clearance / math.max(height, clearance)))
		end
	elseif not inside and base then
		char:ScaleTo(base)
		char:SetAttribute("SurfaceScale", nil)
	end
end
-- Seconds after the Surface action that a trip ends even if the client never says its screen is black.
local surfaceDeadline = 6
-- The end of a trip up (`travel`, made by the Surface action or a renewal): the miner is stood
-- outside, facing away from the mine (or, for a renewal, at their spot facing the boarded doorway),
-- and their screen is told it can clear. Whoever comes first ends it: the client saying its screen
-- is black, or the server's own deadline on a slow connection.
local function land(player, s, travel)
	if s.travel ~= travel then return end
	s.travel = nil
	if player.Character == travel.character then
		mineFit(travel.character, false)
		applySkills(player, s.profile)
		moveCharacter(travel.character, travel.spot or CFrame.lookAt(entrance, entrance + Vector3.zAxis))
	end
	if player.Parent == Players then
		net.Feedback:FireClient(player, "arrive", travel.id)
	end
end
-- A miner who has yet to break their first block starts at the mine door, facing in, rather than at
-- the plaza: the first thing they do is mine. Everyone else starts at the plaza.
local doorstep = entrance + Vector3.zAxis * 10
local function spawnSpot(player)
	local s = sessions[player]
	if s and Profile.expeditionStep(s.profile) == "Dig" then
		return CFrame.lookAt(doorstep, doorstep - Vector3.zAxis)
	end
	return CFrame.new(landing)
end
-- Sends a new character to its spawn spot. A move made just as a character spawns can be lost to its
-- own client, which moves it, so the client makes sure of the door too (client/init).
local function placeSpawned(player, character)
	moveCharacter(character, spawnSpot(player))
end
local function onCharacter(player, character)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root or player.Character ~= character then
		return
	end
	placeSpawned(player, character)
	-- Avatar appearance can replace the head after spawn. Keep the light on the rig.
	if not root:FindFirstChild("Lamp mount") then
		local mount = Instance.new("Attachment")
		local head = character:FindFirstChild("Head")
		mount.Name = "Lamp mount"
		mount.Position = if head then root.CFrame:PointToObjectSpace(head.Position) else Vector3.new(0, 1.5, 0)
		local lamp = Instance.new("PointLight")
		lamp.Name, lamp.Color, lamp.Range, lamp.Brightness = "Mining lamp", Color3.fromRGB(255, 236, 213), 25, 0.8
		-- No shadows from the server copy: each client turns on shadows for its own lamp only.
		lamp.Shadows = false
		lamp.Parent, mount.Parent = mount, root
	end
	if sessions[player] then
		applySkills(player, sessions[player].profile)
	end
	task.spawn(equipKit, player, character)
	task.spawn(Pickaxe.equip, player, character)
end
local function join(player)
	if loading[player] or sessions[player] or shuttingDown then
		return
	end
	loading[player] = true
	-- The game's owner: an OWNER tag over the head and in chat, in place of the VIP tag.
	if player.UserId == PIXELII_USER_ID or (game.CreatorType == Enum.CreatorType.User and game.CreatorId == player.UserId) then
		player:SetAttribute("Owner", true)
	end
	Store.join(player)
	Cosmetics.join(player)
	player.RespawnLocation = site.spawn
	player.CharacterAppearanceLoaded:Connect(function(char)
		task.spawn(equipKit, player, char)
		Pickaxe.equip(player, char)
	end)
	player.CharacterAdded:Connect(function(char)
		onCharacter(player, char)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
	local session = Data.open(player)
	if player.Parent ~= Players or shuttingDown then
		Data.save(player, session, true)
		loading[player] = nil
		return
	end
	local board = Instance.new("Folder")
	board.Name = "leaderstats"
	for _, name in { "Level", "Gold", "Depth" } do
		local stat = Instance.new("IntValue")
		stat.Name, stat.Parent = name, board
	end
	board.Parent = player
	sessions[player], loading[player] = session, nil
	Collection.passRewards(session.profile.col, Store.benefits(player), session.profile.preferences.TrailEnabled)
	updateGifts(player, session, os.time())
	for key, value in session.profile.preferences do
		player:SetAttribute(key, value)
	end
	for entry in session.profile.viewed do
		player:SetAttribute("Seen" .. entry, true)
	end
	for _, node in Skills.nodes do
		player:SetAttribute("Skill" .. node.id, session.profile.skills[node.id] == true)
	end
	sync(player, session.profile)
	applySkills(player, session.profile)
	player:SetAttribute("IntroSeen", session.profile.introSeen)
	-- The character usually spawns before the save has loaded, at the plaza: a miner who has yet to
	-- mine goes on to the mine door now.
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and (root.Position - landing).Magnitude < 12 and Profile.expeditionStep(session.profile) == "Dig" then
		placeSpawned(player, char)
	end
	player:SetAttribute("ProfileReady", true)
	-- Skills that stopped connecting after a tree update came back as points (Skills.prune).
	local refunded = session.profile.refunded
	session.profile.refunded = nil
	if refunded then
		task.delay(6, function()
			if player.Parent == Players then net.Feedback:FireClient(player, "skillsRefunded", refunded) end
		end)
	end
end
local CaveCaches = require(game:GetService("ReplicatedStorage").Shared.CaveCaches)
local cacheRng = Random.new()
world.grid.onFeature = function(player, kind, item)
	local s, char = sessions[player], player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local human = char and char:FindFirstChildOfClass("Humanoid")
	if
		not s
		or s.resetting
		or s.travel
		or not world.ready
		or not human
		or human.Health <= 0
		or not root
		or not item:IsDescendantOf(world.grid.folder)
	then
		return false
	end
	local delta = root.Position - item.Position
	if kind == "Lava" then
		if
			math.abs(delta.X) > item.Size.X / 2 + 1.55
			or math.abs(delta.Z) > item.Size.Z / 2 + 1.55
			or math.abs(delta.Y) > 5
			or os.clock() < (s.lavaUntil or 0)
		then
			return false
		end
		-- A Frost salve (Field Supplies) keeps the lava off.
		if Bonuses.left(bonusState(player, s.profile), "salve") > 0 then return false end
		s.lavaUntil = os.clock() + 2
		local lost = Profile.spill(s.profile)
		moveCharacter(char, CFrame.lookAt(entrance, entrance - Vector3.zAxis))
		sync(player, s.profile)
		net.Feedback:FireClient(
			player,
			"hint",
			if lost == 0
				then "Lava rescue · Your pack is safe"
				else string.format("Lava rescue · Lost %d carried block%s", lost, if lost == 1 then "" else "s")
		)
		return true
	end
	if delta.Magnitude > 10 then
		return false
	end
	local depth = Config.depthInBlocks(world.origin.Y - item.Position.Y)
	if kind == "Egg" then
		-- A drake egg deep in the mine holds a Starfall Crate, and some gold.
		local gold = 25 + 5 * math.floor(depth / 10)
		s.profile.gold += gold
		s.profile.col.items.StarfallGeode = (s.profile.col.items.StarfallGeode or 0) + 1
		sync(player, s.profile)
		net.Feedback:FireClient(player, "caveCache", gold, true)
		return true
	end
	-- A lost miner's chest: a reel spins (client/CacheReel) to what is rolled here (Shared.CaveCaches): gold,
	-- XP or a field supply. A supply the miner can't carry another of comes as gold instead.
	local entry = CaveCaches.roll(depth, cacheRng)
	if entry.kind == "supply" and not Profile.packSupply(s.profile, entry.id) then entry = CaveCaches.pool[1] end
	local amount = CaveCaches.amount(entry, depth)
	if entry.kind == "gold" then
		s.profile.gold += amount
	elseif entry.kind == "xp" then
		s.profile.xp += amount
	end
	sync(player, s.profile)
	net.Feedback:FireClient(player, "caveReel", entry.index, amount, depth)
	return true
end
local function leave(player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player], closing[player], nextAction[player] = nil, true, nil
	Store.leave(player)
	-- Where a new miner gave up on the first trip (Analytics.place). Their character is usually gone
	-- by now, so it's where the server last saw them. Guarded, so nothing here can stop the save below.
	local logged, problem = pcall(function()
		local p = session.profile
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local place = Analytics.place(p, root and root.Position - world.origin, Profile.stat(p, "Power"))
			or session.place or "No character"
		Analytics.left(player, p, Profile.expeditionStep(p), place, Profile.used(p), Profile.stat(p, "Capacity"))
	end)
	if not logged then warn("Analytics on leave", problem) end
	Analytics.leave(player)
	Data.save(player, session, true)
	closing[player] = nil
end

local function atCounter(player, prompt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	return root
		and humanoid
		and humanoid.Health > 0
		and (root.Position - prompt.Parent.Position).Magnitude <= prompt.MaxActivationDistance + 1
end

local counterFor = { Sell = "Sell", Buy = "Shop", Supply = "Supplies", Infuse = "Enchant", InfuseUndo = "Enchant", EnchantRoll = "Enchant" }
-- What server/FieldSupplies needs to move a miner and to place things in the mine.
local supplyCtx = { world = world, net = net, mineFit = mineFit, moveCharacter = moveCharacter, entrance = entrance }
-- Ore offered for Essence can be taken back until a roll spends Essence. What was offered is kept
-- for the visit only (session.offered), and EssenceOffered tells the client how much it gave.
local function setOffered(player, s, offered)
	s.offered = offered
	player:SetAttribute("EssenceOffered", if offered then offered.essence else nil)
end

-- Sells the whole pack wherever the miner is (Sell Anywhere, Auto-Sell). Returns the gold.
local function sellAll(player)
	local s = sessions[player]
	if not s or s.resetting then return 0 end
	local p = s.profile
	local gold, award, quantity = Profile.sell(p, Bonuses.gold(bonusState(player, p)), nil, nil, p.preferences.KeepAltarOres ~= false)
	if gold and quantity > 0 then
		Analytics.gold(player, p, "Source", gold, "Gameplay", "Ore sale")
		sync(player, p, award)
		net.Feedback:FireClient(player, "sale", gold, quantity, p.gold, nil, "anywhere")
	end
	return gold or 0
end

-- Everyone hears about Server Luck, with the buyer's name and how long it lasts.
local function announceServerLuck(buyer)
	local left = math.max(0, (Rep:GetAttribute("ServerLuckUntil") or 0) - os.time())
	for _, other in Players:GetPlayers() do
		net.Feedback:FireClient(other, "serverLuck", buyer.DisplayName, math.ceil(left / 60), other == buyer)
	end
end

-- Opens one of the miner's crates and shows them what was inside. Legendary and better is announced.
local function openCrate(player, geodeId)
	local s = sessions[player]
	if not s or s.resetting then return false end
	local p = s.profile
	local reward, result = Collection.open(p, geodeId or "Starfall", geodeRandom)
	if not reward then
		net.Feedback:FireClient(player, "hint", result)
		return false
	end
	local award = Profile.unlock(p, "FirstCrate")
	Analytics.milestone(player, p, "Opened a crate")
	sync(player, p, award)
	net.Feedback:FireClient(player, "geode", geodeId or "Starfall", reward.kind, reward.id, reward.count or 1, result)
	local entry = Geodes.entry(reward)
	if C.rarities[entry.rarity].rank >= C.rarities.Legendary.rank then
		for _, other in Players:GetPlayers() do
			net.Feedback:FireClient(other, "geodeAnnounce", player.DisplayName, entry.name, entry.rarity)
		end
	end
	return true
end

-- After a skill reset: every skill is unlearned and its points are back to spend.
local function resetSkills(player)
	local s = sessions[player]
	if not s then return end
	for _, node in Skills.nodes do
		player:SetAttribute("Skill" .. node.id, false)
	end
	applySkills(player, s.profile)
end

-- The Fling product: who the buyer pointed at (their FlingTarget action), and the fling itself. The
-- target is sent flying by their own client (it owns their character); the server only picks who.
local flingTargets = {}
local function fling(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local wanted = flingTargets[player]
	flingTargets[player] = nil
	local target, best, spared = nil, 22, false
	for _, other in Players:GetPlayers() do
		local there = other ~= player and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		-- Nobody at the counters is flung (Config.FlingFreeRadius).
		if there and Config.atCounters(there.Position) then
			spared = spared or (there.Position - root.Position).Magnitude <= 22
			there = nil
		end
		if there then
			local gap = (there.Position - root.Position).Magnitude
			-- The miner they chose, if still close; otherwise whoever is nearest.
			if wanted and other.UserId == wanted.id and gap <= 22 then target, best = other, -1 end
			if gap < best then target, best = other, gap end
		end
	end
	if not target then
		net.Feedback:FireClient(player, "hint", if spared then "Miners at the counters can't be flung" else "Nobody close enough to fling")
		return
	end
	local away = (target.Character.HumanoidRootPart.Position - root.Position) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.zAxis
	net.Feedback:FireClient(target, "flung", player.DisplayName, away)
	net.Feedback:FireClient(player, "hint", "You flung " .. target.DisplayName .. "!")
end
local storeContext = {
	fling = fling,
	openCrate = openCrate,
	resetSkills = resetSkills,
	sessions = sessions,
	saveNow = Data.saveNow,
	sellAll = sellAll,
	announce = announceServerLuck,
	sync = function(player, p) sync(player, p) end,
	feedback = function(player, ...) net.Feedback:FireClient(player, ...) end,
}
Store.onChange = function(player)
	local s = sessions[player]
	if s then
		Collection.passRewards(s.profile.col, Store.benefits(player), s.profile.preferences.TrailEnabled)
		sync(player, s.profile)
	end
end
Store.start(storeContext)
local function action(player, key, option, value)
	local s = sessions[player]
	if not s or type(key) ~= "string" then
		return
	end
	if key == "ResetProgress" then
		if not Config.AllowProgressReset or s.resetting then
			return
		end
		if option ~= (s.resetCount or 0) or shuttingDown or s.travel then
			net.Feedback:FireClient(player, "progressReset", false, "Reopen Settings and try again.")
			return
		end
		local previous = s.profile
		local ok, message = Data.resetProgress(player, s)
		if sessions[player] ~= s or player.Parent ~= Players then
			return
		end
		if ok then
			s.resetCount = (s.resetCount or 0) + 1
			player:SetAttribute("ProgressResets", s.resetCount)
			for entry in previous.viewed do
				player:SetAttribute("Seen" .. entry, nil)
			end
			for id in previous.skills do
				player:SetAttribute("Skill" .. id, false)
			end
			local char = player.Character
			if char then
				char:SetAttribute("MiningSwing", nil)
				mineFit(char, false)
				moveCharacter(char, CFrame.new(landing))
			end
			s.climb, s.lavaUntil = nil, nil
			-- Bought pass rewards come back with the fresh collection.
			Collection.passRewards(s.profile.col, Store.benefits(player), s.profile.preferences.TrailEnabled)
			updateGifts(player, s, os.time())
			sync(player, s.profile)
			applySkills(player, s.profile)
		end
		net.Feedback:FireClient(player, "progressReset", ok, message)
		return
	end
	if key == "Rebirth" then
		-- `option` is the rebirth count the client saw, so a repeated request can't rebirth twice.
		if s.resetting or shuttingDown or s.travel or option ~= s.profile.rebirths then
			return
		end
		local count, kept, crates = Profile.rebirth(s.profile)
		if not count then
			net.Feedback:FireClient(player, "rebirth", false, "Find this rebirth's Starfalls first. The Rebirth card shows where.")
			return
		end
		-- The old run's pack is gone, and with it the ore that could be taken back from the altar.
		setOffered(player, s, nil)
		local char = player.Character
		if char then
			char:SetAttribute("MiningSwing", nil)
			mineFit(char, false)
			moveCharacter(char, CFrame.new(landing))
			task.spawn(Pickaxe.equip, player, char)
		end
		s.climb, s.lavaUntil = nil, nil
		sync(player, s.profile)
		applySkills(player, s.profile)
		task.delay(6, function()
			if player.Parent then
				net.Feedback:FireClient(player, "hint", string.format("You kept %s G and got %d Starfall Crate%s",
					tostring(kept):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""), crates, if crates == 1 then "" else "s"))
			end
		end)
		task.spawn(Data.save, player, s)
		net.Feedback:FireClient(player, "rebirth", true, count)
		-- Everyone reads it in chat; the others also see it on screen.
		for _, other in Players:GetPlayers() do
			net.Feedback:FireClient(other, "rebirthAnnounce", player.DisplayName, count, other == player)
		end
		return
	end
	if s.resetting then
		return
	end
	if key == "ShopOpened" then
		Analytics.shopOpened(player)
		return
	end
	-- The intro film's sets (17,000 parts, src/film) go to one miner, only while they watch it: a
	-- holder in their PlayerGui replicates to them alone (see src/client/Starfall/Sets.luau).
	if key == "FilmSets" then
		local gui = player:FindFirstChildOfClass("PlayerGui")
		local sets = game:GetService("ServerStorage"):FindFirstChild("FilmSets")
		-- Cloning 17,000 parts is real work: at most once every 20 seconds a miner.
		local now = os.clock()
		if gui and sets and not gui:FindFirstChild("Film sets") and now >= (s.filmSetsAt or 0) then
			s.filmSetsAt = now + 20
			local holder = Instance.new("ScreenGui")
			holder.Name, holder.Enabled, holder.ResetOnSpawn = "Film sets", false, false
			local count = 0
			for _, set in sets:GetChildren() do
				local copy = set:Clone()
				count += 1 + #copy:GetDescendants()
				copy.Parent = holder
			end
			holder:SetAttribute("Count", count)
			holder.Parent = gui
		end
		return
	end
	if key == "FilmSetsDone" then
		local gui = player:FindFirstChildOfClass("PlayerGui")
		local holder = gui and gui:FindFirstChild("Film sets")
		if holder then holder:Destroy() end
		return
	end
	if key == "IntroSeen" then
		s.profile.introSeen = true
		player:SetAttribute("IntroSeen", true)
		-- The onboarding funnel's "Finished or skipped the opening", now (not with the next sync, which
		-- never comes for a miner who leaves before mining).
		Analytics.progress(player, s.profile, Profile.facts(s.profile))
		return
	end
	if key == "SkipExpedition" then
		if Profile.expeditionStep(s.profile) ~= "Done" then
			s.profile.firstTrip.skipped = true
			player:SetAttribute("ExpeditionStep", "Skipped")
		end
		return
	end
	if key == "ReturnReady" then
		local travel = s.travel
		if travel and travel.id == option then land(player, s, travel) end
		return
	end
	if key == "Viewed" then
		if Profile.markViewed(s.profile, option, value) then
			player:SetAttribute("Seen" .. option .. value, true)
		end
		return
	end
	if key == "Preference" then
		if option == "TrailEnabled" and not player:GetAttribute("PrismTrail") then
			return
		end
		if Preferences.valid(option, value) and s.profile.preferences[option] ~= value then
			s.profile.preferences[option] = value
			player:SetAttribute(option, value)
		end
		return
	end
	local now = os.clock()
	if
		key ~= "Surface"
		and key ~= "Sell"
		and key ~= "Buy"
		and key ~= "Job"
		and key ~= "JobAll"
		and key ~= "JoinFriend"
		and key ~= "Supply"
		and key ~= "Flare"
		and key ~= "Deliver"
		and key ~= "Stamp"
		and key ~= "Gift"
		and key ~= "Pulse"
		and key ~= "OwnerClear"
		and key ~= "UseSupply"
		and key ~= "Infuse"
		and key ~= "InfuseUndo"
		and key ~= "EnchantRoll"
		and key ~= "EnchantKeep"
		and key ~= "Title"
		and key ~= "Skill"
		and key ~= "OpenGeode"
		and key ~= "Wear"
		and key ~= "UseItem"
		and key ~= "BuyPass"
		and key ~= "BuyProduct"
		and key ~= "VipChest"
		and key ~= "Redeem"
	then
		return
	end
	local times = nextAction[player]
	if not times then
		times = {}
		nextAction[player] = times
	end
	local actionKey = key
	if key == "Job" then
		if type(option) ~= "number" or option % 1 ~= 0 or not E.jobs[option] then
			return
		end
		actionKey = "Job" .. option
	end
	if now < (times[actionKey] or 0) then
		-- A purchase asked for again too soon gets an answer, so the checkout screen never waits on it.
		if key == "BuyPass" or key == "BuyProduct" then net.Feedback:FireClient(player, "hint", "One moment…") end
		return
	end
	times[actionKey] = now + 0.18
	local station = counterFor[key]
	if station and not atCounter(player, prompts[station]) then
		net.Feedback:FireClient(player, "away", station)
		return
	end
	local p = s.profile
	if key == "Stamp" then
		local perHour = Store.goldCrate(p)
		local ctx = { perHour = perHour, power = p.levels.Power, intro = p.col.intro }
		local day, reward = Field.claim(p, os.time(), perHour)
		if day then
			sync(player, p)
			net.Feedback:FireClient(player, "reward", "Daily", day, reward.name, Field.describe(reward, ctx))
		end
	elseif key == "Gift" then
		local at = os.time()
		local perHour = Store.goldCrate(p)
		local ctx = { perHour = perHour, power = p.levels.Power, intro = p.col.intro }
		local given = Field.claimGift(s, at, option, perHour)
		updateGifts(player, s, at)
		if given then
			sync(player, p)
			local last = given[#given]
			net.Feedback:FireClient(player, "reward", "Playtime", option,
				if #given > 1 then #given .. " gifts" else last.name, if #given > 1 then "All collected" else Field.describe(last, ctx))
		end
	elseif key == "OpenGeode" and type(option) == "string" and Geodes.byId[option] then
		-- Crates open from the inventory; they are bought with Robux in the Shop.
		if openCrate(player, option) then times[actionKey] = now + 0.6 end
	elseif key == "Wear" and type(option) == "string" then
		if Collection.wear(p.col, option, if type(value) == "string" then value else nil) then
			sync(player, p)
		end
	elseif key == "UseItem" and type(option) == "string" then
		local item, why = Collection.use(p.col, option, os.time(), p.skills)
		if not item then
			net.Feedback:FireClient(player, "hint", why)
			return
		end
		sync(player, p)
		net.Feedback:FireClient(player, "itemUsed", option)
	elseif (key == "BuyPass" or key == "BuyProduct") and type(option) == "string" then
		times[actionKey] = now + 1
		Analytics.shopStep(player, 2, option)
		Store.prompt(player, s, if key == "BuyPass" then "pass" else "product", option, storeContext)
	elseif key == "FlingTarget" and type(option) == "number" then
		flingTargets[player] = { id = option, at = os.clock() }
	elseif key == "VipChest" then
		local given, why = Store.vipChest(player, s)
		if given then
			sync(player, p)
			net.Feedback:FireClient(player, "reward", "VIP", 0, "Starfall Crate", "Your VIP crate is in your inventory")
		else
			net.Feedback:FireClient(player, "hint", why)
		end
	elseif key == "OwnerClear" or key == "Pulse" then
		local owner = key == "OwnerClear"
		if s.travel or (owner and player.UserId ~= PIXELII_USER_ID) or (not owner and p.pulses < 1) then return end
		times[actionKey] = now + 2
		local count = Pulse.clear(world, player.Character, Profile.stat(p, "Power"), owner, p.rebirths)
		if count > 0 then
			if not owner then p.pulses -= 1 end
			sync(player, p)
			net.Feedback:FireClient(player, "close")
			net.Feedback:FireClient(player, "pulse", player.Character.HumanoidRootPart.Position, Config.Cell * (if owner then 3.25 else 2.25))
			net.Feedback:FireClient(player, "hint", string.format("Cleared %d stone. The ore is yours to mine!", count))
		else
			net.Feedback:FireClient(player, "hint", "Stand near exposed stone underground.")
		end
	elseif key == "UseSupply" and type(option) == "string" then
		-- A carried field supply, from the Inventory (server/FieldSupplies).
		if s.travel then return end
		times[actionKey] = now + 1
		local ok, message = FieldSupplies.use(supplyCtx, player, s, option)
		if ok then
			sync(player, p)
			net.Feedback:FireClient(player, "close")
		end
		if message then net.Feedback:FireClient(player, "hint", message) end
	elseif key == "Infuse" and type(option) == "string" then
		-- Ore from the pack for Essence: one kind, or "All".
		local gained, offered, record = Profile.infuse(p, option)
		if gained > 0 then
			-- Added to anything offered earlier this visit, so one Take back returns it all.
			local sum = s.offered or { essence = 0, ores = {} }
			sum.essence += gained
			for ore, entry in record do
				local before = sum.ores[ore]
				if before then
					before.count += entry.count
					before.grades = before.grades or {}
					for grade, count in entry.grades or {} do before.grades[grade] = (before.grades[grade] or 0) + count end
				else
					sum.ores[ore] = entry
				end
			end
			setOffered(player, s, sum)
			sync(player, p)
			net.Feedback:FireClient(player, "infused", gained, offered)
		else
			net.Feedback:FireClient(player, "enchantRefused", "Bring mystery ores from the mine to offer")
		end
	elseif key == "InfuseUndo" then
		if not s.offered then return end
		local returned, why = Profile.takeBack(p, s.offered)
		if returned then
			setOffered(player, s, nil)
			sync(player, p)
			net.Feedback:FireClient(player, "enchantRefused", string.format("Took back %d ore%s", returned, if returned == 1 then "" else "s"))
		else
			net.Feedback:FireClient(player, "enchantRefused", why)
		end
	elseif key == "EnchantRoll" then
		-- `option` is the slot.
		times[actionKey] = now + 0.6
		local power, equipped = Profile.enchantRoll(p, option, enchantRandom)
		if not power then
			net.Feedback:FireClient(player, "enchantRefused", equipped)
			return
		end
		if equipped then Enchanting.reset(player) end
		-- Essence spent on a roll ends the chance to take ore back.
		setOffered(player, s, nil)
		sync(player, p)
		net.Feedback:FireClient(player, "enchantRoll", power.id, option, equipped)
		-- A Mythic or Divine roll is told to the server.
		if Enchants.rank[power.rarity] >= Enchants.rank.Mythic then
			for _, other in Players:GetPlayers() do
				net.Feedback:FireClient(other, "enchantAnnounce", player.DisplayName, power.id, other == player)
			end
		end
	elseif key == "EnchantKeep" then
		if Profile.enchantResolve(p, option == true) then
			Enchanting.reset(player)
			sync(player, p)
		end
	elseif key == "Supply" and type(option) == "string" then
		local ok, message = Profile.buySupply(p, option)
		if ok then
			sync(player, p)
		end
		net.Feedback:FireClient(player, "hint", message)
	elseif key == "Deliver" then
		local day = math.floor(os.time() / 86400)
		if Profile.deliver(p, day, option) then
			sync(player, p)
			local order = Materials.daily(day)
			net.Feedback:FireClient(
				player,
				"job",
				order.name .. (if p.skills.SupplyRunner then " (+2 Gold Tonics)" else " (+1 Gold Tonic)"),
				order.gold
			)
		end
	elseif key == "Flare" and p.flares > 0 and not s.travel then
		local ok, message = Flare.place(world, player.Character, p.skills)
		if ok then
			times.Flare = now + 2
			p.flares -= 1
			sync(player, p)
			net.Feedback:FireClient(player, "close")
		end
		net.Feedback:FireClient(player, "hint", message)
	elseif key == "Redeem" and type(option) == "string" then
		times[actionKey] = now + 2
		local given, why = require(script.Codes).redeem(p, option, os.time(), require(game:GetService("ReplicatedStorage").Shared.Earnings))
		if given then
			sync(player, p)
			net.Feedback:FireClient(player, "milestone", "CODE REDEEMED", "You got " .. given, Color3.fromRGB(120, 230, 140))
		else
			net.Feedback:FireClient(player, "hint", why)
		end
	elseif key == "Title" then
		if Profile.equipTitle(p, option, Store.benefits(player)) then
			sync(player, p)
		end
	elseif key == "Skill" then
		if type(option) == "string" then
			local learned, award = Profile.learn(p, option)
			if learned then
				player:SetAttribute("Skill" .. option, true)
				sync(player, p, award)
				applySkills(player, p)
				net.Feedback:FireClient(player, "skillLearned", option)
			end
		end
	elseif key == "Surface" then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if s.travel or not root then
			return
		end
		s.tripId = (s.tripId or 0) + 1
		local travel = { id = s.tripId, character = character }
		s.climb = nil
		s.travel = travel
		local depth = math.max(0, Config.depthInBlocks(world.origin.Y + Config.FloorY - root.Position.Y))
		net.Feedback:FireClient(player, "depart", travel.id, depth)
		-- A screen that hasn't said it's black by now is on a slow connection: up they come anyway.
		task.delay(surfaceDeadline, land, player, s, travel)
	elseif key == "Sell" then
		local gold, award, quantity, kept = Profile.sell(p, Bonuses.gold(bonusState(player, p)), option, value, p.preferences.KeepAltarOres ~= false)
		if gold == nil then
			return
		end
		-- Ores that give Essence stay in the pack when everything is sold (the Enchanting card's switch).
		if kept > 0 then
			net.Feedback:FireClient(player, "hint", string.format("Kept %d ore%s for the Enchanting Altar", kept, if kept == 1 then "" else "s"))
			if quantity == 0 then return end
		end
		if quantity > 0 then Analytics.gold(player, p, "Source", gold, "Gameplay", "Ore sale") end
		if quantity > 0 then
			sync(player, p, award)
		end
		net.Feedback:FireClient(player, "sale", gold, quantity, p.gold, option)
	elseif key == "Buy" and type(option) == "string" and Upgrades.items[option] then
		local price = Upgrades.price(option, p.levels[option])
		local ok, msg, award = Profile.buy(p, option)
		if ok and price then Analytics.gold(player, p, "Sink", price, "Shop", option .. " " .. p.levels[option]) end
		sync(player, p, award)
		net.Feedback:FireClient(player, if ok then "upgrade" else "hint", msg, option, p.levels[option])
	elseif key == "Job" then
		local job, award = Profile.claimJob(p, option)
		if job then
			Analytics.gold(player, p, "Source", job.reward, "Gameplay", "Job")
			sync(player, p, award)
			net.Feedback:FireClient(player, "job", job.title, job.reward)
		end
	elseif key == "JobAll" then
		local count, gold, award = Profile.claimJobs(p)
		if count > 0 then
			Analytics.gold(player, p, "Source", gold, "Gameplay", "Job")
			sync(player, p, award)
			net.Feedback:FireClient(player, "job", count .. (if count == 1 then " job" else " jobs"), gold)
		end
	elseif key == "JoinFriend" then
		times[actionKey] = now + 4
		local problem = FriendsHere.join(player, option)
		if problem then net.Feedback:FireClient(player, "friend", problem) end
	end
end
net.Action.OnServerEvent:Connect(action)
for name, prompt in prompts do
	if name == "Sell" or name == "Shop" or name == "Store" or name == "Supplies" or name == "Enchant" then
		net:SetAttribute(name .. "Position", prompt.Parent.Position)
		net:SetAttribute(name .. "Range", prompt.MaxActivationDistance + 1)
	end
	prompt.Triggered:Connect(function(player)
		if not atCounter(player, prompt) then
			return
		end
		if name == "Sell" then
			action(player, "Sell")
		elseif name == "Shop" then
			net.Feedback:FireClient(player, "shop")
		else
			net.Feedback:FireClient(player, "page", name)
		end
	end)
end
-- NearMiner: another miner within 30 studs, for the Show Off, Crowd Pleaser and Cash Out Crew skills.
-- Checked once a second; the client reads the same attribute, so both sides time cuts alike.
task.spawn(function()
	while true do
		task.wait(1)
		local roots = {}
		for player in sessions do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root then roots[player] = root.Position end
		end
		for player, at in roots do
			local near = false
			for other, there in roots do
				if other ~= player and (there - at).Magnitude <= 30 then near = true break end
			end
			if (player:GetAttribute("NearMiner") == true) ~= near then player:SetAttribute("NearMiner", near or nil) end
		end
	end
end)
-- The Starfall Compass pass: every StoreConfig.compassEvery seconds underground, look through the rock
-- within compassRadius blocks (buried cells too) and point the owner to the nearest Starfall there
-- (the StarfallAt attribute, a world position; StarfallPing counts the pings).
task.spawn(function()
	local Shop = require(Rep.Shared.StoreConfig)
	local starfall = Ores.byName.Starfall
	local due = {}
	while true do
		task.wait(1)
		local now = os.clock()
		for player, s in sessions do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if not (s.profile and root and world.ready and Store.benefits(player).StarfallCompass
				and Config.inMine(root.Position - world.origin)) then
				continue
			end
			if now < (due[player] or 0) then continue end
			due[player] = now + Shop.compassEvery
			local center = world.grid:cellAt(root.Position)
			local r = Shop.compassRadius
			local best, bestDistance = nil, math.huge
			for x = -r, r do
				for y = -r, r do
					for z = -r, r do
						local offset = Vector3.new(x, y, z)
						if offset.Magnitude <= r + 0.5 and offset.Magnitude < bestDistance then
							local cell = center + offset
							if world.grid:oreAt(cell) == starfall then best, bestDistance = cell, offset.Magnitude end
						end
					end
				end
			end
			player:SetAttribute("StarfallAt", if best then world.grid:center(best) else nil)
			player:SetAttribute("StarfallPing", (player:GetAttribute("StarfallPing") or 0) + 1)
			player:SetAttribute("StarfallPingNext", workspace:GetServerTimeNow() + Shop.compassEvery)
		end
		for player in due do
			if not sessions[player] then due[player] = nil end
		end
	end
end)
-- The ore compass (a Field Supplies craft): every 1.5 seconds underground, the best ore within
-- oreCompassRadius blocks of its owner, buried or not, that their pick can cut and their rebirths have
-- opened: the most valuable, then the nearest. Starfall is the Starfall Compass's to find. OreCompassAt
-- is that block's world position and OreCompassOre its ore's name; neither is set when there is none.
local oreCompassRadius = 6
task.spawn(function()
	while true do
		task.wait(1.5)
		for player, s in sessions do
			local p = s.profile
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local found, at
			if p and p.oreCompass and root and world.ready and not s.resetting
				and Config.inMine(root.Position - world.origin) then
				local grid, power, rebirths = world.grid, Profile.stat(p, "Power"), p.rebirths or 0
				local center, r = grid:cellAt(root.Position), oreCompassRadius
				local value, distance = 0, math.huge
				for x = -r, r do
					for y = -r, r do
						for z = -r, r do
							local d = Vector3.new(x, y, z).Magnitude
							if d > r + 0.5 then continue end
							local cell = center + Vector3.new(x, y, z)
							local ore = grid:oreAt(cell)
							if not ore or ore.host or ore.name == "Starfall" then continue end
							if ore.value < value or (ore.value == value and d >= distance) then continue end
							local localY = grid:center(cell).Y - world.origin.Y
							local required = if grid:practice(cell) then 1 else math.max(ore.hardness, Config.strength(localY))
							if required > power or Config.rebirthsAt(Config.depthInBlocks(Config.FloorY - localY)) > rebirths then continue end
							found, at, value, distance = ore, cell, ore.value, d
						end
					end
				end
			end
			local position = if at then world.grid:center(at) else nil
			if player:GetAttribute("OreCompassAt") ~= position then player:SetAttribute("OreCompassAt", position) end
			local name = if found then found.name else nil
			if player:GetAttribute("OreCompassOre") ~= name then player:SetAttribute("OreCompassOre", name) end
		end
	end
end)
-- Auto Sell (the timed boost) also empties a pack that was already full when it started, or that
-- filled some other way: once a second, anyone with Auto Sell running and a full pack sells.
task.spawn(function()
	while true do
		task.wait(1)
		for player, s in sessions do
			local p = s.profile
			if p and not s.resetting and Profile.used(p) >= Profile.stat(p, "Capacity")
				and Bonuses.autoSell(Bonuses.state(player)) then
				task.spawn(sellAll, player)
			end
		end
	end
end)
Mining.start(world, net, sessions, sync, {
	bonuses = bonusState,
	autoSell = function(player)
		-- The Auto Sell boost (and the old Auto-Sell benefit, if anyone still has it).
		if Store.benefits(player).AutoSell or Bonuses.autoSell(Bonuses.state(player)) then
			return sellAll(player) > 0
		end
		return false
	end,
})
FriendsHere.start()
require(script.Standings).start(site.court)
require(script.JoinLog).start(net, { PIXELII_USER_ID })
require(script.Feedback).start(net, site.spawn)
-- A keeper behind each counter, in a chosen miner's avatar (the owner keeps the Upgrades stall).
require(script.StallKeepers).start(site.stations, PIXELII_USER_ID)
-- Studio only: /test commands in chat that skip the grind (server/StudioTest lists them).
if game:GetService("RunService"):IsStudio() then
	require(script.StudioTest).start({ sessions = sessions, sync = sync, world = world, net = net, mineFit = mineFit, moveCharacter = moveCharacter })
	-- The ore range: every block in labelled rows on the dig floor, for trying each one with the real
	-- pick. It turns on with ReplicatedStorage's OreRange attribute or "/test range".
	require(script.OreRange).start({ sessions = sessions, sync = sync, world = world, net = net })
end
-- The trailer place only: its project (trailer/trailer.project.json) adds this module, and the game's
-- own place never has it. Bot miners and scenes for recording the trailer.
if script:FindFirstChild("TrailerStage") then
	require(script.TrailerStage).start({ sessions = sessions, sync = sync, world = world, net = net, mineFit = mineFit, moveCharacter = moveCharacter })
end
Players.PlayerAdded:Connect(join)
Players.PlayerRemoving:Connect(leave)
for _, player in Players:GetPlayers() do
	task.spawn(join, player)
end

-- A renewal: everyone in the mine comes up through the same black screen as a trip to the surface
-- and stands in rows facing the doorway, which is boarded over until the new rock is in.
local MineBoards = require(script.MineBoards)
local mineClosed, boards, opensAt = false, nil, 0
local function renewalSpot(index)
	local at = entrance + Vector3.new(((index - 1) % 5 - 2) * 3, 0, 1 + math.floor((index - 1) / 5) % 3 * 2.8)
	return CFrame.lookAt(at, at - Vector3.zAxis)
end
local function bringEveryoneUp()
	local leaving, index = {}, 0
	for _, player in Players:GetPlayers() do
		local s = sessions[player]
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and Config.inMine(root.Position - world.origin) then
			local depth = math.max(0, Config.depthInBlocks(world.origin.Y + Config.FloorY - root.Position.Y))
			index += 1
			if not s then
				mineFit(char, false)
				moveCharacter(char, renewalSpot(index))
			elseif s.travel then
				-- Already on the way up: that trip ends at the doorway too.
				s.travel.spot = renewalSpot(index)
				leaving[player] = s.travel
			else
				s.tripId = (s.tripId or 0) + 1
				local travel = { id = s.tripId, character = char, spot = renewalSpot(index) }
				s.climb, s.travel = nil, travel
				leaving[player] = travel
				net.Feedback:FireClient(player, "depart", travel.id, depth, "renewal")
			end
		end
	end
	-- Each screen goes black and then asks to be moved. Anyone who hasn't asked in time is moved anyway.
	local deadline = os.clock() + 2.5
	repeat
		task.wait(0.1)
		local waiting = false
		for player, travel in leaving do
			if sessions[player] and sessions[player].travel == travel then waiting = true end
		end
	until not waiting or os.clock() >= deadline
	for player, travel in leaving do
		local s = sessions[player]
		if s then land(player, s, travel) end
	end
end
-- Miners who join mid-hour hear which theme the mine is in and what it favours, and about the weekend
-- event (shared/Events) if it is on.
local Events = require(game:GetService("ReplicatedStorage").Shared.Events)
local function weekendLine()
	return string.format("%s · %d× XP and %d× luck all weekend", Events.weekend.name, Events.weekend.xp, Events.weekend.luck)
end
Players.PlayerAdded:Connect(function(player)
	task.delay(25, function()
		-- A first visit opens with the film (the client sets IntroSeen when it ends): wait for it, so
		-- these land once the miner can play, and give up if they never finish it.
		local waited = 0
		while player.Parent == Players and not player:GetAttribute("IntroSeen") and waited < 300 do
			waited += task.wait(2)
		end
		if waited > 0 then task.wait(8) end
		if player.Parent ~= Players or not player:GetAttribute("IntroSeen") then return end
		if world.theme then
			net.Feedback:FireClient(player, "milestone", string.upper(world.theme.name), world.theme.perk, world.theme.accent)
		end
		task.wait(7)
		if player.Parent == Players and Events.weekendOn(workspace:GetServerTimeNow()) then
			net.Feedback:FireClient(player, "milestone", string.upper(Events.weekend.name), weekendLine(), Color3.fromRGB(255, 200, 80))
		end
	end)
end)
task.spawn(function()
	local wasOn = Events.weekendOn(workspace:GetServerTimeNow())
	game:GetService("ReplicatedStorage"):SetAttribute("WeekendEvent", wasOn)
	while true do
		task.wait(30)
		local on = Events.weekendOn(workspace:GetServerTimeNow())
		if on ~= wasOn then
			wasOn = on
			game:GetService("ReplicatedStorage"):SetAttribute("WeekendEvent", on)
			if on then
				net.Feedback:FireAllClients("milestone", string.upper(Events.weekend.name) .. " STARTED", weekendLine(), Color3.fromRGB(255, 200, 80))
			end
		end
	end
end)
local studio = game:GetService("RunService"):IsStudio()
task.spawn(function()
	while true do
		world:generate()
		-- A compass find belonged to the old rock.
		for _, miner in Players:GetPlayers() do miner:SetAttribute("StarfallAt", nil) end
		if boards then
			-- The doorway stays boarded until ResetClosed seconds after the boards went up.
			repeat
				MineBoards.count(boards, opensAt - os.clock())
				task.wait(0.2)
			until os.clock() >= opensAt
			MineBoards.open(boards)
			boards, mineClosed = nil, false
			net:SetAttribute("MineClosed", nil)
			net.Feedback:FireAllClients("mineOpen")
			-- Once the "mine is open" notice has had its moment, say which theme the new rock is in.
			local theme = world.theme
			if theme then
				task.delay(4, function()
					net.Feedback:FireAllClients("milestone", string.upper(theme.name), theme.perk, theme.accent)
				end)
			end
		end
		local renewAt = os.clock() + Config.ResetSeconds
		local warnings = table.clone(Config.ResetWarnings)
		net:SetAttribute("Ready", true)
		repeat
			local left = renewAt - os.clock()
			task.wait(if left < 12 then 0.2 else 1)
			-- Studio only: a test sets TestRenewIn to bring the next renewal that many seconds away.
			local hurry = studio and net:GetAttribute("TestRenewIn")
			if hurry then
				net:SetAttribute("TestRenewIn", nil)
				renewAt, warnings = os.clock() + hurry, table.clone(Config.ResetWarnings)
			end
			left = renewAt - os.clock()
			local due
			while warnings[1] and left <= warnings[1] do due = table.remove(warnings, 1) end
			if due and left > 0 then net.Feedback:FireAllClients("resetSoon", due) end
		until os.clock() >= renewAt
		world.ready = false
		net:SetAttribute("Ready", false)
		mineClosed, opensAt = true, os.clock() + Config.ResetClosed
		boards = MineBoards.build(world.origin, surface, Config.ResetClosed)
		net:SetAttribute("MineClosed", true)
		net.Feedback:FireAllClients("mineRenewal", Config.ResetClosed)
		bringEveryoneUp()
		local oldSeed = world.seed
		repeat
			world.seed = seeds:NextInteger(1, 2147483646)
		until world.seed ~= oldSeed
	end
end)
task.spawn(function()
	while task.wait(0.5) do
		local at = os.time()
		local day = math.floor(at / 86400)
		if net:GetAttribute("OrderDay") ~= day then
			net:SetAttribute("OrderDay", day)
		end
		for player, s in sessions do
			if s.resetting then
				continue
			end
			updateGifts(player, s, at)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if not root then
				s.climb = nil
				continue
			end
			local localPos = root.Position - world.origin
			local mining = Config.inMine(localPos)
			-- Where a new miner is, in case they leave partway through the first trip (see leave).
			local a = s.profile.analytics
			if a and a.onboarding < #Analytics.onboarding then
				s.place = Analytics.place(s.profile, localPos, Profile.stat(s.profile, "Power"))
			end
			-- Nobody is in the mine while it is boarded up: anyone who gets in is put back outside.
			if mineClosed and mining and not s.travel then
				mineFit(player.Character, false)
				applySkills(player, s.profile)
				moveCharacter(player.Character, renewalSpot(1))
				continue
			end
			-- Below the dig floor, in a cell the server hasn't opened: inside rock. That happens when a
			-- device drops a miner through ground that hadn't reached it (client/GroundGuard stops it).
			local buried = false
			if mining and localPos.Y < Config.FloorY then
				local cell = world.grid:cellAt(root.Position)
				local chunk, index = world.grid:slot(cell, false)
				mining = chunk ~= nil and chunk[index] ~= nil
				buried = not mining
				-- Where they last stood still in the dug mine, to put them back there (MiningService also
				-- notes each cut it makes). Not just after a refused cut: the client is putting them back.
				if buried and os.clock() - (s.refusedAt or 0) < 2 then
					continue
				elseif mining and math.abs(root.AssemblyLinearVelocity.Y) < 2 then
					s.safe, s.safeGeneration = root.CFrame, world.generation
				end
			end
			local char = player.Character
			local human = char:FindFirstChildOfClass("Humanoid")
			if s.travel or not world.ready or not human or human.Health <= 0 or s.profile.earned.Ascent then
				s.climb = nil
			elseif Ascent.sample(s, char, localPos, mining, os.clock()) then
				sync(player, s.profile, Profile.unlock(s.profile, "Ascent"))
			end
			-- (A miner in rock is put back in the mine below, or leaves it there and is fitted then.)
			if not buried and mining ~= (char:GetAttribute("SurfaceScale") ~= nil) then
				mineFit(char, mining)
				applySkills(player, s.profile)
			end
			if mining then
				local blocks = Config.depthInBlocks(Config.FloorY - localPos.Y)
				if Profile.recordDepth(s.profile, blocks) then
					player.leaderstats.Depth.Value = blocks
				end
			elseif buried and s.safe and s.safeGeneration == world.generation and (s.rescues or 0) < 3 then
				-- Back where they last stood down there, not up on the surface: their trip goes on. Three
				-- times running and it's the surface after all.
				s.rescues = (s.rescues or 0) + 1
				task.delay(30, function()
					s.rescues = math.max(0, (s.rescues or 1) - 1)
				end)
				if Rep:GetAttribute("MiningTrace") then
					print("MINING_TRACE_SERVER", string.format("%.2f", os.clock()), "fell into rock at", tostring(localPos), "put back")
				end
				moveCharacter(char, s.safe + Vector3.yAxis)
			elseif
				localPos.Y < -35
				or math.abs(localPos.X) > Config.SurfaceMax.X + 12
				or localPos.Z > Config.SurfaceMax.Z + 12
				or localPos.Z < Config.SiteMin.Z - 25
			then
				if Rep:GetAttribute("MiningTrace") then
					print("MINING_TRACE_SERVER", string.format("%.2f", os.clock()), "outside the mine at", tostring(localPos))
				end
				mineFit(player.Character, false)
				applySkills(player, s.profile)
				moveCharacter(player.Character, CFrame.new(landing))
			end
		end
	end
end)
-- The big caves (Shared.Caves) open only near miners: four times a second, whatever waits within reach
-- of each miner underground opens (server/MineBlocks revealNear). A fall is caught well before it can
-- outrun this (client/FallGuard caps it at 110 studs a second).
task.spawn(function()
	while task.wait(0.25) do
		if not world.ready then continue end
		for _, player in Players:GetPlayers() do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root.Position.Y < world.origin.Y + Config.FloorY + 12 then
				world.grid:revealNear(world.grid:cellAt(root.Position))
			end
		end
	end
end)
task.spawn(function()
	while task.wait(Config.AutosaveSeconds) do
		for player, s in sessions do
			task.spawn(Data.save, player, s, false)
		end
	end
end)
game:BindToClose(function()
	shuttingDown = true
	for player in sessions do
		task.spawn(leave, player)
	end
	while next(sessions) or next(loading) or next(closing) do
		task.wait()
	end
end)
