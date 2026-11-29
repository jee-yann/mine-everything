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
report.OnServerEvent:Connect(function(_, result)
	finish(tostring(result))
end)
