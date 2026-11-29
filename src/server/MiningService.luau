local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config, Ores = require(Shared.GameConfig), require(Shared.Ores)
local Pattern = require(Shared.BlockPattern)
local Profile = require(script.Parent.Profile)
local Expeditions = require(Shared.Expeditions)
local Skills = require(Shared.Skills)
local Rebirth = require(Shared.Rebirth)
local FriendBonus = require(Shared.FriendBonus)
local Bonuses = require(Shared.Bonuses)
local Enchants = require(Shared.Enchants)
local Enchanting = require(script.Parent.Enchanting)
local Mining = {}
local luckRandom = Random.new()
-- The six cells that share a face with a cell, for Vein Miner.
local faceSteps = { Vector3.xAxis, -Vector3.xAxis, Vector3.yAxis, -Vector3.yAxis, Vector3.zAxis, -Vector3.zAxis }
local enchantRandom = Random.new()

-- Free crates for progress: a Starfall Crate every 5th level (two every 25th). Mining a Starfall gives
-- none: it counts toward a rebirth, and the rebirth gives the crates. Returns the crate items given, in order.
function Mining.progressGeodes(col, oldLevel, level)
	local given = {}
	local function give(n)
		for _ = 1, n do
			col.items.StarfallGeode = (col.items.StarfallGeode or 0) + 1
			table.insert(given, "StarfallGeode")
		end
	end
	for reached = oldLevel + 1, level do
		if reached % 25 == 0 then
			give(2)
		elseif reached % 5 == 0 then
			give(1)
		end
	end
	return given
end

-- A region's odds in percent, Stone included, for luck.
function Mining.regionChances(layer)
	local chances, total = {}, 0
	for name, percent in layer.oreChances do
		chances[name] = percent
		total += percent
	end
	chances.Stone = math.max(0, 100 - total)
	return chances
end

-- Luck: a cut that came up common (Stone or an ore at 1% or more) may turn out to hold one of the
-- region's rare ores instead, so each rare ore turns up exactly `luck` times as often. Returns the
-- rare ore's name, or nil.
function Mining.luckyFind(layer, name, luck, rng)
	if luck <= 1 then return nil end
	local chances = Mining.regionChances(layer)
	if (chances[name] or 0) < Bonuses.rareBelow then return nil end
	local roll = rng:NextNumber()
	for _, entry in Bonuses.upgrades(chances, luck) do
		roll -= entry[2]
		if roll < 0 then return entry[1] end
	end
	return nil
end

function Mining.validPoint(v)
	return typeof(v) == "Vector3" and v.Magnitude < 1e6
end

function Mining.target(world, character, point, normal)
	if not Mining.validPoint(point) or typeof(normal) ~= "Vector3" or not character then
		return nil
	end
	if normal:Abs() ~= Vector3.xAxis and normal:Abs() ~= Vector3.yAxis and normal:Abs() ~= Vector3.zAxis then
		return nil
	end
	local head, human = character:FindFirstChild("Head"), character:FindFirstChildOfClass("Humanoid")
	if not head or not human or human.Health <= 0 then
		return nil
	end
	local anchor = world.origin + (((point - world.origin) / Config.Cell):Floor() + Vector3.one * 0.5) * Config.Cell
	if (anchor - point).Magnitude > 0.03 or anchor.Y >= world.origin.Y + Config.FloorY then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	local part = Pattern.reachablePart(head.Position, anchor, normal, params, character:GetAttribute("PickReach"))
	if not part or part.Parent ~= world.grid.folder then
		return nil
	end
	return anchor
end

function Mining.selection(world, character, point, normal, power, space)
	local center = Mining.target(world, character, point, normal)
	if not center then
		return {}
	end
	return Pattern.select(world.origin, center, world:oreAt(center), power, space, world.grid:practice(world.grid:cellAt(center)))
end

function Mining.start(world, net, sessions, sync, hooks)
	hooks = hooks or {}
	local function state(player, p)
		return if hooks.bonuses then hooks.bonuses(player, p) else Bonuses.make({}, p.col, p.rebirths, 0, os.time())
	end
	local strokes, pending, nextInput, stagedSwing, nextSwing, lastHint, queue = {}, {}, {}, {}, {}, {}, {}
	local credit = Config.BurstCells
	-- Test places only (tests/run_dig.py --refuse N): every Nth finished cut is refused, to check
	-- that a block the client already showed broken comes back with the miner stood on it.
	local refuseEvery = if game:GetService("ReplicatedStorage"):GetAttribute("MiningTestMode")
		then tonumber(game:GetService("ReplicatedStorage"):GetAttribute("TestRefuseEvery")) else nil
	local finishedCuts = 0
	-- A step-by-step log for tests/run_dig.py, only where the place asks for it.
	local function trace(...)
		if game:GetService("ReplicatedStorage"):GetAttribute("MiningTrace") then
			print("MINING_TRACE_SERVER", string.format("%.2f", os.clock()), ...)
		end
	end
	local function hint(player, message, now)
		if now >= (lastHint[player] or 0) then
			lastHint[player] = now + 1.4
			net.Feedback:FireClient(player, "hint", message)
		end
	end

	local function beginStroke(player, character, point, normal, now)
		nextSwing[player] = now + 0.035
		local session = sessions[player]
		if not session or session.resetting or not world.ready then
			return
		end
		local p = session.profile
		-- The rebirth layers below the crater open only after enough rebirths (GameConfig.Layers).
		if Mining.validPoint(point) then
			local need = Config.rebirthsAt(Config.depthInBlocks(Config.FloorY + world.origin.Y - point.Y))
			if (p.rebirths or 0) < need then
				strokes[player] = nil
				hint(player, string.format("Needs Rebirth %d • rebirth to mine this deep", need), now)
				return
			end
		end
		local selected = Mining.selection(
			world,
			character,
			point,
			normal,
			Profile.stat(p, "Power"),
			Profile.stat(p, "Capacity") - Profile.used(p)
		)
		if #selected ~= 1 then
			strokes[player] = nil
			-- MiningTarget names only a stroke the server has taken up and not yet finished: the
			-- client breaks a block at once only for that one.
			character:SetAttribute("MiningTarget", nil)
			trace("stroke refused", point)
			return
		end
		trace("stroke", point)
		local ore = world:oreAt(point)
		-- Where and how they mine, for the depth, crowd and streak skills (the client reads the same).
		local ctx = {
			row = Config.depthInBlocks(Config.FloorY + world.origin.Y - point.Y),
			crowd = player:GetAttribute("NearMiner") == true,
			streak = player:GetAttribute("OreStreak") or 0,
		}
		local duration, tempered = Skills.cutTime(
			Profile.stat(p, "Speed") * Rebirth.cutMultiplier(p.rebirths),
			ore,
			Config.strength(point.Y - world.origin.Y),
			p.temper,
			p.skills,
			p.hasteCuts,
			p.stoneChips,
			Profile.stat(p, "Power"),
			ctx
		)
		duration = Bonuses.cut(state(player, p), duration)
		-- The Swift power (the client reads the same slots from its attributes).
		if p.enchants then duration *= Enchants.cutFactor(p.enchants.s1, p.enchants.s2) end
		strokes[player] = {
			profile = p,
			point = point,
			normal = normal,
			due = now + duration,
			tempered = tempered,
			speedSupply = if ore.name == "Stone" and (p.stoneChips or 0) > 0 then "stoneChips"
				elseif (p.hasteCuts or 0) > 0 then "hasteCuts" else nil,
			character = character,
			generation = world.generation,
		}
		character:SetAttribute("MiningTarget", point)
		character:SetAttribute("MiningOre", ore.name)
		character:SetAttribute("MiningSwing", duration)
	end
	net.Swing.OnServerEvent:Connect(function(player, active, point, normal)
		local character = player.Character
		if not character or type(active) ~= "boolean" then
			return
		end
		strokes[player], stagedSwing[player] = nil, nil
		if not active then
			character:SetAttribute("MiningSwing", nil)
			return
		end
		local now = os.clock()
		if now < (nextSwing[player] or 0) or pending[player] then
			-- A quick change of aim keeps the most recent face for the next check. A swing that comes
			-- while the last cut waits to be made waits for it: the client breaks a block at once and
			-- starts on the next, which the server only builds when it makes that cut.
			stagedSwing[player] = { character = character, point = point, normal = normal }
			trace("swing staged", point)
		else
			beginStroke(player, character, point, normal, now)
		end
	end)
	net.Mine.OnServerEvent:Connect(function(player, point, normal, count, mask)
		local now = os.clock()
		-- The client has already shown this block broken: a cut not made is said, so it can put it back.
		local function refuse()
			net.Feedback:FireClient(player, "cutRefused", point)
		end
		if now < (nextInput[player] or 0) then
			refuse()
			return
		end
		nextInput[player] = now + 0.05
		local cut = strokes[player]
		if
			not cut
			or not world.ready
			or count ~= 1
			or mask ~= 1
			or pending[player]
			or cut.character ~= player.Character
			or cut.generation ~= world.generation
			or point ~= cut.point
			or typeof(normal) ~= "Vector3"
		then
			trace("mine dropped", point, if cut then cut.point else "no stroke", pending[player] ~= nil)
			refuse()
			return
		end
		finishedCuts += 1
		if refuseEvery and finishedCuts % refuseEvery == 0 then
			trace("mine refused for the test", point)
			strokes[player] = nil
			refuse()
			return
		end
		trace("mine queued", point)
		strokes[player] = nil
		cut.character:SetAttribute("MiningSwing", nil)
		cut.time, cut.normal = now, normal
		pending[player] = cut
		table.insert(queue, player)
	end)

	local function pulse(player, profile, request, now)
		local space = Profile.stat(profile, "Capacity") - Profile.used(profile)
		if space <= 0 then
			hint(player, "Pack full • sell your blocks", now)
			return
		end
		local selected = Mining.selection(
			world,
			player.Character,
			request.point,
			request.normal,
			Profile.stat(profile, "Power"),
			space
		)
		if #selected ~= 1 then
			trace("cut refused", request.point)
			return
		end
		-- A practice block (the ore range's) is cut on its own: no talent or enchant power reaches past
		-- it, so what a miner hears and sees there is that one block.
		local alone = world.grid:practice(world.grid:cellAt(selected[1]))
		local loot, finds = world:excavate(selected)
		local name = next(loot)
		if not name then
			return
		end
		local center = selected[1]
		local spread = Config.Cell
		local bonus = state(player, profile)
		local luck = Bonuses.luck(bonus)
		local depthBlocks = Config.depthInBlocks(Config.FloorY + world.origin.Y - center.Y)
		local lucky
		if depthBlocks >= Config.DirtLayers and not world.grid:practice(world.grid:cellAt(center)) then
			lucky = Mining.luckyFind(Config.layer(depthBlocks * Config.Cell + Config.Cell / 2), name, luck, luckRandom)
			-- Luck never hands over an ore the pick couldn't cut (Starfall needs the top pick).
			if lucky and Ores.byName[lucky].hardness > Profile.stat(profile, "Power") then lucky = nil end
		end
		if lucky then
			-- The block opens to show a rare ore inside.
			loot = { [lucky] = 1 }
			finds = { [lucky] = center }
			net.Feedback:FireClient(player, "lucky", name, lucky, luck)
			name = lucky
		end
		local ore = Ores.byName[name]
		-- Hot Streak: ores mined in a row. Stone breaks it (Streak Keeper forgives one stone).
		local streak = player:GetAttribute("OreStreak") or 0
		if not ore.host and name ~= "Stone" then
			streak += 1
			player:SetAttribute("StreakSpared", nil)
		elseif profile.skills.StreakKeeper and streak > 0 and not player:GetAttribute("StreakSpared") then
			player:SetAttribute("StreakSpared", true)
		else
			streak = 0
		end
		if streak ~= (player:GetAttribute("OreStreak") or 0) then player:SetAttribute("OreStreak", streak) end
		local discovery = not ore.host and not profile.discoveries[name]
		local oldLevel, xpBefore = Expeditions.level(profile.xp), profile.xp
		local xpBoost = FriendBonus.multiplier(player:GetAttribute("FriendsHere")) * Bonuses.xp(bonus)
		local awards, purity, units, record = Profile.recordCut(profile, name, depthBlocks, nil, xpBoost)
		-- The pick's enchant powers: more blocks broken, more ore, Essence (server/Enchanting).
		local powers = if alone then Enchanting.idle()
			else Enchanting.strike(world, player, profile, center, request.normal, name, purity, xpBoost, enchantRandom)
		for _, award in powers.awards do table.insert(awards, award) end
		-- Crates for a level are given once: a miner whose level fell with the new curve has had theirs.
		local reached = math.max(oldLevel, profile.crateLevel or 1)
		local freeGeodes = Mining.progressGeodes(profile.col, reached, Expeditions.level(profile.xp))
		profile.crateLevel = math.max(reached, Expeditions.level(profile.xp))
		loot[name] = units
		-- Reborn talents: Vein Miner also takes touching blocks of the same ore, Wide Swing the blocks
		-- straight behind the cut. Each extra block needs pack space, the pick's Power and the server's
		-- cell budget like any other cut, and Starfall is never taken this way: it is always mined by hand.
		local veinCount, wideCount = Skills.bonus(profile.skills, "vein"), Skills.bonus(profile.skills, "wide")
		local extras, extraDiscoveries = {}, {}
		if not alone and ((veinCount > 0 and not ore.host) or wideCount > 0) then
			local grid, power = world.grid, Profile.stat(profile, "Power")
			local function takeExtra(cell)
				if credit < 1 or Profile.used(profile) >= Profile.stat(profile, "Capacity") then return nil end
				local found = grid:oreAt(cell)
				if not found or found.name == "Starfall" then return nil end
				local required = if grid:practice(cell) then 1
					else math.max(found.hardness, Config.strength(grid:center(cell).Y - world.origin.Y))
				if required > power then return nil end
				local taken = grid:take(cell)
				if not taken then return nil end
				world.removed += 1
				credit -= 1
				if not taken.host and not profile.discoveries[taken.name] then table.insert(extraDiscoveries, taken) end
				local more, _, extraUnits = Profile.recordCut(profile, taken.name, depthBlocks, nil, xpBoost)
				for _, award in more do table.insert(awards, award) end
				loot[taken.name] = (loot[taken.name] or 0) + extraUnits
				if not taken.host and not finds[taken.name] then finds[taken.name] = grid:center(cell) end
				table.insert(extras, { grid:center(cell), taken.name })
				return taken
			end
			local start = grid:cellAt(center)
			if veinCount > 0 and not ore.host then
				-- Outward from the cut, one face at a time: each block taken exposes the next.
				local frontier, seen, taken, head = { start }, { [start] = true }, 0, 1
				while head <= #frontier and taken < veinCount do
					local here = frontier[head]
					head += 1
					for _, step in faceSteps do
						if taken >= veinCount then break end
						local cell = here + step
						if not seen[cell] then
							seen[cell] = true
							local found = grid:oreAt(cell)
							if found and found.name == name and takeExtra(cell) then
								taken += 1
								table.insert(frontier, cell)
							end
						end
					end
				end
			end
			if wideCount > 0 then
				local into = -request.normal
				local step = Vector3.new(math.round(into.X), math.round(into.Y), math.round(into.Z))
				local cell = start
				for _ = 1, wideCount do
					cell += step
					if not takeExtra(cell) then break end
				end
			end
			-- Crates for any levels the extra blocks added, from the level already paid for above.
			for _, id in Mining.progressGeodes(profile.col, profile.crateLevel, Expeditions.level(profile.xp)) do
				table.insert(freeGeodes, id)
			end
			profile.crateLevel = math.max(profile.crateLevel, Expeditions.level(profile.xp))
		end
		for found, count in powers.loot do
			loot[found] = (loot[found] or 0) + count
			finds[found] = finds[found] or powers.finds[found]
		end
		if request.speedSupply then
			profile[request.speedSupply] = math.max(0, profile[request.speedSupply] - 1)
		end
		if request.tempered then
			profile.temper = math.max(0, profile.temper - 1)
		end
		sync(player, profile)
		for _, award in awards do
			net.Feedback:FireClient(player, "achievement", award)
		end
		local level = Expeditions.level(profile.xp)
		if level > oldLevel then
			net.Feedback:FireClient(player, "levelUp", level)
		end
		for _, rank in Expeditions.ranks do
			if oldLevel < rank.level and level >= rank.level then
				net.Feedback:FireClient(player, "titleUnlocked", rank.name)
			end
		end
		-- The XP this cut earned (the blocks a Reborn talent took with it included), so the "+XP" shown is
		-- exactly this cut's.
		-- And which cells beside the cut are open air now: the client stood rock in every side of the
		-- hole until the real blocks came, and takes away only these (a cave the cut opened).
		local opened, cut = {}, world.grid:cellAt(center)
		for _, step in faceSteps do
			if world.grid:isOpen(cut + step) then table.insert(opened, world.grid:center(cut + step)) end
		end
		trace("cut", center, name, #opened)
		request.made = true
		net.Feedback:FireClient(player, "loot", loot, center, spread, finds, request.normal, profile.xp - xpBefore, opened)
		if #extras > 0 then net.Feedback:FireClient(player, "vein", extras, request.normal) end
		if purity then net.Feedback:FireClient(player, "assay", name, purity, units, record) end
		if discovery then
			net.Feedback:FireClient(player, "milestone", "ORE DISCOVERED", ore.name, ore.color)
		end
		for _, found in extraDiscoveries do
			net.Feedback:FireClient(player, "milestone", "ORE DISCOVERED", found.name, found.color)
		end
		for _, found in powers.discovered do
			if found ~= name then
				net.Feedback:FireClient(player, "milestone", "ORE DISCOVERED", found, Ores.byName[found].color)
			end
		end
		for _, proc in powers.procs do
			net.Feedback:FireClient(player, "enchant", proc.id, center, proc.blocks)
		end
		if Profile.used(profile) >= Profile.stat(profile, "Capacity") and hooks.autoSell then
			hooks.autoSell(player)
		end
		-- A miner's first Starfall is announced to the whole server.
		for _, id in freeGeodes do
			net.Feedback:FireClient(player, "freeGeode", id)
		end
		if name == "Starfall" then
			player:SetAttribute("StarfallAt", nil) -- the compass's find, if it was this one
			-- The finder always hears of it. The rest of the server only hears of a miner's first.
			local count = profile.counts.Starfall or 1
			for _, other in Players:GetPlayers() do
				if other == player or count == 1 then
					net.Feedback:FireClient(other, "starfall", player.DisplayName, count, other == player)
				end
			end
		end
		-- Every find of an ore rarer than Starfall is announced to the whole server, in chat.
		for found in loot do
			local foundOre = Ores.byName[found]
			if foundOre and (Ores.rarityRank[foundOre.rarity] or 0) > Ores.rarityRank.Celestial then
				net.Feedback:FireAllClients("rareFind", player.DisplayName, found)
			end
		end
		for _, other in Players:GetPlayers() do
			local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
			if other ~= player and root and (root.Position - center).Magnitude < 72 then
				net.Dust:FireClient(other, center, spread, ore.name, finds, request.normal, loot)
			end
		end
	end

	RunService.Heartbeat:Connect(function(dt)
		local tickTime = os.clock()
		for player, swing in stagedSwing do
			if tickTime >= (nextSwing[player] or 0) and not pending[player] then
				stagedSwing[player] = nil
				if swing.character == player.Character then
					beginStroke(player, swing.character, swing.point, swing.normal, tickTime)
				end
			end
		end
		credit = math.min(Config.BurstCells, credit + Config.CellBudget * dt)
		for _ = 1, math.min(2, #queue) do
			local player = queue[1]
			if not player then
				break
			end
			local session, request = sessions[player], pending[player]
			local now = os.clock()
			if request and now < request.due then
				-- An early request waits here until the stroke is due, however early it came: a busy
				-- server frame or a network stall can deliver the swing and the finished cut together.
				-- It was once dropped when more than 0.18 s early, and the miner then waited half a
				-- second and cut the whole block again. Waiting gives nobody a faster cut.
				table.remove(queue, 1)
				table.insert(queue, player)
				continue
			end
			if
				world.ready
				and session
				and not session.resetting
				and request
				and request.profile == session.profile
				and request.generation == world.generation
				and request.character == player.Character
				and now - math.max(request.time, request.due) < 1
			then
				local p = session.profile
				if credit < 1 then
					break
				end
				credit -= 1

				pulse(player, p, request, now)
			end
			if request and request.character and request.character:GetAttribute("MiningTarget") == request.point then
				request.character:SetAttribute("MiningTarget", nil)
			end
			if request and not request.made then
				trace("cut not made", request.point)
				net.Feedback:FireClient(player, "cutRefused", request.point)
			end
			pending[player] = nil
			table.remove(queue, 1)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		stagedSwing[player] = nil
		pending[player], strokes[player], nextInput[player], nextSwing[player], lastHint[player] =
			nil, nil, nil, nil, nil
	end)
end
return Mining
