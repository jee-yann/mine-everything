-- The trailer place's own check (tests/run_trailer.py). The cast comes on stage, everyone mines
-- real blocks in each scene, and every camera shot is played and has to keep its subject in view.
local Players = game:GetService("Players")
local Rep = game:GetService("ReplicatedStorage")
local test = game:GetService("StudioTestService")
local Config = require(Rep.Shared.GameConfig)
-- The test attribute (MiningTestMode) turns the game's "Reset progress" on. The trailer place has
-- it off, and opens it for one request at a time: start as the trailer place starts.
Config.AllowProgressReset = false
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

	-- The leaderboards: the friends lead the level board and stand on its podiums, invented miners
	-- follow, the player's real row is there, and the switch takes it all away again.
	local court = workspace.CitrineCove["Harbor Plaza"]["Miners Court"]
	local Http = game:GetService("HttpService")
	local function ranks(kind)
		local ok, list = pcall(Http.JSONDecode, Http, court.Server:GetAttribute("Ranks" .. kind) or "[]")
		return if ok then list else {}
	end
	local castIds = {}
	for _, miner in Stage.cast do castIds[miner.entry.user] = true end
	waitFor("the filled leaderboard", 10, function() return #ranks("Level") >= #Stage.cast + 12 end)
	local listed = ranks("Level")
	local own, invented = false, 0
	for i, row in listed do
		if i <= 3 then assert(castIds[row.id], "place " .. i .. " on the level board is not a friend: " .. tostring(row.name)) end
		if row.id == player.UserId then own = true end
		if row.id < 0 then invented += 1 end
		assert(i == 1 or row.score <= listed[i - 1].score, "the level board is out of order")
	end
	assert(own and invented == 12, string.format("the level board has the player %s and %d invented miners", tostring(own), invented))
	for i = 1, 3 do assert(castIds[court.Server["Podium " .. i]:GetAttribute("StandingId")], "podium " .. i .. " is not a friend") end
	Stage.boards = false
	waitFor("the leaderboard to go back to the game's own", 10, function() return #ranks("Level") == 1 end)
	assert(ranks("Level")[1].id == player.UserId, "the game's own board is not the player alone")
	Stage.boards = true
	table.insert(summary, string.format("boards %d rows", #listed))

	-- On the surface, before any scene.
	table.insert(summary, shots(player, "surface", { "island", "overhead", "arrive", "orbit", "above", "follow", "court", "keeper" }, { "keeper" }))

	-- Mining by hand, with the autopilot switched on but no scene running: a swing the autopilot
	-- didn't start must not start the autopilot's own swing on the player, or the two together
	-- lean them out of first person and the game puts away the first-person pick.
	answers.ownSwing = nil
	report:FireClient(player, "ownSwing")
	assert(waitFor("the swing check", 15, function() return answers.ownSwing end) == "quiet", "the autopilot's swing played over a hand swing")

	-- The gallery: everyone breaks ground, the player on autopilot through the game's own events.
	assert(Stage.play(player, "gallery", true), "the gallery scene would not start")
	local hero = Stage.heroes[player]
	-- Miners walk and drop: nobody jumps sideways from one block to the next. Watch every bot
	-- every frame for a sideways move no walk could make.
	local snaps, lastAt, watching = 0, {}, true
	local swings, facing, steps, forward = 0, 0, 0, 0
	local lowest = {}
	local watch = game:GetService("RunService").Heartbeat:Connect(function(dt)
		for _, miner in Stage.cast do
			local root = miner.rig.Parent and miner.rig.PrimaryPart
			local was = lastAt[miner]
			if root and was and watching then
				local moved = Vector2.new(root.Position.X - was.X, root.Position.Z - was.Z).Magnitude
				if moved > math.max(2.5, 40 * dt) then snaps += 1 end
			end
			lastAt[miner] = root and root.Position
			if root then lowest[miner] = math.min(lowest[miner] or math.huge, root.Position.Y) end
			-- And they face the block they are swinging at (one beside them: a block underfoot
			-- has no side to face) and the way they are walking.
			local target = root and miner.rig:GetAttribute("MiningSwing") and miner.rig:GetAttribute("MiningTarget")
			if target and watching then
				local toward = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
				if toward.Magnitude > 2.5 then
					swings += 1
					if root.CFrame.LookVector:Dot(toward.Unit) > 0.7 then facing += 1 end
				end
			end
			local velocity = root and Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z)
			if velocity and velocity.Magnitude > 4 and watching then
				steps += 1
				if root.CFrame.LookVector:Dot(velocity.Unit) > 0.5 then forward += 1 end
			end
		end
	end)
	local function everyone(count, base)
		for i, miner in Stage.cast do
			if miner.rig.Parent and miner.mined - (base and base[i] or 0) < count then return false end
		end
		return true
	end
	waitFor("the friends to mine in the gallery", 60, function() return everyone(4) end)
	waitFor("the autopilot to mine in the gallery", 30, function() return hero.mined >= 2 end)
	for _, miner in Stage.cast do
		-- Down into the pit at some point (a miner may be mid-hop at any one moment).
		assert((lowest[miner] or math.huge) < origin.Y + Config.FloorY + 1.5, miner.name .. " did not go down into their cut")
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
	watching = false
	watch:Disconnect()
	local nudges = hero.nudges
	for _, miner in Stage.cast do nudges += miner.nudges end
	assert(snaps <= nudges, snaps .. " sideways jumps between blocks were seen")
	assert(nudges <= 1, nudges .. " miners had to be set down instead of walking")
	assert(swings > 30 and facing >= swings * 0.85, string.format("miners faced the block they were cutting for %d of %d frames", facing, swings))
	-- A walk here is a few studs, and the first part of each is the turn into it: about seven
	-- frames in ten face forward. A miner who never turned would manage three or four.
	assert(steps == 0 or forward >= steps * 0.55, string.format("miners walked facing forward for %d of %d frames", forward, steps))
	table.insert(summary, string.format("walked (%d set down, facing %d%% at the rock, %d%% of %d walking frames forward)", nudges,
		math.floor(100 * facing / swings), if steps > 0 then math.floor(100 * forward / steps) else 100, steps))

	-- Name tags: the player's own is off from the start and the friends' are on, each has its
	-- own switch, and the first-trip guide has been turned off.
	local function tags(set)
		answers.tags = nil
		report:FireClient(player, "tags", set)
		return waitFor("the name tags", 15, function() return answers.tags end)
	end
	local seen = tags()
	local function told(t)
		return string.format("(own plate %s, showing %s, friends %d of %d showing, guide %s)", tostring(t.own), tostring(t.ownShown), t.friendsShown, t.friends, tostring(t.guide))
	end
	assert(seen.own and not seen.ownShown, "the player's own name tag is showing " .. told(seen))
	assert(seen.friends >= 3 and seen.friendsShown == seen.friends, "the friends' name tags are not all showing " .. told(seen))
	assert(seen.guide == "Skipped", "the first-trip guide is still on " .. told(seen))
	seen = tags({ mine = true, friends = false })
	assert(seen.ownShown and seen.friendsShown == 0, "the name tag switches did not take " .. told(seen))
	tags({ mine = false, friends = true })
	table.insert(summary, "name tags ok")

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

	-- Reset: the top gear, the gold and the blocks mined all go, the guide is turned off again,
	-- and the game's reset switch is closed afterwards.
	assert(session.profile.levels.Power > 1 and session.profile.mined > 0, "nothing to reset")
	assert(not Config.AllowProgressReset, "the reset switch was open before anyone asked")
	local before = session.profile
	report:FireClient(player, "reset")
	waitFor("the reset", 15, function() return player:GetAttribute("ProgressResets") == 1 end)
	local fresh = Stage.ctx.sessions[player].profile
	assert(fresh ~= before, "the reset kept the old profile")
	assert(fresh.levels.Power == 1 and fresh.mined == 0 and next(fresh.bag) == nil, string.format(
		"the miner is not brand new after the reset (power %s, mined %s, gold %s)", tostring(fresh.levels.Power), tostring(fresh.mined), tostring(fresh.gold)))
	assert(player:GetAttribute("Power") == 1, "the reset did not reach the player's attributes")
	waitFor("the guide to be turned off again", 10, function() return player:GetAttribute("ExpeditionStep") == "Skipped" end)
	waitFor("the reset switch to close", 10, function() return not Config.AllowProgressReset end)
	table.insert(summary, "reset ok")
	if #faults > 0 then error(table.concat(faults, " | ") .. " || " .. table.concat(summary, " · "), 0) end
	return table.concat(summary, " · ")
end)
finish(if ok then "PASS " .. problem else "FAIL " .. tostring(problem))
