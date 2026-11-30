-- Studio only, while the ore range is on (Server.OreRange): the sound and effects test panel.
-- You mine the range's blocks with the real pick, and this panel changes what you hear and see as
-- you go. Open it with the "Open sound test" button at the top left.
--   Pick's limit      plays the pick's-limit sound on its own, or under every ore you mine here
--                     (in the game it plays under the hardest ore a miner's pick can cut, which the
--                     range's top pick only meets on the deepest ores)
--   This ore's sound  follows the ore you mined last: the recording it is cut from, its length,
--                     level and pitch, and up to two soft glass notes after it
--   Dirt              the layers of the dirt break and of footsteps on dirt
--   Sound levels      each group of sounds, the streak ladder's style, footsteps
--   Break effects     each part of the break (Effects.tune)
--   Numbers to keep   the settings as text, to send back or paste into the game
-- Everything it changes is the game's own tables (Audio.voices, Audio.earth, Audio.limit, the mix
-- groups, Effects.tune), so the panel only ever plays what the game would.
local Players = game:GetService("Players")
local Rep = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local Audio = require(script.Parent.HarborAudio)
local Effects = require(script.Parent.Effects)
local Celebrate = require(script.Parent.Celebrate)

local rgb = Color3.fromRGB
local idle, on = rgb(62, 54, 86), rgb(64, 140, 92)

-- `at.doorway` is the mine doorway's CFrame, for the renewal effects.
return function(at)
	local player = Players.LocalPlayer
	local net = Rep:WaitForChild("EndlessMiningNet")
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "Ore range tools", false, 40, false
	local opener = Instance.new("TextButton")
	opener.Name, opener.Position, opener.Size = "Open", UDim2.fromOffset(12, 6), UDim2.fromOffset(170, 34)
	opener.BackgroundColor3, opener.TextColor3, opener.Font, opener.TextSize = rgb(26, 22, 36), rgb(255, 220, 120), Enum.Font.GothamBold, 14
	Instance.new("UICorner", opener).CornerRadius = UDim.new(0, 8)
	opener.Parent = gui
	local panel = Instance.new("ScrollingFrame")
	panel.Name, panel.Position, panel.Size = "Panel", UDim2.fromOffset(12, 46), UDim2.new(0, 330, 1, -58)
	panel.BackgroundColor3, panel.BackgroundTransparency, panel.BorderSizePixel = rgb(26, 22, 36), 0.06, 0
	panel.ScrollBarThickness, panel.AutomaticCanvasSize, panel.CanvasSize = 6, Enum.AutomaticSize.Y, UDim2.new()
	panel.Visible, panel.Parent = false, gui
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 12), UDim.new(0, 14), UDim.new(0, 10), UDim.new(0, 14)
	pad.Parent = panel
	local list = Instance.new("UIListLayout")
	list.Padding, list.SortOrder, list.Parent = UDim.new(0, 6), Enum.SortOrder.LayoutOrder, panel
	local function showOpener()
		opener.Text = if panel.Visible then "Close sound test" else "Open sound test"
	end
	opener.Activated:Connect(function()
		panel.Visible = not panel.Visible
		showOpener()
	end)
	showOpener()

	-- ---------- building blocks ----------
	local order = 0
	local function place(item)
		order += 1
		item.LayoutOrder, item.Parent = order, panel
		return item
	end
	local function text(value, size, color, bold, height)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency, t.Size = 1, UDim2.new(1, 0, 0, height or size + 8)
		t.Text, t.TextSize, t.TextColor3, t.TextWrapped = value, size, color or rgb(214, 206, 232), true
		t.Font, t.TextXAlignment = if bold then Enum.Font.GothamBold else Enum.Font.Gotham, Enum.TextXAlignment.Left
		return place(t)
	end
	local function heading(value)
		return text(value, 17, rgb(255, 220, 120), true, 30)
	end
	local function button(parent, label, size, action)
		local b = Instance.new("TextButton")
		b.Size, b.BackgroundColor3, b.AutoButtonColor = size, idle, true
		b.Text, b.TextSize, b.TextColor3, b.Font = label, 14, Color3.new(1, 1, 1), Enum.Font.GothamMedium
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
		b.Parent = parent
		b.Activated:Connect(action)
		return b
	end
	-- A wrapping row of buttons: { label, action } pairs. Returns the row and its buttons by label.
	local function buttons(pairs, width)
		local row = Instance.new("Frame")
		row.BackgroundTransparency, row.Size, row.AutomaticSize = 1, UDim2.new(1, 0, 0, 0), Enum.AutomaticSize.Y
		local flow = Instance.new("UIGridLayout")
		flow.CellSize, flow.CellPadding, flow.SortOrder, flow.Parent = UDim2.fromOffset(width or 96, 30), UDim2.fromOffset(6, 6), Enum.SortOrder.LayoutOrder, row
		local made = {}
		for i, pair in pairs do
			local b = button(row, pair[1], UDim2.fromOffset(width or 96, 30), pair[2])
			b.LayoutOrder = i
			made[pair[1]] = b
		end
		place(row)
		return made
	end
	local refreshers, dragging, keep = {}, nil, nil
	local numbers
	local function changed()
		if keep then keep.Text = numbers() end
	end
	-- A slider: `get` and `set` read and write the value it controls.
	local function slider(label, low, high, step, get, set, show)
		local row = Instance.new("Frame")
		row.BackgroundTransparency, row.Size = 1, UDim2.new(1, 0, 0, 40)
		local caption = Instance.new("TextLabel")
		caption.BackgroundTransparency, caption.Size = 1, UDim2.new(1, 0, 0, 18)
		caption.TextSize, caption.TextColor3, caption.Font, caption.TextXAlignment = 14, rgb(232, 226, 245), Enum.Font.Gotham, Enum.TextXAlignment.Left
		caption.Parent = row
		local bar = Instance.new("TextButton")
		bar.Text, bar.AutoButtonColor, bar.Position, bar.Size = "", false, UDim2.fromOffset(0, 22), UDim2.new(1, 0, 0, 12)
		bar.BackgroundColor3 = rgb(58, 52, 74)
		Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
		bar.Parent = row
		local fill = Instance.new("Frame")
		fill.BackgroundColor3, fill.BorderSizePixel, fill.Size = rgb(255, 208, 80), 0, UDim2.fromScale(0, 1)
		Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
		fill.Parent = bar
		local function refresh()
			local value = get()
			fill.Size = UDim2.fromScale(math.clamp((value - low) / (high - low), 0, 1), 1)
			caption.Text = label .. "   " .. (if show then show(value) else string.format("%.2f", value))
		end
		local function drag(x)
			local share = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
			set(math.floor((low + share * (high - low)) / step + 0.5) * step)
			refresh()
			changed()
		end
		bar.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = drag
				drag(input.Position.X)
			end
		end)
		table.insert(refreshers, refresh)
		refresh()
		return place(row)
	end
	UIS.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			dragging(input.Position.X)
		end
	end)
	UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = nil end
	end)

	-- ---------- numbers to keep ----------
	local fxKeys = { "pop", "flash", "dust", "sparks", "chips", "ring", "light", "rays", "beam", "gleam" }
	local fxNames = { pop = "Block pop", flash = "Hit flash", dust = "Dust puff", sparks = "Sparks, shards and glitter", chips = "Flying pieces",
		ring = "Shockwave ring", light = "Flash of light", rays = "Light rays and swirl", beam = "Beam over Epic finds", gleam = "Purity gleam" }
	local mixKeys = { "taps", "breaks", "ladder", "finds", "cues", "steps" }
	local mixNames = { taps = "Pick taps", breaks = "Block breaks", ladder = "Streak ladder", finds = "Rare-find chimes", cues = "Starfall cascade",
		steps = "Footsteps" }
	local earthKeys = { "thump", "crunch", "soil", "mud", "pitch" }
	-- Ores whose own sound was changed here, in the order they were touched.
	local touched = {}
	local function voiceLine(name)
		local voice = Audio.voices[name]
		local notes, body = {}, "?"
		for _, n in voice.pings do
			if n[3] > 0 then table.insert(notes, string.format("{ %d, %.2f, %.2f, %.2f }", n[1], n[2], n[3], n[4])) end
		end
		for key, asset in Audio.bodies do
			if asset == voice.body then body = key end
		end
		return string.format("%s: body = %s, length = %.2f, level = %.3f, pitch = %.2f, pings = { %s }", name, body, voice.length, voice.level, voice.pitch,
			table.concat(notes, ", "))
	end
	numbers = function()
		local a, b, c = {}, {}, {}
		for _, key in fxKeys do table.insert(a, string.format("%s = %.2f", key, Effects.tune[key])) end
		for _, key in mixKeys do table.insert(b, string.format("%s = %.2f", key, Audio.mix[key].Volume)) end
		table.insert(c, 'kind = "' .. Audio.earth.kind .. '"')
		for _, key in earthKeys do table.insert(c, string.format("%s = %.2f", key, Audio.earth[key])) end
		local lines = {
			"Effects.tune = { " .. table.concat(a, ", ") .. " }",
			"Audio.levels = { " .. table.concat(b, ", ") .. " }",
			"Audio.earth = { " .. table.concat(c, ", ") .. " }",
			'Audio.ladder.style = "' .. Audio.ladder.style .. '"',
			string.format("Audio.limit.level = %.2f", Audio.limit.level),
		}
		for _, name in touched do table.insert(lines, voiceLine(name)) end
		return table.concat(lines, "\n")
	end

	-- ---------- the panel ----------
	text("Mine any block in the range with your pick. What you change here is what you hear next.", 13, nil, false, 38)

	heading("Pick's limit")
	text("A small extra under the break of the hardest ore your pick can cut.", 13, nil, false, 34)
	buttons({ { "▶  Play the pick's-limit sound", function() Audio.peak() end } }, 300)
	local every
	local function showEvery()
		every.Text = "Play it with every ore I mine: " .. (if Audio.limit.every then "ON" else "OFF")
		every.BackgroundColor3 = if Audio.limit.every then on else idle
	end
	every = buttons({ { "every", function()
		Audio.limit.every = not Audio.limit.every
		showEvery()
	end } }, 300).every
	showEvery()
	slider("Its level", 0, 2.5, 0.05, function() return Audio.limit.level end, function(v) Audio.limit.level = v end)

	heading("This ore's sound")
	local chosen = "Copper"
	local chosenLabel = text("", 14, Color3.new(1, 1, 1), true, 24)
	text("Follows the ore you mined last. Its body is the recording it is cut from; the glass notes are the soft notes after it.", 13, nil, false, 52)
	local function voice() return Audio.voices[chosen] end
	local function touch()
		if not table.find(touched, chosen) then table.insert(touched, chosen) end
	end
	-- The pick's taps follow the recording once the choice is put in the game.
	local bodyNames = { { "knock", "Stone knock" }, { "crunch", "Coal crunch" }, { "clink", "Gold clink" }, { "clank", "Metal clank" },
		{ "crack", "Crystal crack" }, { "ring", "Gem ring" } }
	local bodyRow = {}
	for _, pair in bodyNames do
		table.insert(bodyRow, { pair[2], function()
			voice().body = Audio.bodies[pair[1]]
			touch()
			changed()
			Audio.ore({ [chosen] = 1 })
		end })
	end
	local bodyButtons = buttons(bodyRow, 96)
	local function showBody()
		for _, pair in bodyNames do
			bodyButtons[pair[2]].BackgroundColor3 = if Audio.bodies[pair[1]] == voice().body then on else idle
		end
	end
	slider("Body length", 0.08, 0.9, 0.01, function() return voice().length end, function(v) voice().length = v; touch() end,
		function(v) return string.format("%.2f s", v) end)
	slider("Body level", 0, 0.4, 0.005, function() return voice().level end, function(v) voice().level = v; touch() end,
		function(v) return string.format("%.3f", v) end)
	slider("Body pitch", 0.4, 2.2, 0.01, function() return voice().pitch end, function(v) voice().pitch = v; touch() end)
	for i = 1, 2 do
		-- The ore's glass note `i`, made (silent) the first time a slider needs it.
		local function ping(make)
			local pings = voice().pings
			if make then
				for k = #pings + 1, i do pings[k] = { 0, if k == 1 then 0.02 else 0.09, 0, 0.5 } end
			end
			return pings[i]
		end
		slider("Glass note " .. i .. " level", 0, 0.4, 0.01, function() local n = ping() return if n then n[3] else 0 end,
			function(v) ping(true)[3] = v; touch() end, function(v) return if v == 0 then "none" else string.format("%.2f", v) end)
		slider("Glass note " .. i .. " pitch", -24, 28, 1, function() local n = ping() return if n then n[1] else 0 end,
			function(v) ping(true)[1] = v; touch() end, function(v) return string.format("%+d semitones from C5", v) end)
		slider("Glass note " .. i .. " ring", 0.05, 1.5, 0.05, function() local n = ping() return if n then n[4] else 0.5 end,
			function(v) ping(true)[4] = v; touch() end, function(v) return string.format("%.2f s", v) end)
	end
	buttons({ { "▶  Hear it again", function() Audio.ore({ [chosen] = 1 }) end } }, 300)

	heading("Dirt")
	text("Six dirt sounds to choose between. Pick one, then mine the dirt rows and walk on them. Each changes the break, the pick's taps and the footsteps.", 13, nil, false, 52)
	local kindNames = { layered = "Layered (live now)", shovel = "Shovel dig", ground = "Crunchy ground", deep = "Deep thud", snow = "Soft crunch",
		wet = "Wet mud" }
	local kindButtons
	local function showKind()
		for _, kind in Audio.earthKinds do
			kindButtons[kindNames[kind]].BackgroundColor3 = if Audio.earth.kind == kind then on else idle
		end
	end
	local kindRow = {}
	for _, kind in Audio.earthKinds do
		table.insert(kindRow, { kindNames[kind], function()
			Audio.setEarth(kind)
			showKind()
			changed()
			Audio.ore({ Dirt = 1 })
		end })
	end
	kindButtons = buttons(kindRow, 146)
	showKind()
	text("Fine tuning: the level of each part and the pitch. 1.00 is as designed, 0 takes a part out. Crunch, soil and mud only move the parts a sound has.", 13, nil, false, 52)
	local earthNames = { thump = "Thump (the soft low hit)", crunch = "Crunch (soil giving way)", soil = "Soil (a shovel into earth)",
		mud = "Mud (the wet squelch)", pitch = "Pitch (lower is heavier)" }
	for _, key in earthKeys do
		local low, high = 0, 2.5
		if key == "pitch" then low, high = 0.6, 1.4 end
		slider(earthNames[key], low, high, 0.05, function() return Audio.earth[key] end, function(v) Audio.earth[key] = v end)
	end
	buttons({
		{ "▶  Dirt break", function() Audio.ore({ Dirt = 1 }) end },
		{ "▶  Steps on dirt", function()
			for i = 0, 4 do task.delay(i * 0.31, Audio.step, "earth") end
		end },
	}, 146)

	heading("Sound levels")
	for _, key in mixKeys do
		slider(mixNames[key], 0, 2, 0.05, function() return Audio.mix[key].Volume end, function(v) Audio.mix[key].Volume = v end)
	end
	text("Streak ladder: each block you break soon after the last plays a pluck one step higher.", 13, nil, false, 38)
	local ladderNames = { { "rise", "Glass rise" }, { "low", "Low, woody" }, { "off", "Off" } }
	local ladderButtons
	local function showLadder()
		for _, pair in ladderNames do
			ladderButtons[pair[2]].BackgroundColor3 = if Audio.ladder.style == pair[1] then on else idle
		end
	end
	local ladderRow = {}
	for _, pair in ladderNames do
		table.insert(ladderRow, { pair[2], function()
			Audio.ladder.style = pair[1]
			showLadder()
			changed()
		end })
	end
	ladderButtons = buttons(ladderRow, 96)
	showLadder()

	heading("Break effects")
	for _, key in fxKeys do
		slider(fxNames[key], 0, 2, 0.05, function() return Effects.tune[key] end, function(v) Effects.tune[key] = v end)
	end

	heading("Starting points")
	-- "As designed" is what the game ships with now.
	local presets = {
		{ "As designed", { pop = 1, flash = 1, dust = 1, sparks = 1, chips = 1, ring = 1, light = 1, rays = 1, beam = 1, gleam = 1 },
			{ taps = 1, breaks = 1, ladder = 1, finds = 1, cues = 1, steps = 1 }, "rise" },
		-- Quiet taps and breaks under a clear ladder: the most like a tapping video.
		{ "Soft", { pop = 0.8, flash = 0.6, dust = 1.2, sparks = 0.8, chips = 0.8, ring = 0.7, light = 0.6, rays = 0.6, beam = 0.8, gleam = 0.9 },
			{ taps = 0.8, breaks = 0.7, ladder = 1.2, finds = 0.7, cues = 0.8, steps = 0.8 }, "rise" },
		-- Everything turned up: the most eye candy.
		{ "Punchy", { pop = 1.5, flash = 1.3, dust = 1, sparks = 1.5, chips = 1.4, ring = 1.3, light = 1.3, rays = 1.2, beam = 1.4, gleam = 1.2 },
			{ taps = 1.15, breaks = 1.25, ladder = 1, finds = 1.1, cues = 1, steps = 1 }, "rise" },
		-- Closest to a real pick on rock: no ladder, no pop, no beam, little dust.
		{ "Plain", { pop = 0, flash = 0.5, dust = 0.6, sparks = 0.6, chips = 0.7, ring = 1, light = 0.8, rays = 0.5, beam = 0, gleam = 1 },
			{ taps = 1, breaks = 1, ladder = 0, finds = 1, cues = 1, steps = 1 }, "off" },
	}
	local presetRow = {}
	for _, preset in presets do
		table.insert(presetRow, { preset[1], function()
			for key, value in preset[2] do Effects.tune[key] = value end
			for key, value in preset[3] do Audio.mix[key].Volume = value end
			Audio.ladder.style = preset[4]
			showLadder()
			for _, refresh in refreshers do refresh() end
			changed()
		end })
	end
	buttons(presetRow, 146)

	heading("Big moments")
	-- The sounds are the game's own (the reward pop and the unlock notes), as the game plays them.
	local function counter()
		local spot = net:GetAttribute("SellPosition")
		return if typeof(spot) == "Vector3" then spot else at.doorway.Position
	end
	buttons({
		{ "Level up", function() Audio.unlock(true); Celebrate.levelUp() end },
		{ "Upgrade", function() Audio.reward(1.55); Celebrate.upgrade(rgb(120, 220, 255)) end },
		{ "Sale", function() Audio.reward(1.45); Celebrate.sale(counter(), 4000) end },
		{ "New region", function() Celebrate.region(rgb(140, 220, 255)) end },
		{ "Boards go up", function() Audio.reward(1.9); Celebrate.boardsUp(at.doorway) end },
		{ "Mine opens", function() Audio.reward(1.65); Celebrate.mineOpen(at.doorway) end },
		{ "Gleam: Pure", function() Audio.gleam(3) end },
		{ "Gleam: Flawless", function() Audio.gleam(4) end },
		{ "Gleam: Perfect", function() Audio.gleam(5) end },
	}, 96)

	heading("Numbers to keep")
	text("Send these lines back once it feels right. Each ore you reshaped gets a line of its own.", 13, nil, false, 38)
	keep = Instance.new("TextBox")
	keep.Size, keep.AutomaticSize, keep.BackgroundColor3 = UDim2.new(1, 0, 0, 150), Enum.AutomaticSize.Y, rgb(16, 13, 24)
	keep.TextSize, keep.TextColor3, keep.Font = 12, rgb(190, 245, 255), Enum.Font.Code
	keep.TextWrapped, keep.TextXAlignment, keep.TextYAlignment = true, Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
	keep.ClearTextOnFocus, keep.TextEditable, keep.MultiLine = false, false, true
	Instance.new("UICorner", keep).CornerRadius = UDim.new(0, 8)
	place(keep)

	-- The ore sliders follow whatever was mined last (HarborAudio sets Audio.heard).
	local heard
	local function choose(name)
		heard = name
		if not Audio.voices[name] then
			-- Dirt has its own section; the ore sliders stay on the last ore.
			chosenLabel.Text = chosen .. "   (" .. name .. ": use its own sliders below)"
			return
		end
		chosen = name
		chosenLabel.Text = name
		showBody()
		for _, refresh in refreshers do refresh() end
	end
	choose(chosen)
	changed()
	task.spawn(function()
		while true do
			task.wait(0.2)
			if gui.Enabled and Audio.heard and Audio.heard ~= heard then choose(Audio.heard) end
		end
	end)

	gui.Parent = player:WaitForChild("PlayerGui")
	local function show()
		gui.Enabled = Rep:GetAttribute("OreRange") == true
		if not gui.Enabled then Audio.limit.every = false end
	end
	Rep:GetAttributeChangedSignal("OreRange"):Connect(show)
	show()
end
