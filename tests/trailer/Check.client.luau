-- The client half of the trailer place's check (tests/trailer/Driver.server.luau asks, this plays
-- the shots and says what the camera saw).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Rep = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local report = Rep:WaitForChild("TrailerTestReport")
local Director = require(player:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("TrailerStage"))
local island = workspace:WaitForChild("CitrineCove")
local rock = RaycastParams.new()
rock.FilterType, rock.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { island }

-- What each shot has to keep in view, and whether it must be seen clear of rock and buildings (a
-- miner) or only be in frame (a landmark, which a lamp post or a banner may cross).
local function subject(id, S)
	if id == "island" or id == "overhead" or id == "arrive" then return S.entrance, false end
	if id == "court" then return (S.court()), false end
	if id == "keeper" then
		local head = S.keeper("Sell")
		return head and head.Position, true
	end
	return S.hero() + Vector3.new(0, 1.5, 0), true
end
local inside = OverlapParams.new()
inside.FilterType, inside.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { island }

local function playShot(id)
	local shot = Director.byId[id]
	local seconds = shot.seconds
	shot.seconds = 1.2
	local ok, why = Director.play(id)
	if not ok then
		shot.seconds = seconds
		return { declined = why or "no reason given" }
	end
	local camera = workspace.CurrentCamera
	local S = Director.S
	local frames, inView, buried, problem = 0, 0, 0, nil
	local blockers = {}
	local hudHidden = true
	while Director.playing do
		RunService.RenderStepped:Wait()
		if not Director.playing then break end
		frames += 1
		local view = camera.CFrame
		local at = view.Position
		if camera.CameraType ~= Enum.CameraType.Scriptable then problem = "the game's camera took the shot back" end
		if at ~= at or at.Magnitude > 1e5 then problem = "the camera left the world" end
		for _, layer in player.PlayerGui:GetChildren() do
			if layer:IsA("ScreenGui") and layer.Name ~= "TrailerDirector" and layer.Enabled then hudHidden = false end
		end
		local function seen(target, clear)
			local point, onScreen = camera:WorldToViewportPoint(target)
			local away = target - at
			-- In view: on screen and, for a miner, no rock or building between the lens and them (a
			-- little short of the miner, who may be standing against a wall).
			local hit = if clear and away.Magnitude > 3 then workspace:Raycast(at, away.Unit * (away.Magnitude - 2.5), rock) else nil
			if not (onScreen and point.Z > 0) then return false, "off screen" end
			if hit then return false, hit.Instance.Name end
			return true
		end
		if id == "wide" then
			-- A group shot. Miners down a pit are often behind its rim from any one place, so this
			-- asks that a third of the group be in clear view (measured to the chest: a head or a
			-- swinging pick often shows when the chest doesn't). It is a floor, to catch a lens that
			-- is looking the wrong way, not a judgement of the shot.
			local members, visible = S.members(), 0
			for _, member in members do
				local ok, why = seen(member + Vector3.new(0, 1.5, 0), true)
				if ok then visible += 1 else blockers[why] = (blockers[why] or 0) + 1 end
			end
			if visible >= math.ceil(#members / 3) then inView += 1 end
		else
			local target, clear = subject(id, S)
			if target then
				local ok, why = seen(target, clear)
				if ok then inView += 1 else blockers[why] = (blockers[why] or 0) + 1 end
			end
		end
		-- A lens inside a wall or a roof shows the back of it.
		local around = workspace:GetPartBoundsInRadius(at, 0.4, inside)
		for _, part in around do
			if part.Transparency < 1 and (part.CFrame:PointToObjectSpace(at)):Abs():Max(part.Size / 2) == part.Size / 2 then
				buried += 1
				blockers["inside " .. part.Name] = (blockers["inside " .. part.Name] or 0) + 1
				break
			end
		end
	end
	shot.seconds = seconds
	task.wait(0.1)
	if not problem and frames < 10 then problem = "only " .. frames .. " frames were drawn" end
	if not problem and not hudHidden then problem = "the HUD was showing during the shot" end
	if not problem and workspace.CurrentCamera.CameraType == Enum.CameraType.Scriptable then problem = "the camera was not handed back" end
	local share = if frames > 0 then math.floor(100 * inView / frames + 0.5) else 0
	local why = {}
	for name, count in blockers do table.insert(why, name .. " x" .. count) end
	table.sort(why)
	if not problem and share < 80 then problem = "its subject was in view for only " .. share .. "% of the shot (" .. table.concat(why, ", ") .. ")" end
	if not problem and buried > frames * 0.05 then problem = "the lens was inside something (" .. table.concat(why, ", ") .. ")" end
	return { problem = problem, inView = share, frames = frames }
end

-- What is showing over heads, and whether the first-trip guide is off. A plate shows when it is
-- on and the writing in it is visible.
local function showing(figure)
	local plate = figure and figure:FindFirstChild("Miner title", true)
	local writing = plate and plate:FindFirstChildWhichIsA("GuiObject")
	return writing ~= nil, writing ~= nil and plate.Enabled and writing.Visible
end
local function tags()
	local own, ownShown = showing(player.Character)
	local friends, shown = 0, 0
	for _, figure in workspace.TrailerCast:GetChildren() do
		local has, on = showing(figure)
		if has then
			friends += 1
			if on then shown += 1 end
		end
	end
	return { own = own, ownShown = ownShown, friends = friends, friendsShown = shown, guide = player:GetAttribute("ExpeditionStep") }
end

report.OnClientEvent:Connect(function(label, ids)
	if label == "ownSwing" then
		-- Stand in for a swing made by hand: the server's mark appears on the character with the
		-- autopilot idle (here it is put there directly). The autopilot's own swing must stay out.
		local character = player.Character
		character:SetAttribute("MiningSwing", 0.6)
		task.wait(0.4)
		local played = Director.ownSwinging and Director.ownSwinging()
		character:SetAttribute("MiningSwing", nil)
		report:FireServer(label, if played then "played" else "quiet")
		return
	end
	if label == "reset" then
		-- As the panel's button does on its second press.
		Rep:WaitForChild("TrailerStage"):FireServer("reset")
		return
	end
	if label == "tags" then
		-- `ids` sets the switches first, as the panel's buttons do.
		if ids then
			Director.myName, Director.friendNames = ids.mine, ids.friends
			Director.nameTags()
		end
		task.wait(0.5)
		report:FireServer(label, tags())
		return
	end
	local started = os.clock()
	while not Director.ready and os.clock() - started < 40 do task.wait(0.2) end
	local results = {}
	if not Director.ready then
		for _, id in ids do results[id] = { problem = "the director never started" } end
	else
		Director.lead, Director.hold = 0.15, 0.15
		for _, id in ids do
			local ok, result = pcall(playShot, id)
			results[id] = if ok then result else { problem = tostring(result) }
			if Director.playing then Director.stop() end
		end
	end
	report:FireServer(label, results)
end)
