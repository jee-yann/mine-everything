-- tests/run_dig.py: stand on the dig floor, look straight down and hold the button. Fails if the
-- miner ever drops more than two blocks below the blocks the server has given them, or is sent
-- back to the surface; passes after `goal` blocks.
local rep = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local p = Players.LocalPlayer
local Config = require(rep:WaitForChild("Shared").GameConfig)
local net = rep:WaitForChild("EndlessMiningNet")
local report = rep:WaitForChild("MiningDigReport")
local goal, limit = 24, 75
local function step(what) print("MINING_DIG_STEP " .. what) end
step("client started")
game:GetService("ScriptContext").Error:Connect(function(message, trace, source)
	if source == script then report:FireServer("FAIL: test error " .. message) end
end)

local function waitFor(check, seconds, what)
	local deadline = os.clock() + seconds
	while not check() do
		if os.clock() > deadline then
			report:FireServer("FAIL: " .. what)
			error(what)
		end
		task.wait(0.1)
	end
end
local input = game:GetService("UserInputService"):CreateVirtualInput()
if rep:GetAttribute("DigFirstVisit") then
	-- A first visit: the loading card, then the film, skipped with Enter as a player can.
	waitFor(function() return p.PlayerGui:FindFirstChild("Mine origins") end, 60, "the film started")
	step("film started; loading card " .. tostring(p.PlayerGui:FindFirstChild("Island loading") ~= nil))
	-- DigWatchFilm: watch that many seconds first, counting how much of the island has streamed in.
	local watch = tonumber(rep:GetAttribute("DigWatchFilm")) or 0
	local watched = os.clock()
	while os.clock() - watched < watch do
		local island, parts = workspace:FindFirstChild("CitrineCove"), 0
		if island then
			for _, item in island:GetDescendants() do
				if item:IsA("BasePart") and not (island:FindFirstChild("MineBlocks") and item:IsDescendantOf(island.MineBlocks)) then parts += 1 end
			end
		end
		print(string.format("MINING_DIG_FILM t=%.0f island parts here %d of %s", os.clock() - watched, parts,
			tostring(rep:GetAttribute("DigIslandParts"))))
		task.wait(2)
	end
	task.wait(3)
	input:SendKey(true, Enum.KeyCode.Return)
	task.wait(0.1)
	input:SendKey(false, Enum.KeyCode.Return)
	waitFor(function() return not p.PlayerGui:FindFirstChild("Mine origins") end, 60, "the film ended")
	step("film ended")
	waitFor(function() return not p.PlayerGui:FindFirstChild("Island loading") end, 5, "the loading card went")
end
waitFor(function()
	return p:GetAttribute("ProfileReady") and net:GetAttribute("Ready") and p.Character
		and p.Character:GetAttribute("MiningViewReady") and p:GetAttribute("IntroSeen")
end, 60, "miner ready")
step("miner ready")
task.wait(1)
local origin = net:GetAttribute("Origin")
local char = p.Character
local root, head = char:WaitForChild("HumanoidRootPart"), char:WaitForChild("Head")
-- A dig-floor cell (DigCell "x,z"; the middle of the floor, where /test depth digs, by default).
local cx, cz = string.match(tostring(rep:GetAttribute("DigCell") or "0,-6"), "(-?%d+),(-?%d+)")
char:PivotTo(CFrame.new(origin + Vector3.new((tonumber(cx) + 0.5) * Config.Cell, 3.5, (tonumber(cz) + 0.5) * Config.Cell)))
task.wait(1.5)
local camera = workspace.CurrentCamera
camera.CameraType = Enum.CameraType.Scriptable
RunService:BindToRenderStep("Dig camera", Enum.RenderPriority.Camera.Value + 1, function()
	local eye = head.Position + Vector3.yAxis * 0.5
	camera.CFrame = CFrame.lookAt(eye, eye - Vector3.yAxis, Vector3.zAxis)
end)
local xy = camera.ViewportSize * 0.5
input:SendMousePosition(xy)
task.wait(0.2)
input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)

local started, startUsed = os.clock(), p:GetAttribute("Used") or 0
local wasDeep, result = false, nil
local nextNote, lastGot, lastGain = 0, 0, os.clock()
while not result do
	RunService.Heartbeat:Wait()
	local got = (p:GetAttribute("Used") or 0) - startUsed
	local feet = root.Position.Y - 3
	local row = math.floor((origin.Y + Config.FloorY - feet) / Config.Cell)
	if row >= 2 then wasDeep = true end
	if os.clock() >= nextNote then
		nextNote = os.clock() + 1
		print(string.format("MINING_DIG_PROGRESS t=%.1f got=%d row=%d", os.clock() - started, got, row))
	end
	if row > got + 2 then
		result = string.format("FAIL: fell to row %d with %d blocks given (%.1fs)", row, got, os.clock() - started)
	elseif wasDeep and feet > origin.Y + Config.FloorY - 1 then
		result = string.format("FAIL: sent back to the surface with %d blocks given (%.1fs)", got, os.clock() - started)
	elseif got > lastGot then
		lastGot, lastGain = got, os.clock()
	elseif os.clock() - lastGain > 8 then
		result = string.format("STOP: no new block for 8s after %d blocks at row %d (an ore the pick can't cut?)", got, row)
	end
	if result then
		-- decided above
	elseif got >= goal then
		result = string.format("PASS %d blocks in %.1fs at %s s lag", got, os.clock() - started, tostring(rep:GetAttribute("DigLag")))
	elseif os.clock() - started > limit then
		result = string.format("FAIL: only %d blocks in %ds (row %d)", got, limit, row)
	end
end
input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
report:FireServer(result)
