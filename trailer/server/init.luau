-- The trailer place only (trailer/trailer.project.json adds this module; the game's place never has
-- it). A cast of bot miners wearing friends' avatars, and the scenes they play, so the camera shots
-- in Client.TrailerStage have something to film. Everything a scene shows is the game doing what it
-- does: real blocks, real ore, real cut times, the real break effects (see Miner).
--
-- Only the people making the trailer can run it: anyone in Studio, or the game's creator in a
-- published copy.
local Players = game:GetService("Players")
local Rep = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(Rep.Shared.GameConfig)
local Cast, Miner = require(script.Cast), require(script.Miner)

local Stage = { cast = {}, heroes = {}, loaded = false, scene = nil }
local X, Y, Z = Vector3.xAxis, Vector3.yAxis, Vector3.zAxis

-- Where everyone starts in the gallery, in cells of the dig floor (x across, z back from the
-- doorway), with the plan each follows (Miner.start lists them). The hero is the player. Their
-- patches touch, so the pits they open run together into one.
local gallery = {
	hero = { x = 0, z = -7, plan = "quarry", heading = -Z },
	cast = {
		{ x = -2, z = -6, plan = "quarry", heading = X },
		{ x = 2, z = -6, plan = "quarry", heading = -X },
		{ x = -3, z = -8, plan = "quarry", heading = X },
		{ x = 3, z = -8, plan = "quarry", heading = -X },
		{ x = -1, z = -9, plan = "quarry", heading = Z },
		{ x = 1, z = -9, plan = "quarry", heading = Z },
	},
}
-- A chamber at depth: five cells wide, six long and three high. Everyone works at its far end,
-- widening it and taking its floor down, and the near end is left open for the camera.
local chamber = {
	min = Vector3.new(-2, 0, -9), max = Vector3.new(2, 2, -4),
	hero = { x = 0, z = -8, plan = "quarry", heading = -Z },
	cast = {
		{ x = -2, z = -7, plan = "quarry", heading = X },
		{ x = 2, z = -7, plan = "quarry", heading = -X },
		{ x = -2, z = -9, plan = "quarry", heading = Z },
		{ x = 2, z = -9, plan = "quarry", heading = Z },
		{ x = 0, z = -6, plan = "quarry", heading = -Z },
		{ x = 0, z = -9, plan = "quarry", heading = Z },
	},
}

local function crew(player)
	if RunService:IsStudio() then return true end
	if game.CreatorType == Enum.CreatorType.User then return player.UserId == game.CreatorId end
	local ok, rank = pcall(player.GetRankInGroup, player, game.CreatorId)
	return ok and rank == 255
end

function Stage.start(ctx)
	Stage.ctx = ctx
	local world, grid = ctx.world, ctx.world.grid
	local folder = Instance.new("Folder")
	folder.Name = "TrailerCast"
	folder.Parent = workspace
	Stage.folder = folder
	local remote = Instance.new("RemoteEvent")
	remote.Name = "TrailerStage"
	remote.Parent = Rep
	Stage.remote = remote
	folder:SetAttribute("Boards", Cast.board ~= nil and Cast.board.on ~= false)

	-- The leaderboards (Cast.board says what goes on them). The game draws its boards from the
	-- miners in the server and the global records; here the cast and some invented miners are
	-- added to what it draws. Server.Standings asks for them each time it draws a board.
	local metals = { "Copper", "Quartz", "Amber", "Silver", "Opal", "Garnet", "Cobalt", "Jade", "Flint", "Onyx", "Pearl", "Pyrite" }
	local beasts = { "Finch", "Otter", "Badger", "Heron", "Lynx", "Marten", "Wren", "Stoat", "Kestrel", "Newt", "Hare", "Vole" }
	Stage.boards = Cast.board ~= nil and Cast.board.on ~= false
	function Stage.boardRows()
		local rows, levels = {}, {}
		for _, miner in Stage.cast do
			local level = miner.entry.level or 1
			table.insert(rows, { id = miner.entry.user, name = miner.name, Level = level, Rebirths = miner.entry.rebirths or 0 })
			table.insert(levels, level)
		end
		-- Invented miners stay under the third friend, so the podiums are always friends.
		table.sort(levels, function(a, b) return a > b end)
		local ceiling = (levels[3] or levels[#levels] or 10) - 1
		local count = Cast.board and Cast.board.filler or 0
		for i = 1, count do
			local level = math.max(2, math.round(ceiling - (ceiling - 2) * (i - 1) / math.max(count - 1, 1)))
			local name = metals[(i * 5) % #metals + 1] .. " " .. beasts[(i * 7) % #beasts + 1]
			-- A negative id belongs to nobody, so no avatar is ever asked for.
			table.insert(rows, { id = -i, name = name, Level = level, Rebirths = 0 })
		end
		return rows
	end
	require(script.Parent.Standings).dress = function(scores, kind)
		if not Stage.boards then return scores end
		local shown = table.clone(scores)
		for _, row in Stage.boardRows() do
			local score = row[kind]
			if score and score > 0 and not shown[row.id] then shown[row.id] = { name = row.name, score = score } end
		end
		return shown
	end

	-- The avatars come from Roblox, each in its own time.
	local waiting = #Cast.members
	local tries = if Rep:GetAttribute("MiningTestMode") then 1 else 3
	for index, entry in Cast.members do
		task.spawn(function()
			local miner = Miner.newBot(ctx, entry, folder, tries)
			if miner then
				miner.index = index
				table.insert(Stage.cast, miner)
				table.sort(Stage.cast, function(a, b) return a.index < b.index end)
			else
				warn("Trailer: no figure for cast member " .. tostring(entry.user))
			end
			waiting -= 1
			if waiting == 0 then
				Stage.loaded = true
				folder:SetAttribute("CastReady", #Stage.cast)
			end
		end)
	end
	if waiting == 0 then
		Stage.loaded = true
		folder:SetAttribute("CastReady", 0)
	end

	local function hero(player)
		local miner = Stage.heroes[player]
		if not miner then
			miner = Miner.newPlayer(ctx, player, remote)
			Stage.heroes[player] = miner
		end
		return miner
	end
	local function clear()
		for _, miner in Stage.cast do miner:leave() end
		for _, miner in Stage.heroes do miner:stop() end
		Stage.scene, Stage.heroPlan = nil, nil
		folder:SetAttribute("Scene", nil)
	end
	Stage.clear = clear

	-- Tells the cameras where the scene is: the middle and size of the open space it plays in.
	local function setStage(name, center, size)
		folder:SetAttribute("StageCenter", center)
		folder:SetAttribute("StageSize", size)
		folder:SetAttribute("Scene", name)
		Stage.scene = name
	end
	-- Top of the block in `cell`, where feet go.
	local function feetOn(cell)
		return grid:center(cell) + Y * (Config.Cell / 2)
	end
	-- A bot's pick, raised to the one the depth it is going to needs (a deep miner would own it).
	local function gearFor(miner, row)
		local need = Config.strength(Config.FloorY - (row + 0.5) * Config.Cell)
		miner.record:SetAttribute("Power", math.clamp(math.max(miner.entry.power or 1, need), 1, 19))
	end
	local function place(layout, floorRow, player, autopilot)
		local inMine = true
		for i, miner in Stage.cast do
			local spot = layout.cast[i]
			if spot then
				gearFor(miner, -floorRow)
				local heading = spot.heading or -Z
				miner:place(feetOn(Vector3.new(spot.x, floorRow, spot.z)), heading, inMine)
				miner:start(spot.plan, heading, 0.4 + 0.37 * i)
			else
				miner:leave()
			end
		end
		if player and player.Character then
			local miner = hero(player)
			miner:stop()
			miner:place(feetOn(Vector3.new(layout.hero.x, floorRow, layout.hero.z)), layout.hero.heading, inMine)
			Stage.heroPlan = layout.hero
			if autopilot then miner:start(layout.hero.plan, layout.hero.heading, 1.2) end
		end
	end

	local scenes = {}
	-- Friends on the dig floor of the gallery, each breaking ground their own way.
	function scenes.gallery(player, autopilot)
		place(gallery, -1, player, autopilot)
		setStage("gallery", world.origin + Vector3.new(0, Config.FloorY + 6, (Config.HallFront + Config.HallBack) / 2),
			Vector3.new(2 * Config.HallHalfWidth, 12, Config.HallFront - Config.HallBack))
	end
	-- Friends in a chamber `row` blocks down, working outward into that region's rock.
	function scenes.deep(player, autopilot, row)
		row = math.clamp(math.floor(tonumber(row) or 95), 6, 640)
		local low = -(row + 2)
		local cells = {}
		for x = chamber.min.X, chamber.max.X do
			for y = 0, chamber.max.Y do
				for z = chamber.min.Z, chamber.max.Z do
					table.insert(cells, Vector3.new(x, low + y, z))
				end
			end
		end
		grid:hollowMany(cells)
		place(chamber, low - 1, player, autopilot)
		local a, b = grid:center(Vector3.new(chamber.min.X, low, chamber.min.Z)), grid:center(Vector3.new(chamber.max.X, low + chamber.max.Y, chamber.max.Z))
		setStage("deep", (a + b) / 2, (b - a):Abs() + Vector3.one * Config.Cell)
	end
	-- The player alone at the bottom of a straight shaft `rows` blocks deep, still digging.
	function scenes.shaft(player, autopilot, rows)
		rows = math.clamp(math.floor(tonumber(rows) or 20), 3, 640)
		for _, miner in Stage.cast do miner:leave() end
		local cells = {}
		for row = 1, rows do table.insert(cells, Vector3.new(0, -row, -6)) end
		grid:hollowMany(cells)
		local layout = { hero = { x = 0, z = -6, plan = "shaft", heading = -Z }, cast = {} }
		place(layout, -rows - 1, player, autopilot)
		local top, bottom = grid:center(Vector3.new(0, -1, -6)), grid:center(Vector3.new(0, -rows, -6))
		setStage("shaft", (top + bottom) / 2, Vector3.new(Config.Cell, (top - bottom).Y + Config.Cell, Config.Cell))
	end

	-- Plays a scene for `player`. Returns false if it can't start yet.
	function Stage.play(player, name, autopilot, option)
		if not scenes[name] or not world.ready or not player.Character then return false end
		if not ctx.sessions[player] then return false end
		scenes[name](player, autopilot ~= false, option)
		return true
	end

	-- The top pick, speed and pack the player's rebirths allow (Server.StudioTest's "/test pick"), and
	-- an empty pack. The starter pack holds eight blocks, which the autopilot fills in seconds.
	function Stage.gear(player)
		local session = ctx.sessions[player]
		if not session or session.resetting then return false end
		local p = session.profile
		require(script.Parent.StudioTest).run(ctx, player, p, { "pick" })
		table.clear(p.bag)
		table.clear(p.grades)
		ctx.sync(player, p)
		if player.Character then task.spawn(require(script.Parent.Pickaxe).equip, player, player.Character) end
		ctx.net.Feedback:FireClient(player, "hint", "Top pick, speed and pack • pack emptied")
		return true
	end

	-- Starts the player again as a brand-new miner, with the game's own "Reset progress" (the
	-- Settings row GameConfig.AllowProgressReset adds, which is off for release). The switch is
	-- opened for this one request and closed again, and the player's client then asks for the
	-- reset exactly as that Settings button does.
	local resetTurn = 0
	function Stage.reset(player)
		local session = ctx.sessions[player]
		if not session or session.resetting then return false end
		clear()
		player:SetAttribute("TrailerNote", nil)
		resetTurn += 1
		local turn = resetTurn
		Config.AllowProgressReset = true
		remote:FireClient(player, "reset")
		task.delay(6, function()
			if resetTurn == turn then Config.AllowProgressReset = false end
		end)
		return true
	end

	-- New rock goes in at a renewal, and nobody may be standing where it lands.
	ctx.net:GetAttributeChangedSignal("Ready"):Connect(function()
		if not ctx.net:GetAttribute("Ready") then clear() end
	end)

	remote.OnServerEvent:Connect(function(player, command, a, b)
		if not player:GetAttribute("TrailerCrew") then return end
		if command == "scene" and type(a) == "string" then
			Stage.play(player, a, player:GetAttribute("TrailerAutopilot") ~= false, b)
		elseif command == "clear" then
			clear()
		elseif command == "autopilot" then
			player:SetAttribute("TrailerAutopilot", a == true)
			local miner, plan = hero(player), Stage.heroPlan
			if a == true and plan and Stage.scene then miner:start(plan.plan, miner.heading, 0) else miner:stop() end
		elseif command == "cutFailed" then
			local miner = Stage.heroes[player]
			if miner then miner.refused = true end
		elseif command == "arrived" then
			local miner = Stage.heroes[player]
			if miner then miner.landed = true end
		elseif command == "gear" then
			Stage.gear(player)
		elseif command == "reset" then
			Stage.reset(player)
		elseif command == "boards" then
			Stage.boards = a == true
			folder:SetAttribute("Boards", Stage.boards)
		elseif command == "renew" and RunService:IsStudio() then
			-- The server's own Studio switch: brings the hourly renewal a few seconds away.
			ctx.net:SetAttribute("TestRenewIn", 3)
		end
	end)

	local function joined(player)
		player:SetAttribute("TrailerCrew", crew(player))
		if player:GetAttribute("TrailerAutopilot") == nil then player:SetAttribute("TrailerAutopilot", true) end
		if Cast.skipFilm then
			-- The client plays the film when a profile arrives unseen. Mark it seen for this visit.
			local function seen()
				if player:GetAttribute("ProfileReady") and not player:GetAttribute("IntroSeen") then player:SetAttribute("IntroSeen", true) end
			end
			player:GetAttributeChangedSignal("ProfileReady"):Connect(seen)
			player:GetAttributeChangedSignal("IntroSeen"):Connect(seen)
			seen()
		end
	end
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do joined(player) end
	Players.PlayerRemoving:Connect(function(player)
		local miner = Stage.heroes[player]
		if miner then miner.run = nil end
		Stage.heroes[player] = nil
	end)
end

return Stage
