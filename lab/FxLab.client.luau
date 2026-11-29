-- The FX lab: a small separate place for trying the game's block-break effects and sounds and
-- choosing between settings. It is not part of the game. It loads the game's own Effects,
-- HarborAudio and Celebrate modules, so what you see and hear here is exactly what the game does.
--
--   Click (or tap) any ore block on the wall to break it. It grows back at once.
--   The panel on the left sets the purity of the piece, how strong each part of the break is and
--   how loud each group of sounds is. It has a play button for the pick's-limit sound, sliders for
--   the sound of the ore you broke last, footsteps to preview, and the big moments.
--   "Numbers to keep" at the bottom is the text to send back (or paste into Effects.tune,
--   Audio.levels and Audio.voices) once a setting feels right.
--
-- See lab/README.md for how to build and open it.
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local Rep = game:GetService("ReplicatedStorage")
local Shared, Client = Rep:WaitForChild("Shared"), Rep:WaitForChild("GameClient")
local Config, Ores, Purity = require(Shared.GameConfig), require(Shared.Ores), require(Shared.OrePurity)
local Art = require(Shared.MineralRelief)
local Effects, Audio, Celebrate = require(Client.Effects), require(Client.HarborAudio), require(Client.Celebrate)

local player = Players.LocalPlayer
local fx = Effects.new()
Audio.volume("MusicVolume", 0)
Audio.volume("EffectsVolume", 100)

local rgb, V = Color3.fromRGB, Vector3.new
local CELL = Config.Cell
local state = { purity = 80, randomPurity = false, auto = false, quiet = false, music = 0, limitEvery = false }
-- The ore whose sound the "This ore's sound" sliders change: the one broken last.
local chosen, choose = "Copper", nil
local rolls = Random.new()

-- ---------- the wall of ore blocks ----------
local base = workspace:WaitForChild("Baseplate")
local floor = base.Position.Y + base.Size.Y / 2
local wall = Instance.new("Folder")
wall.Name, wall.Parent = "Ore wall", workspace
local backdrop = Instance.new("Part")
backdrop.Name, backdrop.Anchored, backdrop.CanQuery = "Backdrop", true, false
backdrop.Size, backdrop.CFrame = Vector3.new(400, 120, 2), CFrame.new(0, floor + 60, -74)
backdrop.Color, backdrop.Material, backdrop.Parent = Color3.fromRGB(36, 31, 50), Enum.Material.SmoothPlastic, workspace
local blocks, byName = {}, {}
-- The wall stands to the right of centre, clear of the panel on the left of the screen.
local columns, gap, depth, shift = 10, 8, -62, 16
local stoneGrey = rgb(150, 146, 140)

local function sign(text, color, at, width)
	local plate = Instance.new("Part")
	plate.Name, plate.Anchored, plate.CanCollide, plate.CanQuery = "Sign", true, false, false
	plate.Size, plate.CFrame, plate.Color = V(width or 6.6, 1.3, 0.3), CFrame.new(at), rgb(26, 22, 36)
	plate.Material, plate.Parent = Enum.Material.SmoothPlastic, wall
	local gui = Instance.new("SurfaceGui")
	gui.Face, gui.SizingMode, gui.PixelsPerStud, gui.LightInfluence = Enum.NormalId.Back, Enum.SurfaceGuiSizingMode.PixelsPerStud, 50, 0
	gui.Parent = plate
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency, label.Size, label.Position = 1, UDim2.fromScale(0.94, 0.8), UDim2.fromScale(0.03, 0.1)
	label.Text, label.TextScaled, label.Font, label.TextColor3 = text, true, Enum.Font.FredokaOne, color
	label.Parent = gui
end

for i, ore in Ores.list do
	local column, row = (i - 1) % columns, math.floor((i - 1) / columns)
	local at = V((column - (columns - 1) / 2) * gap + shift, floor + 4.6 + row * 9, depth)
	local part = Instance.new("Part")
	part.Name, part.Anchored, part.Size, part.CFrame = ore.name, true, V(CELL, CELL, CELL), CFrame.new(at)
	part.Color, part.Material = Art.rockColor(ore.name, stoneGrey), Enum.Material.SmoothPlastic
	part.Parent = wall
	local face = CFrame.new(at + V(0, 0, CELL / 2))
	local relief
	if Art.isMineral(ore.name) then
		relief = Art.face(ore.name, face, 1, true)
	else
		local ok, decor = pcall(Art.decor, ore.name, face, 1)
		relief = if ok then decor else nil
	end
	if relief then relief.Parent = wall end
	sign(ore.name .. "  ·  " .. ore.rarity, ore.color:Lerp(Color3.new(1, 1, 1), 0.45), at + V(0, -CELL / 2 - 0.9, CELL / 2 - 0.2))
	local entry = { ore = ore, part = part, relief = relief, at = at, gone = false }
	blocks[part], byName[ore.name] = entry, entry
end

-- A doorway and a counter to stand in for the mine entrance and the Sell counter.
local doorway = CFrame.new(shift + 54, floor + 5.45, depth + 10)
for _, x in { -9, 9 } do
	local post = Instance.new("Part")
	post.Name, post.Anchored, post.Size, post.Color = "Doorway post", true, V(1.6, 11, 1.6), rgb(124, 77, 44)
	post.CFrame, post.Parent = doorway * CFrame.new(x, 0, 0), wall
end
local beam = Instance.new("Part")
beam.Name, beam.Anchored, beam.Size, beam.Color = "Doorway beam", true, V(21, 1.4, 1.8), rgb(160, 104, 60)
beam.CFrame, beam.Parent = doorway * CFrame.new(0, 6.1, 0), wall
sign("Mine doorway", rgb(190, 245, 255), (doorway * CFrame.new(0, 7.8, 0.4)).Position, 9)
local counter = Instance.new("Part")
counter.Name, counter.Anchored, counter.Size, counter.Color = "Sell counter", true, V(7, 3.4, 3), rgb(240, 170, 50)
counter.CFrame, counter.Parent = CFrame.new(shift + 52, floor + 1.7, depth + 30), wall
sign("Sell counter", rgb(255, 220, 120), counter.Position + V(0, 2.6, 1.3), 7)

-- ---------- breaking a block ----------
local function breakBlock(entry)
	if entry.gone then return end
	entry.gone = true
	local ore, at = entry.ore, entry.at
	Audio.dig(ore.name, entry.part)
	task.delay(0.12, function()
		entry.part.Transparency = 1
		if entry.relief then entry.relief.Parent = nil end
		Audio.ore({ [ore.name] = 1 })
		if Audio.limit.every and not ore.host then Audio.peak() end
		if choose then choose(ore.name) end
		fx:burst(at, 3, ore, state.quiet)
		fx:labels({ [ore.name] = at }, { [ore.name] = 1 }, Vector3.zAxis, false)
		if not ore.host then
			local grade = if state.randomPurity then Purity.roll(rolls) else state.purity
			fx:assay(ore.name, grade, 1, false)
			fx:gleam(grade, at)
		end
		if ore.name == "Starfall" then
			Audio.cue("starfall")
			Celebrate.starfall(at)
		end
		task.wait(if state.auto then 0.22 else 0.75)
		entry.part.Transparency = 0
		if entry.relief then entry.relief.Parent = wall end
		entry.gone = false
	end)
end

local rayParams = RaycastParams.new()
rayParams.FilterType, rayParams.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { wall }
local function blockAt(position)
	local camera = workspace.CurrentCamera
	if not camera then return nil end
	local ray = camera:ViewportPointToRay(position.X, position.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, rayParams)
	return hit and blocks[hit.Instance]
end
local held
UIS.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		held = input
		local entry = blockAt(input.Position)
		if entry then breakBlock(entry) end
	end
end)
UIS.InputEnded:Connect(function(input)
	if input == held or input.UserInputType == Enum.UserInputType.MouseButton1 then held = nil end
end)
task.spawn(function()
	while true do
		task.wait(0.28)
		if state.auto and held then
			local entry = blockAt(if held.UserInputType == Enum.UserInputType.Touch then held.Position else UIS:GetMouseLocation() - Vector2.new(0, game:GetService("GuiService"):GetGuiInset().Y))
			if entry then breakBlock(entry) end
		end
	end
end)

-- ---------- the panel ----------
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn = "FxLab", false
gui.Parent = player:WaitForChild("PlayerGui")
local panel = Instance.new("ScrollingFrame")
panel.Name, panel.Position, panel.Size = "Panel", UDim2.fromOffset(12, 12), UDim2.new(0, 330, 1, -24)
panel.BackgroundColor3, panel.BackgroundTransparency, panel.BorderSizePixel = rgb(26, 22, 36), 0.08, 0
panel.ScrollBarThickness, panel.AutomaticCanvasSize, panel.CanvasSize = 6, Enum.AutomaticSize.Y, UDim2.new()
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
local pad = Instance.new("UIPadding")
pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 12), UDim.new(0, 14), UDim.new(0, 10), UDim.new(0, 14)
pad.Parent = panel
local list = Instance.new("UIListLayout")
list.Padding, list.SortOrder, list.Parent = UDim.new(0, 6), Enum.SortOrder.LayoutOrder, panel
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
	b.Size, b.BackgroundColor3, b.AutoButtonColor = size, rgb(62, 54, 86), true
	b.Text, b.TextSize, b.TextColor3, b.Font = label, 14, Color3.new(1, 1, 1), Enum.Font.GothamMedium
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	b.Parent = parent
	b.Activated:Connect(action)
	return b
end
-- A wrapping row of buttons: { label, action } pairs.
local function buttons(pairs, width)
	local row = Instance.new("Frame")
	row.BackgroundTransparency, row.Size, row.AutomaticSize = 1, UDim2.new(1, 0, 0, 0), Enum.AutomaticSize.Y
	local flow = Instance.new("UIGridLayout")
	flow.CellSize, flow.CellPadding, flow.Parent = UDim2.fromOffset(width or 96, 30), UDim2.fromOffset(6, 6), row
	for _, pair in pairs do
		button(row, pair[1], UDim2.fromOffset(width or 96, 30), pair[2])
	end
	return place(row)
end
local function toggle(label, key, changed)
	local b
	local function show()
		b.Text = (if state[key] then "ON    " else "OFF   ") .. label
		b.BackgroundColor3 = if state[key] then rgb(64, 140, 92) else rgb(62, 54, 86)
	end
	b = button(nil, "", UDim2.new(1, 0, 0, 30), function()
		state[key] = not state[key]
		show()
		if changed then changed(state[key]) end
	end)
	b.TextXAlignment = Enum.TextXAlignment.Left
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft, inset.Parent = UDim.new(0, 10), b
	show()
	return place(b)
end

local refreshers, dragging = {}, nil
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

local fxKeys = { "pop", "flash", "dust", "sparks", "chips", "ring", "light", "rays", "beam", "gleam" }
local fxNames = { pop = "Block pop", flash = "Hit flash", dust = "Dust puff", sparks = "Sparks, shards and glitter", chips = "Flying pieces",
	ring = "Shockwave ring", light = "Flash of light", rays = "Light rays and swirl", beam = "Beam over Epic finds", gleam = "Purity gleam" }
local mixKeys = { "taps", "breaks", "ladder", "finds", "cues", "steps" }
local mixNames = { taps = "Pick taps", breaks = "Block breaks", ladder = "Streak ladder", finds = "Rare-find chimes", cues = "Starfall cascade",
	steps = "Footsteps" }
local keep
-- Ores whose own sound was changed here, in the order they were touched.
local touched = {}
local function voiceLine(name)
	local voice = Audio.voices[name]
	local notes = {}
	for _, n in voice.pings do
		if n[3] > 0 then table.insert(notes, string.format("{ %d, %.2f, %.2f, %.2f }", n[1], n[2], n[3], n[4])) end
	end
	local body = "?"
	for key, asset in Audio.bodies do
		if asset == voice.body then body = key end
	end
	return string.format("%s: body = %s, length = %.2f, level = %.3f, pitch = %.2f, pings = { %s }", name, body, voice.length, voice.level, voice.pitch,
		table.concat(notes, ", "))
end
local function numbers()
	local a, b = {}, {}
	for _, key in fxKeys do table.insert(a, string.format("%s = %.2f", key, Effects.tune[key])) end
	for _, key in mixKeys do table.insert(b, string.format("%s = %.2f", key, Audio.mix[key].Volume)) end
	local lines = {
		"Effects.tune = { " .. table.concat(a, ", ") .. " }",
		"Audio.levels = { " .. table.concat(b, ", ") .. " }",
		"Audio.ladder.style = \"" .. Audio.ladder.style .. "\"",
		string.format("Audio.limit.level = %.2f", Audio.limit.level),
	}
	for _, name in touched do table.insert(lines, voiceLine(name)) end
	return table.concat(lines, "\n")
end
local function refreshAll()
	for _, refresh in refreshers do refresh() end
	if keep then keep.Text = numbers() end
end
-- Starting points to compare. "As designed" is what the game ships with now.
local presets = {
	{ "As designed", { pop = 1, flash = 1, dust = 1, sparks = 1, chips = 1, ring = 1, light = 1, rays = 1, beam = 1, gleam = 1 },
		{ taps = 1, breaks = 1, ladder = 1, finds = 1, cues = 1, steps = 1 }, "rise" },
	-- Quiet taps and breaks under a clear ladder: the most like a tapping video.
	{ "Soft", { pop = 0.8, flash = 0.6, dust = 1.2, sparks = 0.8, chips = 0.8, ring = 0.7, light = 0.6, rays = 0.6, beam = 0.8, gleam = 0.9 },
		{ taps = 0.8, breaks = 0.7, ladder = 1.2, finds = 0.7, cues = 0.8, steps = 1 }, "rise" },
	-- Everything turned up: the most eye candy.
	{ "Punchy", { pop = 1.5, flash = 1.3, dust = 1, sparks = 1.5, chips = 1.4, ring = 1.3, light = 1.3, rays = 1.2, beam = 1.4, gleam = 1.2 },
		{ taps = 1.15, breaks = 1.25, ladder = 1, finds = 1.1, cues = 1, steps = 1 }, "rise" },
	-- Closest to a real pick on rock: no ladder, no pop, no beam, little dust.
	{ "Plain", { pop = 0, flash = 0.5, dust = 0.6, sparks = 0.6, chips = 0.7, ring = 1, light = 0.8, rays = 0.5, beam = 0, gleam = 1 },
		{ taps = 1, breaks = 1, ladder = 0, finds = 1, cues = 1, steps = 1 }, "off" },
}
local ladderButtons = {}
local function showLadder()
	for style, b in ladderButtons do
		b.BackgroundColor3 = if Audio.ladder.style == style then rgb(64, 140, 92) else rgb(62, 54, 86)
	end
end
local function apply(preset)
	for key, value in preset[2] do Effects.tune[key] = value end
	for key, value in preset[3] do Audio.mix[key].Volume = value end
	Audio.ladder.style = preset[4]
	showLadder()
	refreshAll()
end

text("FX lab", 22, Color3.new(1, 1, 1), true, 30)
text("Click any ore block on the wall to break it.", 14)
heading("The piece")
local tiers = { [0] = "no gleam", "glints", "more glints", "Pure: bloom", "Flawless: ring and light", "Perfect: gold" }
slider("Purity", 50, 100, 0.5, function() return state.purity end, function(v) state.purity = v end, function(v)
	return string.format("%.1f%%  ·  %s", v, tiers[Purity.gleam(v)])
end)
toggle("Random purity each time", "randomPurity")
toggle("Hold to keep mining", "auto")
toggle("Seen as another miner's break", "quiet")
toggle("Reduce motion", "calm", function(on) player:SetAttribute("MenuMotion", not on) end)
heading("Pick's limit")
text("A small extra under the break of the hardest ore your pick can cut. Play it alone, or switch it on to hear it with every ore you break here.", 13, nil, false, 52)
buttons({ { "▶  Play the pick's-limit sound", function() Audio.peak() end } }, 300)
toggle("Play it with every ore I break", "limitEvery", function(on) Audio.limit.every = on end)
slider("Its level", 0, 2.5, 0.05, function() return Audio.limit.level end, function(v) Audio.limit.level = v; if keep then keep.Text = numbers() end end)

heading("This ore's sound")
local chosenLabel = text("", 14, Color3.new(1, 1, 1), true, 24)
text("Break an ore, then shape its sound: the recording it is cut from (its body), and up to two soft glass notes after it.", 13, nil, false, 38)
local function changed()
	if not table.find(touched, chosen) then table.insert(touched, chosen) end
	if keep then keep.Text = numbers() end
end
local function voice() return Audio.voices[chosen] end
-- The recording the body is cut from. The pick's taps follow once the choice is put in the game.
local bodyButtons = {}
local function showBody()
	for key, b in bodyButtons do
		b.BackgroundColor3 = if Audio.bodies[key] == voice().body then rgb(64, 140, 92) else rgb(62, 54, 86)
	end
end
do
	local row = Instance.new("Frame")
	row.BackgroundTransparency, row.Size, row.AutomaticSize = 1, UDim2.new(1, 0, 0, 0), Enum.AutomaticSize.Y
	local flow = Instance.new("UIGridLayout")
	flow.CellSize, flow.CellPadding, flow.Parent = UDim2.fromOffset(96, 30), UDim2.fromOffset(6, 6), row
	for _, pair in { { "knock", "Stone knock" }, { "crunch", "Coal crunch" }, { "clink", "Gold clink" }, { "clank", "Metal clank" },
		{ "crack", "Crystal crack" }, { "ring", "Gem ring" } } do
		bodyButtons[pair[1]] = button(row, pair[2], UDim2.fromOffset(96, 30), function()
			voice().body = Audio.bodies[pair[1]]
			showBody()
			changed()
			if byName[chosen] then breakBlock(byName[chosen]) end
		end)
	end
	place(row)
end
slider("Body length", 0.08, 0.9, 0.01, function() return voice().length end, function(v) voice().length = v; changed() end,
	function(v) return string.format("%.2f s", v) end)
slider("Body level", 0, 0.4, 0.005, function() return voice().level end, function(v) voice().level = v; changed() end,
	function(v) return string.format("%.3f", v) end)
slider("Body pitch", 0.4, 2.2, 0.01, function() return voice().pitch end, function(v) voice().pitch = v; changed() end)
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
		function(v) ping(true)[3] = v; changed() end, function(v) return if v == 0 then "none" else string.format("%.2f", v) end)
	slider("Glass note " .. i .. " pitch", -24, 28, 1, function() local n = ping() return if n then n[1] else 0 end,
		function(v) ping(true)[1] = v; changed() end, function(v) return string.format("%+d semitones from C5", v) end)
	slider("Glass note " .. i .. " ring", 0.05, 1.5, 0.05, function() local n = ping() return if n then n[4] else 0.5 end,
		function(v) ping(true)[4] = v; changed() end, function(v) return string.format("%.2f s", v) end)
end
buttons({ { "▶  Break it again", function() if byName[chosen] then breakBlock(byName[chosen]) end end } }, 300)

heading("Starting points")
local presetRow = {}
for _, preset in presets do
	table.insert(presetRow, { preset[1], function() apply(preset) end })
end
buttons(presetRow, 146)
heading("Break effects")
for _, key in fxKeys do
	slider(fxNames[key], 0, 2, 0.05, function() return Effects.tune[key] end, function(v) Effects.tune[key] = v; if keep then keep.Text = numbers() end end)
end
heading("Sound levels")
for _, key in mixKeys do
	slider(mixNames[key], 0, 2, 0.05, function() return Audio.mix[key].Volume end, function(v) Audio.mix[key].Volume = v; if keep then keep.Text = numbers() end end)
end
text("Footsteps: a few steps on each kind of ground.", 13)
local function walk(kind)
	return function()
		for i = 0, 4 do task.delay(i * 0.31, Audio.step, kind) end
	end
end
buttons({ { "On dirt", walk("earth") }, { "On rock", walk("rock") }, { "On ore", walk("gem") } }, 96)
text("Streak ladder: each block you break soon after the last plays a pluck one step higher.", 13, nil, false, 38)
do
	local row = Instance.new("Frame")
	row.BackgroundTransparency, row.Size = 1, UDim2.new(1, 0, 0, 30)
	local flow = Instance.new("UIGridLayout")
	flow.CellSize, flow.CellPadding, flow.Parent = UDim2.fromOffset(96, 30), UDim2.fromOffset(6, 6), row
	for _, pair in { { "rise", "Glass rise" }, { "low", "Low, woody" }, { "off", "Off" } } do
		ladderButtons[pair[1]] = button(row, pair[2], UDim2.fromOffset(96, 30), function()
			Audio.ladder.style = pair[1]
			showLadder()
			if keep then keep.Text = numbers() end
		end)
	end
	place(row)
	showLadder()
end
slider("Music under it", 0, 100, 5, function() return state.music end, function(v)
	if v > 0 and state.music == 0 then Audio.startHarborMusic() end
	state.music = v
	Audio.volume("MusicVolume", v)
end, function(v) return if v == 0 then "off" else string.format("%d%%", v) end)
heading("Big moments")
text("The mine doorway and the Sell counter stand to the right of the wall.", 13)
local function face(entryName)
	local entry = byName[entryName]
	return if entry then entry.at else V(shift, floor + 6, depth)
end
-- The sounds are the game's own (the reward pop and the unlock notes), as the game plays them.
buttons({
	{ "Level up", function() Audio.unlock(true); Celebrate.levelUp() end },
	{ "Upgrade", function() Audio.reward(1.55); Celebrate.upgrade(rgb(120, 220, 255)) end },
	{ "Starfall", function() Audio.cue("starfall"); Celebrate.starfall(face("Starfall")) end },
	{ "Small sale", function() Audio.reward(1.45); Celebrate.sale(counter.Position, 120) end },
	{ "Huge sale", function() Audio.reward(1.45); Celebrate.sale(counter.Position, 4000000) end },
	{ "New region", function() Celebrate.region(rgb(140, 220, 255)) end },
	{ "Boards go up", function() Audio.reward(1.9); Celebrate.boardsUp(doorway) end },
	{ "Mine opens", function() Audio.reward(1.65); Celebrate.mineOpen(doorway) end },
}, 146)
heading("Purity gleam")
local gleamRow = {}
for level = 3, 5 do
	table.insert(gleamRow, { "gleam " .. level, function() Audio.gleam(level) end })
end
buttons(gleamRow, 96)
heading("Numbers to keep")
text("Send these lines back once a setting feels right. Each ore you reshaped gets a line of its own.", 13, nil, false, 38)
keep = Instance.new("TextBox")
keep.Size, keep.AutomaticSize, keep.BackgroundColor3 = UDim2.new(1, 0, 0, 150), Enum.AutomaticSize.Y, rgb(16, 13, 24)
keep.TextSize, keep.TextColor3, keep.Font = 12, rgb(190, 245, 255), Enum.Font.Code
keep.TextWrapped, keep.TextXAlignment, keep.TextYAlignment = true, Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
keep.ClearTextOnFocus, keep.TextEditable, keep.MultiLine = false, false, true
Instance.new("UICorner", keep).CornerRadius = UDim.new(0, 8)
place(keep)
choose = function(name)
	if not Audio.voices[name] then
		chosenLabel.Text = chosen .. "   (" .. name .. " has no sliders)"
		return
	end
	chosen = name
	chosenLabel.Text = name
	showBody()
	for _, refresh in refreshers do refresh() end
end
choose(chosen)
refreshAll()

-- For automated checks: script.Command:Fire("break", "Gold"), ("preset", 2), ("purity", 97), ("peak"), ("walk", "earth").
local command = Instance.new("BindableEvent")
command.Name, command.Parent = "Command", script
command.Event:Connect(function(what, value)
	if what == "break" and byName[value] then
		breakBlock(byName[value])
	elseif what == "preset" and presets[value] then
		apply(presets[value])
	elseif what == "purity" and type(value) == "number" then
		state.purity = value
		refreshAll()
	elseif what == "peak" then
		Audio.peak()
	elseif what == "walk" then
		walk(value)()
	end
end)
script:SetAttribute("Ready", true)
