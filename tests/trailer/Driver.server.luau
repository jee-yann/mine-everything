-- The trailer place's own check (tests/run_trailer.py). The cast comes on stage, everyone mines
-- real blocks in each scene, and every camera shot is played and has to keep its subject in view.
local Players = game:GetService("Players")
local Rep = game:GetService("ReplicatedStorage")
local test = game:GetService("StudioTestService")
local Config = require(Rep.Shared.GameConfig)
local Stage = require(game:GetService("ServerScriptService").Server.TrailerStage)
local run = Rep:GetAttribute("MiningTestRun")

local finished = false
local function finish(result)
	if finished then return end
	finished = true
	print("TRAILER_RESULT " .. result .. " [" .. run .. "]")
	test:EndTest(result)
end
task.delay(220, function() finish("FAIL: timeout") end)

local report = Instance.new("RemoteEvent")
report.Name = "TrailerTestReport"
report.Parent = Rep
local answers = {}
report.OnServerEvent:Connect(function(_, key, value)
	answers[key] = value
end)

-- Shots that failed. The scenes carry on, so one run reports every shot.
local faults = {}
local function waitFor(what, seconds, check)
	local started = os.clock()
	repeat
		local value = check()
		if value then return value end
		task.wait(0.2)
	until os.clock() - started > seconds
	error("timed out waiting for " .. what, 0)
end
-- Asks the client to play a list of shots and waits for what it saw. `optional` shots may decline
-- (no room to orbit in a tunnel, a keeper whose avatar never arrived).
local function shots(player, label, ids, optional)
	answers[label] = nil
	report:FireClient(player, label, ids)
	local seen = waitFor(label .. " shots", 60, function() return answers[label] end)
	local lines = {}
	for _, id in ids do
		local result = seen[id]
		if not result then error(label .. ": no result for " .. id, 0) end
		if result.declined then
			if not table.find(optional or {}, id) then table.insert(faults, label .. ": " .. id .. " declined: " .. result.declined) end
			table.insert(lines, id .. " declined")
		elseif result.problem then
			table.insert(faults, label .. ": " .. id .. ": " .. result.problem)
			table.insert(lines, id .. " ✗")
		else
			table.insert(lines, string.format("%s %d%%", id, result.inView))
		end
	end
	return label .. " [" .. table.concat(lines, ", ") .. "]"
end

local ok, problem = pcall(function()
	local player = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
	local net = Rep:WaitForChild("EndlessMiningNet")
	waitFor("the profile and the mine", 60, function()
		return player:GetAttribute("ProfileReady") and net:GetAttribute("Ready") and player.Character
			and player.Character:FindFirstChild("HumanoidRootPart")
	end)
	waitFor("the cast", 90, function() return Stage.loaded end)
	assert(#Stage.cast >= 3, "only " .. #Stage.cast .. " cast members could be made")
	assert(player:GetAttribute("IntroSeen") == true, "the film was not held back")
	assert(player:GetAttribute("TrailerCrew") == true, "the player is not marked as crew")
	local summary = {}
	local origin = net:GetAttribute("Origin")
	local plain = 0
	for _, miner in Stage.cast do
		if miner.plain then plain += 1 end
	end
	table.insert(summary, string.format("cast %d (%d without an avatar)", #Stage.cast, plain))

	-- On the surface, before any scene.
	table.insert(summary, shots(player, "surface", { "island", "overhead", "arrive", "orbit", "above", "follow", "court", "keeper" }, { "keeper" }))

	-- The gallery: everyone breaks ground, the player on autopilot through the game's own events.
	assert(Stage.play(player, "gallery", true), "the gallery scene would not start")
	local hero = Stage.heroes[player]
	local function everyone(count, base)
		for i, miner in Stage.cast do
			if miner.rig.Parent and miner.mined - (base and base[i] or 0) < count then return false end
		end
		return true
	end
	waitFor("the friends to mine in the gallery", 60, function() return everyone(4) end)
	waitFor("the autopilot to mine in the gallery", 30, function() return hero.mined >= 2 end)
	for _, miner in Stage.cast do
		local root = miner:root()
		assert(root and root.Position.Y < origin.Y + Config.FloorY + 1.5, miner.name .. " did not go down into their cut")
		assert(miner.rig:FindFirstChild("Harbor pick") and miner.rig:FindFirstChild("Prospector kit", true), miner.name .. " has no pick or pack")
	end
	local session = Stage.ctx.sessions[player]
	assert(session.profile.mined >= 2, "the autopilot's blocks did not reach the player's profile")
	table.insert(summary, string.format("gallery mined %d + hero %d", (function()
		local total = 0
		for _, miner in Stage.cast do total += miner.mined end
		return total
	end)(), hero.mined))
	table.insert(summary, shots(player, "gallery", { "wide", "orbit", "above", "follow" }, { "orbit", "follow" }))

	-- A chamber in the Prism Grotto. The friends' picks are raised to what that rock needs, and the
	-- player takes top gear (their starter pick can't cut there, and their starter pack is full).
	assert(Stage.gear(player), "top gear was not given")
	assert(session.profile.levels.Power > 1 and next(session.profile.bag) == nil, "top gear did not arrive with an empty pack")
	local base, heroBase = {}, hero.mined
	for i, miner in Stage.cast do base[i] = miner.mined end
	assert(Stage.play(player, "deep", true, 96), "the deep scene would not start")
	waitFor("the friends to mine at depth", 90, function() return everyone(2, base) end)
	waitFor("the autopilot to mine at depth", 40, function() return hero.mined >= heroBase + 2 end)
	local heroRoot = player.Character.HumanoidRootPart
	assert(Config.layer(origin.Y + Config.FloorY - heroRoot.Position.Y).name == "Prism Grotto", "the player is not in the Prism Grotto")
	table.insert(summary, string.format("deep hero +%d", hero.mined - heroBase))
	table.insert(summary, shots(player, "deep", { "wide", "above", "orbit" }, { "orbit" }))

	-- Alone down a shaft, still digging.
	local before = hero.mined
	assert(Stage.play(player, "shaft", true, 6), "the shaft scene would not start")
	for _, miner in Stage.cast do assert(miner.rig.Parent == nil, miner.name .. " stayed on stage for the shaft") end
	local shaftCell = hero:cell()
	assert(shaftCell and shaftCell.Y <= -6 and shaftCell.X == 0 and shaftCell.Z == -6, "the player is not at the bottom of the shaft: " .. tostring(shaftCell))
	-- What became of the player, a sample every fifth of a second, for when this goes wrong.
	local trace, tracing, firstCharacter = {}, true, player.Character
	task.spawn(function()
		local grid = Stage.ctx.world.grid
		local last
		while tracing and #trace < 40 do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local human = character and character:FindFirstChildOfClass("Humanoid")
			local line = "gone"
			if root and human then
				local cell = grid:cellAt(root.Position)
				local chunk, i = grid:slot(cell, false)
				local slot = chunk and chunk[i]
				line = string.format("%s %s hp%d %s%s%s", tostring(cell), if slot == nil then "buried" elseif slot == false then "open" else "rock",
					human.Health, human:GetState().Name, if root.Anchored then " anchored" else "", if character ~= firstCharacter then " NEWCHAR" else "")
			end
			if line ~= last then
				table.insert(trace, string.format("%.1f %s", os.clock() % 100, line))
				last = line
			end
			task.wait(0.2)
		end
	end)
	local dug, slow = pcall(waitFor, "the autopilot to dig down the shaft", 40, function() return hero.mined >= before + 2 end)
	tracing = false
	if not dug then slow = slow .. " TRACE " .. table.concat(trace, " / ") end
	if not dug then
		local cell, root = hero:cell()
		error(string.format("%s: mined %d, in cell %s at %s, last reason: %s, pack %s", slow, hero.mined - before, tostring(cell),
			tostring(root and root.Position - origin), tostring(hero.why), tostring(player:GetAttribute("Used"))), 0)
	end
	-- The group shot has no room in a shaft and says so.
	table.insert(summary, shots(player, "shaft", { "above", "wide" }, { "wide" }))

	Stage.clear()
	assert(Stage.scene == nil and #Stage.folder:GetChildren() == 0, "the stage did not clear")
	if #faults > 0 then error(table.concat(faults, " | ") .. " || " .. table.concat(summary, " · "), 0) end
	return table.concat(summary, " · ")
end)
finish(if ok then "PASS " .. problem else "FAIL " .. tostring(problem))
