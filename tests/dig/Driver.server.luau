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
server.Parent = game.ServerScriptService
task.spawn(function()
	local island = workspace:WaitForChild("CitrineCove")
	task.wait(5)
	local parts = 0
	for _, item in island:GetDescendants() do
		if item:IsA("BasePart") and not (island:FindFirstChild("MineBlocks") and item:IsDescendantOf(island.MineBlocks)) then parts += 1 end
	end
	rep:SetAttribute("DigIslandParts", parts)
end)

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
-- A first visit also checks the first trip's analytics. The opening's funnel step goes when the film
-- is skipped, before the first block (not with it). And a miner who leaves partway through the trip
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
	if rep:GetAttribute("DigFirstVisit") and result:find("^PASS") then
		local extra = leaveCheck()
		result = if extra:find("^FAIL") then extra else result .. extra
	end
	finish(result)
end)
