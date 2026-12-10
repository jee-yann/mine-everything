local Shared = game:GetService("ReplicatedStorage").Shared
local Ores = require(Shared.Ores)
local Purity = require(Shared.OrePurity)
local miningRandom = Random.new()
local Upgrades = require(Shared.Upgrades)
local Materials = require(Shared.Materials)
local Field = require(Shared.FieldRewards)
local Expeditions = require(Shared.Expeditions)
local Preferences = require(Shared.Preferences)
local Guide = require(Shared.FieldGuide)
local Skills = require(Shared.Skills)
local Rebirth = require(Shared.Rebirth)
local Enchants = require(Shared.Enchants)
local Collection = require(script.Parent.Collection)
local Analytics = require(script.Parent.Analytics)
local Config = require(Shared.GameConfig)
local craterRow = Config.Crater.depthBlocks
local Profile = {}

function Profile.new()
	return {
		version = 1,
		progression = 6,
		crateLevel = 1,
		introSeen = false,
		firstTrip = {},
		analytics = Analytics.record(true),
		gold = 0,
		gems = 0,
		stampDay = 0,
		stampAt = 0,
		giftStart = 0,
		stampCount = 0,
		shiftDay = 0,
		shiftSeconds = 0,
		shiftClaims = 0,
		giftDay = 0,
		giftSeconds = 0,
		giftClaims = 0,
		hasteCuts = 0,
		stoneChips = 0,
		pulses = 0,
		levels = { Power = 1, Capacity = 1 },
		bag = {},
		grades = {},
		bestPurity = {},
		flares = 0,
		temper = 0,
		dailyClaim = 0,
		mined = 0,
		xp = 0,
		counts = {},
		recentCuts = {},
		earned = {},
		skills = {},
		pet = "",
		petName = "Pebble",
		bestDepth = 0,
		rebirths = 0,
		runStarfalls = 0,
		essence = 0,
		enchants = { pity = 0, rolls = 0 },
		supplies = {},
		charges = {},
		jobs = 0,
		claimedJobs = 0,
		discoveries = {},
		viewed = {},
		preferences = table.clone(Preferences.defaults),
		volumeMix = 2,
		col = Collection.new(),
		store = { receipts = {}, order = {} },
	}
end

-- What the store remembers: granted receipt IDs (so a retried receipt is never paid twice), whether
-- the one-time Starter Pack was claimed, and when VIP's chest was last opened.
local function validStore(store)
	if store == nil then return true end
	if type(store) ~= "table" or type(store.receipts) ~= "table" or type(store.order) ~= "table" then return false end
	for id, done in store.receipts do
		if type(id) ~= "string" or done ~= true then return false end
	end
	for _, id in store.order do
		if type(id) ~= "string" then return false end
	end
	if store.starter ~= nil and type(store.starter) ~= "boolean" then return false end
	if store.vipAt ~= nil and (type(store.vipAt) ~= "number" or store.vipAt < 0) then return false end
	if store.testGems ~= nil and type(store.testGems) ~= "boolean" then return false end
	if store.limited ~= nil then
		if type(store.limited) ~= "table" then return false end
		for key, done in store.limited do
			if type(key) ~= "string" or done ~= true then return false end
		end
	end
	-- Redeemed codes (server/Codes).
	if store.codes ~= nil then
		if type(store.codes) ~= "table" then return false end
		for key, done in store.codes do
			if type(key) ~= "string" or #key > 32 or done ~= true then return false end
		end
	end
	return true
end

local function integer(n, max)
	return type(n) == "number" and n >= 0 and n <= max and n % 1 == 0
end

function Profile.used(p)
	local n = 0
	for _, count in p.bag do
		n += count
	end
	return n
end

function Profile.stat(p, key)
	-- Mining speed comes with the pick: seconds per plain stone for the Power level.
	if key == "Speed" then return Upgrades.swing[p.levels.Power] end
	local base = Upgrades.items[key].values[p.levels[key]]
	-- `bigPack` is set while the miner owns the Bigger Pack pass. It is never saved.
	return if key == "Capacity" then math.floor(Skills.capacity(base, p.skills) * (if p.bigPack then 1.5 else 1)) else base
end

function Profile.hasUpgrade(p)
	-- Rebirths reset the levels. A reborn miner keeps the aura and does not repeat the first expedition.
	return p.levels.Power > 1 or p.levels.Capacity > 1 or (p.rebirths or 0) > 0
end

-- What Analytics needs worked out from the profile.
function Profile.facts(p)
	return { upgrade = Profile.hasUpgrade(p), crater = Profile.depthRecord(p) >= craterRow }
end

function Profile.expeditionStep(p)
	local trip = p.firstTrip
	if trip.skipped then return "Skipped" end
	if p.mined == 0 then return "Dig" end
	if not trip.sold then
		if p.xp == 0 and Profile.used(p) < Profile.stat(p, "Capacity") then return "Ore" end
		return "Sell"
	end
	if not Profile.hasUpgrade(p) then return "Upgrade" end
	return if trip.tried then "Done" else "Return"
end

-- Existing profiles store five units per depth record block, including saves
-- written by older servers. Keep that storage unit independent of the physical grid.
local savedUnitsPerBlock = 5
function Profile.depthRecord(p)
	return math.floor(p.bestDepth / savedUnitsPerBlock)
end

function Profile.recordDepth(p, blocks)
	if blocks > Profile.depthRecord(p) then
		p.bestDepth = blocks * savedUnitsPerBlock
		return true
	end
	return false
end

local function takeStack(p, name, amount)
	local count = p.bag[name] or 0
	local grades = p.grades[name]
	local value = Purity.remove(Ores.byName[name], count, grades, amount, p.skills.Broker)
	if grades and not next(grades) then p.grades[name] = nil end
	p.bag[name] = if count > amount then count - amount else nil
	return value
end

function Profile.consume(p, recipe)
	for name, count in recipe do takeStack(p, name, count) end
end

function Profile.spill(p)
	local used = Profile.used(p)
	local loss = math.floor(used / 10)
	local left = loss
	for _, ore in Ores.list do
		if left == 0 then
			break
		end
		local stock = p.bag[ore.name] or 0
		local removed = math.min(stock, left)
		if removed > 0 then
			takeStack(p, ore.name, removed)
			left -= removed
		end
	end
	return loss
end

-- Legacy profiles can return with a full pre-rebalance bag. This ceiling is for
-- reading saves only; every new cut uses the current workshop and skill capacity.
local oldBackpackSlots = { 36, 80, 170, 360, 760, 1600, 3400, 7200 }

-- Refuse incompatible records instead of silently replacing them with defaults.
function Profile.valid(p)
	if type(p) ~= "table" or p.version ~= 1 or type(p.levels) ~= "table" or type(p.bag) ~= "table" then
		return false
	end
	if p.analytics ~= nil and not Analytics.valid(p.analytics) then return false end
	if p.firstTrip ~= nil then
		if type(p.firstTrip) ~= "table" then return false end
		for _, key in { "sold", "tried", "skipped" } do
			if p.firstTrip[key] ~= nil and type(p.firstTrip[key]) ~= "boolean" then return false end
		end
	end
	for _, n in { "gold", "mined", "bestDepth" } do
		if not integer(p[n], 9e15) then
			return false
		end
	end
	for _, n in { "rebirths", "runStarfalls", "essence" } do
		if p[n] ~= nil and not integer(p[n], 9e15) then
			return false
		end
	end
	-- Field supplies carried (up to each one's `max`) and treatments on the pick (up to its `charges`).
	for field, limit in { supplies = "max", charges = "charges" } do
		if p[field] ~= nil then
			if type(p[field]) ~= "table" then return false end
			for key, n in p[field] do
				local item = Materials.supplies[key]
				if not item or not item[limit] or not integer(n, item[limit]) then return false end
			end
		end
	end
	-- Enchanting: the power in each slot (s1, s2), a roll waiting to be kept or let go (pending, for
	-- pendingSlot), and the roll counts. Saves from before it have none of this.
	if p.enchants ~= nil then
		local e = p.enchants
		if type(e) ~= "table" then return false end
		for _, key in { "s1", "s2", "pending" } do
			if e[key] ~= nil and not Enchants.byId[e[key]] then return false end
		end
		if e.pendingSlot ~= nil and not Enchants.slots[e.pendingSlot] then return false end
		if (e.pending == nil) ~= (e.pendingSlot == nil) then return false end
		for _, key in { "pity", "rolls" } do
			if e[key] ~= nil and not integer(e[key], 9e15) then return false end
		end
	end
	-- Legacy profiles may omit all of the field rewards.
	-- The shift fields belonged to the old timed rewards. They are kept so older servers can read the save.
	for key, max in { gems = 9e15, stampDay = 9e15, stampCount = #Field.daily, hasteCuts = Field.hasteCuts,
		stoneChips = Field.stoneChips, pulses = 9e15, shiftDay = 9e15, shiftSeconds = 3600, shiftClaims = 3,
		giftDay = 9e15, giftSeconds = 86400, giftClaims = 1000, stampAt = 9e15, giftStart = 9e15 } do
		if p[key] ~= nil and not integer(p[key], max) then return false end
	end
	for _, key in { "oreCompass", "auraOff" } do
		if p[key] ~= nil and type(p[key]) ~= "boolean" then return false end
	end
	if p.levels.Radius ~= nil and (not integer(p.levels.Radius, 8) or p.levels.Radius < 1) then
		return false
	end
	for _, k in Upgrades.order do
		if not integer(p.levels[k], #Upgrades.items[k].values) or p.levels[k] < 1 then
			return false
		end
	end
	-- The retired Speed upgrade, in saves from before progression 6 (up to the old 100 levels before
	-- progression 3). Progression 6 refunds it and drops it.
	if p.levels.Speed ~= nil then
		local most = if (p.progression or 1) < 3 then 100 else #Upgrades.retiredSpeed
		if not integer(p.levels.Speed, most) or p.levels.Speed < 1 then
			return false
		end
	end
	for name, n in p.bag do
		if not Ores.byName[name] or not integer(n, 9e15) then
			return false
		end
	end
	if p.bestPurity ~= nil then
		if type(p.bestPurity) ~= "table" then return false end
		for name, percent in p.bestPurity do
			local ore = Ores.byName[name]
			if not ore or ore.host or type(percent) ~= "number" or not Purity.valid(percent) then return false end
		end
	end
	if p.grades ~= nil then
		if type(p.grades) ~= "table" then return false end
		for name, stack in p.grades do
			local ore = Ores.byName[name]
			if not ore or ore.host or type(stack) ~= "table" then return false end
			local count = 0
			for grade, n in stack do
				if not Purity.validGrade(grade) or not integer(n, 9e15) or n == 0 then return false end
				if not p.bestPurity or tonumber(grade) > (p.bestPurity[name] or 0) then return false end
				count += n
			end
			if count > (p.bag[name] or 0) then return false end
		end
	end
	if p.xp ~= nil and not integer(p.xp, 9e15) then
		return false
	end
	for _, key in { "flares", "dailyClaim", "crateLevel" } do
		if p[key] ~= nil and not integer(p[key], 9e15) then
			return false
		end
	end
	if p.title ~= nil and not (integer(p.title, #Expeditions.ranks) and p.title >= 1) then
		return false
	end
	if not Collection.valid(p.col) or not validStore(p.store) then
		return false
	end
	if p.drake ~= nil and type(p.drake) ~= "boolean" then
		return false
	end
	if p.pet ~= nil and p.pet ~= "" and p.pet ~= "Rock" and not (p.pet == "Drake" and p.drake) then
		return false
	end
	if p.petName ~= nil and (type(p.petName) ~= "string" or #p.petName > 100 or not utf8.len(p.petName)) then
		return false
	end
	if p.counts ~= nil then
		if type(p.counts) ~= "table" then
			return false
		end
		for ore, v in p.counts do
			if not Ores.byName[ore] or not integer(v, 9e15) then
				return false
			end
		end
	end
	if p.recentCuts ~= nil then
		if type(p.recentCuts) ~= "table" or #p.recentCuts > Guide.cutWindow then
			return false
		end
		for i, ore in p.recentCuts do
			if not integer(i, #p.recentCuts) or i < 1 or not Ores.byName[ore] then
				return false
			end
		end
		for i = 1, #p.recentCuts do
			if not p.recentCuts[i] then
				return false
			end
		end
	end
	if p.earned ~= nil then
		if type(p.earned) ~= "table" then
			return false
		end
		for id, value in p.earned do
			if not Guide.storedAwards[id] or value ~= true then
				return false
			end
		end
	end
	if p.claimedJobs ~= nil and not integer(p.claimedJobs, 2 ^ #Expeditions.jobs - 1) then
		return false
	end
	if p.skills ~= nil then
		if type(p.skills) ~= "table" then
			return false
		end
		-- Ids from an older tree are fine here: Profile.upgradeSave refunds them (Skills.prune).
		for id, owned in p.skills do
			if type(id) ~= "string" or #id > 40 or owned ~= true then
				return false
			end
		end
	end
	if p.jobs ~= nil and not integer(p.jobs, #Expeditions.jobs) then
		return false
	end
	if p.discoveries ~= nil then
		if type(p.discoveries) ~= "table" then
			return false
		end
		for name, seen in p.discoveries do
			if not Ores.byName[name] or seen ~= true then
				return false
			end
		end
	end
	if p.viewed ~= nil then
		if type(p.viewed) ~= "table" then
			return false
		end
		for key, value in p.viewed do
			if type(key) ~= "string" or value ~= true then
				return false
			end
		end
	end
	if p.preferences ~= nil then
		if type(p.preferences) ~= "table" then
			return false
		end
		for key, value in p.preferences do
			if not Preferences.valid(key, value) then
				return false
			end
		end
	end
	local level = p.levels.Capacity
	local storedCapacity = Skills.capacity(math.max(oldBackpackSlots[level] or 0, Upgrades.items.Capacity.values[level]), p.skills)
	return (p.temper == nil or integer(p.temper, Materials.temperCharges + Skills.bonus(p.skills, "charges")))
		-- Bigger Pack adds half again, and the save may hold a full one.
		and Profile.used(p) <= math.floor(storedCapacity * 1.5)
end

function Profile.upgradeSave(p)
	for _, key in { "gems", "stampDay", "stampCount", "shiftDay", "shiftSeconds", "shiftClaims", "giftDay", "giftSeconds", "giftClaims", "hasteCuts", "stoneChips", "pulses" } do
		p[key] = p[key] or 0
	end
	p.essence = p.essence or 0
	p.supplies, p.charges = p.supplies or {}, p.charges or {}
	p.enchants = p.enchants or {}
	p.enchants.pity, p.enchants.rolls = p.enchants.pity or 0, p.enchants.rolls or 0
	-- Saves from when rewards followed the UTC day start their wait at that day's midnight.
	p.stampAt = p.stampAt or p.stampDay * 86400
	p.giftStart = p.giftStart or p.giftDay * 86400
	-- Profiles predating the opening belong to returning players.
	if p.introSeen == nil then p.introSeen = true end
	if p.firstTrip == nil then p.firstTrip = { skipped = true } end
	p.grades, p.bestPurity = p.grades or {}, p.bestPurity or {}
	local beforeSupplies = p.flares == nil
	p.flares, p.temper, p.dailyClaim = p.flares or 0, p.temper or 0, p.dailyClaim or 0
	-- Repay retired area upgrades once, using their original workshop prices.
	for level = 1, (p.levels.Radius or 1) - 1 do
		p.gold += math.floor(24 * 2.5 ^ (level - 1) + 0.5)
	end
	p.levels.Radius = nil
	-- Move workshop levels from the short pre-expansion tables onto the long curves.
	if (p.progression or 1) < 2 then
		for _, key in { "Speed", "Capacity" } do
			p.levels[key] = Upgrades.migrateLevel(key, p.levels[key])
		end
		p.progression = 2
	end
	-- The 30-level Speed curve: keep at least the speed they had.
	if p.progression < 3 then
		p.levels.Speed = Upgrades.migrateSpeed(p.levels.Speed)
		p.progression = 3
	end
	-- The smaller Capacity curve: the first level at least as roomy (the biggest old packs shrink to
	-- the new top, 852 slots).
	if p.progression < 4 then
		p.levels.Capacity = Upgrades.migrateCapacity(p.levels.Capacity)
		p.progression = 4
	end
	if p.xp == nil then
		p.xp = 0
		for name, count in p.bag do
			p.xp += Ores.byName[name].xp * count
		end
	end
	-- The 100-hour level curve (Expeditions.levelXP). The XP saved is the same, so the level it makes
	-- is lower: skills already learned stay (no new points until the level catches up), the crates
	-- for every fifth level were already given up to the old level (crateLevel), and a title worn
	-- from a level the miner no longer has goes back to the one their level gives.
	if p.progression < 5 then
		p.crateLevel = Expeditions.oldLevel(p.xp)
		if p.title and Expeditions.ranks[p.title] and Expeditions.ranks[p.title].level > Expeditions.level(p.xp) then
			p.title = nil
		end
		p.progression = 5
	end
	-- Speed is no longer bought: it comes with the pick (Upgrades.swing). Every Speed level bought
	-- this run comes back as gold, at the price it was bought for.
	if p.progression < 6 then
		for level = 1, (p.levels.Speed or 1) - 1 do
			p.gold += Upgrades.retiredSpeedPrice(level)
		end
		p.levels.Speed = nil
		p.progression = 6
	end
	p.crateLevel = p.crateLevel or 1
	p.viewed = p.viewed or {}
	p.skills = p.skills or {}
	-- Saves from before analytics count as already logged: only new miners make the funnels.
	p.analytics = p.analytics or Analytics.record(false)
	p.refunded = Skills.prune(p.skills)
	if #p.refunded == 0 then p.refunded = nil end
	if p.counts == nil then
		-- Earlier fields measured records in four-stud blocks.
		p.bestDepth = math.floor(p.bestDepth / 4) * savedUnitsPerBlock
		p.counts = table.clone(p.bag)
	end
	p.pet, p.petName = p.pet or "", p.petName or "Pebble"
	Collection.upgrade(p)
	p.store = p.store or { receipts = {}, order = {} }
	-- Saves from before rebirths: every Starfall so far belongs to the current run.
	p.rebirths = p.rebirths or 0
	if p.runStarfalls == nil then p.runStarfalls = p.counts.Starfall or 0 end
	p.runTrail = nil -- the retired Starfall trail
	p.preferences = p.preferences or {}
	for key, value in Preferences.defaults do
		if p.preferences[key] == nil then
			p.preferences[key] = value
		end
	end
	-- Saves from before effects came first in the sound mix (client/HarborAudio) may still hold the old
	-- defaults, music 55% and effects 80%, untouched: they move to the new defaults, once. A level a
	-- miner chooses after that is theirs.
	if p.volumeMix == nil then
		if p.preferences.MusicVolume == 55 and p.preferences.SfxVolume == 80 then
			p.preferences.MusicVolume = Preferences.defaults.MusicVolume
			p.preferences.SfxVolume = Preferences.defaults.SfxVolume
		end
		p.volumeMix = 2
	end
	p.jobs = p.jobs or 0
	p.claimedJobs = p.claimedJobs or (2 ^ p.jobs - 1)
	p.recentCuts = p.recentCuts or {}
	p.earned = p.earned or {}
	p.discoveries = p.discoveries or {}
	for _, id in { "PickUpgrade", "Branch", "Shifts" } do
		local award = Guide.awardsById[id]
		if Guide.progress(p, award) == award.goal then
			p.earned[id] = true
		end
	end
	if p.petName ~= "Pebble" then
		p.earned.PetName = true
	end
	for name, amount in p.counts do
		if amount > 0 then
			p.discoveries[name] = true
		end
	end
	if beforeSupplies then
		for name, amount in p.bag do
			if amount > 0 then
				p.discoveries[name] = true
			end
		end
	end
	return p
end

function Profile.markViewed(p, page, id)
	if type(id) ~= "string" then
		return false
	end
	if page == "Book" then
		if not p.discoveries[id] then
			return false
		end
	elseif page == "Achievements" then
		local award = Guide.awardsById[id]
		if not award or Guide.progress(p, award) < award.goal then
			return false
		end
	elseif page == "Guide" then
		-- One-time guides the miner has followed (the Rebirth button) or seen (the ask to favorite the
		-- game, the depths scene on their first step into the mine), so they never show again.
		if id ~= "Rebirth" and id ~= "Favorite" and id ~= "Depths" then return false end
	else
		return false
	end
	local key = page .. id
	if p.viewed[key] then
		return false
	end
	p.viewed[key] = true
	return true
end

function Profile.unlock(p, id)
	if p.earned[id] then
		return nil
	end
	p.earned[id] = true
	return Guide.awardsById[id].name
end
function Profile.learn(p, id)
	local node = Guide.byId[id]
	if not node or p.skills[id] or not Skills.ready(node, p.skills, p.rebirths or 0) or Guide.points(p.xp, p.skills) < 1 then
		return false
	end
	p.skills[id] = true
	local award = Guide.awardsById.Branch
	return true, if Guide.progress(p, award) == award.goal then Profile.unlock(p, award.id) else nil
end
-- `passes` is the set of benefits the miner's passes give (Store.benefits): a pass title needs its pass.
function Profile.equipTitle(p, id, passes)
	if not integer(id, #Expeditions.ranks) or id < 1 or not Expeditions.titleOwned(id, Expeditions.level(p.xp), passes) then
		return false
	end
	p.title = id
	return true
end
-- `boost` multiplies the XP of this cut, for mining with a friend.
function Profile.recordCut(p, name, depth, random, boost)
	local ore = Ores.byName[name]
	local units, grade, record = 1, nil, false
	if not ore.host then
		random = random or miningRandom
		grade = Purity.roll(random)
		-- Assayer: some finds roll twice and keep the better. Polish: never under 55%.
		local assay = Skills.bonus(p.skills, "assay")
		if assay > 0 and random:NextInteger(1, 100) <= assay then
			grade = math.max(grade, Purity.roll(random))
		end
		if p.skills.Polish then grade = math.max(grade, 55) end
		-- Treatments from Field Supplies (Materials `charges`), a charge an ore: the lens rolls purity
		-- again, the loupe keeps a gem at 80% or better.
		local charges = p.charges
		if charges and (charges.Lens or 0) > 0 then
			grade = math.max(grade, Purity.roll(random))
			charges.Lens = if charges.Lens > 1 then charges.Lens - 1 else nil
		end
		if charges and ore.gem and (charges.Loupe or 0) > 0 then
			grade = math.max(grade, 80)
			charges.Loupe = if charges.Loupe > 1 then charges.Loupe - 1 else nil
		end
		local odds = if p.skills.FortuneII then 7 else 10
		if p.skills.Fortune and Profile.used(p) + 1 < Profile.stat(p, "Capacity") and random:NextInteger(1, odds) == 1 then
			units = 2
		end
		-- The sieve: 15% of the time, one more piece, while there is room for it.
		if charges and (charges.Sieve or 0) > 0 then
			charges.Sieve = if charges.Sieve > 1 then charges.Sieve - 1 else nil
			if Profile.used(p) + units < Profile.stat(p, "Capacity") and random:NextInteger(1, 100) <= 15 then units += 1 end
		end
		local stock = p.grades[name] or {}
		local key = Purity.key(grade)
		stock[key] = (stock[key] or 0) + units
		p.grades[name] = stock
		record = grade > (p.bestPurity[name] or 0)
		if record then p.bestPurity[name] = grade end
	end
	local xp = math.floor(Skills.oreXP(ore, p.skills, (p.bag[name] or 0) == 0, depth or 0, grade) * Rebirth.xpMultiplier(p.rebirths) * (boost or 1) + 0.5)
	if name == Rebirth.requirement.ore then p.runStarfalls += 1 end
	p.discoveries[name] = true
	p.bag[name] = (p.bag[name] or 0) + units
	p.counts[name] = (p.counts[name] or 0) + 1
	p.mined += 1
	if Profile.hasUpgrade(p) then p.firstTrip.tried = true end
	p.xp += xp
	if #p.recentCuts == Guide.cutWindow then
		table.remove(p.recentCuts, 1)
	end
	table.insert(p.recentCuts, name)
	local unlocked = {}
	for _, award in Guide.achievements do
		if award.ore then
			if award.ore == name and p.counts[name] == award.goal then
				table.insert(unlocked, award.name)
			end
		elseif award.sequence and not p.earned[award.id] and Guide.progress(p, award) == award.goal then
			p.earned[award.id] = true
			table.insert(unlocked, award.name)
		end
	end
	return unlocked, grade, units, record
end

-- Starts a new run when the current one has met Rebirth.requirement. Resets the pack, workshop
-- levels and field supplies, keeps some of the gold (Rebirth.keptGold) and everything earned for the
-- miner, and gives Starfall Crates (Rebirth.crates). Returns the new count, the gold kept and the crates.
function Profile.rebirth(p)
	if not Rebirth.ready(p.runStarfalls, p.rebirths) then
		return nil
	end
	local kept = Rebirth.keptGold(p.gold, p.rebirths)
	p.rebirths += 1
	p.runStarfalls = 0
	p.gold = kept
	local crates = Rebirth.crates(p.rebirths)
	p.col.items.StarfallGeode = (p.col.items.StarfallGeode or 0) + crates
	p.bag, p.grades = {}, {}
	p.levels = { Power = 1, Capacity = 1 }
	p.flares, p.temper = 0, 0
	p.supplies, p.charges = {}, {}
	-- Bag skins that come with a rebirth count (Collectibles.bags `rebirth`): unlocked and worn.
	for _, look in require(Shared.Collectibles).bags do
		if look.rebirth and p.rebirths >= look.rebirth and not p.col.cos[look.id] then
			p.col.cos[look.id] = true
			p.col.bag = look.id
		end
	end
	return p.rebirths, kept, crates
end

-- Enchanting (Shared.Enchants). Essence and the pick's powers belong to the miner: a rebirth keeps
-- them.

-- Adds one more of an ore just cut, at the same purity (the Bounty power). The caller checks for room.
function Profile.addUnit(p, name, grade)
	if grade then
		local stock = p.grades[name] or {}
		local key = Purity.key(grade)
		stock[key] = (stock[key] or 0) + 1
		p.grades[name] = stock
	end
	p.bag[name] = (p.bag[name] or 0) + 1
end

-- Offers ore from the pack for Essence: every `name`, or with "All" every ore that gives Essence.
-- Returns the Essence gained, the ores offered, and a record of exactly what went (each ore's count
-- and purities) for Profile.takeBack.
function Profile.infuse(p, name)
	local gained, offered, record = 0, 0, {}
	for ore, each in Enchants.essence do
		local count = p.bag[ore] or 0
		if count > 0 and (name == ore or name == "All") then
			record[ore] = { count = count, grades = if p.grades[ore] then table.clone(p.grades[ore]) else nil }
			takeStack(p, ore, count)
			gained += each * count
			offered += count
		end
	end
	p.essence += gained
	return gained, offered, record
end

-- Undoes offerings: `offered` is { essence = what they gave, ores = Profile.infuse's records, added
-- up }. The ores come back as they were, purities and all, and the Essence goes. It needs that
-- Essence still unspent and room in the pack. Returns the ores returned, or nil and why not.
function Profile.takeBack(p, offered)
	local total = 0
	for _, entry in offered.ores do total += entry.count end
	if total == 0 then return nil, "Nothing to take back" end
	if p.essence < offered.essence then return nil, "That Essence has been spent" end
	local room = Profile.stat(p, "Capacity") - Profile.used(p)
	if room < total then return nil, string.format("Make room for %d ores in your pack first", total) end
	for ore, entry in offered.ores do
		p.bag[ore] = (p.bag[ore] or 0) + entry.count
		if entry.grades then
			local stock = p.grades[ore] or {}
			for key, count in entry.grades do stock[key] = (stock[key] or 0) + count end
			p.grades[ore] = stock
		end
	end
	p.essence -= offered.essence
	return total
end

-- Rolls a power for slot `slot`, paid with Essence. An empty slot takes the power at once;
-- otherwise it waits (pending) for Profile.enchantResolve. Returns the power and whether it was
-- equipped, or nil and why not.
function Profile.enchantRoll(p, slot, rng)
	local e = p.enchants
	if not Enchants.slots[slot] then return nil, "Unknown slot" end
	if not Enchants.slotOpen(slot, p.rebirths) then
		return nil, "The second slot opens at Rebirth " .. Enchants.slots[slot]
	end
	if e.pending then return nil, "Keep or let go of your last roll first" end
	if p.essence < Enchants.rollCost then
		return nil, "Need " .. (Enchants.rollCost - p.essence) .. " more Essence"
	end
	p.essence -= Enchants.rollCost
	local other = e[if slot == 1 then "s2" else "s1"]
	local due = e.pity + 1 >= Enchants.pityAt
	local power = Enchants.roll(rng or miningRandom, due, other and Enchants.byId[other].family)
	e.rolls += 1
	e.pity = if Enchants.rank[power.rarity] >= Enchants.pityRank then 0 else e.pity + 1
	local key = "s" .. slot
	if e[key] == nil then
		e[key] = power.id
		return power, true
	end
	e.pending, e.pendingSlot = power.id, slot
	return power, false
end

-- Ends a waiting roll: `keep` puts it in its slot in place of the old power; otherwise it is let go.
-- Returns the power, or nil when no roll is waiting.
function Profile.enchantResolve(p, keep)
	local e = p.enchants
	local id, slot = e.pending, e.pendingSlot
	if not id then return nil end
	if keep then e["s" .. slot] = id end
	e.pending, e.pendingSlot = nil, nil
	return Enchants.byId[id]
end

function Profile.claimJob(p, i)
	if not integer(i, #Expeditions.jobs) or i < 1 then
		return nil
	end
	local job = Expeditions.jobs[i]
	if Expeditions.jobClaimed(p.claimedJobs, i) or p.mined < job.goal then
		return nil
	end
	p.claimedJobs = bit32.bor(p.claimedJobs, bit32.lshift(1, i - 1))
	p.jobs += 1
	p.gold += job.reward
	return job, if p.jobs == #Expeditions.jobs then Profile.unlock(p, "Shifts") else nil
end

-- Collects every finished job. Returns how many, their gold and an award, if any.
function Profile.claimJobs(p)
	local count, gold, award = 0, 0, nil
	for i in Expeditions.jobs do
		local job, earned = Profile.claimJob(p, i)
		if job then
			count += 1
			gold += job.reward
			award = earned or award
		end
	end
	return count, gold, award
end

function Profile.value(bag, grades, broker)
	local amount = 0
	for name, n in bag do
		amount += Purity.quote(Ores.byName[name], n, grades and grades[name], n, broker)
	end
	return amount
end

-- Sells one ore (`selectedOre`, all of it or `portion`) or the whole pack. With `keepAltar`, selling
-- the whole pack leaves the ores that give Essence (Enchants.essence) for the Enchanting Altar; one
-- chosen by name is always sold. Returns the gold, an achievement, the blocks sold and the ores kept.
function Profile.sell(p, multiplier, selectedOre, portion, keepAltar)
	if selectedOre ~= nil or portion ~= nil then
		if type(selectedOre) ~= "string" or not Ores.byName[selectedOre] then
			return nil
		end
		if portion ~= "Stack" then
			if type(portion) ~= "number" or portion < 1 or portion % 1 ~= 0 then
				return nil
			end
			if portion > (p.bag[selectedOre] or 0) then
				-- More than the pack holds (a second tap after the stack sold): nothing sold, nothing kept.
				return 0, nil, 0, 0
			end
		end
	end
	local value, quantity, oreOnly, kept = 0, 0, true, 0
	for name, count in p.bag do
		if selectedOre == nil and keepAltar and Enchants.essence[name] then
			kept += count
		elseif selectedOre == nil or selectedOre == name then
			local sold = if type(portion) == "number" then portion else count
			local ore = Ores.byName[name]
			value += takeStack(p, name, sold)
			quantity += sold
			if sold > 0 and ore.host then
				oreOnly = false
			end
		end
	end
	-- Bulk Seller: a big sale at once pays 5% more.
	if p.skills.BulkSeller and quantity >= 50 then multiplier = (multiplier or 1) * 1.05 end
	-- Gold is always whole: passes and boosts can make fractions.
	local amount = math.floor(value * (multiplier or 1) + 0.5)
	if quantity > 0 then p.firstTrip.sold = true end
	p.gold += amount
	local award = if quantity > 0 and oreOnly and Profile.used(p) == 0 then Profile.unlock(p, "CleanSale") else nil
	return amount, award, quantity, kept
end

function Profile.buy(p, key)
	local item = Upgrades.items[key]
	if not item then
		return false, "Unknown upgrade"
	end
	local price = Upgrades.price(key, p.levels[key])
	if not price then
		return false, "Already at maximum level"
	end
	-- The deep picks, above the Starcaller, need their rebirth layer's rebirths.
	local rebirths = Upgrades.rebirthsFor(key, p.levels[key] + 1)
	if (p.rebirths or 0) < rebirths then
		return false, "Needs Rebirth " .. rebirths
	end
	if p.gold < price then
		return false, "Need " .. (price - p.gold) .. " more gold"
	end
	p.gold -= price
	p.levels[key] += 1
	return true, (item.label or key) .. " upgraded!", if key == "Power" then Profile.unlock(p, "PickUpgrade") else nil
end
function Profile.buySupply(p, key)
	local item = Materials.supplies[key]
	if not item then
		return false, "Unknown supply"
	end
	if key == "Temper" and p.temper > 0 then
		return false, "Your pick is already tempered"
	end
	if (key == "Haste" and p.hasteCuts > 0) or (key == "Chips" and p.stoneChips > 0) then
		return false, "Finish the charges on your pick first"
	elseif key == "Compass" and p.oreCompass then
		return false, "You already have an ore compass"
	end
	-- The catalogue's carried supplies have a limit; a treatment has to run out before another.
	if item.max and (p.supplies[key] or 0) >= item.max then
		return false, string.format("You can carry %d at most", item.max)
	elseif item.charges and (p.charges[key] or 0) > 0 then
		return false, "Finish the charges on your pick first"
	end
	local name, count = Materials.missing(item.recipe, p.bag)
	if name then
		return false, string.format("Bring %d more %s to Field Supplies", count, name)
	end
	Profile.consume(p, item.recipe)
	if item.max then
		p.supplies[key] = (p.supplies[key] or 0) + 1
		return true, item.name .. " packed. Use it from your Inventory."
	elseif item.charges then
		p.charges[key] = item.charges
		return true, string.format("%s ready for %d ores", item.name, item.charges)
	end
	if key == "Haste" then
		p.hasteCuts = Field.hasteCuts
		return true, "Quick-cut wax ready for 12 cuts"
	elseif key == "Chips" then
		p.stoneChips = Field.stoneChips
		return true, "Diamond teeth ready for 6 stone cuts"
	elseif key == "Pulse" then
		p.pulses += 1
		return true, "Cave pulse packed. Use it underground from Supplies."
	elseif key == "Compass" then
		p.oreCompass = true
		return true, "Ore compass crafted. Underground, it points to the best ore within 6 blocks."
	end
	if key == "Flare" then
		p.flares += 1
		return true, "Flare packed • use it from Inventory → Supplies"
	end
	p.temper = Materials.temperCharges + Skills.bonus(p.skills, "charges")
	return true, string.format("Pick tempered for %d hard blocks", p.temper)
end
-- Packs one of field supply `key` (a cave cache's reward, Shared.CaveCaches), as crafting it would.
-- Returns false, packing nothing, if the miner already carries as many as they can.
function Profile.packSupply(p, key)
	local item = Materials.supplies[key]
	if not item then return false end
	if key == "Flare" then
		p.flares += 1
		return true
	end
	if not item.max or (p.supplies[key] or 0) >= item.max then return false end
	p.supplies[key] = (p.supplies[key] or 0) + 1
	return true
end
function Profile.deliver(p, day, requestedDay)
	if day ~= requestedDay or p.dailyClaim >= day then
		return false
	end
	local order = Materials.daily(day)
	if Materials.missing(order.recipe, p.bag) then
		return false
	end
	Profile.consume(p, order.recipe)
	p.dailyClaim = day
	p.gold += order.gold
	-- And Gold Tonics: two with the Supply Runner skill.
	p.col.items.GoldTonic = (p.col.items.GoldTonic or 0) + (if p.skills.SupplyRunner then 2 else 1)
	return true
end
return Profile
