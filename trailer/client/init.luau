-- The trailer place only (trailer/trailer.project.json adds this module; the game's place never has
-- it). The director: a small panel that starts a scene (Server.TrailerStage) and plays a camera shot
-- (Shots) over it with the screen cleared for recording. It also gives the bot miners their pick
-- swing, the same one the game plays for any other miner, and does the player's mining for them
-- when the autopilot is on.
--
--   ]           show or hide the panel
--   Backspace   stop the shot that is playing
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local StarterGui = game:GetService("StarterGui")
local UIS = game:GetService("UserInputService")
local Rep = game:GetService("ReplicatedStorage")
local Config = require(Rep.Shared.GameConfig)
local Swing = require(script.Parent.PickSwing)
local Shots = require(script.Shots)

local Director = { shots = Shots.list, byId = Shots.byId, playing = nil, loop = false }
-- What a session starts with (the panel's switches change them while it runs):
--   myName        the title plate over your own head
--   friendNames   the title plates over the friends (and any other player)
--   skipGuide     turn off the first-trip guide (its gold line, arrows and markers), with the
--                 game's own "Skip guide" from Settings, so it isn't drawn across a shot
Director.myName, Director.friendNames, Director.skipGuide = false, true, true
-- A shot holds on its first frame for `lead` seconds and on its last for `hold`, so a recording has
-- handles to cut on.
Director.lead, Director.hold = 1, 1

local function run(ctx)
	local player = Players.LocalPlayer
	local net, origin, hud = ctx.net, ctx.origin, ctx.hud
	local remote = Rep:WaitForChild("TrailerStage", 30)
	local folder = workspace:WaitForChild("TrailerCast", 30)
	local island = workspace:WaitForChild("CitrineCove", 30)
	if not remote or not folder or not island then return end

	-- The pick swing. The game plays it for other players from the MiningSwing attribute the server
	-- puts on their character (PickSwing.observe). A bot's figure carries the same attribute.
	local function bind(figure, when)
		local swing
		if when then Director.ownSwinging = function() return swing ~= nil and swing.playing == true end end
		local function changed()
			local duration = figure:GetAttribute("MiningSwing")
			if duration and (not when or when()) then
				swing = swing or Swing.new(figure)
				if swing then swing:play(duration) end
			elseif swing then
				swing:stop()
			end
		end
		figure:GetAttributeChangedSignal("MiningSwing"):Connect(changed)
		changed()
	end
	folder.ChildAdded:Connect(bind)
	for _, figure in folder:GetChildren() do bind(figure) end
	-- The player's own swing is driven by their mouse. When the autopilot cuts there is no mouse, so
	-- for that cut it is played from the attribute like everyone else's. Only for that cut: played
	-- on top of a swing the player makes by hand it would lean them over twice as far, and the game
	-- takes a head that far from the camera to mean "not in first person" and puts away the
	-- first-person pick (Client.FirstPersonPick).
	local function autopilot()
		return player:GetAttribute("TrailerAutopilot") == true
	end
	local cut, swinging = 0, false
	local function ownCharacter(character)
		bind(character, function() return swinging end)
	end
	player.CharacterAdded:Connect(ownCharacter)
	if player.Character then ownCharacter(player.Character) end

	-- Autopilot: the server's plan says which block, and this client mines it the way it mines any
	-- block, over the game's own Swing and Mine events.
	local turning = 0
	remote.OnClientEvent:Connect(function(command, a, b)
		local character = player.Character
		local human = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if command == "stop" then
			cut += 1
			if swinging then net.Swing:FireServer(false) end
			swinging = false
			return
		end
		if command == "reset" then
			-- The server has opened the game's "Reset progress" for this request. Ask for it as
			-- the Settings button does: with the count of resets so far, so it can't run twice.
			net.Action:FireServer("ResetProgress", player:GetAttribute("ProgressResets") or 0)
			return
		end
		if command == "arrive" then
			-- The server has moved the player a long way and is holding them there. Say when this
			-- device has the place loaded and there is ground under their feet.
			task.spawn(function()
				pcall(player.RequestStreamAroundAsync, player, a, 5)
				local ground = RaycastParams.new()
				ground.FilterType, ground.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { island }
				local started = os.clock()
				while os.clock() - started < 6 and not workspace:Raycast(a + Vector3.yAxis * 2, Vector3.yAxis * -6, ground) do
					task.wait(0.1)
				end
				task.wait(0.15)
				remote:FireServer("arrived")
			end)
			return
		end
		if not human or not root then return end
		if command == "walk" then
			human:MoveTo(a)
		elseif command == "hop" then
			human.Jump = true
		elseif command == "face" then
			-- Round to face it over a moment, not in one frame.
			turning += 1
			local turn = turning
			task.spawn(function()
				local started = os.clock()
				while turning == turn and root.Parent and os.clock() - started < 0.3 do
					local dt = RunService.Heartbeat:Wait()
					local to = Vector3.new(a.X, root.Position.Y, a.Z)
					if (to - root.Position).Magnitude < 0.6 then break end
					root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, to), 1 - math.exp(-dt * 16))
				end
			end)
		elseif command == "cut" then
			cut += 1
			local id = cut
			swinging = true
			task.spawn(function()
				net.Swing:FireServer(true, a, b)
				-- The server answers a swing it accepts with the cut's length, on the character.
				local asked, duration = os.clock(), nil
				repeat
					task.wait()
					if character:GetAttribute("MiningTarget") == a then duration = character:GetAttribute("MiningSwing") end
				until duration or cut ~= id or os.clock() - asked > 1.5
				if cut ~= id then return end
				if not duration then
					swinging = false
					remote:FireServer("cutFailed")
					return
				end
				local due = os.clock() + duration - 0.1
				while os.clock() < due do
					task.wait()
					if cut ~= id then return end
				end
				net.Mine:FireServer(a, b, 1, 1)
				swinging = false
			end)
		end
	end)

	-- Everything below is for the people making the trailer.
	local waited = 0
	while player:GetAttribute("TrailerCrew") == nil and waited < 30 do waited += task.wait(0.2) end
	if not player:GetAttribute("TrailerCrew") then return end

	-- What a shot can ask about the world (Shots describes each).
	local rock = RaycastParams.new()
	rock.FilterType, rock.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { island }
	local S = { origin = origin, landing = net:GetAttribute("Landing"), entrance = net:GetAttribute("Entrance"), dt = 0 }
	local function heroRoot()
		local character = player.Character
		return character and character:FindFirstChild("HumanoidRootPart")
	end
	function S.hero()
		local root = heroRoot()
		return if root then root.Position else S.landing
	end
	function S.heroFacing()
		local root = heroRoot()
		local look = if root then root.CFrame.LookVector else -Vector3.zAxis
		look = Vector3.new(look.X, 0, look.Z)
		return if look.Magnitude > 0.01 then look.Unit else -Vector3.zAxis
	end
	function S.members()
		local all = { S.hero() }
		for _, figure in folder:GetChildren() do
			local root = figure:FindFirstChild("HumanoidRootPart")
			if root then table.insert(all, root.Position) end
		end
		return all
	end
	function S.group()
		local all = S.members()
		local sum = Vector3.zero
		for _, at in all do sum += at end
		return sum / #all
	end
	function S.stage()
		if not folder:GetAttribute("Scene") then return nil end
		return folder:GetAttribute("StageCenter"), folder:GetAttribute("StageSize")
	end
	function S.reach(from, direction, far)
		local hit = workspace:Raycast(from, direction * far, rock)
		return if hit then hit.Distance else far
	end
	function S.court()
		local plaza = island:FindFirstChild("Harbor Plaza")
		local court = plaza and plaza:FindFirstChild("Miners Court")
		if not court then return nil end
		local at, size = court:GetBoundingBox()
		return at.Position, size
	end
	function S.keeper(stall)
		local market = island:FindFirstChild("Shore market")
		local model = market and market:FindFirstChild(stall)
		local keeper = model and model:FindFirstChild("Stall keeper", true)
		local head = keeper and keeper:FindFirstChild("Head")
		return head and head.CFrame
	end
	Director.S = S

	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.IgnoreGuiInset = "TrailerDirector", false, 900, true
	gui.Parent = player.PlayerGui
	-- While a shot plays, a clear sheet over the whole screen: the game takes a pointer over a button
	-- as "not aiming at the mine", so no block lights up under a stray mouse.
	local sheet = Instance.new("TextButton")
	sheet.Name, sheet.Text, sheet.AutoButtonColor = "Recording sheet", "", false
	sheet.Size, sheet.BackgroundTransparency, sheet.Visible = UDim2.fromScale(1, 1), 1, false
	sheet.Parent = gui
	local panel = Instance.new("ScrollingFrame")
	panel.Name, panel.Position, panel.Size = "Panel", UDim2.new(0, 10, 0, 70), UDim2.new(0, 246, 1, -90)
	panel.BackgroundColor3, panel.BackgroundTransparency, panel.BorderSizePixel = Color3.fromRGB(22, 20, 36), 0.12, 0
	panel.ScrollBarThickness, panel.CanvasSize, panel.AutomaticCanvasSize = 5, UDim2.new(), Enum.AutomaticSize.Y
	panel.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius, corner.Parent = UDim.new(0, 8), panel
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 12)
	pad.Parent = panel
	local rows = Instance.new("UIListLayout")
	rows.Padding, rows.SortOrder, rows.Parent = UDim.new(0, 4), Enum.SortOrder.LayoutOrder, panel
	local order = 0
	local function label(text, size, tint)
		order += 1
		local line = Instance.new("TextLabel")
		line.Text, line.Font, line.TextSize, line.TextColor3 = text, Enum.Font.GothamBold, size or 13, tint or Color3.fromRGB(255, 214, 120)
		line.Size, line.AutomaticSize, line.BackgroundTransparency = UDim2.new(1, 0, 0, 0), Enum.AutomaticSize.Y, 1
		line.TextXAlignment, line.TextWrapped, line.LayoutOrder = Enum.TextXAlignment.Left, true, order
		line.Parent = panel
		return line
	end
	local function button(text, pressed)
		order += 1
		local b = Instance.new("TextButton")
		b.Text, b.Font, b.TextSize, b.TextColor3 = text, Enum.Font.Gotham, 13, Color3.fromRGB(240, 240, 250)
		b.Size, b.BackgroundColor3, b.BorderSizePixel = UDim2.new(1, 0, 0, 26), Color3.fromRGB(52, 48, 82), 0
		b.TextXAlignment, b.TextTruncate, b.LayoutOrder = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd, order
		local inset = Instance.new("UIPadding")
		inset.PaddingLeft, inset.Parent = UDim.new(0, 8), b
		local round = Instance.new("UICorner")
		round.CornerRadius, round.Parent = UDim.new(0, 5), b
		b.Activated:Connect(function() pressed(b) end)
		b.Parent = panel
		return b
	end
	label("TRAILER DIRECTOR", 15)
	local status = label("Loading the cast…", 12, Color3.fromRGB(190, 200, 230))
	local function say(text)
		status.Text = text
	end
	Director.say = say
	local function castLine()
		local ready = folder:GetAttribute("CastReady")
		say(if ready then ready .. " friends ready. Pick a scene, then a shot." else "Loading the cast…")
	end
	folder:GetAttributeChangedSignal("CastReady"):Connect(castLine)
	castLine()
	-- Why the autopilot is waiting, when it is (a full pack, rock its pick can't cut).
	player:GetAttributeChangedSignal("TrailerNote"):Connect(function()
		local note = player:GetAttribute("TrailerNote")
		if note then say("Autopilot is waiting: " .. note) else castLine() end
	end)

	-- Clears the screen for a recording, and puts it back.
	local hidden, core, camera, saved
	local coreKinds = { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Chat, Enum.CoreGuiType.Backpack, Enum.CoreGuiType.EmotesMenu, Enum.CoreGuiType.Health }
	-- Title plates. A standing rule, in a shot or out of one, so a take played by hand is as clean
	-- as a scripted one. The game switches a plate itself (your own goes off in first person, other
	-- players' go off underground), so the rule is kept on the writing inside the plate, which
	-- nothing else touches. A plate is made again whenever its miner respawns, so the rule is
	-- applied over and over.
	local function nameTags()
		local own = player.Character
		local figures = folder:GetChildren()
		for _, other in Players:GetPlayers() do
			if other.Character then table.insert(figures, other.Character) end
		end
		for _, figure in figures do
			local plate = figure:FindFirstChild("Miner title", true)
			local writing = plate and plate:FindFirstChildWhichIsA("GuiObject")
			local show = if figure == own then Director.myName else Director.friendNames
			if writing and writing.Visible ~= show then writing.Visible = show end
		end
	end
	Director.nameTags = nameTags
	task.spawn(function()
		while gui.Parent do
			nameTags()
			task.wait(0.3)
		end
	end)
	-- Markers the game hangs in the world for the player alone (the ore compass, the Starfall
	-- compass, friends' markers) live in PlayerGui. They are set aside for a shot.
	local parked
	local function clean(on)
		if on then
			hidden, core = {}, {}
			for _, layer in player.PlayerGui:GetChildren() do
				if layer:IsA("ScreenGui") and layer ~= gui and layer.Enabled then
					layer.Enabled = false
					table.insert(hidden, layer)
				end
			end
			for _, kind in coreKinds do
				core[kind] = StarterGui:GetCoreGuiEnabled(kind)
				StarterGui:SetCoreGuiEnabled(kind, false)
			end
			pcall(StarterGui.SetCore, StarterGui, "TopbarEnabled", false)
			UIS.MouseIconEnabled = false
			parked = {}
			for _, marker in player.PlayerGui:GetChildren() do
				if marker:IsA("BillboardGui") then
					table.insert(parked, marker)
					marker.Parent = nil
				end
			end
		else
			for _, layer in hidden or {} do
				if layer.Parent then layer.Enabled = true end
			end
			for kind, was in core or {} do StarterGui:SetCoreGuiEnabled(kind, was) end
			pcall(StarterGui.SetCore, StarterGui, "TopbarEnabled", true)
			UIS.MouseIconEnabled = true
			for _, marker in parked or {} do marker.Parent = player.PlayerGui end
			hidden, core, parked = nil, nil, nil
		end
		sheet.Visible, panel.Visible = on, not on
	end

	-- Underground the game's light is built around a camera near the miner: fog closes in a few
	-- blocks past the lamp, measured from the eye, and a miner the camera is "inside" goes clear.
	-- Both are worked out again here for where the shot's camera really is, with the game's own
	-- numbers (Client.TunnelVisibility), after the game has set them for the frame.
	local function underground(view)
		local character = player.Character
		local head = character and character:FindFirstChild("Head")
		if not head then return end
		for _, part in character:GetDescendants() do
			if (part:IsA("BasePart") or part:IsA("Decal")) and part.LocalTransparencyModifier ~= 0 then part.LocalTransparencyModifier = 0 end
		end
		local depth = origin.Y + Config.FloorY - head.Position.Y
		if depth <= 0 or not Config.inMine(head.Position - origin) then return end
		local mount = character:FindFirstChild("Lamp mount", true)
		local lamp = mount and mount:FindFirstChildOfClass("PointLight")
		local range = if lamp then lamp.Range else 25
		local reach = character:GetAttribute("PickReach") or Config.Reach
		local eye = (view.Position - head.Position).Magnitude
		local cover = math.clamp(depth / (Config.Cell * 2.5), 0.01, 1)
		Lighting.FogEnd = eye + math.max(range + Config.Cell * 4, reach + Config.Cell * 2) / cover
		Lighting.FogStart = eye + range * 0.8 / cover
	end

	local function finish()
		local now = Director.playing
		if not now then return end
		Director.playing = nil
		RunService:UnbindFromRenderStep("Trailer shot")
		if camera then
			camera.CameraType, camera.FieldOfView = saved.type, saved.fov
			local human = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			camera.CameraSubject = human or saved.subject
		end
		clean(false)
	end
	Director.stop = finish

	-- Plays a shot (by id). Returns false and the reason if it can't be taken from here.
	function Director.play(id)
		local shot = Shots.byId[id]
		if not shot then return false, "No such shot" end
		if hud.inOpening then return false, "The film is playing" end
		finish()
		S.dt = 0
		local P = {}
		if shot.prepare then
			local why
			P, why = shot.prepare(S)
			if not P then return false, why end
		end
		camera = workspace.CurrentCamera
		saved = { type = camera.CameraType, subject = camera.CameraSubject, fov = camera.FieldOfView }
		camera.CameraType = Enum.CameraType.Scriptable
		clean(true)
		local now = { shot = shot, P = P, clock = -Director.lead, frames = 0 }
		Director.playing = now
		-- After the game's own camera work for the frame (Client.MineView runs at Camera + 2).
		RunService:BindToRenderStep("Trailer shot", Enum.RenderPriority.Camera.Value + 20, function(dt)
			now.clock += dt
			now.frames += 1
			S.dt = dt
			local ok, view, lens = pcall(shot.frame, math.clamp(now.clock / shot.seconds, 0, 1), S, P)
			if ok and view then
				camera.CFrame, camera.FieldOfView = view, lens or 60
				camera.Focus = CFrame.new(S.hero())
				underground(view)
			elseif not ok then
				warn("Trailer shot " .. shot.id .. ": " .. tostring(view))
			end
			if now.clock >= shot.seconds + Director.hold then
				if Director.loop then now.clock = -Director.lead else finish() end
			end
		end)
		return true
	end

	label("SCENES")
	local function scene(name, option)
		return function()
			if not folder:GetAttribute("CastReady") then say("The cast is still loading") end
			remote:FireServer("scene", name, option)
		end
	end
	button("Friends in the gallery", scene("gallery"))
	button("Me, down a 25-block shaft", scene("shaft", 25))
	label("Friends at depth", 12, Color3.fromRGB(190, 200, 230))
	for index, layer in Config.Layers do
		-- The rebirth layers are sealed to a miner without the rebirths, autopilot or not.
		if index > 1 and not layer.rebirths then button("    " .. layer.name, scene("deep", layer.depthBlocks + 6)) end
	end
	button("Send the friends home", function() remote:FireServer("clear") end)

	label("SHOTS")
	for _, shot in Shots.list do
		button(shot.name .. "  ·  " .. shot.seconds .. "s", function()
			local ok, why = Director.play(shot.id)
			if not ok then say(why or "That shot can't be taken from here") end
		end)
	end

	label("OPTIONS")
	local function toggle(text, get, set)
		local b
		b = button("", function()
			set(not get())
			b.Text = text .. ": " .. (if get() then "on" else "off")
		end)
		b.Text = text .. ": " .. (if get() then "on" else "off")
	end
	toggle("Autopilot (mine for me)", autopilot, function(on)
		player:SetAttribute("TrailerAutopilot", on)
		remote:FireServer("autopilot", on)
	end)
	toggle("My name tag", function() return Director.myName end, function(on)
		Director.myName = on
		nameTags()
	end)
	toggle("Friends' name tags", function() return Director.friendNames end, function(on)
		Director.friendNames = on
		nameTags()
	end)
	toggle("Loop the shot", function() return Director.loop end, function(on) Director.loop = on end)
	toggle("Fill the leaderboards", function() return folder:GetAttribute("Boards") == true end, function(on)
		folder:SetAttribute("Boards", on)
		remote:FireServer("boards", on)
	end)
	button("Top gear, and empty my pack", function() remote:FireServer("gear") end)
	if RunService:IsStudio() then
		button("Renew the mine (fresh rock)", function() remote:FireServer("renew") end)
	end
	-- Back to a brand-new miner, for the starter-gear beats. Two presses, because it erases
	-- everything this miner has in this place.
	local armed = 0
	local reset
	reset = button("Reset my progress…", function()
		if os.clock() < armed then
			armed = 0
			reset.Text = "Reset my progress…"
			say("Resetting your miner…")
			remote:FireServer("reset")
		else
			armed = os.clock() + 4
			reset.Text = "Press again to erase everything"
			task.delay(4, function()
				if armed ~= 0 and os.clock() >= armed then reset.Text = "Reset my progress…" end
			end)
		end
	end)
	reset.BackgroundColor3 = Color3.fromRGB(110, 44, 52)
	label("]  hides this panel.  Backspace stops a shot.  A shot waits a second before it moves.", 11, Color3.fromRGB(160, 168, 200))

	-- The first-trip guide draws a gold line, arrows and a marker toward its next step, and every
	-- new miner starts on it (a session's first, and again after a reset). Turned off the way a
	-- player turns it off (Settings → First expedition → Skip guide).
	if Director.skipGuide then
		local function skipGuide()
			local step = player:GetAttribute("ExpeditionStep")
			if player:GetAttribute("ProfileReady") and step ~= nil and step ~= "Done" and step ~= "Skipped" then
				net.Action:FireServer("SkipExpedition")
			end
		end
		player:GetAttributeChangedSignal("ExpeditionStep"):Connect(skipGuide)
		player:GetAttributeChangedSignal("ProfileReady"):Connect(skipGuide)
		skipGuide()
	end

	UIS.InputBegan:Connect(function(input, processed)
		if UIS:GetFocusedTextBox() then return end
		if input.KeyCode == Enum.KeyCode.Backspace and Director.playing then
			finish()
		elseif input.KeyCode == Enum.KeyCode.RightBracket and not processed and not Director.playing then
			panel.Visible = not panel.Visible
		end
	end)
	Director.ready = true
end

function Director.start(ctx)
	task.spawn(run, ctx)
end

return Director
