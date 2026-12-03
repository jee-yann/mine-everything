-- tests/run_perf.py: watches a play session from the client and prints what it costs, about once a
-- second: frame rate, client memory by tag, instance counts and network. It changes nothing in the game.
-- Lines look like MINING_PERF {json}; run_perf.py reads them from Studio's log.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local HttpService = game:GetService("HttpService")
local rep = game:GetService("ReplicatedStorage")
local p = Players.LocalPlayer
local started = time()

local function emit(kind, data)
	data.kind, data.t = kind, math.round((time() - started) * 100) / 100
	print("MINING_PERF " .. HttpService:JSONEncode(data))
end

local tags = { "Instances", "LuaHeap", "Script", "Signals", "PhysicsParts", "PhysicsCollision", "GraphicsParts",
	"GraphicsSolidModels", "GraphicsMeshParts", "GraphicsTexture", "GraphicsParticles", "Gui", "Sounds", "Animation" }
local function memory()
	local m = { total = math.round(Stats:GetTotalMemoryUsageMb()) }
	for _, tag in tags do
		local ok, mb = pcall(function() return Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag[tag]) end)
		if ok then m[tag] = math.round(mb * 10) / 10 end
	end
	return m
end
local function stat(name)
	local ok, v = pcall(function() return (Stats :: any)[name] end)
	return if ok and type(v) == "number" then math.round(v * 100) / 100 else nil
end

-- Everything the client holds, and where: the script folder (copied from StarterPlayerScripts),
-- the world, the GUI, and replicated storage.
local function census()
	local function count(root) return if root then #root:GetDescendants() else 0 end
	return {
		all = #game:GetDescendants(),
		playerScripts = count(p:FindFirstChildOfClass("PlayerScripts")),
		workspace = count(workspace),
		playerGui = count(p:FindFirstChildOfClass("PlayerGui")),
		replicated = count(rep),
		starterPlayer = count(game:GetService("StarterPlayer")),
	}
end

emit("start", { loaded = game:IsLoaded(), census = census(), memory = memory() })

-- Any script error on this client, with where it came from (run_perf.py prints them).
game:GetService("ScriptContext").Error:Connect(function(message, trace, source)
	emit("error", { message = message, source = if source then source:GetFullName() else "?", trace = trace })
end)
-- The Workshop's two upgrades on the HUD: the Pickaxe (Power, which sets the speed) and the Backpack.
task.spawn(function()
	while not (p:GetAttribute("ProfileReady") and p.Character) do task.wait(0.1) end
	task.wait(3)
	local Upgrades = require(rep:WaitForChild("Shared"):WaitForChild("Upgrades"))
	local hud = p.PlayerGui:FindFirstChild("MiningHUD")
	local gear = hud and hud:FindFirstChild("Equipment", true)
	local chips = {}
	if gear then for _, chip in gear:GetChildren() do if chip:IsA("GuiButton") then table.insert(chips, chip.Name) end end end
	table.sort(chips)
	-- run_perf.py --shot: a picture of the HUD (Studio saves it in tmp-capture-storage).
	if rep:GetAttribute("PerfShot") then
		pcall(function() game:GetService("CaptureService"):CaptureScreenshot(function() end) end)
	end
	local goal = hud and hud:FindFirstChild("Next pick", true)
	emit("goal", { visible = goal and goal.Visible, name = goal and goal:FindFirstChild("TextLabel") and goal:FindFirstChild("TextLabel").Text,
		texts = goal and (function() local t = {} for _, l in goal:GetDescendants() do if l:IsA("TextLabel") then table.insert(t, l.Text) end end return t end)() })
	emit("gear", { chips = chips, power = p:GetAttribute("Power"), speedAttribute = p:GetAttribute("Speed"),
		swing = Upgrades.swing[p:GetAttribute("Power") or 1], order = Upgrades.order })
end)

-- run_perf.py --film-sets: once ready, fetch the intro film's sets the way the film does
-- (src/client/Starfall/Sets.luau), time it, check every set arrived whole, then hand them back.
if rep:GetAttribute("PerfFilmSets") then
	task.spawn(function()
		while not (p:GetAttribute("ProfileReady") and p.Character) do task.wait(0.1) end
		task.wait(2)
		local Sets = require(p:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Starfall"):WaitForChild("Sets"))
		local net = rep:WaitForChild("EndlessMiningNet")
		local before = census()
		local asked = os.clock()
		local ok = Sets.load(net, 60)
		local seconds = os.clock() - asked
		local names = {}
		if ok then
			for _, name in { "CoveChronicle", "CoveReplay", "CoveCast", "MoonlitShelves", "FaultRocks", "PressureBloom" } do
				local found, set = pcall(Sets.get, name)
				names[name] = if found then #set:GetDescendants() else -1
			end
		end
		local loaded = census()
		Sets.release(net)
		local deadline = os.clock() + 10
		while p.PlayerGui:FindFirstChild(Sets.holderName) and os.clock() < deadline do task.wait(0.1) end
		emit("filmSets", { ok = ok, seconds = math.round(seconds * 100) / 100, sets = names,
			before = before.playerGui, loaded = loaded.playerGui, gone = p.PlayerGui:FindFirstChild(Sets.holderName) == nil,
			memory = memory() })
	end)
end

-- Frame times: every frame's delta, summarised each second (mean fps, worst frame, frames over 33 ms).
local frames, worst, slow, windowStart = 0, 0, 0, os.clock()
local depth = function()
	local character = p.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root then math.round(root.Position.Y) else nil
end
RunService.RenderStepped:Connect(function(dt)
	frames += 1
	worst = math.max(worst, dt)
	if dt > 1 / 30 then slow += 1 end
end)

local ready = false
task.spawn(function()
	while not (p:GetAttribute("ProfileReady") and p.Character and p.Character:GetAttribute("MiningViewReady")) do
		task.wait(0.1)
	end
	ready = true
	emit("ready", { census = census(), memory = memory() })
end)

local n = 0
while true do
	task.wait(1)
	n += 1
	local now = os.clock()
	local elapsed = now - windowStart
	local sample = {
		fps = math.round(frames / elapsed * 10) / 10,
		worstMs = math.round(worst * 1000),
		slow = slow,
		y = depth(),
		ready = ready,
		memory = memory(),
		instanceCount = stat("InstanceCount"),
		primitives = stat("PrimitivesCount"),
		moving = stat("MovingPrimitivesCount"),
		contacts = stat("ContactsCount"),
		recvKbps = stat("DataReceiveKbps"),
		sendKbps = stat("DataSendKbps"),
		heartbeatMs = stat("HeartbeatTimeMs"),
		physicsMs = stat("PhysicsStepTimeMs"),
		renderCpuMs = stat("RenderCPUFrameTime"),
		frameMs = stat("FrameTime"),
	}
	if n % 10 == 0 then sample.census = census() end
	emit("sample", sample)
	frames, worst, slow, windowStart = 0, 0, 0, now
end
