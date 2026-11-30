-- tests/run_dig.py: stand on the dig floor, look straight down and hold the button. Fails if the
-- miner ever drops more than two blocks below the blocks the server has given them, or is sent
-- back to the surface; passes after `goal` blocks. With DigChecks (run_dig.py --checks) the miner has an
-- ore compass, whose first-person marker must show while they dig (pointing at buried ore at least
-- once), and after the dig they drop from the top of the shaft: a short knock-down, a small bounce.
local rep = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local p = Players.LocalPlayer
local Config = require(rep:WaitForChild("Shared").GameConfig)
local net = rep:WaitForChild("EndlessMiningNet")
local report = rep:WaitForChild("MiningDigReport")
local checks = rep:GetAttribute("DigChecks") == true
local goal, limit = if checks then 40 else 24, 75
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

-- DigDepthShots (run_dig.py --depth-shots): no dig. Plays the first-visit depths scene and takes
-- screenshots through it (Studio keeps them in tmp-capture-storage).
if rep:GetAttribute("DigDepthShots") then
	local Depths = require(p.PlayerScripts.Client.DepthsCutscene)
	local Capture = game:GetService("CaptureService")
	local notes = {}
	game:GetService("LogService").MessageOut:Connect(function(message, kind)
		if kind ~= Enum.MessageType.MessageOutput and string.find(string.lower(message), "depths") then table.insert(notes, message) end
	end)
	-- As a new miner sees it: just inside the doorway, facing in.
	char:PivotTo(CFrame.lookAt(origin + Vector3.new(0, 3.5, -10), origin + Vector3.new(0, 3.5, -30)))
	-- Holes other miners left (taken away on this screen only), and the dirt that covers them.
	for _, folder in game:GetService("CollectionService"):GetTagged(Config.MineBlockTag) do
		for _, part in folder:GetChildren() do
			local at = part:IsA("BasePart") and (part.Position - origin)
			if at and at.Y < Config.FloorY and at.Y > Config.FloorY - Config.Cell and (math.floor(at.X / Config.Cell) + math.floor(at.Z / Config.Cell)) % 3 == 0 then
				part:Destroy()
			end
		end
	end
	task.wait(0.3)
	Capture:CaptureScreenshot(function() end)
	Depths.cover(true)
	local cover = workspace:FindFirstChild("Floor cover")
	table.insert(notes, "cover " .. (if cover then #cover:GetChildren() else 0))
	task.wait(1.7)
	Capture:CaptureScreenshot(function() end)
	task.wait(0.3)
	assert(Depths.play(function() Depths.cover(false) end), "the depths scene didn't start")
	local started = os.clock()
	for _, at in { 0.9, 1.75, 2.6, 4.4, 6.3, 8.3, 10.0, 11.2, 12.4, 13.7 } do
		while os.clock() - started < at do RunService.RenderStepped:Wait() end
		Capture:CaptureScreenshot(function() end)
		local set = workspace:FindFirstChild("Depths set")
		if at == 10.0 and set then
			table.insert(notes, string.format("set %d", #set:GetChildren()))
		end
	end
	task.wait(1.5)
	report:FireServer("PASS depth shots taken; " .. table.concat(notes, "; "))
	return
end

-- DigShots (run_dig.py --shots LEVEL): no dig. Plays the forge scene for that Power level and takes
-- screenshots through it, printed for run_dig.py to save as pictures.
if (tonumber(rep:GetAttribute("DigShots")) or 0) > 0 then
	local Forge = require(p.PlayerScripts.Client.ForgeCutscene)
	local Capture = game:GetService("CaptureService")
	local Assets = game:GetService("AssetService")
	local Encoding = game:GetService("EncodingService")
	assert(Forge.play(rep:GetAttribute("DigShots")), "the forge scene didn't start")
	local started, ids = os.clock(), {}
	for n, at in { 0.6, 1.85, 3.45, 4.32, 5.3, 7.0 } do
		while os.clock() - started < at do RunService.RenderStepped:Wait() end
		Capture:CaptureScreenshot(function(id) ids[n] = id end)
	end
	task.wait(2)
	Forge.skip()
	for n = 1, 6 do
		local id = ids[n]
		if not id then
			print("MINING_DIG_STEP shot " .. n .. " never came")
			continue
		end
		local ok, image = pcall(function() return Assets:CreateEditableImageAsync(Content.fromUri(id)) end)
		if not ok then
			print("MINING_DIG_STEP shot " .. n .. " couldn't be read: " .. tostring(image))
			continue
		end
		local size = image.Size
		local w, h = size.X // 2, size.Y // 2
		local full = image:ReadPixelsBuffer(Vector2.zero, size)
		local half = buffer.create(w * h * 4)
		for y = 0, h - 1 do
			for x = 0, w - 1 do
				buffer.writeu32(half, (y * w + x) * 4, buffer.readu32(full, ((y * 2) * size.X + x * 2) * 4))
			end
			if y % 40 == 0 then task.wait() end
		end
		local packed = buffer.tostring(Encoding:Base64Encode(Encoding:CompressBuffer(half, Enum.CompressionAlgorithm.Zstd, 9)))
		local chunk = 3000
		local parts = math.ceil(#packed / chunk)
		for i = 1, parts do
			print(string.format("MINING_DIG_SHOT %d %d %d %d/%d %s", n, w, h, i, parts, string.sub(packed, (i - 1) * chunk + 1, i * chunk)))
			if i % 20 == 0 then task.wait() end
		end
	end
	report:FireServer("PASS shots taken")
	return
end

-- DigSurface (run_dig.py --surface N): no dig. A shaft 3 blocks across is mined out 20 deep, and N times the
-- miner stands at the bottom and presses R. Each time the screen must go black and clear with them
-- outside at the entrance, and they must still be there two seconds later.
if rep:GetAttribute("DigSurface") and rep:GetAttribute("DigSurface") > 0 then
	local function finish(result)
		print("MINING_DIG_SURFACE " .. result)
		report:FireServer(result)
	end
	local trips = rep:GetAttribute("DigSurface")
	local cells = {}
	-- Three blocks across, so a miner still at full size when they land isn't pushed into the rock.
	for y = -1, -20, -1 do
		for x = -1, 1 do
			for z = -7, -5 do table.insert(cells, Vector3.new(x, y, z)) end
		end
	end
	step("hollowed " .. tostring(rep:WaitForChild("MiningDigHollow"):InvokeServer(cells)))
	local entrance = net:GetAttribute("Entrance")
	local floorY = origin.Y + Config.FloorY
	-- Over the shaft on the hall floor: from there they drop to the bottom as a miner would. (Put straight
	-- at the bottom, the server can catch them on the way there inside solid rock, and sends them up.)
	local above = Vector3.new(origin.X + 0.5 * Config.Cell, floorY + 3.5, origin.Z - 5.5 * Config.Cell)
	local shade = p.PlayerGui:WaitForChild("SurfaceReturn")
	local stuck = {}
	for trip = 1, trips do
		char = p.Character
		root = char:WaitForChild("HumanoidRootPart")
		char:PivotTo(CFrame.new(above))
		waitFor(function() return root.Position.Y < floorY - 19 * Config.Cell end, 8, "dropped down the shaft on trip " .. trip)
		-- Long enough for the server to see them down there (and fit them to the mine) through the lag.
		task.wait(1 + 2 * (rep:GetAttribute("DigLag") or 0))
		local button = p.PlayerGui:FindFirstChild("Surface", true)
		print(string.format("MINING_DIG_SURFACE trip %d pressing R at %s (%.1f studs under the floor), Surface button %s",
			trip, tostring(root.Position - origin), floorY - root.Position.Y,
			if button then tostring(button.Visible and button.Parent.Visible) .. " " .. button:GetFullName() else "missing"))
		local pressed = os.clock()
		input:SendKey(true, Enum.KeyCode.R)
		task.wait(0.05)
		input:SendKey(false, Enum.KeyCode.R)
		-- R reaches the server and its answer comes back: two trips through the lag.
		waitFor(function() return shade.Enabled end, 4 + 3 * (rep:GetAttribute("DigLag") or 0), "R didn't start trip " .. trip)
		local black = os.clock()
		waitFor(function() return not shade.Enabled end, 25, "the screen stayed black on trip " .. trip)
		local cleared = os.clock()
		local atFade = (root.Position - entrance).Magnitude
		task.wait(2)
		local after = (root.Position - entrance).Magnitude
		print(string.format("MINING_DIG_SURFACE trip %d: black after %.1fs for %.1fs; %.1f studs from the entrance as it cleared, %.1f two seconds on",
			trip, black - pressed, cleared - black, atFade, after))
		if atFade > 10 or after > 10 then table.insert(stuck, trip) end
	end
	if #stuck > 0 then
		return finish(string.format("FAIL: still in the mine after %d of %d trips (trips %s)", #stuck, trips, table.concat(stuck, ", ")))
	end
	return finish(string.format("PASS %d trips up with R, every one ending outside", trips))
end

-- DigGuards (run_dig.py --guards): no dig. The front three rows of the hall are mined out 30 blocks
-- deep; the miner walks in at the doorway and round the hole on the ledge to the rock beyond it,
-- and must never drop. There they aim over the boards at the rock under the ledge, which must be
-- picked out and mined. Then, as if their pick were the starter one, they step off into the hole and
-- must land on the pick floor at the top of Hard Stone (row 27), not the bottom of the hole (row 30).
if rep:GetAttribute("DigGuards") then
	local function finish(result)
		print("MINING_DIG_GUARDS " .. result)
		report:FireServer(result)
	end
	local human = char:FindFirstChildOfClass("Humanoid")
	local floorY = origin.Y + Config.FloorY
	local cells = {}
	for z = -4, -2 do
		for x = -5, 4 do
			for y = -1, -30, -1 do table.insert(cells, Vector3.new(x, y, z)) end
		end
	end
	local removed = rep:WaitForChild("MiningDigHollow"):InvokeServer(cells)
	step("hollowed " .. tostring(removed))
	local guards = workspace:WaitForChild("Mine guards", 10)
	if not guards or #guards:GetChildren() < 5 then return finish("FAIL: no ledge or pick floor") end
	-- In the doorway, facing in, with the hole just ahead.
	char:PivotTo(CFrame.lookAt(origin + Vector3.new(0, 3.5, -2), origin + Vector3.new(0, 3.5, -20)))
	task.wait(2)
	local lowest = root.Position.Y
	local function walk(x, z, what)
		local goal = origin + Vector3.new(x, 0, z)
		human:MoveTo(Vector3.new(goal.X, root.Position.Y, goal.Z))
		local deadline, began, frames = os.clock() + 12, os.clock(), 0
		while os.clock() < deadline do
			RunService.Heartbeat:Wait()
			frames += 1
			-- A scripted walk can be cancelled under a humanoid (a player's own keys never are): ask again.
			if frames % 30 == 0 then human:MoveTo(Vector3.new(goal.X, root.Position.Y, goal.Z)) end
			if frames % 40 == 0 and os.clock() - began > 3 then
				local ray = RaycastParams.new()
				ray.FilterDescendantsInstances = { char }
				local ahead = workspace:Raycast(root.Position, (goal - root.Position) * Vector3.new(1, 0, 1), ray)
				local touching = {}
				for _, part in char:GetChildren() do
					if part:IsA("BasePart") then
						for _, other in workspace:GetPartsInPart(part) do
							if not other:IsDescendantOf(char) then touching[other.Name] = true end
						end
					end
				end
				local names = {}
				for name in touching do table.insert(names, name) end
				print(string.format("MINING_DIG_WALK %s at %s state %s walkTo %s ahead %s scale %.2f anchored %s speed %s floor %s vel %s touching %s",
					what, tostring(root.Position - origin), human:GetState().Name, tostring(human.WalkToPoint - origin),
					if ahead then ahead.Instance:GetFullName() .. " " .. string.format("%.1f", ahead.Distance) else "clear",
					char:GetScale(), tostring(root.Anchored), tostring(human.WalkSpeed), human.FloorMaterial.Name,
					tostring(root.AssemblyLinearVelocity), table.concat(names, ",")))
			end
			lowest = math.min(lowest, root.Position.Y)
			if root.Position.Y < floorY - 2 then return string.format("FAIL: fell off the ledge %s (%.1f studs down)", what, floorY - root.Position.Y) end
			if Vector2.new(root.Position.X - goal.X, root.Position.Z - goal.Z).Magnitude < 1 then return nil end
		end
		return string.format("FAIL: didn't reach %s at %s (%.0f frames a second)", what, tostring(root.Position - origin),
			frames / (os.clock() - began))
	end
	local edge = Config.HallHalfWidth - 1.5
	local front = Config.HallFront - 1.5
	for _, leg in { { 0, front, "the front ledge" }, { -edge, front, "the corner" }, { -edge, -33, "the end of the hole" }, { -20, -33, "the rock beyond" } } do
		local failed = walk(leg[1], leg[2], leg[3])
		if failed then return finish(failed) end
		step("reached " .. leg[3])
	end
	-- The rock along a wall is half under the ledge, and is mined through it: aimed at over the
	-- boards, the block under them is the one picked out, and holding the button mines it.
	local Ores = require(rep.Shared.Ores)
	local head = char:WaitForChild("Head")
	local blocks = OverlapParams.new()
	blocks.FilterType = Enum.RaycastFilterType.Include
	blocks.FilterDescendantsInstances = { workspace.CitrineCove.MineBlocks }
	local under, block
	for z = -6, -10, -1 do
		local at = origin + Vector3.new(-4.5 * Config.Cell, Config.FloorY - Config.Cell / 2, (z + 0.5) * Config.Cell)
		local found = workspace:GetPartBoundsInRadius(at, 0.5, blocks)[1]
		local ore = found and Ores.byName[found.Name]
		if ore and ore.hardness <= 1 then under, block = at, found break end
	end
	if not block then return finish("FAIL: no soft block along the wall under the ledge") end
	-- A point on the boards a stud out from the wall, over that block.
	local lift = require(p.PlayerScripts.Client.MineGuards).ledgeLift
	local spot = Vector3.new(origin.X - Config.HallHalfWidth + 1, floorY + lift, under.Z)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep("Ledge camera", Enum.RenderPriority.Camera.Value + 1, function()
		camera.CFrame = CFrame.lookAt(head.Position, spot)
	end)
	local function letGo(failure)
		RunService:UnbindFromRenderStep("Ledge camera")
		camera.CameraType = Enum.CameraType.Custom
		return if failure then finish(failure) else nil
	end
	task.wait(0.3)
	-- A plain ray from the eye stops on the boards: the aim has to pass them.
	local plain = RaycastParams.new()
	plain.FilterDescendantsInstances = { char }
	local first = workspace:Raycast(head.Position, (spot - head.Position) * 1.2, plain)
	if not (first and string.find(first.Instance.Name, "^Ledge")) then
		return letGo("FAIL: the aim doesn't cross the ledge's boards: " .. tostring(first and first.Instance:GetFullName()))
	end
	local xy = camera.ViewportSize * 0.5
	input:SendMousePosition(xy)
	local function picked()
		local marker = workspace.MiningSelection:FindFirstChild("Selected block")
		return marker ~= nil and (marker.Position - under).Magnitude < 0.05
	end
	local deadline = os.clock() + 4
	while not picked() and os.clock() < deadline do task.wait(0.1) end
	if not picked() then
		local marker = workspace.MiningSelection:FindFirstChild("Selected block")
		return letGo("FAIL: through the ledge, the block under it isn't picked out; marker at "
			.. tostring(marker and marker.Position - origin))
	end
	local used = p:GetAttribute("Used") or 0
	input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)
	deadline = os.clock() + 12
	while (p:GetAttribute("Used") or 0) <= used and os.clock() < deadline do task.wait(0.1) end
	input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
	if (p:GetAttribute("Used") or 0) <= used then
		return letGo("FAIL: holding the button over the ledge didn't mine the " .. block.Name .. " under it")
	end
	letGo()
	step("mined the " .. block.Name .. " under the ledge through its boards")
	-- The starter pick: the floor moves up to the top of Hard Stone.
	p:SetAttribute("Power", 1)
	task.wait(0.2)
	char:PivotTo(CFrame.new(origin + Vector3.new(0, 3.5, -18)))
	task.wait(4)
	local feet = root.Position.Y - human.HipHeight - root.Size.Y / 2
	local onFloor = floorY - 27 * Config.Cell
	print(string.format("MINING_DIG_GUARDS landed %.1f studs down; pick floor %.1f, hole bottom %.1f",
		floorY - feet, floorY - onFloor, 30 * Config.Cell))
	if math.abs(feet - onFloor) > 1.5 then
		return finish(string.format("FAIL: landed %.1f studs down, not on the pick floor %.1f down", floorY - feet, floorY - onFloor))
	end
	-- A see-through barrier with its requirement written on it, under the miner.
	local barrier, sign = guards:FindFirstChild("Pick floor"), guards:FindFirstChild("Pick floor sign")
	local label
	for _, item in (if sign then sign:GetDescendants() else {}) do
		if item:IsA("TextLabel") and item.Text == "POWER 2" then label = item break end
	end
	if not (barrier and barrier.Material == Enum.Material.ForceField and barrier.Transparency < 1) then
		return finish("FAIL: the pick floor isn't a visible force field")
	elseif not (label and label.TextFits) then
		return finish("FAIL: the pick floor doesn't say what it needs: " .. tostring(label and label.Text))
	elseif math.abs(sign.Position.Y - onFloor) > 0.5 or Vector2.new(sign.Position.X - root.Position.X, sign.Position.Z - root.Position.Z).Magnitude > 13 then
		return finish("FAIL: the requirement isn't under the miner: " .. tostring(sign.Position - root.Position))
	end
	print("MINING_DIG_GUARDS barrier says " .. label.Text)
	return finish(string.format("PASS ledge round the hole (lowest %.1f over the floor), rock under it mined through it, pick floor caught a starter pick at row 27", lowest - floorY))
end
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

local compass = { seen = 0, shown = nil, buried = false }
local blockParams = OverlapParams.new()
blockParams.FilterType = Enum.RaycastFilterType.Include
blockParams.FilterDescendantsInstances = { workspace:WaitForChild("CitrineCove"):WaitForChild("MineBlocks") }
local function checkCompass()
	local at = p:GetAttribute("OreCompassAt")
	if typeof(at) ~= "Vector3" then return end
	compass.seen += 1
	local screen = p.PlayerGui:FindFirstChild("Ore compass (first person)")
	local text = screen and screen.Enabled and screen:FindFirstChildWhichIsA("TextLabel", true)
	if text and text.Text ~= "" then
		compass.shown = text.Text
		-- Over the pick cursor, never on it (the "Mine …" line goes under the cursor).
		local cursor = p.PlayerGui:FindFirstChild("MiningAim") and p.PlayerGui.MiningAim:FindFirstChild("Mining cursor")
		local line = text.Parent
		if cursor and cursor.Visible and line.AbsolutePosition.Y + line.AbsoluteSize.Y > cursor.AbsolutePosition.Y + 1 then
			compass.overlap = string.format("line bottom %.0f, cursor top %.0f", line.AbsolutePosition.Y + line.AbsoluteSize.Y, cursor.AbsolutePosition.Y)
		end
	end
	if not compass.buried and #workspace:GetPartBoundsInRadius(at, 1, blockParams) == 0 then
		compass.buried = true
		print("MINING_DIG_COMPASS buried " .. tostring(p:GetAttribute("OreCompassOre")) .. " at " .. tostring(at))
	end
end
local started, startUsed = os.clock(), p:GetAttribute("Used") or 0
local wasDeep, result = false, nil
local nextNote, lastGot, lastGain = 0, 0, os.clock()
while not result do
	RunService.Heartbeat:Wait()
	local got = (p:GetAttribute("Used") or 0) - startUsed
	if checks then checkCompass() end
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
if checks and string.sub(result, 1, 4) == "PASS" then
	print(string.format("MINING_DIG_COMPASS seen %d, last shown %q", compass.seen, tostring(compass.shown)))
	if compass.overlap then
		result = "FAIL: the first-person compass overlaps the pick cursor: " .. compass.overlap
	elseif compass.seen == 0 or not compass.shown or not compass.buried then
		result = "FAIL: ore compass (pointed " .. compass.seen .. " times, shown " .. tostring(compass.shown)
			.. ", buried " .. tostring(compass.buried) .. ")"
	else
		-- Back to the top of the shaft, and down it.
		local human = char:FindFirstChildOfClass("Humanoid")
		local state = Enum.HumanoidStateType
		local shaft = root.Position
		task.wait(1)
		char:PivotTo(CFrame.new(Vector3.new(shaft.X, origin.Y + 3.5, shaft.Z)))
		local top = root.Position.Y
		local deadline = os.clock() + 12
		while human:GetState() ~= state.Physics and os.clock() < deadline do RunService.Heartbeat:Wait() end
		if human:GetState() ~= state.Physics then
			result = string.format("FAIL: not knocked down by a %.0f stud fall (state %s)", top - root.Position.Y, human:GetState().Name)
		else
			local knocked, landY, peak = os.clock(), root.Position.Y, root.Position.Y
			while human:GetState() == state.Physics and os.clock() - knocked < 8 do
				peak = math.max(peak, root.Position.Y)
				RunService.Heartbeat:Wait()
			end
			local down, bounce = os.clock() - knocked, peak - landY
			print(string.format("MINING_DIG_FALL %.0f studs, down %.2fs, bounce %.1f studs", top - landY, down, bounce))
			if down < 1.3 or down > 2.5 or bounce > 8 then
				result = string.format("FAIL: fall knock-down %.2fs with a %.1f stud bounce", down, bounce)
			else
				result ..= string.format("; compass shown %q; fall down %.2fs, bounce %.1f", compass.shown, down, bounce)
			end
		end
	end
end
report:FireServer(result)
