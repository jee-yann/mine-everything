-- tests/run_dig.py: a returning miner (no film) with the biggest pack, and the result line.
local rep = game:GetService("ReplicatedStorage")
local test = game:GetService("StudioTestService")
local server = game:GetService("ServerStorage").Server
local data = require(server.DataService)
local Upgrades = require(rep.Shared.Upgrades)
local open = data.open
function data.open(player)
	local session = open(player)
	local saved = data.snapshot(session.profile)
	saved.introSeen = not rep:GetAttribute("DigFirstVisit")
	-- DigSale: a new miner partway through the first trip, the starter pack full and not yet sold.
	if rep:GetAttribute("DigSale") then
		saved.introSeen = true
		session.profile = data.claim({ profile = saved }, session.token, os.time()).profile
		local p = session.profile
		p.bag = { Dirt = 4, Stone = 2, Coal = 1, Copper = 1 }
		for name, count in p.bag do
			p.discoveries[name], p.counts[name] = true, count
		end
		p.mined, p.xp = 8, 20
		return session
	end
	if rep:GetAttribute("DigChecks") then saved.oreCompass = true end
	-- The best levels a miner without rebirths may hold (as /test pick gives).
	local function top(key)
		local level = #Upgrades.items[key].values
		while Upgrades.rebirthsFor(key, level) > (saved.rebirths or 0) do level -= 1 end
		saved.levels[key] = level
	end
	top("Capacity")
	if rep:GetAttribute("DigTopGear") then
		top("Power")
		top("Speed")
	end
	session.profile = data.claim({ profile = saved }, session.token, os.time()).profile
	return session
end
-- DigGuards: the client asks for cells to be mined out (as /test hole does), so the driver borrows
-- the world the server lends the Studio /test commands.
local world
local StudioTest = require(server.StudioTest)
local startTests = StudioTest.start
function StudioTest.start(ctx)
	world = ctx.world
	return startTests(ctx)
end
local hollow = Instance.new("RemoteFunction")
hollow.Name, hollow.Parent = "MiningDigHollow", rep
hollow.OnServerInvoke = function(_, cells)
	while not (world and world.ready) do task.wait(0.1) end
	local removed = world.grid:hollowMany(cells)
	world.removed += removed
	return removed
end
-- DigCaves (run_dig.py --caves): the mine is made with the big caves (Shared.Caves). Their rock is
-- checked here, where the whole grid is known, and a cave is opened for the miner to visit.
if rep:GetAttribute("DigCaves") then
	rep:SetAttribute("TestCaves", true)
	rep:SetAttribute("TestReveal", true)
	task.spawn(function()
		while not (world and world.ready) do task.wait(0.1) end
		local grid = world.grid
		local caves = grid.geology.caves
		local function cell(x, row, z) return Vector3.new(x, -1 - row, z) end
		local problems = {}
		-- The hall's floor is whole: no cave comes up into it.
		for x = -5, 4 do
			for z = -11, -2 do
				if grid:isOpen(cell(x, 0, z)) then table.insert(problems, "the floor is open at " .. x .. "," .. z) end
			end
		end
		-- How often a straight dig of 30 blocks meets a cave.
		local rng, rays, hits = Random.new(3), 0, 0
		local dirs = { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis, Vector3.yAxis, -Vector3.yAxis }
		while rays < 1200 do
			local p = Vector3.new(rng:NextInteger(-150, 150), rng:NextInteger(40, 500), rng:NextInteger(-150, 150))
			if not caves:open(p.X, p.Y, p.Z) then
				for _, d in dirs do
					rays += 1
					for k = 1, 30 do
						local q = p + d * k
						if caves:open(q.X, q.Y, q.Z) then hits += 1 break end
					end
				end
			end
		end
		if hits / rays < 0.3 then table.insert(problems, string.format("only %.0f%% of digs meet a cave", hits / rays * 100)) end
		-- A cavern to visit: down a column off to the side, the first cavern cell with rock under it. It is
		-- opened as a miner breaking in would (and only round about).
		local spot
		for row = 110, 600 do
			if caves:cavern(60, row, -6) and not caves:open(60, row + 1, -6) and caves:cavern(60, row - 1, -6) then
				spot = cell(60, row, -6)
				break
			end
		end
		local before = #grid.folder:GetChildren()
		if spot then
			grid:hollow(spot)
			rep:SetAttribute("DigCaveSpot", grid:center(spot))
		else
			table.insert(problems, "no cavern down the column at 60, -6")
		end
		local opened = #grid.folder:GetChildren() - before
		-- The visit: the server moves the miner there (as R or a renewal would), once their client has
		-- streamed the place in.
		local visit = Instance.new("RemoteFunction")
		visit.Name, visit.Parent = "MiningDigVisit", rep
		visit.OnServerInvoke = function(player)
			local char = player.Character
			if not (spot and char) then return false end
			char:PivotTo(CFrame.new(grid:center(spot) + Vector3.new(0, 1, 0)))
			return true
		end
		-- A lost miner's chest at the visitor's feet, opened for them (as its prompt would).
		local fn = Instance.new("RemoteFunction")
		fn.Name, fn.Parent = "MiningDigCache", rep
		fn.OnServerInvoke = function(player)
			local chunk, i = grid:slot(spot - Vector3.yAxis, false)
			local under = chunk and chunk[i]
			if not under then return false end
			require(server.CaveDetails).place(grid, under, "Cache")
			local item = under:FindFirstChild(require(server.CaveDetails).chestName)
			local opened = item ~= nil and grid.onFeature(player, "Cache", item)
			if opened then item:Destroy() end
			return opened
		end
		rep:SetAttribute("DigCaveRock", if #problems > 0 then "FAIL: " .. table.concat(problems, "; ")
			else string.format("%.0f%% of 30-block digs meet a cave; breaking into a cave showed %d blocks",
				hits / rays * 100, opened))
	end)
end
-- DigBore (run_dig.py --bore): every cut also empties the three cells under it, two to four blocks
-- down, as a Bore enchant does: rock a fast miner's screen is already showing as stand-ins.
if rep:GetAttribute("DigBore") then
	task.spawn(function()
		while not (world and world.ready) do task.wait(0.1) end
		local excavate = world.excavate
		function world.excavate(self, selected)
			local loot, finds = excavate(self, selected)
			for _, point in selected do
				local cell = self.grid:cellAt(point)
				self.removed += self.grid:hollowMany({ cell - Vector3.yAxis * 2, cell - Vector3.yAxis * 3, cell - Vector3.yAxis * 4 })
			end
			return loot, finds
		end
	end)
end
-- DigCaveFall (run_dig.py --cave-fall): the mine has the big caves, and the miner digs straight down
-- from the dig floor into one. The cave's blocks reach the miner's device late, as they do on a slow
-- phone when breaking in builds hundreds at once: every block the server builds below the cave's roof
-- is held back from them for DigCaveDelay seconds.
if rep:GetAttribute("DigCaveFall") then
	rep:SetAttribute("TestCaves", true)
	task.spawn(function()
		while not (world and world.ready) do task.wait(0.1) end
		local grid = world.grid
		local caves = grid.geology.caves
		local air = Enum.Material.Air
		local function cell(x, row, z) return Vector3.new(x, -1 - row, z) end
		-- A dig-floor column with solid rock down to a cavern at least four blocks tall.
		local found
		for row = 8, 60 do
			for x = -4, 3 do
				for z = -10, -2 do
					if not found and caves:cavern(x, row, z) then
						local solid = true
						for above = 0, row - 1 do
							if grid.geology:material(cell(x, above, z)) == air then solid = false break end
						end
						local tall = 0
						while caves:open(x, row + tall, z) do tall += 1 end
						if solid and tall >= 4 then found = { x = x, z = z, row = row, tall = tall } end
					end
				end
			end
			if found then break end
		end
		if not found then
			rep:SetAttribute("DigCaveFallSpot", "none")
			return
		end
		-- The cave's own blocks (its roof row and down), not the rock the miner digs to reach it.
		local roof = grid:center(cell(0, found.row, 0)).Y + 1
		local holding = Instance.new("Folder")
		holding.Name, holding.Parent = "Held back", game:GetService("ServerStorage")
		local held = {}
		local delay = rep:GetAttribute("DigCaveDelay") or 2.5
		grid.folder.ChildAdded:Connect(function(part)
			if not part:IsA("BasePart") or held[part] or part.Position.Y > roof then return end
			held[part] = true
			task.defer(function()
				if part.Parent ~= grid.folder then return end
				part.Parent = holding
				task.delay(delay, function()
					if part.Parent == holding then part.Parent = grid.folder end
				end)
			end)
		end)
		rep:SetAttribute("DigCaveFallSpot", string.format("%d,%d,%d,%d", found.x, found.z, found.row, found.tall))
	end)
end
-- DigSale: the miner is taken to the Sell counter (the client taps its prompt), with the first trip's
-- step-by-step HUD.
if rep:GetAttribute("DigSale") then
	rep:SetAttribute("TestReveal", true)
	local toSell = Instance.new("RemoteFunction")
	toSell.Name, toSell.Parent = "MiningDigToSell", rep
	toSell.OnServerInvoke = function(player)
		local net = rep:WaitForChild("EndlessMiningNet")
		local at, char = net:GetAttribute("SellPosition"), player.Character
		if typeof(at) ~= "Vector3" or not char then return false end
		local landing = net:GetAttribute("Landing")
		local from = if typeof(landing) == "Vector3" then Vector3.new(landing.X, at.Y, landing.Z) else at + Vector3.new(0, 0, 12)
		local stand = at + Vector3.new(0, 3.2, 0)
		-- Facing the counter from the landing's side, so the camera behind the miner sees it.
		char:PivotTo(CFrame.lookAt(stand + (from - at).Unit * 3, at + Vector3.new(0, 3.2, 0)))
		return true
	end
end
-- DigPhoneCamera, DigFirstTrip: the miner is moved between the surface and the mine's dig floor (as a
-- trip down and Surface would), for the client to watch its camera or start mining.
if rep:GetAttribute("DigPhoneCamera") or rep:GetAttribute("DigFirstTrip") then
	local move = Instance.new("RemoteFunction")
	move.Name, move.Parent = "MiningDigMove", rep
	move.OnServerInvoke = function(player, where)
		local net = rep:WaitForChild("EndlessMiningNet")
		local char = player.Character
		local to = net:GetAttribute(if where == "mine" then "DigFloor" else "Landing")
		if not char or typeof(to) ~= "Vector3" then return false end
		char:PivotTo(CFrame.new(to + Vector3.new(0, 4, 0)))
		return true
	end
end
server.Parent = game.ServerScriptService

local completed = false
local function finish(result)
	if completed then return end
	completed = true
	print("MINING_DIG_RESULT " .. result .. " [" .. rep:GetAttribute("MiningTestRun") .. "]")
	test:EndTest(result)
end
task.delay(130, function() finish("FAIL: dig timeout") end)
local report = Instance.new("RemoteEvent")
report.Name = "MiningDigReport"
report.Parent = rep
-- A first visit also checks the first trip's analytics. The opening's funnel step goes when the miner
-- loads in (there is no film on joining now), before the first block (not with it). And a miner who leaves partway through the trip
-- is placed where the server last saw them, though (as on a live server) their character goes first.
local Analytics = require(server.Analytics)
local firstSeen = {}
if rep:GetAttribute("DigFirstVisit") then
	task.spawn(function()
		while not completed do
			for _, event in Analytics.sent do
				local key = if event[1] == "LogOnboardingFunnelStepEvent" then "step " .. event[3]
					elseif event[1] == "LogCustomEvent" then event[3] else nil
				if key and not firstSeen[key] then firstSeen[key] = { at = os.clock(), event = event } end
			end
			task.wait(0.05)
		end
	end)
end
local function leaveCheck()
	local opening, mined = firstSeen["step 2"], firstSeen["step 3"]
	if not (opening and mined) then return "FAIL: the onboarding funnel never reached the first block" end
	if mined.at - opening.at < 0.5 then
		return string.format("FAIL: the opening's step went %.2fs before the first block's, with it", mined.at - opening.at)
	end
	local player = game:GetService("Players"):GetPlayers()[1]
	player.Character:Destroy()
	player:Kick("Dig test: leaving partway through the first trip")
	local deadline = os.clock() + 5
	while not firstSeen["Left during first trip"] and os.clock() < deadline do task.wait(0.05) end
	local left = firstSeen["Left during first trip"]
	local place = left and left.event[5].CustomField02
	print("MINING_DIG_ANALYTICS opening step " .. string.format("%.1f", mined.at - opening.at)
		.. "s before the first block; left from " .. tostring(place))
	if place ~= "In the mine" then return "FAIL: a miner who left in the mine was placed " .. tostring(place) end
	return string.format("; opening step %.1fs before the first block, left from %s", mined.at - opening.at, place)
end
report.OnServerEvent:Connect(function(_, result)
	result = tostring(result)
	local rock = rep:GetAttribute("DigCaveRock")
	if rep:GetAttribute("DigCaves") and type(rock) == "string" and rock:find("^FAIL") then result = rock end
	if rep:GetAttribute("DigFirstVisit") and result:find("^PASS") then
		local extra = leaveCheck()
		result = if extra:find("^FAIL") then extra else result .. extra
	end
	finish(result)
end)
