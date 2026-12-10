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

-- How far (studs) from where the server sees a miner's head their client may say it is (Mining.target).
Mining.lagSlack = 16
-- How far (in cells) round each cut its miner's client is told what the rock holds (MineBlocks:peek),
-- and how far on the way they're digging: a miner on a slow connection is a few blocks ahead.
Mining.peekRadius, Mining.peekReach = 2, 10
-- And how far round where each miner stands, a few times a second (Mining.start), so the rock round
-- them shows true before their first cut comes back.
Mining.peekAround = 3
-- How many cells a miner's client is told of before it starts again (it forgets them too).
Mining.peekMemory = 20000
-- How far down (in cells) a Ground answer looks for something to stand on.
Mining.groundRows = 48

function Mining.validPoint(v)
	return typeof(v) == "Vector3" and v.Magnitude < 1e6
end

function Mining.target(world, character, point, normal, eye)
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
	local reach = character:GetAttribute("PickReach")
	local part = Pattern.reachablePart(head.Position, anchor, normal, params, reach)
	-- The server sees a miner where they were a moment ago: digging fast, a block or two above where
	-- they are on their own screen, from where the face may be hidden. `eye` is where their client
	-- says their head is: close to where the server last saw it, with nothing between the two, the
	-- face may be seen from there instead (in reach of it, and through nothing, as ever).
	if not part and typeof(eye) == "Vector3" and (eye - head.Position).Magnitude <= Mining.lagSlack then
		local between = eye - head.Position
		if between.Magnitude < 0.05 or not workspace:Raycast(head.Position, between, params) then
			part = Pattern.reachablePart(eye, anchor, normal, params, reach)
		end
	end
	if not part or part.Parent ~= world.grid.folder then
		return nil
	end
	return anchor
end

function Mining.selection(world, character, point, normal, power, space, eye)
	local center = Mining.target(world, character, point, normal, eye)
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
	local strokes, pending, nextSwing, lastHint, queue = {}, {}, {}, {}, {}
	-- Each miner's swings and finished cuts, in the order they came, each with when it came (see drain).
	local inbox = {}
	-- When each miner's last cut was due: the next stroke is never timed from before it.
	local lastDue = {}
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
	-- The cells each miner's client has been told of (look-ahead), this mine.
	local peeked = {}
	-- Tells `player`'s client what the rock round cell `cut` holds, so the stand-ins it shows ahead of
	-- the server (client/StandIns) look like the real blocks, ore and all, and none goes in a cave.
	local function peek(player, cut, normal, radius)
		if not net:FindFirstChild("Peek") then
			trace("peek: no remote")
			return
		end
		local sent = peeked[player]
		if not sent or sent.generation ~= world.generation or sent.count > Mining.peekMemory then
			sent = { generation = world.generation, count = 0, cells = {} }
			peeked[player] = sent
		end
		local into = typeof(normal) == "Vector3" and -Vector3.new(math.round(normal.X), math.round(normal.Y), math.round(normal.Z))
		if into and into.Magnitude ~= 1 then into = nil end
		local data = world.grid:peek(cut, radius or Mining.peekRadius, sent, into or nil, Mining.peekReach)
		trace("peek", cut, buffer.len(data) / 10)
		if buffer.len(data) > 0 then net.Peek:FireClient(player, world.generation, data, sent.count == buffer.len(data) / 10) end
	end
	-- A cut the client has already shown broken isn't made: it puts the block back. For a moment the
	-- miner may be down in holes the server never made (the client mines ahead of it), so the server's
	-- check for miners inside rock leaves them be meanwhile (Server init, refusedAt).
	-- Whether the cell at `point` is open air here, so the client takes its block away for good rather
	-- than putting it back (a power or talent of the miner's broke it already, for one).
	local function refuse(player, point)
		local session = sessions[player]
		if session then session.refusedAt = os.clock() end
		local open = Mining.validPoint(point) and world.ready and world.grid:isOpen(world.grid:cellAt(point))
		net.Feedback:FireClient(player, "cutRefused", point, open == true)
	end
	local function hint(player, message, now)
		if now >= (lastHint[player] or 0) then
			lastHint[player] = now + 1.4
			net.Feedback:FireClient(player, "hint", message)
		end
	end

	-- `start`: when the swing came. The stroke is timed from then, not from when the server got round
	-- to it, so a swing that waited for the last cut to be made isn't made to wait again.
	local function beginStroke(player, character, point, normal, now, start, eye)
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
			Profile.stat(p, "Capacity") - Profile.used(p),
			eye
		)
		if #selected ~= 1 then
			strokes[player] = nil
			-- MiningTarget names only a stroke the server has taken up and not yet finished (other
			-- miners see the pick swing at it, client/PickSwing).
			character:SetAttribute("MiningTarget", nil)
			if game:GetService("ReplicatedStorage"):GetAttribute("MiningTrace") then
				local head = character:FindFirstChild("Head")
				local block
				if Mining.validPoint(point) then
					local chunk, i = world.grid:slot(world.grid:cellAt(point), false)
					block = chunk and chunk[i]
				end
				trace("stroke refused", point, normal, "head", head and head.Position,
					"block", if block then block.Name else tostring(block), "target", Mining.target(world, character, point, normal, eye) ~= nil)
			end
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
			due = math.max(start or now, lastDue[player] or 0) + duration,
			tempered = tempered,
			speedSupply = if ore.name == "Stone" and (p.stoneChips or 0) > 0 then "stoneChips"
				elseif (p.hasteCuts or 0) > 0 then "hasteCuts" else nil,
			character = character,
			generation = world.generation,
			eye = eye,
		}
		character:SetAttribute("MiningTarget", point)
		character:SetAttribute("MiningOre", ore.name)
		character:SetAttribute("MiningSwing", duration)
	end
	-- A finished cut (the client has already shown the block broken): queued to be made when its stroke
	-- is due, or refused, so the client can put the block back.
	local function finish(player, event, now)
		local point, normal, count, mask = event.point, event.normal, event.count, event.mask
		local cut = strokes[player]
		if
			not cut
			or not world.ready
			or count ~= 1
			or mask ~= 1
			or cut.character ~= player.Character
			or cut.generation ~= world.generation
			or point ~= cut.point
			or typeof(normal) ~= "Vector3"
		then
			trace("mine dropped", point, if cut then cut.point else "no stroke")
			refuse(player, point)
			return
		end
		finishedCuts += 1
		if refuseEvery and finishedCuts % refuseEvery == 0 then
			trace("mine refused for the test", point)
			strokes[player] = nil
			refuse(player, point)
			return
		end
		trace("mine queued", point)
		strokes[player] = nil
		cut.character:SetAttribute("MiningSwing", nil)
		cut.time, cut.normal = now, normal
		lastDue[player] = cut.due
		pending[player] = cut
		table.insert(queue, player)
	end
	-- Works through a miner's inbox in order. The client mines on without waiting for the server: it
	-- breaks a block the moment its cut finishes and starts on the next straight away, often on rock the
	-- server hasn't built yet (the client's stand-in, see the client's predictBreak). So a swing waits
	-- here until the last cut is made (its rock is built then), and a finished cut until its swing has
	-- begun. Nothing is refused for coming early: each waits its turn.
	local function drain(player, now)
		local list = inbox[player]
		while list and list[1] do
			local event = list[1]
			if event.kind == "stop" then
				table.remove(list, 1)
				strokes[player] = nil
				if event.character then event.character:SetAttribute("MiningSwing", nil) end
			elseif event.kind == "swing" then
				-- A newer swing straight after this one (a quick change of aim) replaces it.
				local after = list[2]
				if after and after.kind ~= "mine" then
					table.remove(list, 1)
					continue
				end
				if pending[player] or now < (nextSwing[player] or 0) then break end
				table.remove(list, 1)
				strokes[player] = nil
				if event.character == player.Character then
					beginStroke(player, event.character, event.point, event.normal, now, event.at, event.eye)
				end
			else
				if pending[player] then break end
				table.remove(list, 1)
				finish(player, event, now)
			end
		end
		if list and not list[1] then inbox[player] = nil end
	end
	local function post(player, event)
		local list = inbox[player]
		if not list then
			list = {}
			inbox[player] = list
		end
		-- Nobody honest has this many waiting (a very fast pick on a slow connection has a dozen or so):
		-- the oldest goes (and a cut in it is refused).
		if #list >= 64 then
			local dropped = table.remove(list, 1)
			if dropped.kind == "mine" then refuse(player, dropped.point) end
		end
		table.insert(list, event)
		drain(player, event.at)
	end
	net.Swing.OnServerEvent:Connect(function(player, active, point, normal, eye)
		local character = player.Character
		if not character or type(active) ~= "boolean" then
			return
		end
		post(player, {
			kind = if active then "swing" else "stop",
			character = character,
			point = point,
			normal = normal,
			eye = if Mining.validPoint(eye) then eye else nil,
			at = os.clock(),
		})
	end)
	net.Mine.OnServerEvent:Connect(function(player, point, normal, count, mask)
		post(player, { kind = "mine", point = point, normal = normal, count = count, mask = mask, at = os.clock() })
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
			space,
			request.eye
		)
		if #selected ~= 1 then
			trace("cut refused", request.point)
			return
		end
		-- A practice block (the ore range's) is cut on its own: no talent or enchant power reaches past
		-- it, so what a miner hears and sees there is that one block.
		local alone = world.grid:practice(world.grid:cellAt(selected[1]))
		world.grid.journal = {}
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
		-- Every cell this cut turned to air, the blocks a talent or power broke with it included (those
		-- can be rock the client is already showing as a stand-in, deep in the rock ahead).
		local broke = world.grid.journal or {}
		world.grid.journal = nil
		if #broke > 1 then
			local centers = table.create(#broke)
			for k, p in broke do centers[k] = world.grid:center(p) end
			net.Feedback:FireClient(player, "air", centers)
		end
		trace("cut", center, name, #opened)
		peek(player, cut, request.normal)
		request.made = true
		local session = sessions[player]
		if session then
			session.safe, session.safeGeneration = CFrame.new(center), world.generation
		end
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
		for player in inbox do
			drain(player, tickTime)
		end
		credit = math.min(Config.BurstCells, credit + Config.CellBudget * dt)
		-- Up to six cuts a frame (the cell budget, `credit`, still caps the work): miners mine at their own
		-- speed now, without a round trip between blocks.
		for _ = 1, math.min(6, #queue) do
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
				refuse(player, request.point)
			end
			pending[player] = nil
			table.remove(queue, 1)
			-- The cut is made: the swing after it (on the rock it built) can begin this frame.
			drain(player, os.clock())
		end
	end)
	-- A client asks what is now in cells where it has shown a stand-in for a while (client/StandIns):
	-- told afresh, whatever it was told before.
	local nextCheck = {}
	if net:FindFirstChild("Peek") then
		net.Peek.OnServerEvent:Connect(function(player, centers)
			local now = os.clock()
			if type(centers) ~= "table" or not world.ready or now < (nextCheck[player] or 0) then return end
			nextCheck[player] = now + 0.2
			local cells = {}
			for _, center in centers do
				if #cells >= 64 then break end
				if Mining.validPoint(center) then table.insert(cells, world.grid:cellAt(center)) end
			end
			if #cells > 0 then net.Peek:FireClient(player, world.generation, world.grid:describe(cells), false) end
		end)
	end
	-- The rock round each miner in the mine, before they cut it (only what their client hasn't been told).
	task.spawn(function()
		while task.wait(0.3) do
			if not world.ready then continue end
			for _, player in Players:GetPlayers() do
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if root and root.Position.Y < world.origin.Y + Config.FloorY + 12 and Config.inMine(root.Position - world.origin) then
					peek(player, world.grid:cellAt(root.Position), nil, Mining.peekAround)
				end
			end
		end
	end)
	-- A miner falling with nothing under them on their device asks what's below (client/GroundGuard,
	-- which holds them meanwhile): the cave round them opens now, and the answer is the first solid
	-- cell under them and under the cells round them, for the client to stand rock in until the real
	-- blocks reach it.
	local nextGround = {}
	if net:FindFirstChild("Ground") then
		net.Ground.OnServerEvent:Connect(function(player, id, at)
			local now = os.clock()
			if type(id) ~= "number" or not Mining.validPoint(at) or not world.ready or now < (nextGround[player] or 0) then
				return
			end
			nextGround[player] = now + 0.1
			local grid = world.grid
			local start = grid:cellAt(at)
			local cells = {}
			if start.Y < 0 then
				grid:revealNear(start)
				-- Air: opened, or a cave's (opened or not). Rock above the first air may be rock the client
				-- has dug ahead of the server, and a floor may be a block it has already broken: each column
				-- gives its first three floors (rock under air), top down, for the client to choose from.
				local function airy(cell)
					return grid:isOpen(cell) or grid:material(cell) == Enum.Material.Air
				end
				for dx = -1, 1 do
					for dz = -1, 1 do
						local cell, seenAir, floors = start + Vector3.new(dx, 0, dz), false, 0
						for _ = 1, Mining.groundRows do
							if cell.Y >= 0 then break end
							if airy(cell) then
								seenAir = true
							elseif seenAir then
								table.insert(cells, grid:center(cell))
								floors += 1
								if floors >= 3 then break end
								seenAir = false
							end
							cell -= Vector3.yAxis
						end
					end
				end
			end
			trace("ground", start, #cells)
			net.Ground:FireClient(player, id, cells)
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		nextGround[player], peeked[player], nextCheck[player] = nil, nil, nil
		inbox[player], lastDue[player] = nil, nil
		pending[player], strokes[player], nextSwing[player], lastHint[player] = nil, nil, nil, nil
	end)
end
return Mining
