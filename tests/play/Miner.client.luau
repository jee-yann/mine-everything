local rep = game:GetService("ReplicatedStorage")
local p = game.Players.LocalPlayer
local r = rep:WaitForChild("MiningTestReport")
local function waitFor(check, seconds, msg)
	local start = os.clock()
	repeat
		local result = check()
		if result then
			return result
		end
		task.wait(0.08)
	until os.clock() - start > seconds
	error(msg)
end
local function equippedKit()
	return p.Character and p.Character:FindFirstChild("Prospector kit", true)
end
local function expectGuideArrow(button)
	local marker = waitFor(function()
		local mark = button:FindFirstChild("Guide highlight")
		return mark and mark.Visible and mark:FindFirstChild("Guide arrow") and mark
	end, 3, "onboarding arrow on " .. button.Name)
	assert(button.Interactable and not marker.Active, "onboarding blocked its own action")
end
-- The art on an ore block's open faces, one item per face: its drawn faces (each also carries a
-- raised-pieces model), or relief models when drawings are unavailable.
local function faceArt(block)
	local drawn, relief = {}, {}
	for _, child in block:GetChildren() do
		if child:IsA("Decal") and child.Name == block.Name .. " face" then
			table.insert(drawn, child)
		elseif child:IsA("Model") and child.Name ~= block.Name .. " raised" then
			table.insert(relief, child)
		end
	end
	return if #drawn > 0 then drawn else relief
end
local function checkOreFaces()
	local folder = Instance.new("Folder")
	folder:AddTag(require(rep.Shared.GameConfig).MineBlockTag)
	folder.Parent = workspace
	local blocks = {}
	local view = workspace.CurrentCamera.CFrame
	for i = 0, 63 do
		local block = Instance.new("Part")
		block.Name, block.Anchored, block.Size = "Iron", true, Vector3.one * 6
		block.CanCollide, block.CanTouch, block.CanQuery = false, false, false
		block.Position = view * Vector3.new((i % 8 - 3.5) * 6, (math.floor(i / 8) % 4 - 1.5) * 6, if i < 32 then -28 else -90)
		block:SetAttribute("OpenFaces", 1)
		block.Parent = folder
		table.insert(blocks, block)
	end
	waitFor(function()
		for _, block in blocks do
			if #faceArt(block) == 0 then return false end
		end
		return true
	end, 3, "nearby and distant ore faces all have their texture in a crowded cave")
	local block = blocks[1]
	local first = faceArt(block)[1]
	block:SetAttribute("OpenFaces", 3)
	waitFor(function() return #faceArt(block) == 2 end, 2, "newly exposed ore face receives art")
	assert(first.Parent == block)
	block:SetAttribute("OpenFaces", 2)
	waitFor(function() return not first.Parent and #faceArt(block) == 1 end, 2, "sealed face loses its art")
	block.Parent = nil
	waitFor(function() return #block:GetChildren() == 0 end, 2, "streamed-out block releases its art")
	block.Parent = folder
	waitFor(function() return #faceArt(block) > 0 end, 2, "restreamed ore receives art")
	folder:Destroy()
end
local function test()
	assert(not p.PlayerGui:FindFirstChild("MiningLoading"), "custom loading screen removed")
	local n = rep:WaitForChild("EndlessMiningNet", 25)
	assert(n, "server bootstrap")
	waitFor(function()
		return n:GetAttribute("Ready")
			and p:GetAttribute("ProfileReady")
			and p.Character
			and p.Character:FindFirstChild("Head")
	end, 30, "profile/world readiness")
	local gui = p.PlayerGui:WaitForChild("MiningHUD", 10)
	assert(gui and gui.SafeArea:FindFirstChild("ShopOverlay"), "HUD did not mount")
	waitFor(function()
		return workspace:FindFirstChild("MiningSelection")
	end, 8, "aim controller did not start")
	assert(p:GetAttribute("SaveStatus") == "Practice session", "local data scope")
	waitFor(function()
		return p.Character:FindFirstChild("Harbor pick")
	end, 8, "equipped pickaxe")
	local kit = waitFor(equippedKit, 8, "starter equipment")
	assert(kit and kit["Miner title"].TextLabel.Text:find("Noob Miner", 1, true), "starter backpack and title")
	local packSize = kit["Field pack"].Size
	local harbor = game.SoundService:WaitForChild("Harbor audio", 8)
	local song = harbor:WaitForChild("Prima Bossa Nova", 5)
	assert(not song.IsPlaying and song.Volume < 0.1, "test music must stay muted")
	waitFor(function()
		return gui:GetAttribute("ControllerReady") and not p.PlayerGui:FindFirstChild("MiningLoading")
	end, 18, "controller starts without a loading screen")
	assert(not p.Character.HumanoidRootPart.Anchored, "free to move at spawn")
	do
		local returning = not r:GetAttribute("CheckSwing") and p.UserId % 2 == 0
		-- Nobody gets the film on joining, a first visit included: the miner goes straight into play
		-- (and a first visit says IntroSeen at once). Settings plays it.
		local opened = p.PlayerGui:FindFirstChild("Mine origins") ~= nil
		local watch = p.PlayerGui.ChildAdded:Connect(function(child)
			if child.Name == "Mine origins" then opened = true end
		end)
		waitFor(function() return p:GetAttribute("IntroSeen") end, 10, (if returning then "a returning" else "a first-time") .. " miner goes straight in")
		task.wait(3)
		watch:Disconnect()
		assert(not opened and gui.SafeArea.Visible and workspace.CurrentCamera.CameraType == Enum.CameraType.Custom,
			"a miner joins without the film")
		-- Both have yet to mine, so both start at the mine door, not the plaza.
		local door = (p.Character.HumanoidRootPart.Position - n:GetAttribute("Entrance")) * Vector3.new(1, 0, 1)
		assert(door.Magnitude < 16, "a miner who has yet to mine starts at the mine door, not " .. tostring(door))
		if returning then
			-- The first-time miner beside them goes straight in too.
			local peer
			waitFor(function()
				for _, miner in game.Players:GetPlayers() do
					if miner ~= p then peer = miner end
				end
				return peer and peer:GetAttribute("ProfileReady")
			end, 20, "the other first-time miner joined")
			kit = waitFor(equippedKit, 8, "miner equipment")
			waitFor(function() return peer:GetAttribute("IntroSeen") end, 10, "the other miner goes straight in too")
			-- They then watch the film from Settings; wait for them, so the two stay in step.
			waitFor(function() return peer:GetAttribute("FilmWatched") end, 120, "the other miner finishes the film")
		else
			-- Settings' Watch intro plays the film.
			local function watchFromSettings()
				local input = game.UserInputService:CreateVirtualInput()
				input:SendKey(true, Enum.KeyCode.P)
				task.wait(0.08)
				input:SendKey(false, Enum.KeyCode.P)
				local menu = gui.SafeArea.ShopOverlay["Harbor menu"]
				local listing = waitFor(function()
					return menu.Visible and menu.Listings:FindFirstChild("Where the Stars Took Root")
				end, 4, "Settings opens")
				menu.Listings.CanvasPosition = Vector2.new(0, menu.Listings.AbsoluteCanvasSize.Y)
				task.wait(0.3)
				local watchButton = listing.Action
				assert(watchButton.Interactable and watchButton.Text == "Watch intro", "Settings offers the film")
				local xy = watchButton.AbsolutePosition + watchButton.AbsoluteSize * 0.5 + game.GuiService:GetGuiInset()
				input:SendMousePosition(xy)
				task.wait(0.07)
				input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)
				task.wait(0.07)
				input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
				local film = p.PlayerGui:WaitForChild("Mine origins", 6)
				if not film then
					-- No film: say what was under the click. Roblox's touch controls there mean Studio is
					-- emulating a device, and a mouse click on a button no longer lands.
					local inset = game.GuiService:GetGuiInset()
					local under = {}
					for _, item in p.PlayerGui:GetGuiObjectsAtPosition(xy.X - inset.X, xy.Y - inset.Y) do
						table.insert(under, (item:GetFullName():gsub("Players%.%w+%.PlayerGui%.", "")))
					end
					print("MINING_PLAYTEST_DIAG click " .. tostring(xy) .. " button " .. tostring(watchButton.AbsolutePosition)
						.. " size " .. tostring(watchButton.AbsoluteSize) .. " interactable " .. tostring(watchButton.Interactable)
						.. " menu " .. tostring(menu.Visible) .. " under: " .. table.concat(under, " | "))
				end
				return film
			end
			-- The film's 17,000-part sets are not in what a miner downloads (src/film, ServerStorage):
			-- the server sends them only to a miner who plays the film, and takes them back after it.
			assert(not p.PlayerScripts.Client.Starfall:FindFirstChild("CoveChronicle")
				and not p.PlayerGui:FindFirstChild("Film sets"), "no film sets before the film")
			local opening = watchFromSettings()
			local top = opening:WaitForChild("Top matte", 2)
			local bottom = opening:WaitForChild("Bottom matte", 2)
			assert(top.Size == bottom.Size and top.Size.Y.Scale >= 0.04 and top.Size.Y.Scale <= 0.09)
			assert(top.BackgroundColor3 == Color3.new() and bottom.AnchorPoint.Y == 1 and bottom.Position.Y.Scale == 1)
			local titles = p.PlayerGui:WaitForChild("Mine subtitles", 2)
			assert(opening and titles and titles.Skip and not gui.SafeArea.Visible, "a skippable film from Settings")
			local camera = workspace.CurrentCamera
			local stage = camera:WaitForChild("Mine origins set", 4)
			local resonance = opening:WaitForChild("Star harmonics", 4)
			local acousticRig = camera:WaitForChild("Cinematic sound sources", 25)
			-- The sets arrive behind the opening's black before the film can build its scenes (the sound
			-- rig above is made first, so they may still be on their way).
			assert(p.PlayerGui:WaitForChild("Film sets", 30), "the film's sets arrived for the film")
			assert(stage and camera.CameraType == Enum.CameraType.Scriptable)
			assert(
				resonance.SoundGroup == song.SoundGroup
					and resonance.SoundId == "rbxasset://sounds/volume_slider.ogg"
			)
			assert(not song.IsPlaying and resonance:FindFirstChildOfClass("ReverbSoundEffect"))
			local effects = game.SoundService["Starfall effects"]
			local gameplayEffects = game.SoundService["Harbor effects"]
			local effectsScale = require(p.PlayerScripts.Client.HarborAudio).effectsScale
			assert(gameplayEffects.Volume == 0 and math.abs(effects.Volume - p:GetAttribute("SfxVolume") / 100 * effectsScale) < 0.001,
				"only film effects should be audible at the viewer's effects level")
			assert(opening["Residual ringing"].SoundGroup == effects and opening.Eruption.SoundGroup == effects)
			assert(acousticRig.outbound["Ablation flypast"].SoundGroup == effects)
			assert(acousticRig.inbound["Shale through the air"].SoundGroup == effects)
			assert(acousticRig.inbound["Debris at the lens"].SoundGroup == effects)
			assert(acousticRig.left["Resonance in the crystal"].SoundGroup == effects)
			assert(opening["Iron pick at the working mine"].SoundGroup == effects)
			if r:GetAttribute("CheckSwing") then
				local mix = song.SoundGroup.Volume
				song.SoundGroup.Volume = 0
				rep:SetAttribute("MuteTestMusic", false)
				local harborStarts = 0
				local trackStarts = song.Played:Connect(function() harborStarts += 1 end)
				local firstCharacter = p.Character
				r:FireServer("respawnOpening")
				waitFor(function()
					return not opening.Parent and not stage.Parent and not acousticRig.Parent and p.Character and p.Character ~= firstCharacter
				end, 14, "respawn releases the interrupted film")
				kit = waitFor(equippedKit, 8, "replacement miner equipment")
				-- A film from Settings doesn't come back after a respawn: play does, with its music.
				waitFor(function() return song.IsPlaying end, 4, "music comes back with play after a respawn")
				assert(not p.PlayerGui:FindFirstChild("Mine origins") and harborStarts == 1, "the film stays gone after a respawn")
				opening = watchFromSettings()
				titles = p.PlayerGui:WaitForChild("Mine subtitles", 3)
				camera = workspace.CurrentCamera
				stage = camera:WaitForChild("Mine origins set", 4)
				assert(opening and opening:WaitForChild("Landfall", 4) and titles.Skip)
				waitFor(function() return not song.IsPlaying end, 2, "the film stops the harbor music")
				-- During a respawn the Scriptable camera can retain the retired Humanoid.
				local retired = Instance.new("Model")
				local subject = Instance.new("Humanoid")
				retired.Parent, subject.Parent = workspace, retired
				camera.CameraSubject = subject
				retired.Parent = nil
				assert(camera.CameraSubject == subject, "retired camera subject fixture")
				local input = game.UserInputService:CreateVirtualInput()
				input:SendKey(true, Enum.KeyCode.Return)
				task.wait(0.08)
				input:SendKey(false, Enum.KeyCode.Return)
				waitFor(function()
					return not opening.Parent
				end, 2, "skip immediately")
				assert(camera.CameraSubject == p.Character.Humanoid, "skip restored the playable avatar as camera subject")
				retired:Destroy()
				waitFor(function()
					return song.IsPlaying and song.Volume > 0.06
				end, 3, "music fades up after skip")
				assert(harborStarts == 2 and song.SoundGroup.Volume == 0, "Skip handed music over exactly once")
				trackStarts:Disconnect()
				rep:SetAttribute("MuteTestMusic", true)
				song:Stop()
				song.SoundGroup.Volume = mix
			else
				local spawnAt = p.Character.HumanoidRootPart.Position
				local orchestraStarts, fallbackNotes = 0, 0
				opening["Rising Hope underscore"].Played:Connect(function() orchestraStarts += 1 end)
				for _, voice in opening:GetChildren() do
					if voice.Name == "Expedition horns" or voice.Name == "Ostinato bass" then
						voice.Played:Connect(function() fallbackNotes += 1 end)
					end
				end
				local landed, eruption, breaker, fire, rock, collapse, bow, debris
				local seamHeard, modernPick
				acousticRig.left["Resonance in the crystal"].Played:Once(function() seamHeard = os.clock() end)
				opening["Iron pick at the working mine"].Played:Once(function() modernPick = os.clock() end)
				opening.Landfall.Played:Once(function() landed = os.clock() end)
				opening["Collapsing crater wall"].Played:Once(function() collapse = os.clock() end)
				opening.Eruption.Played:Once(function() eruption = os.clock() end)
				acousticRig.inbound["Shockwave arrival"].Played:Once(function() breaker = os.clock() end)
				acousticRig.inbound["Shockwave bow"].Played:Once(function() bow = os.clock() end)
				acousticRig.inbound["Debris at the lens"].Played:Once(function() debris = os.clock() end)
				acousticRig.right["Fire in the fissure"].Played:Once(function() fire = os.clock() end)
				acousticRig.left["Slumping basalt"].Played:Once(function() rock = os.clock() end)
				waitFor(function()
					return opening["Atmospheric entry"].IsPlaying or landed or eruption or breaker
				end, 30, "the film clock starts after native scene construction")
				waitFor(function() return landed end, 13, "Landfall attack on frame 240")
				waitFor(function() return eruption end, 2, "Eruption attack on frame 243")
				waitFor(function() return collapse end, 2, "crater wall collapses after ignition")
				waitFor(function() return breaker end, 5, "shockwave arrives on frame 324")
				waitFor(function() return bow end, 1, "directional bow plays with the shockwave")
				assert(collapse >= landed and collapse - landed < 0.45 and opening["Collapsing crater wall"].IsPlaying, "crumbling rock carries the blast to the coast")
				assert(eruption - landed > 0.045 and eruption - landed < 0.23, "ignition follows contact by three film frames")
				waitFor(function() return debris end, 1, "debris lands after the passing wave")
				assert(math.abs(debris - bow - 3 / 24) < 0.13 and math.abs(bow - breaker - 0.14) < 0.14,
					"the quieter debris report follows the wave edge")
				assert(bow - landed > 3.2 and bow - landed < 3.8, "the front reaches the fixed lens 84 film frames after impact")
				waitFor(function() return fire and rock end, 7, "fire and settling debris sustain the burned basin")
				assert(rock > breaker and fire > breaker, "the close aftermath follows the pressure wave")
				waitFor(function()
					return titles.Caption.Text:find("the star took root", 1, true)
				end, 10, "the crane finds the star")
				waitFor(function()
					return titles.Caption.Text == "Millions of years later"
				end, 7, "the island today")
				waitFor(function() return stage:FindFirstChild("Cinematic miner") end, 16, "the dressed performer")
				local actor
				waitFor(function()
					for _, model in stage:GetChildren() do
						if model.Name == "Cinematic miner" and model:FindFirstChild("Harbor pick") then actor = model end
					end
					return actor
				end, 22, "the player walks in with their own pick")
				-- The miner watches from the mine door, away from the plaza where the film's miner walks
				-- in, so the film leaves their own character as it is (Starfall/Arrival's remote showing).
				assert(actor.Head.Anchored and p.Character.Head.Transparency < 1, "the film masked a miner watching from the door")
				assert(not actor:FindFirstChildWhichIsA("Animator", true), "gameplay animation entered the shot")
				for _, body in actor:GetDescendants() do
					if body:IsA("BasePart") then assert(not body.CanCollide, "the performance rig can push the real miner") end
				end
				local strike = titles:WaitForChild("Strike sample", 2)
				waitFor(function() return strike.Visible end, 16, "strike control opens")
				local struck
				opening["Body of the break"].Played:Connect(function() struck = struck or os.clock() end)
				struck = nil
				local prompt = titles["Strike prompt"]
				local cap, breaks, clicks, jumped = prompt["Strike face"], 0, 0, false
				opening["Body of the break"].Played:Connect(function() breaks += 1 end)
				opening["Letterpress snap"].Played:Connect(function() clicks += 1 end)
				local human = p.Character.Humanoid
				local leaping = human.StateChanged:Connect(function(_, state)
					jumped = jumped or state == Enum.HumanoidStateType.Jumping
				end)
				-- The cap is clearly ready before it is taken.
				task.wait(0.6)
				assert(strike.Interactable and cap.BackgroundTransparency < 0.05)
				local restY = cap.Position.Y.Offset
				local tappedAt = os.clock()
				local input = game.UserInputService:CreateVirtualInput()
				input:SendKey(true, Enum.KeyCode.Space)
				waitFor(function() return prompt.Visible and not strike.Interactable end, 0.2, "control shows the accepted press")
				local answered = os.clock() - tappedAt
				assert(answered < 0.1, "input lag " .. answered)
				waitFor(function() return cap.Position.Y.Offset > restY + 3 end, 0.15, "the cap goes down with the key")
				-- Holding it, and then mashing it, adds nothing.
				task.wait(0.25)
				input:SendKey(false, Enum.KeyCode.Space)
				for _ = 1, 8 do
					input:SendKey(true, Enum.KeyCode.Space)
					task.wait(0.03)
					input:SendKey(false, Enum.KeyCode.Space)
					task.wait(0.03)
				end
				waitFor(function() return struck end, 1.9, "input causes the break")
				assert(struck - tappedAt < 1.35, "the swing waited for the automatic beat")
				assert(not prompt.Visible and not strike.Visible, "the prompt outlived the press")
				local card = titles:WaitForChild("Player introduction", 2)
				waitFor(function() return card.Visible end, 5, "the introduction")
				assert(breaks == 1 and clicks == 1, "one press, one break: " .. breaks .. " " .. clicks)
				leaping:Disconnect()
				assert(not jumped, "the strike also jumped")
				waitFor(function() return card.Visible and stage:FindFirstChild("Glass stage") end, 5, "the glass reveal")
				local named = false
				for _, label in card:GetDescendants() do
					named = named or (label:IsA("TextLabel") and label.Text == p.DisplayName)
				end
				assert(named, "the reveal carries the player's own name")
				waitFor(function() return titles["Closing line"].Visible end, 8, "the goal")
				assert((orchestraStarts == 1 and fallbackNotes == 0) or (orchestraStarts == 0 and fallbackNotes > 0),
					"the screening keeps one score")
				local sheet = require(p.PlayerScripts.Client.Starfall.ExposureSheet)
				local ironAfterLandfall = (sheet.frames.firstHit - sheet.frames.contact) / sheet.fps
				assert(seamHeard and modernPick and seamHeard < modernPick
					and math.abs(modernPick - landed - ironAfterLandfall) < 0.24,
					string.format("first blow: resonance %s, iron %s, expected %.3fs after impact",
						tostring(seamHeard and seamHeard - landed), tostring(modernPick and modernPick - landed), ironAfterLandfall))
				for _, miner in game.Players:GetPlayers() do
					if miner ~= p then
						local head = miner.Character and miner.Character:FindFirstChild("Head")
						assert(head and head.LocalTransparencyModifier == 1, "a respawned miner is still hidden at the live mine")
					end
				end
				assert((p.Character.HumanoidRootPart.Position - spawnAt).Magnitude < 8, "the private film moved the miner")
				assert(((spawnAt - n:GetAttribute("Entrance")) * Vector3.new(1, 0, 1)).Magnitude < 16, "the miner watched from the mine door")
			end
			waitFor(function()
				return not opening.Parent
					and not stage.Parent
					and not titles.Parent
					and p:GetAttribute("IntroSeen")
					and gui.SafeArea.Visible
					and workspace.CurrentCamera.CameraType ~= Enum.CameraType.Scriptable
					and not camera:FindFirstChild("Specimen focus")
					and not camera:FindFirstChild("Light through ash")
					and not camera:FindFirstChild("Cinematic sound sources")
			end, 16, "opening returns camera and HUD")
			waitFor(function() return not p.PlayerGui:FindFirstChild("Film sets") end, 5, "the film's sets go after the film")
			waitFor(function() return math.abs(gameplayEffects.Volume - effects.Volume) < 0.001 end, 2, "gameplay sound restored after film")
			-- The other miner waits for this, so the two stay in step.
			r:FireServer("filmWatched")
		end
	end
	do
		local marker = workspace.Terrain:WaitForChild("First expedition waypoint", 4)
		waitFor(function() return marker.Destination.Enabled end, 4, "dig floor waypoint on joining")
		-- From the mine door, where a new miner starts, the marker is already on the floor inside.
		assert(p:GetAttribute("ExpeditionStep") == "Dig" and marker.Destination.TextLabel.Text:find("Dig floor"))
		assert((marker.WorldPosition - (n:GetAttribute("DigFloor") + Vector3.yAxis * 3)).Magnitude < 6)
		if r:GetAttribute("CheckSwing") then
			local guide = require(p.PlayerScripts.Client.FirstExpedition).new(p, n)
			checkOreFaces()
			local eye = p.Character.Head
			local _, touch = guide:objective(eye, true, 0, true, false, "Dig")
			local _, mouse = guide:objective(eye, true, 0, false, false, "Dig")
			assert(touch:find("hold Mine") and mouse:find("mouse button"))
			local sellEye = { Position = n:GetAttribute("SellPosition") + Vector3.yAxis * 4 }
			local _, touchSale = guide:objective(sellEye, false, 0, true, true, "Ore")
			assert(touchSale:find("Tap the prompt") and guide.label.Text:find("Sell"))
			assert(guide.waypoint.glow.Adornee:HasTag("MiningInteractionPad"), "draw attention to the actual Sell pad")
			guide:objective({Position = n:GetAttribute("Entrance")}, false, 0, false, false, "Dig")
			assert(guide.label.Text == "Dig floor", "carry the player through the doorway")
			local floorEye = {Position = n:GetAttribute("DigFloor") + Vector3.yAxis * 5}
			guide:objective(floorEye, true, 0, true, false, "Dig")
			local first = guide.waypoint.glow.Adornee
			assert(first and first.Name == "Dirt" and first.Parent == workspace.CitrineCove.MineBlocks, "guide selects a real diggable floor block")
			local probe = { Position = Vector3.new(3000, 1800, 3000) }
			local coal = Instance.new("Part")
			coal.Name, coal.Anchored, coal.Size = "Coal", true, Vector3.one * 6
			coal.Position, coal.Parent = probe.Position - Vector3.zAxis * 16, workspace.CitrineCove.MineBlocks
			local cover = coal:Clone()
			cover.Name, cover.Position, cover.Parent = "Stone", probe.Position - Vector3.zAxis * 8, coal.Parent
			assert(not guide:visibleOre(probe), "no guidance through a solid stone wall")
			cover:Destroy()
			guide.nextSearch = 0
			assert(guide:visibleOre(probe) == coal, "mark the exposed coal")
			coal:Destroy()
			guide:hide()
			assert(not guide.pin.Enabled and not guide.waypoint.glow.Enabled)
			guide.anchor:Destroy()
		end
	end
	-- The owner-only X-ray tool was removed; nobody gets its controls or its scan remote.
	assert(not p.PlayerGui:FindFirstChild("OwnerOreVision"), "no X-ray tool")
	assert(not gui.SafeArea.HUD.Location:FindFirstChild("X-ray controls") and not n:FindFirstChild("Scan", true))
	waitFor(function()
		local mount = p.Character.HumanoidRootPart:FindFirstChild("Lamp mount")
		return mount and mount:FindFirstChildOfClass("PointLight") and p.Character:GetAttribute("MiningViewReady")
	end, 10, "spawn camera and character light")
	local audio = require(p.PlayerScripts.Client.HarborAudio)
	-- The channel the Sound effects setting turns up and down. Each kind of sound has its own mix
	-- group inside it (HarborAudio's Audio.mix).
	local effectsChannel = game.SoundService["Harbor effects"]
	for _, voice in harbor:GetChildren() do
		if voice == song then
			continue
		end
		waitFor(function()
			return voice.IsLoaded
		end, 8, voice.Name .. " failed to load")
	end
	if r:GetAttribute("CheckSwing") then
		local seenIds, digSignatures = {}, {}
		local emitter = Instance.new("Attachment")
		emitter.Parent = workspace.Terrain
		-- The pick's taps and the breaks each have their own level in the mix (Audio.mix), and both sit
		-- inside the effects channel, so the Sound effects setting still turns every one of them down.
		local taps, breaks = audio.mix.taps, audio.mix.breaks
		assert(taps ~= breaks and taps.Parent == effectsChannel and breaks.Parent == effectsChannel, "taps and breaks are mixed inside the effects channel")
		assert(harbor["Coal break"].SoundGroup == breaks, "an ore's break plays in the breaks group")
		for _, ore in require(rep.Shared.Ores).list do
			audio.dig(ore.name, emitter)
			local signature = ""
			for _, layer in emitter:GetChildren() do
				local what = ore.name .. " " .. layer.Name
				waitFor(function() return layer.IsLoaded end, 3, ore.name .. " dig sample")
				assert(layer.SoundGroup == taps, what .. " plays in " .. (if layer.SoundGroup then layer.SoundGroup:GetFullName() else "no group") .. ", not the taps group")
				assert(layer.PlaybackRegion.Min < layer.TimeLength,
					string.format("%s starts at %.3fs, past the end of its %.3fs sample", what, layer.PlaybackRegion.Min, layer.TimeLength))
				signature ..= layer.SoundId .. tostring(layer.PlaybackRegion)
			end
			assert(emitter:FindFirstChild("Pick impact") and not digSignatures[signature], ore.name .. " dig sound")
			digSignatures[signature] = true
			emitter:ClearAllChildren()
			local voice = harbor[ore.name .. " break"]
			assert(not seenIds[voice.SoundId .. voice.PlaybackSpeed], "duplicate ore sound")
			seenIds[voice.SoundId .. voice.PlaybackSpeed] = true
			local played, notes = false, 0
			local strike = voice.Played:Connect(function()
				played = true
			end)
			local flourishes = {}
			for i = 1, 6 do
				table.insert(
					flourishes,
					harbor["Find bell " .. i].Played:Connect(function()
						notes += 1
					end)
				)
			end
			audio.ore({ [ore.name] = 1 })
			-- The reward bell run: two notes for a Rare find, one more per rarity step, six for Starfall.
			local Ores = require(rep.Shared.Ores)
			local rank = Ores.rarityRank[ore.rarity]
			local expected = if rank >= Ores.rarityRank.Rare then math.min(rank, 7) - 1 else 0
			waitFor(function()
				return played and notes == expected
			end, 2, ore.name .. " break and reward notes")
			strike:Disconnect()
			for _, signal in flourishes do
				signal:Disconnect()
			end
			-- Let this flourish finish so a lower-ranked ore next in the list is not held back by it.
			task.wait(0.15)
		end
		emitter:Destroy()
	end
	local car = workspace.CitrineCove["Citrine Highlands"]["Moving cabins"]["Ore carrier 1"]
	local start = car:GetPivot().Position
	-- A bucket can be loading at the terminal when this client arrives.
	waitFor(function()
		return (car:GetPivot().Position - start).Magnitude > 0.12
	end, 9, "tram leaves its loading stop")
	local overlay = gui.SafeArea.ShopOverlay
	local menu = overlay["Harbor menu"]
	local map = workspace.CitrineCove
	local counters = {
		Sell = map["Shore market"].Sell["Service mat"],
		Gear = map["Shore market"].Upgrades["Service mat"],
		Store = map["Harbor Plaza"].Store.Counter,
		Book = map["Harbor Plaza"].Book.Counter,
		Supplies = map["Harbor Plaza"].Supplies.Counter,
	}
	local function visit(key, activate)
		local pad = counters[key]
		r:FireServer("station", key)
		waitFor(function()
			return (p.Character.HumanoidRootPart.Position - pad.Position).Magnitude < 7
		end, 5, "walk to " .. key)
		if activate then
			task.wait(0.25)
			local service = assert(pad:FindFirstChildOfClass("ProximityPrompt"))
			service:InputHoldBegin()
			task.wait(service.HoldDuration + 0.15)
			service:InputHoldEnd()
		end
	end
	visit("Book", true)
	waitFor(function()
		local index = overlay:FindFirstChild("Ore index")
		return overlay.Visible and index and index.Visible and index.Body.Odds:FindFirstChild("Iron Shelf")
	end, 5, "open the Ore Index at its stall")
	r:FireServer("closePage")
	waitFor(function() return not overlay.Visible end, 5, "leave the Ore Index stall")
	-- The feedback post beside spawn: its prompt opens the form, a message goes, and the owner's
	-- reader (anyone, in Studio) has it.
	do
		r:FireServer("feedbackPost")
		local post = workspace:FindFirstChild("Feedback post", true)
		assert(post, "a feedback post beside spawn")
		waitFor(function() return (p.Character.HumanoidRootPart.Position - post.Board.Position).Magnitude < 7 end, 5, "walk to the feedback post")
		task.wait(0.3)
		local prompt = post.Board.Feedback
		prompt:InputHoldBegin()
		task.wait(0.1)
		prompt:InputHoldEnd()
		local form = waitFor(function()
			local g = p.PlayerGui:FindFirstChild("Feedback form")
			return g and g.Enabled and g
		end, 4, "the post opens the feedback form")
		local message = "Playtest note from " .. p.Name
		n.FeedbackPost:FireServer("send", "Idea", message)
		waitFor(function() return string.find(form.Card.Status.Text, "Thank you", 1, true) end, 4, "the message is sent")
		waitFor(function() return not form.Enabled end, 4, "the form closes after sending")
		task.wait(1.2)
		n.FeedbackPost:FireServer("page")
		local reader = waitFor(function()
			local g = p.PlayerGui:FindFirstChild("Feedback reader")
			return g and g.Enabled and g
		end, 5, "the owner's feedback reader opens")
		local shown = false
		for _, item in reader:GetDescendants() do
			if item:IsA("TextLabel") and item.Text == message then shown = true end
		end
		assert(shown, "the reader shows the message")
		reader.Enabled = false
	end
	local roster = gui.SafeArea.HUD["Server leaderboard"]
	assert(not game.StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.PlayerList))
	if game.UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		assert(not roster.Visible and not roster.Miners.Visible, "phone roster starts in Menu")
	else
		local size = gui.SafeArea.AbsoluteSize
		-- The HUD says whether the roster waits in Menu: on any touch-capable screen it does (the play
		-- test can run under Studio's device emulator, phone or tablet).
		local touchLayout = gui:GetAttribute("RosterOnDemand") == true
		assert(roster.Visible == (not touchLayout) and roster.Miners.Visible == (not touchLayout)
			and roster.Columns.Visible == (not touchLayout), string.format("desktop roster initial layout: size %s, touch %s, overlay %s, visible %s/%s/%s", tostring(size), tostring(touchLayout), tostring(overlay.Visible), tostring(roster.Visible), tostring(roster.Miners.Visible), tostring(roster.Columns.Visible)))
	end
	local me = roster.Miners:WaitForChild(tostring(p.UserId), 3)
	assert(me and me.Level.Text == "1" and me.Gold.Text == "0" and me.Title.Text == "Noob Miner")
	local wallet = gui.SafeArea.HUD.Wallet
	local controls = gui.SafeArea.HUD["Equipment and level"]
	local ring = controls["Level progress"]
	assert(ring:IsA("GuiButton") and ring:FindFirstChild("XP segment"), "interactive XP ring")
	assert(wallet.BackgroundTransparency == 1 and gui.SafeArea.HUD.Location.BackgroundTransparency == 1)
	for _, key in { "Power", "Capacity" } do
		assert(controls.Equipment[key]:FindFirstChild(key .. " icon"), "equipment icon " .. key)
	end
	assert(gui.SafeArea.HUD["Menu buttons"]:FindFirstChild("Achievements") and gui.SafeArea.HUD["Reward buttons"]:FindFirstChild("Playtime"))
	local safe = gui.SafeArea
	assert(
		safe.Mine.BackgroundTransparency == 1 and not safe:FindFirstChild("Auto mine"),
		"single clear mining control"
	)
	assert(safe.Mine["Mining mode"].Text == "Hold to mine" and safe.Mine["Gesture hint"].Text == "Double-tap for auto")
	local jobButton = safe.HUD["Current job"].OpenJob
	assert(jobButton:IsA("GuiButton") and jobButton.BackgroundTransparency == 0 and jobButton:FindFirstChild("Rim"), "solid jobs button")
	assert(roster:FindFirstChild("Rim"), "leaderboard and job card share a look")
	for _, b in gui:GetDescendants() do
		if b:IsA("TextButton") and b.Text == "×" then
			assert(b.BackgroundColor3.R > b.BackgroundColor3.G * 2, "red close button")
			local gleam = b["Enamel highlight"]
			assert(
				not b.AutoButtonColor and gleam.Size.X.Scale <= 0.4 and gleam.Size.X.Offset == 0,
				"short close highlight"
			)
		elseif b.Name == "Enamel highlight" then
			-- Sized from its button, so a button resized for phones never has a line poking out of it.
			assert(b.Size.X.Scale > 0 and b.Size.X.Offset <= 0, "button highlight follows its button: " .. b.Parent:GetFullName())
		end
		-- Roblox applies one UIScale per object; a second one (a pulse, a pop) would silently do nothing.
		local scales = 0
		for _, child in b:GetChildren() do
			if child:IsA("UIScale") then scales += 1 end
		end
		assert(scales <= 1, "two UIScales on " .. b:GetFullName())
	end
	local originalSize = safe.Size
	assert(game.StarterGui.ScreenOrientation == Enum.ScreenOrientation.LandscapeSensor
		and p.PlayerGui.ScreenOrientation == Enum.ScreenOrientation.LandscapeSensor, "mobile play stays in landscape")
	local sizes = { Vector2.new(760, 323), Vector2.new(615, 320), Vector2.new(568, 250) }
	if game.UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
		table.insert(sizes, Vector2.new(320, 615))
	end
	for _, size in sizes do
		safe.Size = UDim2.fromOffset(size.X, size.Y)
		game:GetService("RunService").PreRender:Wait()
		waitFor(function()
			return safe.AbsoluteSize == size and safe.HUD["Edge shortcuts"].Visible
		end, 3, "compact HUD")
		-- Touch screens keep the side buttons as compact rails (no Menu button); small keyboard
		-- windows fold them into Menu.
		local rails = game.UserInputService.TouchEnabled
		-- The haul card stays on touch screens (in place of the Pack shortcut); the job card never shows.
		assert(safe.HUD.Haul.Visible == rails and not safe.HUD["Current job"].Visible, "compact HUD cards")
		assert(safe.HUD["Edge shortcuts"].Pack.Visible ~= rails, "Pack only without the haul card")
		assert(safe.HUD["Menu buttons"].Visible == rails and safe.HUD["Reward buttons"].Visible == rails, "side buttons on touch only")
		local pack = safe.HUD["Edge shortcuts"].Pack
		local menuButton = safe.HUD["Edge shortcuts"].Menu
		assert(menuButton.Visible ~= rails, "Menu replaces the rails on small keyboard windows")
		local equipment = controls.Equipment
		if not rails then
			assert(pack.AbsoluteSize.Y >= 44 and menuButton.AbsoluteSize.Y >= 44, "edge tap targets")
			local right = menuButton.AbsolutePosition.X + menuButton.AbsoluteSize.X
			assert(math.abs(equipment.AbsolutePosition.X + equipment.AbsoluteSize.X - right) <= 1, "stats align with Menu")
		end
		if rails then
			-- Phones: the pick, the Bag and the level ring share one row.
			assert(math.abs(ring.AbsolutePosition.Y - equipment.AbsolutePosition.Y) <= 2, "level in the stats row")
		else
			assert(ring.AbsolutePosition.Y >= equipment.AbsolutePosition.Y + equipment.AbsoluteSize.Y, "separate level row")
		end
		waitFor(function()
			local a, b = wallet.AbsolutePosition, safe.HUD.Location.AbsolutePosition
			local aEnd, bEnd = a + wallet.AbsoluteSize, b + safe.HUD.Location.AbsoluteSize
			return aEnd.X <= b.X + 1 or bEnd.X <= a.X + 1 or aEnd.Y <= b.Y + 1 or bEnd.Y <= a.Y + 1
		end, 2, string.format("corner stats overlap at %s: wallet %s+%s, location %s+%s, roster %s+%s", tostring(size),
			tostring(wallet.AbsolutePosition), tostring(wallet.AbsoluteSize), tostring(safe.HUD.Location.AbsolutePosition),
			tostring(safe.HUD.Location.AbsoluteSize), tostring(roster.AbsolutePosition), tostring(roster.AbsoluteSize)))
	end
	safe.Size = originalSize
	assert(not menu["Inventory tabs"]:FindFirstChild("Achievements"))
	assert(not menu["Inventory tabs"]:FindFirstChild("Kit") and not menu["Inventory tabs"]:FindFirstChild("Skills"))
	assert(not menu["Inventory tabs"]:FindFirstChild("Passes") and not menu["Inventory tabs"]:FindFirstChild("Pets"), "the inventory and pets are their own cards")
	local tabViewport = menu["Inventory pages"]
	local pager = tabViewport.UIPageLayout
	assert(
		tabViewport.ClipsDescendants and pager.FillDirection == Enum.FillDirection.Horizontal,
		"horizontal tab viewport"
	)
	for _, page in
		{
			"Menu",
			"Pack",
			"Settings",
			"Inventory",
			"Bags",
			"Titles",
			"Skills",
			"Achievements",
			"Gear",
			"Jobs",
			"Book",
			"Daily",
			"Playtime",
			"Shop",
			"ShopGeodes",
			"ShopPasses",
			"Supplies",
			"Enchant",
		}
	do
		if counters[page] then
			visit(page, true)
		else
			r:FireServer("openPage", page)
		end
		local listing = ({
			Menu = "Miners",
			Settings = "Music volume",
			Shop = "Starter Pack",
			ShopGeodes = "Starfall Crate",
			Titles = "Starfall Seeker",
			Bags = "FishBucket",
			ShopPasses = "Double Gold",
			Achievements = "Once Is Luck, Twice Is Skill",
			Gear = "Pickaxe",
			Jobs = "First strike",
			Pack = "Stone",
			Supplies = "Survey flare",
		})[page]
		-- The Inventory card's page for this key: its items, the bag skins (a tile for each) or the titles.
		local inventoryPage = ({ Inventory = "Items", Bags = "Bags", Titles = "Titles" })[page]
		waitFor(function()
			if page == "Skills" then
				local map = overlay:FindFirstChild("Skill map")
				return map and map.Visible and not menu.Visible
			end
			-- The Shop, the Inventory and Pets are wide cards with a page per tab.
			local cardName = if page:match("^Shop") then "Shop"
				elseif inventoryPage then "Inventory" else nil
			if cardName then
				local wideCard = overlay:FindFirstChild(cardName)
				if not (wideCard and wideCard.Visible) or menu.Visible then return false end
				-- The Shop is one scrolling page; the Inventory has a page per tab.
				if cardName == "Shop" then return wideCard.Body:FindFirstChild(listing, true) ~= nil end
				local body = wideCard.Body:FindFirstChild(inventoryPage)
				return body and body.Visible and (listing == nil or body:FindFirstChild(listing, true) ~= nil)
			end
			if page == "Supplies" then
				-- Field Supplies: a tab for each kind, with the first supplies under Survey.
				local card = overlay:FindFirstChild("Field Supplies")
				return card and card.Visible and not menu.Visible and card.Body.Survey.Supplies:FindFirstChild("Survey flare") ~= nil
					and card.Body.Blasting.Supplies:FindFirstChild("Dynamite") ~= nil and card.Body.Blasting.Visible
			end
			if page == "Enchant" then
				-- The Enchanting card: Essence, both slots (the second locked for a new miner) and the roll.
				local card = overlay:FindFirstChild("Enchanting")
				local pick = card and card.Visible and not menu.Visible and card.Body.Page["Your pick"]
				return pick and pick["Slot 1"]:FindFirstChildOfClass("TextLabel") ~= nil and pick["Slot 2"] ~= nil
					and pick.Roll ~= nil and card.Body.Page:FindFirstChild("Amethyst offering") ~= nil
			end
			if page == "Book" or page == "Daily" or page == "Playtime" then
				local card = overlay:FindFirstChild(if page == "Book" then "Ore index" else "Rewards")
				return overlay.Visible and card and card.Visible and not menu.Visible
					and (if page == "Book" then card.Body.Collection.Ores:FindFirstChild("Stone") else card.Body[page].Visible)
			end
			local tab = tabViewport:FindFirstChild(page)
			if tab then
				return tabViewport.Visible and pager.CurrentPage == tab and tab:FindFirstChild(listing)
			end
			return overlay.Visible and menu.Listings:FindFirstChild(listing)
		end, 5, "open " .. page)
		local wide = if page == "Book" then overlay["Ore index"] elseif page == "Daily" or page == "Playtime" then overlay.Rewards
			elseif page:match("^Shop") then overlay.Shop
			elseif page == "Enchant" then overlay.Enchanting
			elseif page == "Supplies" then overlay["Field Supplies"]
			elseif inventoryPage then overlay.Inventory else nil
		local close = if page == "Skills" then overlay["Skill map"]["Map header"].Close else (wide or menu).Marquee.Close
		assert(close.Visible and close.Modal, page .. " must release the first-person pointer")
		if page == "Gear" and r:GetAttribute("CheckSwing") then
			-- The Workshop sells the Pickaxe and the Backpack (its rows named "Pickaxe" and "Capacity"); a pick's speed comes with the pick.
			assert(not menu.Listings:FindFirstChild("Speed"), "no Speed upgrade in the Workshop")
			for key, price in { Pickaxe = 8, Capacity = 8 } do
				local row = menu.Listings[key]
				waitFor(function()
					return row.Requirements.ContentText == "0 / " .. price .. " G" and row.Requirements.TextFits
						and row.Action.Text == "Need " .. price .. " G" and row.Action.Interactable
				end, 2, "gold cost of " .. key .. " for a new miner")
			end
			local benefit = menu.Listings.Pickaxe.Benefit
			assert(benefit.Text:sub(1, 12) == "Mines Copper" and benefit.TextFits, benefit.Text)
			assert(benefit.AbsolutePosition.X + benefit.AbsoluteSize.X <= menu.Listings.Pickaxe.Action.AbsolutePosition.X)
			assert(menu.Marquee.Purse.Visible, "the workshop shows what the miner can spend")
			-- The Backpack says how many slots it adds.
			local packText = menu.Listings.Capacity.Benefit
			assert(packText.ContentText:find("8 → 16 blocks", 1, true) and packText.ContentText:find("+8", 1, true)
				and packText.TextFits, packText.ContentText)
		end
		if page == "Enchant" then
			-- The altar it belongs to stands between Jobs and Field Supplies with its crystals and its prompt.
			local place = n:GetAttribute("EnchantPosition")
			assert(typeof(place) == "Vector3", "the altar's place is not shared")
			-- The island streams: the altar is only sure to be here for a miner standing near it.
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if root and (root.Position - place).Magnitude < 100 then
				local altar = workspace.CitrineCove["Harbor Plaza"]:WaitForChild("Enchanting Altar", 5)
				assert(altar and altar:WaitForChild("Pedestal", 5):FindFirstChildOfClass("ProximityPrompt")
					and altar:WaitForChild("Altar crystal", 5):HasTag("EnchantCrystal"), "no Enchanting Altar")
			end
			local pick = wide.Body.Page["Your pick"]
			local texts = {}
			for _, label in pick["Slot 2"]:GetChildren() do
				if label:IsA("TextLabel") then texts[label.Text] = true end
			end
			assert(texts.Locked, "a new miner's second slot is locked")
		end
		if page == "Daily" then
			assert(wide.Body.Daily["Day 1"].Claim.Interactable and not wide.Body.Daily["Day 2"].Claim.Interactable, "day 1 is ready")
		elseif page == "Playtime" then
			assert(p:GetAttribute("GiftClock") and not wide.Body.Playtime["Gift 1"].Claim.Interactable, "the first gift takes five minutes")
			n.Action:FireServer("Gift", 7)
			task.wait(0.3)
			assert(p:GetAttribute("GiftClaims") == 0, "a gift was given early")
		end
		if page == "ShopGeodes" then
			-- Odds come before buying: every geode has its odds button.
			assert(not overlay.Shop["Odds sheet"].Visible)
			local crate = overlay.Shop.Body:FindFirstChild("Starfall Crate", true)
			assert(crate and crate:FindFirstChild("Odds") and crate:FindFirstChild("Rarity mix"), "the crate shows its odds and rarity mix")
		end
		if page == "Achievements" then
			assert(not menu["Inventory tabs"].Visible)
			assert(menu.Listings:FindFirstChild("Practicing My Scales"))
		end
		if page == "Inventory" then
			n.Action:FireServer("Title", 6)
			task.wait(0.2)
			assert(p:GetAttribute("EquippedTitle") == 1)
		end
		if page == "Book" then
			local odds = wide.Body.Odds
			assert(odds["Iron Shelf"].Depth.Text == "27–59 blocks", "index depth in blocks")
			assert(odds:FindFirstChild("Rock hardness"), "index depth and Power guide")
			assert(wide.Body.Collection.Visible and not odds.Visible, "the index opens on the collection")
		end
		task.wait(0.26)
		local shown = wide or menu
		local left, top = shown.AbsolutePosition.X, shown.AbsolutePosition.Y
		local safe = gui.SafeArea
		local raise = 0
		assert(left >= safe.AbsolutePosition.X - 1 and top >= safe.AbsolutePosition.Y - raise - 1, "menu origin")
		assert(
			shown.AbsoluteSize.X <= safe.AbsoluteSize.X + 1 and shown.AbsoluteSize.Y <= safe.AbsoluteSize.Y + raise + 1,
			"menu bounds"
		)
	end
	r:FireServer("closePage")
	waitFor(function()
		return not overlay.Visible
	end, 5, "close")
	if not r:GetAttribute("CheckSwing") then
		r:FireServer("depthSample")
		local location = gui.SafeArea.HUD.Location
		waitFor(function()
			return location.Depth.Text == "Mine entrance"
				and location.Region.Text == "SUNSTONE HOLLOW"
				and p.leaderstats.Depth.Value == 0
		end, 8, "block coordinates and region on the hut floor")
		assert(not location:FindFirstChild("Coordinates") and location.Depth.TextFits, "location readout clipped")
	end
	if r:GetAttribute("CheckSwing") then
		assert(p.CameraMaxZoomDistance <= 28)
		r:FireServer("gateApproach")
		local origin = n:GetAttribute("Origin")
		waitFor(function()
			return (p.Character.HumanoidRootPart.Position - origin - Vector3.new(0, 3, 2)).Magnitude < 5
		end, 5, "approach")
		p.Character.Humanoid:MoveTo(origin + Vector3.new(0, 0, -12))
		waitFor(function()
			local at = p.Character.HumanoidRootPart.Position - origin
			return at.Z < -8 and at.Y > 0 and at.Y < 5
		end, 5, "walk through the narrow gate")
	end
	r:FireServer("position")
	local origin = n:GetAttribute("Origin")
	waitFor(function()
		local pos = p.Character.Head.Position - origin
		return pos.Z < 0 and math.abs(pos.Y - 4) < 3
	end, 8, "placement at starter seam")
	-- The Ore Index knows the region the miner is in, for its YOU ARE HERE mark.
	local IndexPanel = require(p.PlayerScripts.Client.IndexPanel)
	waitFor(function() return IndexPanel.where.now and IndexPanel.where.index == 1 end, 3, "the Ore Index knows the miner's region")
	-- The forge: buying Power forges the new pick (client/ForgeCutscene). The tests buy with remotes,
	-- which skip it, so it's played here for Power 2: the room, the blows, the new pick, its name and
	-- what comes next, then back to play.
	do
		local Forge = require(p.PlayerScripts.Client.ForgeCutscene)
		local PickLooks = require(rep.Shared.PickLooks)
		local camera = workspace.CurrentCamera
		local returned = false
		assert(Forge.play(2, function() returned = true end), "the forge scene starts")
		local set = waitFor(function() return workspace:FindFirstChild("Forge set") end, 3, "the forge is built")
		waitFor(function()
			local forge = workspace:FindFirstChild("Forge room")
			return camera.CameraType == Enum.CameraType.Scriptable and set:FindFirstChild("Pick") and forge and forge:FindFirstChild("Anvil face")
		end, 3, "the camera on the anvil")
		local steel = set.Pick.Steel
		assert(steel.Color == PickLooks.tint(1), "the old pick on the anvil")
		waitFor(function() return steel.Color == PickLooks.tint(2) end, 6, "the last blow forges the new pick")
		local gui = p.PlayerGui:WaitForChild("Forge cutscene")
		local function says(text)
			for _, label in gui:GetDescendants() do
				if label:IsA("TextLabel") and string.find(label.Text, text, 1, true) then return true end
			end
			return false
		end
		waitFor(function() return says("COPPER PICK") end, 3, "the new pick's name")
		waitFor(function() return says("Cuts Hard Stone") and says("NEXT") and says("PICK 2 / 19") end, 4, "what it does and what comes next")
		Forge.skip()
		waitFor(function()
			return returned and not workspace:FindFirstChild("Forge set") and camera.CameraType ~= Enum.CameraType.Scriptable
		end, 3, "back to play after the forge")
	end
	-- The depths: a new miner's first step into the mine (client/DepthsCutscene; the tests turn the
	-- automatic one off, so it's played here). The shaft, a region's banner, the heaps at the bottom, then back.
	do
		local Depths = require(p.PlayerScripts.Client.DepthsCutscene)
		local camera = workspace.CurrentCamera
		local returned = false
		assert(Depths.play(function() returned = true end), "the depths scene starts")
		local gui = p.PlayerGui:WaitForChild("Depths cutscene", 3)
		local function says(text)
			for _, label in gui:GetDescendants() do
				if label:IsA("TextLabel") and string.find(label.Text, text, 1, true) then return true end
			end
			return false
		end
		waitFor(function() return says("HOW DEEP DOES IT GO?") end, 2, "the depths title")
		local set = waitFor(function() return workspace:FindFirstChild("Depths set") end, 5, "the floor breaks into the cave")
		waitFor(function() return #set:GetChildren() > 300 and camera.CameraType == Enum.CameraType.Scriptable end, 4, "the cave and the camera")
		waitFor(function() return says("SUNSTONE HOLLOW") end, 4, "the first region's banner")
		waitFor(function() return says("THE DEEPEST FINDS") and says("125,000 G") end, 10, "the heaps at the bottom")
		assert(not says("STARFALL"), "the scene keeps Starfall unnamed")
		Depths.skip()
		waitFor(function()
			return returned and not workspace:FindFirstChild("Depths set") and camera.CameraType ~= Enum.CameraType.Scriptable
		end, 3, "back to play after the depths")
	end
	waitFor(function()
		local gallery = workspace.CitrineCove["Citrine Mine"]:FindFirstChild("Gallery glow")
		local center = workspace.CitrineCove:FindFirstChild("Working gallery")
		local lamp = center and center:FindFirstChild("Center lantern")
		local light = lamp and lamp:FindFirstChildOfClass("SurfaceLight")
		return gallery
			and gallery:FindFirstChildOfClass("PointLight")
			and light
			and light.Enabled
			and light.Face == Enum.NormalId.Bottom
			and light.Brightness >= 0.94
	end, 8, "streamed mine lighting")
	local first = os.clock()
	local discovered
	n.Feedback.OnClientEvent:Connect(function(kind, title, name)
		if kind == "milestone" then
			if title == "ORE DISCOVERED" then
				discovered = name
			end
		end
	end)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.CitrineCove:WaitForChild("MineBlocks") }
	local head = p.Character.Head
	local config = require(rep.Shared.GameConfig)
	local pattern = require(rep.Shared.BlockPattern)
	local ores = require(rep.Shared.Ores)
	if r:GetAttribute("CheckSwing") then
		local camera = workspace.CurrentCamera
		local input = game:GetService("UserInputService"):CreateVirtualInput()
		assert(input, "Studio virtual input unavailable")
		local function tapKey(code)
			input:SendKey(true, code)
			task.wait()
			input:SendKey(false, code)
		end
		tapKey(Enum.KeyCode.Tab)
		waitFor(function() return not roster.Miners.Visible end, 2, "fold default roster")
		tapKey(Enum.KeyCode.Tab)
		waitFor(function() return roster.Miners.Visible end, 2, "reopen roster")
		do
			local rail = safe.HUD["Menu buttons"]
			assert(rail.Inventory.Face.Key.Text == "[B]" and rail.Settings.Face.Key.Text == "[P]" and rail.Book.Face.Key.Visible, "letters on the side buttons")
			tapKey(Enum.KeyCode.O)
			game:GetService("RunService").Heartbeat:Wait()
			assert(not overlay.Visible, "O is reserved for the camera")
			for _, slot in {
				{ "Inventory", Enum.KeyCode.B }, { "Skills", Enum.KeyCode.Q }, { "Achievements", Enum.KeyCode.H },
				{ "Book", Enum.KeyCode.C }, { "Settings", Enum.KeyCode.P },
			} do
				local page, code = slot[1], slot[2]
				tapKey(code)
				waitFor(function()
					if not overlay.Visible then
						return false
					elseif page == "Skills" then
						return overlay["Skill map"].Visible
					elseif page == "Inventory" then
						return overlay:FindFirstChild("Inventory") and overlay.Inventory.Visible
					end
					if page == "Book" then return overlay["Ore index"].Visible end
					local row = ({ Achievements = "Practicing My Scales", Settings = "Music volume" })[page]
					return menu.Visible and menu.Listings:FindFirstChild(row)
				end, 3, page .. " shortcut")
			end
			tapKey(Enum.KeyCode.P)
			waitFor(function() return not overlay.Visible end, 2, "toggle Settings closed")
		end
		tapKey(Enum.KeyCode.P)
		waitFor(function()
			return overlay.Visible and menu.Listings:FindFirstChild("Music volume")
		end, 4, "settings")
		task.wait(0.3)
		local function clickAt(xy)
			input:SendMousePosition(xy)
			task.wait(0.07)
			input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)
			task.wait(0.07)
			input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
			task.wait(0.07)
		end
		-- A slider's 100% is a share of its channel's full level (client/HarborAudio): effects first.
		local Audio = require(p.PlayerScripts.Client.HarborAudio)
		assert(Audio.effectsScale > 1 and Audio.musicScale < 1, "effects sit over the music")
		local function level(key, value)
			return value / 100 * (if key == "MusicVolume" then Audio.musicScale else Audio.effectsScale)
		end
		local function adjust(row, value, key, group)
			local track = menu.Listings[row].Slider.Track
			local xy = track.AbsolutePosition
				+ track.AbsoluteSize * Vector2.new(value / 100, 0.5)
				+ game:GetService("GuiService"):GetGuiInset()
			clickAt(xy)
			waitFor(function()
				return p:GetAttribute(key) == value and math.abs(group.Volume - level(key, value)) < 0.02
			end, 2, row .. " slider")
		end
		assert(harbor["Coal break"].SoundGroup:IsDescendantOf(effectsChannel), "ore breaks follow the Sound effects setting")
		adjust("Music volume", 0, "MusicVolume", song.SoundGroup)
		assert(effectsChannel.Volume > 0.5, "music muted effects")
		adjust("Sound effects", 23, "SfxVolume", effectsChannel)
		assert(song.SoundGroup.Volume == 0, "effects changed music")
		adjust("Music volume", 55, "MusicVolume", song.SoundGroup)
		adjust("Sound effects", 80, "SfxVolume", effectsChannel)
		local function clickButton(button)
			clickAt(button.AbsolutePosition + button.AbsoluteSize * 0.5 + game.GuiService:GetGuiInset())
		end
		for _, channel in {
			{ "Music volume", "MusicMuted", "MusicVolume", song.SoundGroup },
			{ "Sound effects", "SfxMuted", "SfxVolume", effectsChannel },
		} do
			local row = menu.Listings[channel[1]]
			local button, track = row.Mute, row.Slider.Track
			local volume, tint = p:GetAttribute(channel[3]), track.Fill.BackgroundColor3
			clickButton(button)
			waitFor(function()
				return p:GetAttribute(channel[2]) and button["Mute slash"].Visible and not button.Waves.Visible
					and not row.Slider.Interactable and channel[4].Volume == 0
			end, 3, "mute " .. channel[1])
			assert(track.Fill.BackgroundColor3 ~= tint and not row.Slider.Selectable)
			clickButton(track)
			assert(p:GetAttribute(channel[3]) == volume and math.abs(track.Fill.Size.X.Scale - volume / 100) < 0.001)
			clickButton(button)
			waitFor(function()
				return not p:GetAttribute(channel[2]) and math.abs(channel[4].Volume - level(channel[3], volume)) < 0.001
					and row.Slider.Interactable and button.Waves.Visible and not button["Mute slash"].Visible
					and track.Fill.BackgroundColor3 == tint
			end, 3, "restore volume")
		end
		r:FireServer("closePage")
		waitFor(function()
			return not overlay.Visible
		end, 2, "animated close")
		local ringPoint = ring.AbsolutePosition + ring.AbsoluteSize * 0.5 + game.GuiService:GetGuiInset()
		input:SendMousePosition(ringPoint)
		waitFor(function()
			return ring["Interaction scale"].Scale > 1.02
		end, 2, "hover feedback")
		input:SendMouseButton(ringPoint, Enum.UserInputType.MouseButton1, true)
		waitFor(function()
			return ring["Interaction scale"].Scale < 0.98
		end, 2, "press feedback")
		input:SendMouseButton(ringPoint, Enum.UserInputType.MouseButton1, false)
		waitFor(function()
			return overlay.Visible
				and overlay["Skill map"].Visible
				and overlay["Skill map"]["Map header"].Summary.Text:find("0 / " .. require(rep.Shared.Expeditions).levelXP(2) .. " XP", 1, true)
		end, 3, "tap the level ring for exact XP")
		local map = overlay["Skill map"]
		local viewport = map["Map viewport"]
		local canvas = viewport.Branches
		assert(map["Map header"]["Skill point balance"].Count.Text == "0")
		assert(canvas.Reach["Skill state"].Symbol.Text == "1" and canvas.Focus["Skill state"].Padlock.Visible)
		assert(not ring["Skill points"].Visible and #canvas["Unlock lights"]:GetChildren() == 0)
		assert(canvas:FindFirstChild("Reach to Focus") and canvas:FindFirstChild("Lamp to Focus"))
		assert(canvas:FindFirstChild("Constellation") and canvas:FindFirstChild("HotSteel"))
		local before = canvas.AbsolutePosition
		local dragStart = viewport.AbsolutePosition
			+ viewport.AbsoluteSize * Vector2.new(0.55, 0.24)
			+ game.GuiService:GetGuiInset()
		input:SendMousePosition(dragStart)
		input:SendMouseButton(dragStart, Enum.UserInputType.MouseButton1, true)
		task.wait(0.08)
		input:SendMousePosition(dragStart + Vector2.new(70, 28))
		task.wait(0.12)
		input:SendMouseButton(dragStart + Vector2.new(70, 28), Enum.UserInputType.MouseButton1, false)
		waitFor(function()
			return (canvas.AbsolutePosition - before).Magnitude > 50
		end, 2, "drag skill tree")
		task.wait(0.15)
		local node = canvas.Reach
		clickAt(node.AbsolutePosition + node.AbsoluteSize * 0.5 + game.GuiService:GetGuiInset())
		waitFor(function()
			return map["Skill details"].Learn.Visible and map["Skill details"].Learn.Text == "Need 1 point"
		end, 2, "inspect skill")
		r:FireServer("closePage")
		waitFor(function()
			return not overlay.Visible
		end, 3, "leave skill tree")
		local hand = p.Character:FindFirstChild("RightHand") or p.Character:FindFirstChild("Right Arm")
		-- Inspect six surfaces, including an isolated block that can be viewed from every side.
		local painter = require(p.PlayerScripts.Client.Effects).new()
		local face = head.Position + Vector3.xAxis * 6
		local warm = Color3.fromRGB(255, 225, 169)
		painter:aim({ face })
		assert(not painter.faceLamp and not painter.preview:FindFirstChildWhichIsA("Light", true), "hover lit a block")
		local rim = painter.preview["Selected block"]:FindFirstChildOfClass("Beam")
		local idleBrightness = rim.Brightness
		painter:setMiningLight(face, 9, warm)
		assert(rim.Brightness < idleBrightness, "the working lamp takes visual priority over the mint outline")
		local source = painter.faceLamp
		assert(
			source.Enabled
				and source.Shadows
				and source.Range == 9
				and source.Color == warm
				and (painter.faceMount.WorldPosition - face).Magnitude < 0.01
		)
		painter:aim(nil)
		assert(source.Enabled and source.Color == warm, "outline changed the mining light")
		painter:setMiningLight(face + Vector3.one, 15, ores.byName.Emerald.color)
		assert(source == painter.faceLamp and source.Range == 15 and source.Color == ores.byName.Emerald.color)
		painter:setMiningLight(nil)
		assert(rim.Brightness == idleBrightness, "hover must restore the outline")
		assert(not source.Enabled)
		for i = 1, 6 do
			painter:oreLight(face + Vector3.xAxis * i, false)
		end
		assert(#painter.oreLights == 4)
		painter:clearOreLights()
		assert(#painter.oreLights == 0)
		local cube = Instance.new("Part")
		cube.Anchored, cube.Size, cube.Position, cube.Parent =
			true, Vector3.one * config.Cell, head.Position + Vector3.yAxis * 48, workspace
		cube:SetAttribute("OpenFaces", 63)
		painter:damage(cube, 0.15)
		local overlays = cube.Fractures:GetChildren()
		assert(#overlays == 6)
		for _, surface in overlays do
			local growing = 0
			for _, line in surface:GetChildren() do
				if line.Visible and line.Name == "Vein" then
					growing += 1
				end
			end
			assert(
				growing == 3 and not surface.AlwaysOnTop and surface.ZOffset == 0 and surface.Adornee == cube,
				"early cracks did not radiate together"
			)
		end
		painter:damage(cube, 1)
		for _, surface in overlays do
			local visible = 0
			for _, line in surface:GetChildren() do
				if line.Visible then
					visible += 1
				end
			end
			assert(visible >= 48)
		end
		cube:Destroy()
		for _, surface in overlays do
			assert(not surface.Parent, "orphan crack")
		end
		painter:clearDamage()
		painter.faceMount:Destroy()
		painter.preview:Destroy()
		painter.sparkOrigin:Destroy()
		local function visibleOre(name)
			for _, part in workspace.CitrineCove.MineBlocks:GetChildren() do
				if part.Name ~= name or (part.Position - head.Position).Magnitude > 36 then
					continue
				end
				for _, normal in { Vector3.zAxis, Vector3.yAxis, Vector3.xAxis, -Vector3.xAxis, -Vector3.zAxis } do
					local half = part.Size * 0.5
					local at = config.blockCenter(origin, part.Position + normal * half, normal)
					if pattern.visiblePart(head.Position, at, normal, params) == part then
						return at, normal
					end
				end
			end
		end
		-- Drill the two starter shafts through the real cut protocol before aiming at ore.
		for _, x in { -0.5, 0.5, -1.5, 1.5 } do
			for _, y in (if math.abs(x) == 0.5 then { -0.5, -1.5 } else { -0.5 }) do
				local at = origin + Vector3.new(x, y, -2.5) * config.Cell
				local used = p:GetAttribute("Used")
				local floor = workspace.CitrineCove.MineBlocks:GetChildren()
				local material
				for _, block in floor do
					if block:IsA("BasePart") and (block.Position - at).Magnitude < 0.02 then material = ores.byName[block.Name]; break end
				end
				if not material then
					local nearest, distance = nil, math.huge
					for _, block in floor do
						if block:IsA("BasePart") and (block.Position - at).Magnitude < distance then
							nearest, distance = block, (block.Position - at).Magnitude
						end
					end
					error(string.format("visible block to drill in the starter shafts at %s (%d blocks shown; nearest %s %.1f studs off; mined %s, used %s)",
						tostring((at - origin) / config.Cell), #floor, if nearest then nearest.Name else "none", distance,
						tostring(p:GetAttribute("Mined")), tostring(used)))
				end
				n.Swing:FireServer(true, at, Vector3.yAxis)
				task.wait(ores.cutTime(require(game.ReplicatedStorage.Shared.Upgrades).swing[1], material) + 0.18)
				n.Mine:FireServer(at, Vector3.yAxis, 1, 1)
				waitFor(function()
					return p:GetAttribute("Used") == used + 1
				end, 3, "shaft block awarded")
			end
		end
		local startingHaul = p:GetAttribute("Used")
		local aim, aimNormal = visibleOre("Coal")
		assert(aim, "expected visible coal in the test field")
		camera.CameraType = Enum.CameraType.Scriptable
		local root = p.Character.HumanoidRootPart
		local eye = root.Position + Vector3.yAxis * math.min(1.3, root.Size.Y * 0.6)
		local face = aim + aimNormal * (config.Cell / 2)
		local intoWall = CFrame.lookAt(face - aimNormal * 1.5, eye)
		local render = game:GetService("RunService")
		local attempted = false
		render:BindToRenderStep("Test wall camera", Enum.RenderPriority.Camera.Value + 1, function()
			camera.CFrame = intoWall
			attempted = true
		end)
		waitFor(function()
			return attempted and (camera.CFrame.Position - face):Dot(aimNormal) > 0.15
		end, 3, "camera clipped through an exposed face")
		render:UnbindFromRenderStep("Test wall camera")
		camera.CFrame = CFrame.lookAt(head.Position, aim + aimNormal * (config.Cell / 2))
		local xy = camera.ViewportSize * 0.5
		input:SendMousePosition(xy)
		local meter = gui.SafeArea.HUD.Feedback["Mining progress"]
		local function outlined()
			local marker = workspace.MiningSelection:FindFirstChild("Selected block")
			return marker and (marker.Position - aim).Magnitude <= 0.02
		end
		p:SetAttribute("SkillFocus", true)
		waitFor(outlined, 4, "depth-tested borders on the selected cell")
		assert(not workspace.Terrain:FindFirstChild("Face lantern"), "hover activated Face Lantern")
		local selection = workspace.MiningSelection["Selected block"]
		assert(not selection:FindFirstChildWhichIsA("Light", true))
		assert(selection.Transparency == 1 and not selection.CanQuery and not selection.CanCollide)
		local corners, edges = 0, 0
		local neighbors = {}
		for _, item in selection:GetChildren() do
			if item:IsA("Attachment") then
				corners += 1
			else
				assert(item:IsA("Beam") and item.LightInfluence == 0 and item.LightEmission > 0 and item.ZOffset == 0)
				local a, b = item.Attachment0, item.Attachment1
				assert(a.Parent == selection and b.Parent == selection)
				neighbors[a], neighbors[b] = neighbors[a] or {}, neighbors[b] or {}
				assert(not table.find(neighbors[a], b), "duplicate visible edge")
				table.insert(neighbors[a], b)
				table.insert(neighbors[b], a)
				edges += 1
			end
		end
		assert(corners == 8 and edges == 12, "a single glowing outline")
		for _, adjacent in neighbors do
			assert(#adjacent == 3, "disconnected corner")
		end
		local cursor = p.PlayerGui.MiningAim["Mining cursor"]
		assert(cursor.Visible and not cursor["No entry"].Visible, "mineable cursor")
		p:SetAttribute("Used", p:GetAttribute("PackSlots"))
		waitFor(function() return cursor.Visible and cursor["No entry"].Visible end, 2, "full bag uses blocked cursor")
		input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)
		task.wait(0.2)
		assert(not meter.Visible and not workspace.Terrain:FindFirstChild("Face lantern"))
		input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
		p:SetAttribute("Used", startingHaul)
		waitFor(function() return cursor.Visible and not cursor["No entry"].Visible end, 2, "bag with room restores pick cursor")
		assert(game:GetService("StarterPlayer").LoadCharacterAppearance, "account appearance disabled")
		assert(
			not p.PlayerGui:FindFirstChild("Inside rock") and p.Character:FindFirstChild("Head clearance", true),
			"head collision guard"
		)
		local pick = p.Character["Harbor pick"]
		local palm = hand:FindFirstChild("RightGripAttachment")
		local function gripError()
			local expected = if palm
				then palm.WorldPosition
				else hand.CFrame:PointToWorldSpace(Vector3.new(0, -hand.Size.Y * 0.4, 0))
			return (pick["Grip tape"].Position - expected).Magnitude
		end
		-- Measure the arm's arc relative to the torso across avatar sizes and idle poses.
		local arm = p.Character:FindFirstChild("RightUpperArm") or hand
		local torso = p.Character:FindFirstChild("UpperTorso") or p.Character.Torso
		local function armPose()
			return torso.CFrame:ToObjectSpace(arm.CFrame).Rotation
		end
		local idlePose = armPose()
		local function swingAngle()
			local _, angle = idlePose:ToObjectSpace(armPose()):ToAxisAngle()
			return math.deg(angle)
		end
		assert(gripError() < 0.035, "idle hand grip")
		r:FireServer("renewalNotice")
		waitFor(function()
			for _, label in meter.Parent:GetChildren() do
				if label:IsA("TextLabel") and label.Text == "Mine renews in 30 seconds" then
					return true
				end
			end
			return false
		end, 3, "mining notice")
		input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)
		waitFor(function()
			return meter.Visible and meter.Charge.Size.X.Scale > 0.1 and swingAngle() > 60
		end, 3, "raised pick and progress")
		local barGap = meter.AbsolutePosition.Y - (cursor.AbsolutePosition.Y + cursor.AbsoluteSize.Y)
		assert(barGap >= 4 and barGap <= 16, "expected the progress bar just below the animated pick, gap " .. barGap)
		local mount = workspace.Terrain:FindFirstChild("Face lantern")
		local lamp = mount and mount:FindFirstChildOfClass("PointLight")
		assert(lamp and lamp.Enabled and lamp.Color == warm and lamp.Range == 9, "active cut is missing its warm light")
		local firstContact = mount.WorldPosition
		input:SendMousePosition(xy + Vector2.new(6, 0))
		waitFor(function()
			return lamp.Enabled and (mount.WorldPosition - firstContact).Magnitude > 0.015
		end, 2, "lantern follows the pick across the face")
		local mouse = game.UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		local contact = workspace:Raycast(ray.Origin, ray.Direction * 64, params)
		assert(
			contact and (mount.WorldPosition - contact.Position - contact.Normal * 0.45).Magnitude < 0.1,
			"lamp missed the struck face"
		)
		assert(workspace.CitrineCove.MineBlocks:FindFirstChild("Fractures", true) ~= nil, "visible impact cracks")
		local impact = root:WaitForChild("Pick impact", 2)
		assert(impact and impact.SoundId == harbor["Coal break"].SoundId)
		input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
		waitFor(function()
			return not meter.Visible and swingAngle() < 20
		end, 3, "cancelled swing")
		assert(not lamp.Enabled and outlined(), "release must extinguish the lamp while keeping the border")
		assert(p:GetAttribute("Used") == startingHaul, "early release spent a block")
		p:SetAttribute("SkillFocusII", true)
		p:SetAttribute("SkillLongbeam", true)
		p:SetAttribute("FoundCoal", true)
		local hitCount = 0
		local hits = impact.Played:Connect(function() hitCount += 1 end)
		input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)
		local coalTint = ores.byName.Coal.color:Lerp(Color3.new(1, 1, 1), 0.35)
		waitFor(function()
			return lamp.Enabled and lamp.Color == coalTint and lamp.Range == 15
		end, 2, "Prism Lens ore tint and Wide Beam range during a cut")
		local peaks, high, maxGap, replicated = 0, false, 0, false
		local deadline = os.clock() + 3
		repeat
			game:GetService("RunService").PostSimulation:Wait()
			maxGap = math.max(maxGap, gripError())
			replicated = replicated
				or (p.Character:GetAttribute("MiningSwing") ~= nil and p.Character:GetAttribute("MiningOre") == "Coal")
			local angle = swingAngle()
			if not high and angle > 85 then
				high = true
				peaks += 1
			elseif high and angle < 55 then
				high = false
			end
		until p:GetAttribute("Used") > startingHaul or os.clock() > deadline
		input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
		assert(p:GetAttribute("Used") == startingHaul + 1, "completed cut")
		hits:Disconnect()
		assert(hitCount >= 2, "expected repeated digging sounds during the cut")
		-- The block breaks on this client at its last crack, and a held button goes straight on to the
		-- next block (the rock behind stands in until the server builds it), so the lamp and cracks are
		-- the next cut's until the release lands, a frame later.
		waitFor(function()
			return not lamp.Enabled and not workspace.CitrineCove.MineBlocks:FindFirstChild("Fractures", true)
		end, 1, "completed cut left its lamp on or its cracks")
		assert(peaks >= 2, "expected repeated swings during the first cut, saw " .. peaks)
		assert(maxGap < 0.035, "grip drift: " .. maxGap)
		assert(replicated, "swing start was not replicated")
		waitFor(function()
			return not p.Character:GetAttribute("MiningSwing")
		end, 3, "replicated swing release")
		local popup
		waitFor(function()
			popup = workspace.Terrain:FindFirstChild("Ore find")
			return popup and popup:FindFirstChild("Ore popup") and popup["Ore popup"]:FindFirstChild("Purity")
		end, 2, "world ore popup")
		assert(
			(popup.WorldPosition - (aim + aimNormal * (config.Cell / 2))).Magnitude < 0.02
				and popup["Ore popup"].TextLabel.Text == "+1 Coal"
				and popup["Ore popup"].Purity.Text:find("%d+%% pure"),
			"popup location and label"
		)
		waitFor(function()
			return not popup.Parent
		end, 2, "popup fades out")
		local copper, copperNormal = visibleOre("Copper")
		assert(copper, "visible locked copper")
		camera.CFrame = CFrame.lookAt(head.Position, copper + copperNormal * (config.Cell / 2))
		waitFor(function()
			return cursor.Visible and cursor["No entry"].Visible
		end, 5, "locked copper cursor")
		local collected = p:GetAttribute("Used")
		input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)
		task.wait(0.85)
		do
			-- The reason shows where the player is aiming, and grows there.
			local reason = safe.HUD.Blocked
			local middle = reason.AbsolutePosition + reason.AbsoluteSize / 2
			assert(reason.Visible and reason.ContentText:find("Needs Power 2!") and not safe.HUD.Feedback.Visible, "no reason shown for a locked block")
			assert((middle - (cursor.AbsolutePosition + cursor.AbsoluteSize / 2)).Magnitude < 190, "the reason left the cursor")
		end
		assert(not lamp.Enabled, "locked ore lit up while holding mine")
		input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
		assert(
			p:GetAttribute("Used") == collected
				and not meter.Visible
				and not workspace.CitrineCove.MineBlocks:FindFirstChild("Fractures", true),
			"locked ore started a cut"
		)
		local at = aim - Vector3.zAxis * config.Cell
		r:FireServer("walk")
		waitFor(function()
			return not root.Anchored
		end, 3, "walking enabled")
		p.Character.Humanoid:MoveTo(aim)
		waitFor(function()
			return (root.Position - aim).Magnitude < 1.8
		end, 6, "enter the shaft mined from above")
		local hit = workspace:Raycast(head.Position, at - head.Position, params)
		assert(hit and hit.Instance.Position == at and hit.Instance.Name == "Stone", "underground workface")
		local target = hit.Instance
		n.Swing:FireServer(true, at, Vector3.zAxis)
		task.wait(ores.cutTime(require(game.ReplicatedStorage.Shared.Upgrades).swing[1], ores.byName[target.Name]) + 0.15)
		n.Mine:FireServer(at, Vector3.zAxis, 1, 1)
		waitFor(function()
			return not target.Parent
		end, 3, "single block doorway")
		p.Character.Humanoid:MoveTo(at)
		waitFor(function()
			return (root.Position - at).Magnitude < 1.8
		end, 5, "avatar fits one six-stud cut")
		visit("Sell", false)
		r:FireServer("openPage", "Sell")
		waitFor(function() return overlay.Visible and menu.Listings:FindFirstChild("Stone") end, 3, "sell controls")
		task.wait(0.3)
		do
			local row = menu.Listings.Dirt
			assert(p:GetAttribute("HeldDirt") == 4, "four dirt from the starter shafts")
			local worth = p:GetAttribute("BagValue")
			local gold = p:GetAttribute("Gold")
			waitFor(function() return row["Sell quantity"].Text == "Sell 1 Dirt\n+1 gold" and row.More.Interactable end, 2, "default sell one")
			clickButton(row["Select stack"])
			assert(row["Sell quantity"].Text == "Sell 4 Dirt\n+4 gold" and row["Unit price"].ContentText:find("0 left after sale"))
			assert(p:GetAttribute("HeldDirt") == 4 and p:GetAttribute("Gold") == gold, "selection must only preview")
			local track = row.Slider.Track
			local start = track.AbsolutePosition + Vector2.new(0, track.AbsoluteSize.Y / 2) + game.GuiService:GetGuiInset()
			local target = start + Vector2.new(track.AbsoluteSize.X * 2 / 3, 0)
			input:SendMousePosition(start)
			input:SendMouseButton(start, Enum.UserInputType.MouseButton1, true)
			task.wait(0.07)
			input:SendMousePosition(target)
			task.wait(0.07)
			input:SendMouseButton(target, Enum.UserInputType.MouseButton1, false)
			waitFor(function() return row["Sell quantity"].Text == "Sell 3 Dirt\n+3 gold" and row["Unit price"].ContentText:find("1 left after sale") end, 2, "quantity drag preview")
			clickButton(row.Fewer)
			assert(row["Sell quantity"].Text == "Sell 2 Dirt\n+2 gold" and p:GetAttribute("Gold") == gold)
			clickButton(row["Sell quantity"])
			waitFor(function()
				return p:GetAttribute("HeldDirt") == 2 and p:GetAttribute("Gold") == gold + 2 and row["Sell quantity"].Text == "Sell 1 Dirt\n+1 gold"
			end, 3, "sell two and reset quantity")
			assert(menu.Status["Sell all"].ContentText == string.format("Sell all  +%d G", worth - 2))
			task.wait(0.25)
			clickButton(menu.Status["Sell all"])
			waitFor(function()
				return p:GetAttribute("Used") == 0 and p:GetAttribute("Gold") == gold + worth and not menu.Status["Sell all"].Interactable
			end, 3, "sell entire pack from menu")
		end
		do
			r:FireServer("openPage", "Settings")
			waitFor(function() return menu.Listings:FindFirstChild("Reset progress") end, 3, "reset option")
			task.wait(0.3)
			local guide = menu.Listings["First expedition"].Action
			menu.Listings.CanvasPosition = Vector2.new(0, menu.Listings.AbsoluteCanvasSize.Y)
			task.wait(.18)
			clickButton(guide)
			waitFor(function() return p:GetAttribute("ExpeditionStep") == "Skipped" and not guide.Interactable end, 3, "skip expedition")
			menu.Listings.CanvasPosition = Vector2.zero
			task.wait(.18)
			local row = menu.Listings["Reset progress"]
			local gold = p:GetAttribute("Gold")
			assert(gold > 0 and not row.Erase.Visible)
			clickButton(row.Review)
			assert(row.Erase.Visible and row.Review.Text == "Cancel" and p:GetAttribute("Gold") == gold)
			clickButton(row.Review)
			assert(not row.Erase.Visible and p:GetAttribute("Gold") == gold, "cancel kept the miner")
			clickButton(menu.Listings["Sound effects"].Mute)
			clickButton(row.Review)
			clickButton(row.Erase)
			waitFor(function()
				return p:GetAttribute("Gold") == 0 and p:GetAttribute("Mined") == 0 and p:GetAttribute("ProgressResets") == 1
					and (root.Position - n:GetAttribute("Landing")).Magnitude < 8
			end, 5, "confirmed reset returns a fresh miner to spawn")
			assert(p:GetAttribute("MiningXP") == 0 and not p:GetAttribute("FoundCoal") and p:GetAttribute("Level") == 1)
			assert(p:GetAttribute("ExpeditionStep") == "Dig" and p:GetAttribute("IntroSeen"))
			assert(p:GetAttribute("SfxMuted") and p:GetAttribute("SfxVolume") == 80 and not row.Erase.Visible)
			assert(menu.Listings["Sound effects"].Mute["Mute slash"].Visible)
			local replay = menu.Listings["Where the Stars Took Root"].Action
			menu.Listings.CanvasPosition = Vector2.new(0,menu.Listings.AbsoluteCanvasSize.Y)
			task.wait(.2)
			clickButton(replay)
			local subs = p.PlayerGui:WaitForChild("Mine subtitles",3)
			assert(subs and not gui.SafeArea.Visible and p:GetAttribute("IntroSeen"), "returning miner can replay")
			clickButton(subs.Skip)
			waitFor(function() return not subs.Parent and gui.SafeArea.Visible end,2,"on-screen skip restores play")
			assert(p:GetAttribute("ExpeditionStep")=="Dig" and p:GetAttribute("ProgressResets")==1)
		end
		return string.format(
			"reset controls, mute icons, %d swings in one cut, grip error %.4f studs, early release",
			peaks,
			maxGap
		)
	end
	local gameRay = RaycastParams.new()
	gameRay.FilterDescendantsInstances = { p.Character }
	local normals = { Vector3.yAxis, Vector3.zAxis, Vector3.xAxis, -Vector3.xAxis, -Vector3.zAxis, -Vector3.yAxis }
	local function dig(count)
		-- Two miners deplete the same gallery. Re-aim at an exposed face each cut,
		-- including the sides and the floor that open up behind the original wall.
		local eye = head.Position
		local best, side, material, score = nil, nil, nil, math.huge
		for _, brick in workspace.CitrineCove.MineBlocks:GetChildren() do
			local ore = ores.byName[brick.Name]
			if not ore or ore.hardness > 1 then
				continue
			end
			local half = brick.Size * 0.5
			local near = (eye - brick.Position):Max(-half + Vector3.one * 0.01):Min(half - Vector3.one * 0.01)
			for _, normal in normals do
				local face = brick.Position + near * (Vector3.one - normal:Abs()) + half * normal
				local center = config.blockCenter(origin, face, normal)
				local distance = (eye - center).Magnitude
				local priority = distance - (if not discovered and not ore.host then 35 else 0)
				if
					distance <= config.Reach + 2
					and priority < score
					and pattern.visiblePart(eye, center, normal, gameRay) == brick
				then
					best, side, material, score = center, normal, ore, priority
				end
			end
		end
		if not best then
			return
		end
		n.Swing:FireServer(true, best, side)
		task.wait(ores.cutTime(require(game.ReplicatedStorage.Shared.Upgrades).swing[1], material) + 0.05)
		n.Mine:FireServer(best, side, count, 2 ^ count - 1)
		n.Swing:FireServer(false)
	end
	local starterSlots = p:GetAttribute("PackSlots")
	assert(starterSlots == 8, "the first pack introduces a short trip")
	for i = 1, 650 do
		dig(1)
		if p:GetAttribute("Used") == starterSlots then
			break
		end
		task.wait(0.12)
	end
	assert(p:GetAttribute("Used") == starterSlots, "starter pack incomplete: " .. tostring(p:GetAttribute("Used")))
	assert(p:GetAttribute("ExpeditionStep") == "Sell", "a full starter pack must always lead to sale")
	local spotlight = waitFor(function()
		local layer = safe:FindFirstChild("Surface spotlight")
		return layer and layer.Visible and layer
	end, 3, "focus Surface when the starter pack fills")
	-- The guide's arrow to a counter (its label and its trail) stays up while the miner is in the mine.
	local function arrowTo(key, what)
		waitFor(function()
			local anchor = workspace.Terrain:FindFirstChild("First expedition waypoint")
			local pin = anchor and anchor:FindFirstChild("Destination")
			local at = n:GetAttribute(key .. "Position")
			local trail = workspace.Terrain:FindFirstChild("Guide line", true)
			return pin and pin.Enabled and at and (anchor.WorldPosition - at).Magnitude < 6 and trail and trail.Enabled
		end, 3, what)
	end
	arrowTo("Sell", "the arrow to Sell stays up in the mine")
	for _, side in { "Top", "Bottom", "Left", "Right" } do
		assert(not spotlight[side].Active, "the shade must leave Surface usable")
		assert(spotlight[side].BackgroundTransparency <= 0.15, "on the first trip all but Surface goes nearly black")
	end
	assert(spotlight["Return arrow"].Visible and safe.HUD.Location.Surface.Interactable)
	local value = p:GetAttribute("BagValue")
	assert(value >= starterSlots, "material valuation")
	local purity = require(rep.Shared.OrePurity)
	local quantity, total, earnedXP = 0, 0, 0
	for _, ore in ores.list do
		local held = p:GetAttribute("Held" .. ore.name)
		if held > 0 then
			assert(
				gui.SafeArea.HUD.Haul.Rows[ore.name].Visible and gui.SafeArea.HUD.Haul.Rows[ore.name].Quantity.Text == "×" .. held,
				"live haul row"
			)
		end
		quantity += held
		total += purity.quote(ore, held, purity.decode(p:GetAttribute("Grades" .. ore.name)), held, p:GetAttribute("SkillBroker"))
		earnedXP += held * ore.xp
	end
	assert(quantity == starterSlots and total == value, "pack quantities and value")
	assert(p:GetAttribute("MiningXP") == earnedXP, "XP from each material in the first haul")
	local level = require(rep.Shared.Expeditions).level(earnedXP)
	assert(p:GetAttribute("Level") == level and controls.Equipment.Power.Visible, "level and equipment HUD")
	n.Action:FireServer("Sell")
	task.wait(0.4)
	assert(p:GetAttribute("Used") == starterSlots and p:GetAttribute("Gold") == 0, "exchange must require a visit")
	visit("Sell", false)
	waitFor(function() return not spotlight.Visible end, 3, "release the Surface spotlight at the exchange")
	local sellPrompt = counters.Sell.Service
	-- At the counters nobody is offered a fling (GameConfig.FlingFreeRadius).
	task.wait(0.4)
	for _, other in game.Players:GetPlayers() do
		local fling = other ~= p and other.Character and other.Character:FindFirstChild("Fling prompt", true)
		assert(not (fling and fling.Enabled), "a fling offered at the Sell counter")
	end
	-- The first sale is one tap: no hold and no menu, the whole pack sold at once (Client.PadAura).
	waitFor(function()
		return sellPrompt.HoldDuration == 0 and sellPrompt.ActionText == "Sell pack"
			and sellPrompt.ObjectText:find("+" .. value .. " G", 1, true) ~= nil
	end, 2, "the first sale is one tap")
	task.wait(0.25)
	sellPrompt:InputHoldBegin()
	task.wait(0.08)
	sellPrompt:InputHoldEnd()
	local saleGold = value
	waitFor(function()
		return p:GetAttribute("Used") == 0 and p:GetAttribute("Gold") == saleGold and safe:FindFirstChild("Sale receipt")
	end, 4, "one tap sells the whole first pack")
	assert(not overlay.Visible, "the first sale opens no menu")
	-- The step can reach this client a moment after the gold.
	waitFor(function() return p:GetAttribute("ExpeditionStep") == "Upgrade" end, 2,
		"sale advanced the expedition")
	-- From then on a tap opens the menu and a hold sells the pack.
	waitFor(function()
		return sellPrompt.HoldDuration > 0 and sellPrompt.ActionText == "Tap to choose ores"
	end, 2, "after the first sale the prompt holds to sell")
	task.wait(0.25)
	sellPrompt:InputHoldBegin()
	task.wait(0.08)
	sellPrompt:InputHoldEnd()
	waitFor(function()
		return overlay.Visible and menu.Status:FindFirstChild("Sell all") and not sellPrompt.Enabled
	end, 4, "tap opens sell menu")
	expectGuideArrow(menu.Marquee.Close)
	r:FireServer("closePage")
	waitFor(function() return not overlay.Visible and sellPrompt.Enabled end, 3, "return to sell prompt")
	-- Back down the mine with the gold for the upgrade but without buying it: Surface is spotlit
	-- again, this time for the workshop.
	r:FireServer("position")
	waitFor(function()
		if not (spotlight.Visible and (p.Character.Head.Position - origin).Z < 0) then return false end
		for _, item in spotlight:GetDescendants() do
			if item:IsA("TextLabel") and item.Text == "Your upgrade is ready" then return true end
		end
		return false
	end, 5, "spotlight Surface in the mine while the upgrade is unbought")
	-- ...and the guide's arrow still points at the Upgrades pad.
	arrowTo("Shop", "the arrow to Upgrades stays up in the mine")
	n.Action:FireServer("Buy", "Capacity")
	task.wait(0.4)
	assert(p:GetAttribute("Capacity") == 1 and p:GetAttribute("Gold") == saleGold, "workshop must require a visit")
	visit("Supplies", true)
	waitFor(function()
		local card = overlay:FindFirstChild("Field Supplies")
		return card and card.Visible and card.Body.Survey.Supplies:FindFirstChild("Survey flare")
	end, 3, "Field Supplies")
	assert(not menu.Listings:FindFirstChild("Coal") and not menu.Listings:FindFirstChild("Copper"))
	n.Action:FireServer("Supply", "Coal")
	task.wait(0.3)
	assert(p:GetAttribute("HeldCoal") == 0 and p:GetAttribute("Gold") == saleGold)
	visit("Gear", true)
	for key, price in { Pickaxe = 8, Capacity = 8 } do
		waitFor(function()
			local gear = menu.Listings:FindFirstChild(key)
			local affordable = saleGold >= price
			return gear and gear.Requirements.ContentText == (if affordable then price .. " G" else saleGold .. " / " .. price .. " G")
				and gear.Action.Interactable and (if affordable then gear.Action.Text == "Upgrade" else gear.Action.Text:sub(1, 5) == "Need ")
		end, 3, "correct cost of " .. key .. " after selling")
	end
	do
		local upgrades = require(rep.Shared.Upgrades)
		for gold, key in { [0] = "Power", [7] = "Power", [8] = "Power", [29] = "Power", [30] = "Power" } do
			local suggested, price = upgrades.onboardingPick(gold)
			assert(suggested == key and price == upgrades.price(key, 1))
		end
		local pick = upgrades.onboardingPick(saleGold)
		-- The Workshop's rows go by their labels: the Pickaxe (Power) and Capacity.
		local rows = { Power = "Pickaxe", Capacity = "Capacity" }
		expectGuideArrow(menu.Listings[rows[pick]].Action)
		local other = if pick == "Power" then "Capacity" else "Pickaxe"
		assert(not menu.Listings[other].Action:FindFirstChild("Guide highlight"), "only one upgrade cue at a time")
	end
	-- The guide points at the Copper Pick; this miner buys the Backpack instead (the rest of the test
	-- wants the bigger pack), which completes the step just the same.
	n.Action:FireServer("Buy", "Capacity")
	waitFor(function()
		return p:GetAttribute("Capacity") == 2 and p:GetAttribute("PackSlots") == 16 and p:GetAttribute("Gold") == saleGold - 8
	end, 5, "buy backpack with sale gold alone")
	assert(p:GetAttribute("Used") == 0)
	assert(kit["Field pack"].Size.Magnitude > packSize.Magnitude, "pack grew after capacity upgrade")
	assert(p:GetAttribute("ExpeditionStep") == "Return", "any workshop upgrade counts")
	expectGuideArrow(menu.Marquee.Close)
	r:FireServer("position")
	waitFor(function()
		return (p.Character.Head.Position - origin).Z < 0 and not overlay.Visible
	end, 5, "leave workshop")
	for i = 1, 6 do
		dig(2)
		task.wait(0.12)
	end
	assert(p:GetAttribute("Used") == 0, "multi-block request was accepted")
	local upgradeSlots = p:GetAttribute("PackSlots")
	local secondSale = 0
	for i = 1, 100 do
		if p:GetAttribute("Mined") == 40 then break end
		if p:GetAttribute("Used") == upgradeSlots then
			-- Past the first expedition a full pack still gets the arrow and its words by Surface, without
			-- darkening the screen.
			local step = p:GetAttribute("ExpeditionStep")
			if step ~= "Dig" and step ~= "Ore" and step ~= "Sell" and step ~= "Upgrade" and step ~= "Return" then
				waitFor(function()
					if not spotlight.Visible or spotlight.Top.BackgroundTransparency < 1 then return false end
					for _, item in spotlight:GetDescendants() do
						if item:IsA("TextLabel") and string.find(item.Text, "Backpack full", 1, true) then return true end
					end
					return false
				end, 3, "point at Surface when the pack fills after the first expedition")
				print("MINING_PLAYTEST full pack cue after the expedition: " .. tostring(step))
			end
			-- What the sale actually paid (the pack's shown value can lag its last block by a moment).
			local before = p:GetAttribute("Gold")
			if secondSale == 0 then
				-- The first full pack after the first trip goes through the menu: a tap opens it, part
				-- of a stack sells, then the rest of the stack, then everything.
				visit("Sell", false)
				local sellPrompt = counters.Sell.Service
				task.wait(0.25)
				sellPrompt:InputHoldBegin()
				task.wait(0.08)
				sellPrompt:InputHoldEnd()
				waitFor(function()
					return overlay.Visible and menu.Status["Sell all"].Interactable and not sellPrompt.Enabled
				end, 4, "a tap opens the sell menu")
				assert(p:GetAttribute("Used") == upgradeSlots and p:GetAttribute("Gold") == before, "a tap must not sell the pack")
				local selected
				for _, ore in ores.list do
					if ore.host and p:GetAttribute("Held" .. ore.name) > 1 then
						selected = ore
						break
					end
				end
				local row = menu.Listings[selected.name]
				local initial = p:GetAttribute("Held" .. selected.name)
				assert(row.Visible and row["Sell quantity"].Interactable and row["Select stack"].Interactable)
				assert(row.Stock.RichText and row.Stock.Text:find("×" .. initial .. "</font>", 1, true))
				assert(row["Unit price"].Text:lower():find('<font color="#ffd14c">' .. selected.value .. " g each</font>", 1, true))
				assert(not row["Unit price"].ContentText:find("needs", 1, true), "sell counter reserves ore for gear")
				local portion = math.min(initial - 1, 3)
				n.Action:FireServer("Sell", selected.name, portion)
				waitFor(function()
					return p:GetAttribute("Used") == upgradeSlots - portion and p:GetAttribute("Gold") == before + selected.value * portion
				end, 3, "sell chosen quantity")
				task.wait(0.22)
				n.Action:FireServer("Sell", selected.name, "Stack")
				waitFor(function()
					return p:GetAttribute("Used") == upgradeSlots - initial and not row["Select stack"].Interactable
				end, 3, "sell one material")
				assert(p:GetAttribute("Gold") == before + selected.value * initial and overlay.Visible)
				task.wait(0.25)
				n.Action:FireServer("Sell")
				waitFor(function() return p:GetAttribute("Used") == 0 end, 3, "sell the entire remaining haul")
				r:FireServer("closePage")
				waitFor(function() return not overlay.Visible and sellPrompt.Enabled end, 3, "back to the sell prompt")
			else
				visit("Sell", true)
			end
			waitFor(function() return p:GetAttribute("Used") == 0 and p:GetAttribute("Gold") > before end, 5, "sell the full upgraded pack")
			secondSale = p:GetAttribute("Gold") - before
			r:FireServer("position")
			waitFor(function() return (p.Character.Head.Position - origin).Z < 0 and not overlay.Visible end, 5, "back to mine")
		end
		dig(1)
		task.wait(0.14)
	end
	assert(secondSale > 0 and p:GetAttribute("Used") == 40 - starterSlots - upgradeSlots, "second and third mining trips")
	assert(p:GetAttribute("ExpeditionStep") == "Done", "new gear tested in the field")
	assert(discovered and p:GetAttribute("Found" .. discovered) and p:GetAttribute("Mined") == 40, "ore discovery and lifetime blocks")
	n.Action:FireServer("Job", 2)
	n.Action:FireServer("Job", 1)
	waitFor(function()
		return p:GetAttribute("Jobs") == 2 and p:GetAttribute("ClaimedJobs") == 3
	end, 5, "two eligible jobs claimed back to back in reverse order")
	-- A crate can hold gold (a Gold Pouch, Sack or Chest), so whatever it paid is counted below.
	local crateGold = 0
	do
		local gold = p:GetAttribute("Gold")
		local Bonuses = require(rep.Shared.Bonuses)
		local function held(id)
			return ((Bonuses.decode(p:GetAttribute("Collection")) or {}).items or {})[id] or 0
		end
		r:FireServer("openPage", "Daily")
		waitFor(function() return overlay.Rewards.Visible end, 4, "daily rewards")
		n.Action:FireServer("Stamp")
		waitFor(function()
			return p:GetAttribute("StampCount") == 1 and held("WelcomeGeode") == 1 and overlay.Rewards.Body.Daily["Day 1"].Collected.Visible
		end, 4, "day 1 gives the Welcome Crate")
		n.Action:FireServer("Stamp")
		task.wait(0.4)
		assert(p:GetAttribute("StampCount") == 1 and held("WelcomeGeode") == 1 and p:GetAttribute("Gold") == gold, "a day was claimed twice")
		-- A crate won from the daily card offers to open it now, like a bought one. Put it away.
		local checkoutGui = p.PlayerGui:WaitForChild("Checkout", 4)
		waitFor(function()
			if not checkoutGui.Enabled then return false end
			for _, label in checkoutGui:GetDescendants() do
				if label:IsA("TextLabel") and label.Text == "Open it now" and label.Visible then return true end
			end
			return false
		end, 4, "a won crate offers to open now")
		checkoutGui.Enabled = false
		-- A crate bought (free while playtesting) goes to the inventory unopened, then opens with a reel.
		n.Action:FireServer("BuyProduct", "Crate1")
		waitFor(function() return held("StarfallGeode") >= 1 end, 4, "a bought crate waits in the inventory")
		local beforeCrate = p:GetAttribute("Gold")
		n.Action:FireServer("OpenGeode", "Starfall")
		local reveal = p.PlayerGui:WaitForChild("GeodeReveal")
		-- A reel of rewards scrolls past the marker first, then the reward card opens.
		waitFor(function()
			return reveal.Enabled and reveal.Stage.Reel.Visible and #reveal.Stage.Reel.Clip.Strip:GetChildren() >= 8
		end, 4, "the crate reel spins")
		waitFor(function()
			return reveal.Enabled and reveal.Stage.Caption.Text == "STARFALL CRATE" and reveal.Stage.Reward.Visible
				and not reveal.Stage.Reel.Visible
		end, 9, "the Starfall Crate opens")
		assert(reveal.Stage.Reward["Reward name"].Text ~= "" and held("StarfallGeode") == 0, "the crate gave its reward")
		task.wait(0.3)
		crateGold = p:GetAttribute("Gold") - beforeCrate
		-- Every effect can be worn while playtesting.
		n.Action:FireServer("Wear", "trail", "Comet")
		waitFor(function() return p:GetAttribute("Trail") == "Comet" end, 3, "wear the Comet Trail")
		reveal.Enabled = false
	end
	r:FireServer("openPage", "Book")
	waitFor(function()
		return p:GetAttribute("SeenBookDirt") and overlay["Ore index"].Body.Collection.Ores.Dirt.Notification.Visible
	end, 5, "reading a discovered ore")
	r:FireServer("openPage", "Book")
	waitFor(function()
		return not overlay["Ore index"].Body.Collection.Ores.Dirt.Notification.Visible
	end, 4, "seen ore stays read on return")
	r:FireServer("openPage", "Achievements")
	waitFor(function()
		return menu.Visible and menu.Listings:FindFirstChild("Crack It Open")
	end, 4, "achievement list")
	task.wait(0.55)
	assert(not p:GetAttribute("SeenAchievementsFirstCrate"), "offscreen achievement incorrectly marked read")
	local petAward = menu.Listings["Crack It Open"]
	-- From wherever the list already is (it opens scrolled to its first new unlock), in the list's own
	-- units (on-screen sizes are scaled), as HarborMenu:scrollToNew does.
	do
		local list = menu.Listings
		local scale = math.max(list.AbsoluteSize.Y / math.max(list.Size.Y.Offset, 1), 0.01)
		if list.Size.Y.Offset <= 0 then scale = 1 end
		local y = (petAward.AbsolutePosition.Y - list.AbsolutePosition.Y - list.AbsoluteWindowSize.Y * 0.4) / scale + list.CanvasPosition.Y
		list.CanvasPosition = Vector2.new(0, math.max(0, y))
	end
	waitFor(function()
		return p:GetAttribute("SeenAchievementsFirstCrate")
	end, 5, "scroll reads new achievement")
	local afterJob = p:GetAttribute("Gold")
	assert(afterJob == saleGold - 8 + secondSale + 80 + 25 + crateGold,
		string.format("gold after jobs %d, expected %d (sales %d and %d, crate %d)", afterJob,
			saleGold - 8 + secondSale + 105 + crateGold, saleGold, secondSale, crateGold))
	task.wait(0.25)
	n.Action:FireServer("Job", 2)
	task.wait(0.3)
	assert(p:GetAttribute("Gold") == afterJob, "repeat claim")
	n.Action:FireServer("BuyPass", "DoubleGold")
	waitFor(function()
		return p:GetAttribute("DoubleGold")
	end, 5, "studio pass trial")
	local double = p:GetAttribute("BagValue") * 2
	-- Passes are bought from anywhere now, so leave the open menu before using the counter.
	r:FireServer("closePage")
	waitFor(function() return not overlay.Visible end, 3, "close the menu before selling")
	visit("Sell", true)
	local soldDouble = pcall(waitFor, function()
		return p:GetAttribute("Gold") == afterJob + double and gui.SafeArea:FindFirstChild("Sale receipt")
	end, 5, "double sale")
	assert(soldDouble, string.format("double sale: gold %s, expected %s + %s, passes %s, pets %s, receipt %s",
		tostring(p:GetAttribute("Gold")), tostring(afterJob), tostring(double), tostring(p:GetAttribute("Passes")),
		tostring(p:GetAttribute("Pet")), tostring(gui.SafeArea:FindFirstChild("Sale receipt") ~= nil)))
	assert(p:GetAttribute("Used") == 0 and not overlay.Visible, "hold quick-sell empties the pack")
	n.Action:FireServer("BuyPass", "PrismTrail")
	task.wait(1.1) -- purchases have a one-second cooldown
	assert(p:GetAttribute("Ribbon") ~= "Prism", "the retired Prism Trail pass isn't sold")
	n.Action:FireServer("BuyPass", "Everything")
	local everything = pcall(waitFor, function()
		return p:GetAttribute("Ribbon") == "Prism" and p.Character.HumanoidRootPart:FindFirstChild("Trail ribbon")
	end, 5, "everything")
	assert(everything, string.format("the Everything Pass includes the Prism Ribbon and wears it: ribbon %s, passes %s, restricted %s, trail %s",
		tostring(p:GetAttribute("Ribbon")), tostring(p:GetAttribute("Passes")), tostring(p:GetAttribute("PaidRandomRestricted")),
		tostring(p:GetAttribute("Trail"))))
	n.Action:FireServer("Wear", "ribbon", nil)
	waitFor(function()
		return p:GetAttribute("Ribbon") == "" and not p.Character.HumanoidRootPart:FindFirstChild("Trail ribbon")
	end, 3, "take the trail off")
	n.Action:FireServer("Wear", "ribbon", "Prism")
	local coastalAir = assert(game.Lighting:FindFirstChildOfClass("Atmosphere"))
	local outdoorDistance = game.Lighting.FogEnd
	r:FireServer("minedShaft")
	waitFor(function()
		local blocks = p:GetAttribute("TestShaftDepth")
		return blocks
			and blocks >= 1
			and gui.SafeArea.HUD.Location.Depth.Text
				== (if blocks == 1 then "1 block deep" else blocks .. " blocks deep")
	end, 4, "return starts inside the mined shaft")
	waitFor(function()
		return coastalAir.Parent ~= game.Lighting and game.Lighting.FogEnd < outdoorDistance
	end, 3, "entering the actual shaft limits distant visibility")
	-- In first person (where a miner turns to face the camera's way), looking into the mine: coming up
	-- still faces the miner away from it, and the camera with them (client/Passage).
	local camera, minZoom = workspace.CurrentCamera, p.CameraMinZoomDistance
	p.CameraMode = Enum.CameraMode.LockFirstPerson
	task.wait(0.4)
	camera.CFrame = CFrame.lookAt(camera.CFrame.Position, camera.CFrame.Position - Vector3.zAxis)
	n.Action:FireServer("Surface")
	local passage = p.PlayerGui.SurfaceReturn
	waitFor(function()
		return passage.Enabled
	end, 2, "surface fade begins")
	local departed = os.clock()
	local landing = n:GetAttribute("Entrance")
	waitFor(function()
		return (p.Character.HumanoidRootPart.Position - landing).Magnitude < 8
	end, 5, "surface recall")
	waitFor(function()
		return not passage.Enabled
	end, 6, "surface fade completed")
	waitFor(function()
		return camera.CFrame.LookVector.Z > 0.5 and p.Character.HumanoidRootPart.CFrame.LookVector.Z > 0.5
	end, 1, "first person comes up facing away from the mine")
	p.CameraMode = Enum.CameraMode.Classic
	p.CameraMinZoomDistance = 12
	task.wait(0.2)
	p.CameraMinZoomDistance = minZoom
	-- The first expedition's guide turns the camera to a counter it sends the miner to that's out of
	-- sight (client/FirstExpedition), a moment after it becomes the goal.
	do
		local guide = require(p.PlayerScripts.Client.FirstExpedition).new(p, n)
		local counter = n:GetAttribute("SellPosition") + Vector3.yAxis * 2.5
		local focus = camera.Focus.Position
		local away = ((focus - counter) * Vector3.new(1, 0, 1)).Unit
		camera.CFrame = CFrame.lookAt(focus - away * 12 + Vector3.yAxis * 3, focus + Vector3.yAxis * 3)
		task.wait()
		guide.goal = { name = "Sell", position = counter, near = false }
		guide:watchGoal(false, 0, true)
		guide:watchGoal(false, 1, true)
		waitFor(function()
			local toward = ((counter - camera.Focus.Position) * Vector3.new(1, 0, 1)).Unit
			return (camera.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit:Dot(toward) > 0.95
		end, 2, "the guide turns the camera to the Sell counter")
		guide:hide()
	end
	assert(coastalAir.Parent == game.Lighting and game.Lighting.FogEnd == outdoorDistance, "return restores the original sky")
	assert(os.clock() - departed > 0.6 and not song.IsPlaying, "depth travel and test mute")
	do
		local other
		r:FireServer("readyForPracticeReset")
		waitFor(function()
			for _, miner in game.Players:GetPlayers() do
				if miner ~= p then other = miner end
			end
			return other and other:GetAttribute("ReadyForPracticeReset")
		end, 35, "both practice miners are ready")
		if p.UserId < other.UserId then
			n.Action:FireServer("ResetProgress", 0)
			waitFor(function()
				return p:GetAttribute("ProgressResets") == 1 and p:GetAttribute("Capacity") == 1
					and p.leaderstats.Depth.Value == 0 and p:GetAttribute("Jobs") == 0
					and not p:GetAttribute("SeenBookDirt") and p:GetAttribute("AwardFirstCrate") == 0
			end, 4, "reset clears gear, depth, jobs, achievements and read markers")
			assert(p:GetAttribute("PrismTrail") and p:GetAttribute("DoubleGold"), "passes survive reset")
			n.Action:FireServer("Preference", "SfxVolume", 79)
			n.Action:FireServer("ResetProgress", 0)
			waitFor(function() return p:GetAttribute("SfxVolume") == 79 end, 2, "fresh miner can change a setting")
			task.wait(0.3)
			assert(p:GetAttribute("SfxVolume") == 79 and p:GetAttribute("ProgressResets") == 1, "stale confirmation")
		else
			waitFor(function() return other:GetAttribute("ProgressResets") == 1 end, 5, "peer reset")
			assert(p:GetAttribute("Gold") == afterJob + double and p:GetAttribute("Capacity") == 2 and p:GetAttribute("Jobs") == 2)
		end
	end
	local joinLogBy
	-- The owner's join log (anyone, in Studio): /joins in chat opens it, with both miners and their @names.
	do
		-- A simulated player's chat message never leaves the Studio test (SendAsync waits for ever), so
		-- /joins gets two seconds and then the panel is asked for the way Ctrl+Shift+J asks.
		local channels = game:GetService("TextChatService"):WaitForChild("TextChannels", 3)
		local channel = channels and channels:WaitForChild("RBXGeneral", 3)
		if channel then task.spawn(function() channel:SendAsync("/joins") end) end
		local log
		local typed = channel and pcall(waitFor, function()
			log = p.PlayerGui:FindFirstChild("Join log")
			return log and log.Enabled
		end, 2, "")
		if not typed then
			assert(p:GetAttribute("JoinLogViewer"), "the owner is marked as a join log viewer")
			rep.EndlessMiningNet.JoinLog:FireServer("page")
		end
		joinLogBy = if typed then "/joins" else "its shortcut"
		waitFor(function()
			log = p.PlayerGui:FindFirstChild("Join log")
			return log and log.Enabled
		end, 8, "/joins opens the join log")
		local mine = log.Card.Players:FindFirstChild("Player " .. p.UserId)
		assert(mine, "this miner is in the join log")
		local named = false
		for _, label in mine:GetChildren() do
			if label:IsA("TextLabel") and string.find(label.Text, "@" .. p.Name, 1, true) then named = true end
		end
		assert(named and string.find(log.Card.Total.Text, "2 players have joined", 1, true), "the log names both miners: " .. log.Card.Total.Text)
		log.Enabled = false
	end
	-- Every other miner has a headshot over their head, friend or not.
	do
		local other
		for _, someone in game:GetService("Players"):GetPlayers() do
			if someone ~= p then other = someone end
		end
		assert(other, "the play test has two miners")
		local marker = waitFor(function()
			for _, gui in p.PlayerGui:GetChildren() do
				if gui.Name == "Miner marker" and gui.Adornee and other.Character and gui.Adornee:IsDescendantOf(other.Character) then
					return gui
				end
			end
			return nil
		end, 8, "a headshot over the other miner")
		assert(marker.Enabled and marker.AlwaysOnTop and marker.Headshot:FindFirstChild("Ring"), "the headshot shows with its ring")
		local count = 0
		for _, gui in p.PlayerGui:GetChildren() do
			if gui.Name == "Miner marker" then count += 1 end
		end
		assert(count == 1, "one headshot per other miner, none for yourself: " .. count)
	end
	-- The court boards scroll and have no buttons, and the global board names the category its podiums
	-- stand for.
	do
		local Boards = require(p.PlayerScripts.Client.CourtBoards)
		for _, key in { "Server", "Global" } do
			local board = p.PlayerGui:FindFirstChild(key .. " standings")
			assert(board and not board:FindFirstChildWhichIsA("GuiButton", true), key .. " board has buttons")
			local rows = board.Board.Rows
			assert(rows:IsA("ScrollingFrame") and rows.ScrollingEnabled and rows.ScrollBarThickness > 0, key .. " board scrolls")
		end
		local court = workspace.CitrineCove:FindFirstChild("Miners Court", true)
		assert(court.Server:GetAttribute("Kind") == "Level", "the server board ranks levels")
		waitFor(function()
			local kind = court.Global:GetAttribute("Kind")
			local podium = court.Global["Podium 1"]
			local stands = if podium:GetAttribute("StandingRebirths") then "Rebirths"
				elseif podium:GetAttribute("StandingLevel") then "Level" else kind
			return Boards.categories[kind] and stands == kind
				and p.PlayerGui["Global standings"].Board.Header.Category.Text == Boards.categories[kind]
		end, 4, "the global board and its podiums show the same category")
	end
	-- The podium statues are copies of miners: none may carry a miner's Fling prompt.
	for _, item in workspace:GetDescendants() do
		if item.Name == "Podium miner" then
			assert(not item:FindFirstChildWhichIsA("ProximityPrompt", true), "a podium statue offers a fling")
		end
	end
	-- A Starfall find is a line in everyone's chat, naming the finder.
	do
		local chat = game:GetService("TextChatService")
		assert(chat.ChatVersion == Enum.ChatVersion.TextChatService, "the place uses the current chat")
		local heard = {}
		local function note(message)
			if not message.TextSource then table.insert(heard, message.Text) end
		end
		local listening = chat.MessageReceived:Connect(note)
		chat.OnIncomingMessage = function(message) note(message) return nil end
		r:FireServer("starfallFound")
		local wanted = p.DisplayName .. " unearthed Starfall!"
		waitFor(function()
			for _, text in heard do
				if string.find(text, wanted, 1, true) then return true end
			end
			return false
		end, 12, "the Starfall find is announced in chat")
		listening:Disconnect()
		-- Hand chat back to the game's own tags.
		local Tags = require(p.PlayerScripts.Client.ChatTags)
		Tags.start()
		-- The owner's tag: OWNER before the name over the head (in place of VIP) and [OWNER] in chat.
		local plate = p.Character:FindFirstChild("Miner title", true)
		assert(plate and not string.find(plate.TextLabel.Text, "OWNER", 1, true) and Tags.of(p) == nil, "no owner tag on an ordinary miner")
		r:FireServer("makeOwner", true)
		waitFor(function() return string.find(plate.TextLabel.Text, ">OWNER</font> " .. p.DisplayName, 1, true) end, 3, "OWNER over the owner's head")
		assert(not string.find(plate.TextLabel.Text, "VIP", 1, true), "the owner tag takes the VIP tag's place")
		local shown = Tags.incoming({ TextSource = { UserId = p.UserId }, PrefixText = p.DisplayName .. ":" })
		assert(shown and shown.PrefixText == Tags.owner .. p.DisplayName .. ":", "[OWNER] before the owner's name in chat")
		r:FireServer("makeOwner", false)
		waitFor(function() return not string.find(plate.TextLabel.Text, "OWNER", 1, true) end, 3, "the tag goes with the attribute")
		assert(Tags.incoming({ TextSource = { UserId = p.UserId }, PrefixText = "x:" }) == nil)
	end
	-- A fling throws the miner into the air and leaves them down for five seconds: no jumping or getting
	-- up early, then they stand. (The test's stations hold the miner in place, so let them go first.)
	do
		local Fling = require(p.PlayerScripts.Client.TrollFling)
		local human = p.Character:FindFirstChildOfClass("Humanoid")
		local body = p.Character.HumanoidRootPart
		local state = Enum.HumanoidStateType
		r:FireServer("walk")
		waitFor(function() return not body.Anchored and human:GetState() == state.Running end, 5, "standing free before the fling")
		local from, peak = body.Position.Y, 0
		Fling.throw(Vector3.zero)
		local flung = os.clock()
		while os.clock() - flung < 1 do
			peak = math.max(peak, body.Position.Y - from)
			task.wait()
		end
		assert(peak > 3, "a fling throws the miner into the air: " .. peak)
		human.Jump = true
		human:ChangeState(state.GettingUp)
		task.wait(Fling.downSeconds - 1.6)
		assert(human:GetState() == state.Physics and human.Health > 0, "a flung miner stays down")
		waitFor(function() return human:GetState() ~= state.Physics end, 3, "a flung miner gets up")
		assert(os.clock() - flung >= Fling.downSeconds - 0.1, "down for the full five seconds")
		local seen, stood = {}, false
		local limit = os.clock() + 6
		while os.clock() < limit and not stood do
			local now = human:GetState()
			if seen[#seen] ~= now.Name then table.insert(seen, now.Name) end
			stood = now == state.Running
			task.wait()
		end
		assert(stood and human.Health > 0, "a flung miner stands again: " .. table.concat(seen, " > "))
	end
	-- A renewal: warnings, then every miner in the mine comes up through the black screen to the boarded
	-- doorway. When the boards come off, every miner, deep or not, is still
	-- outside: everyone starts again from the top. (The renewal is the server's, so it waits until both miners are here.)
	do
		local Config = require(rep.Shared.GameConfig)
		local net = rep.EndlessMiningNet
		local body = p.Character.HumanoidRootPart
		local deep = p.UserId % 2 == 0
		local origin, entrance = net:GetAttribute("Origin"), net:GetAttribute("Entrance")
		if deep then
			-- Down the deepest shaft this test dug.
			r:FireServer("minedShaft")
			waitFor(function()
				return Config.depthInBlocks(origin.Y + Config.FloorY - body.Position.Y) >= 1 and body.AssemblyLinearVelocity.Magnitude < 0.5
			end, 6, "down a shaft before the renewal")
			task.wait(0.7)
			assert(Config.inMine(body.Position - origin), "still down the shaft")
		else
			r:FireServer("position")
			waitFor(function() return body.Anchored and Config.inMine(body.Position - origin) end, 5, "in the mine before the renewal")
		end
		local passage = p.PlayerGui:WaitForChild("SurfaceReturn", 5)
		local black, counted = false, false
		local watching = game:GetService("RunService").Heartbeat:Connect(function()
			if passage.Enabled and passage.Blackout.GroupTransparency < 0.1 then
				for _, label in passage.Blackout:GetChildren() do
					if label:IsA("TextLabel") and label.Text == "The mine is renewing" then black = true end
				end
			end
			for _, label in gui.SafeArea.HUD.Feedback:GetChildren() do
				if label:IsA("TextLabel") and string.match(label.Text, "^Mine renews in %d$") then counted = true end
			end
		end)
		r:FireServer("renewalReady")
		local boards = waitFor(function() return workspace.CitrineCove:FindFirstChild("Mine boards") end, 60, "boards over the mine doorway")
		assert(counted, "the last seconds before a renewal are counted down")
		assert(net:GetAttribute("Ready") == false and net:GetAttribute("MineClosed"), "the mine is closed while it renews")
		local wall = boards:WaitForChild("Closed doorway", 2)
		local planks = 0
		for _, part in boards:GetChildren() do
			if part.Name == "Board" or part.Name == "Brace" then planks += 1 end
		end
		assert(wall and wall.CanCollide and planks == 8, "the doorway is boarded and blocked: " .. planks)
		assert(string.find(boards["Renewal sign"].Notice.Count.Text, "opens in", 1, true), "the sign counts down")
		waitFor(function() return (body.Position - entrance).Magnitude < 10 end, 6, "brought up to the doorway")
		assert(black, "the renewal comes up through the black screen")
		assert(body.CFrame.LookVector.Z < -0.9, "facing the boarded doorway")
		waitFor(function()
			return not workspace.CitrineCove:FindFirstChild("Mine boards") and net:GetAttribute("Ready") and not net:GetAttribute("MineClosed")
		end, Config.ResetClosed + 8, "the mine reopens")
		watching:Disconnect()
		task.wait(0.6)
		assert((body.Position - entrance).Magnitude < 10, "every miner stays outside after a renewal")
	end
	return string.format(
		"40 blocks, %d gold sale, larger pack, physical ore index, settings, join log by %s, Starfall in chat, fling, renewal, entrance return (%.1fs)",
		saleGold,
		joinLogBy,
		os.clock() - first
	)
end
local ok, result = pcall(test)
r:FireServer(if ok then "passed" else "failed", tostring(result))
