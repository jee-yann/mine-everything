local shared = game:GetService("ReplicatedStorage").Shared
local Config = require(shared.GameConfig)
local Ores = require(shared.Ores)
local Purity = require(shared.OrePurity)
local Audio = require(script.Parent.HarborAudio)
local Tween = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Effects = {}
Effects.__index = Effects
local rng = Random.new()
local idleRim, workingRim = 1.25, 0.85
-- How strong each part of a block break is, as a multiplier (1 is the designed amount, 0 turns it
-- off). These rebalance the break for every ore at once; the FX lab (lab/README.md) has a slider
-- for each.
--   flash  the hit flash        dust   the dust puff          sparks  metal sparks, gem shards, glints
--   chips  the flying chips     ring   the shockwave ring     light   the flash of light down the tunnel
--   rays   light rays, swirl    gleam  the purity gleam       pop     the block's own bright pop
--   beam   the column of light over an Epic or rarer find
Effects.tune = { flash = 1, dust = 1, sparks = 1, chips = 1, ring = 1, light = 1, rays = 1, gleam = 1, pop = 1, beam = 1 }
local tune = Effects.tune
-- Whether this miner wants the flashier parts (menu motion on, Reduce Motion off).
local function lively()
	local player = game:GetService("Players").LocalPlayer
	return player:GetAttribute("MenuMotion") ~= false and not game:GetService("GuiService").ReducedMotionEnabled
end
function Effects.new()
	local self = setmetatable({ activeChips = 0, lastBurst = 0, markers = {}, oreLabels = {} }, Effects)
	local preview = Instance.new("Folder")
	preview.Name, preview.Parent = "MiningSelection", workspace
	self.preview = preview
	local sparkOrigin = Instance.new("Attachment")
	sparkOrigin.Name, sparkOrigin.Parent = "Ore discovery", workspace.Terrain
	local glints = Instance.new("ParticleEmitter")
	glints.Texture, glints.Rate, glints.LightEmission = "rbxassetid://4963436775", 0, 1 -- the VFX pack's star
	glints.Lifetime, glints.Speed = NumberRange.new(0.28, 0.48), NumberRange.new(2, 8)
	glints.SpreadAngle, glints.Size = Vector2.new(120, 120), NumberSequence.new(0.75, 0)
	glints.Parent = sparkOrigin
	self.glints, self.sparkOrigin = glints, sparkOrigin
	self.breakRig = Effects.breakRig()
	return self
end

-- The reusable emitters a block break fires (see Effects:burst). They sit on one attachment that
-- moves to each break and turns to face out of the rock, and only ever Emit, so nothing is made or
-- destroyed per break.
local textures = require(shared.CosmeticLooks).textures
local function nums(...)
	local points = {}
	for i, pair in { ... } do points[i] = NumberSequenceKeypoint.new(pair[1], pair[2]) end
	return NumberSequence.new(points)
end
function Effects.breakRig()
	local at = Instance.new("Attachment")
	at.Name, at.Parent = "Block break", workspace.Terrain
	local function emitter(name, texture, light)
		local e = Instance.new("ParticleEmitter")
		e.Name, e.Texture, e.Rate, e.Enabled = name, texture, 0, true
		e.LightEmission, e.LightInfluence = light, 1 - light
		e.Parent = at
		return e
	end
	local rig = { at = at }
	-- A hit flash that pops and fades in a tenth of a second.
	rig.flash = emitter("Hit flash", textures.glow, 1)
	rig.flash.Lifetime, rig.flash.Speed = NumberRange.new(0.12), NumberRange.new(0)
	rig.flash.Transparency = nums({ 0, 0.15 }, { 1, 1 })
	-- Dust in the rock's colour, pushed out of the face and settling.
	rig.dust = emitter("Break dust", textures.smoke, 0)
	rig.dust.Lifetime, rig.dust.Speed = NumberRange.new(0.35, 0.7), NumberRange.new(4, 10)
	rig.dust.Drag, rig.dust.SpreadAngle, rig.dust.Acceleration = 6, Vector2.new(110, 110), Vector3.new(0, -2, 0)
	rig.dust.Transparency = nums({ 0, 0.45 }, { 1, 1 })
	rig.dust.Rotation, rig.dust.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-60, 60)
	-- Hot sparks off metal, arcing down.
	rig.sparks = emitter("Metal sparks", textures.embers, 1)
	rig.sparks.Lifetime, rig.sparks.Speed = NumberRange.new(0.3, 0.6), NumberRange.new(12, 22)
	rig.sparks.Acceleration, rig.sparks.Drag, rig.sparks.SpreadAngle = Vector3.new(0, -40, 0), 2, Vector2.new(60, 60)
	rig.sparks.Orientation, rig.sparks.Brightness = Enum.ParticleOrientation.VelocityParallel, 2
	rig.sparks.Size = nums({ 0, 0.5 }, { 1, 0 })
	rig.sparks.Color = ColorSequence.new(Color3.fromRGB(255, 250, 220), Color3.fromRGB(255, 140, 40))
	-- Glassy shards off gems, tumbling.
	rig.shards = emitter("Crystal shards", textures.shards, 1)
	rig.shards.Brightness = 1.6
	rig.shards.Lifetime, rig.shards.Speed = NumberRange.new(0.4, 0.75), NumberRange.new(8, 14)
	rig.shards.Acceleration, rig.shards.Drag, rig.shards.SpreadAngle = Vector3.new(0, -30, 0), 1.5, Vector2.new(75, 75)
	rig.shards.Rotation, rig.shards.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-300, 300)
	rig.shards.Size = nums({ 0, 0.9 }, { 1, 0.15 })
	-- Glitter in the ore's colour: every mineral twinkles a little as it breaks.
	rig.specks = emitter("Ore glitter", textures.glint, 1)
	rig.specks.Lifetime, rig.specks.Speed = NumberRange.new(0.35, 0.7), NumberRange.new(5, 12)
	rig.specks.Acceleration, rig.specks.Drag, rig.specks.SpreadAngle = Vector3.new(0, -14, 0), 2, Vector2.new(80, 80)
	rig.specks.RotSpeed, rig.specks.Size = NumberRange.new(-200, 200), nums({ 0, 0.34 }, { 1, 0 })
	-- Rare and up: a shockwave ring, then light rays and a swirl for the rarest.
	rig.ring = emitter("Shockwave", textures.ring, 1)
	rig.ring.Lifetime, rig.ring.Speed = NumberRange.new(0.35), NumberRange.new(0)
	rig.ring.Transparency = nums({ 0, 0.15 }, { 1, 1 })
	rig.rays = emitter("Light rays", textures.rays, 1)
	rig.rays.Lifetime, rig.rays.Speed = NumberRange.new(0.55), NumberRange.new(0)
	rig.rays.Rotation, rig.rays.RotSpeed = NumberRange.new(0, 360), NumberRange.new(30, 60)
	rig.rays.Transparency = nums({ 0, 0.3 }, { 1, 1 })
	rig.swirl = emitter("Find swirl", textures.vortex, 1)
	rig.swirl.Lifetime, rig.swirl.Speed = NumberRange.new(0.6), NumberRange.new(0)
	rig.swirl.Rotation, rig.swirl.RotSpeed = NumberRange.new(0, 360), NumberRange.new(220, 320)
	rig.swirl.Transparency = nums({ 0, 0.25 }, { 1, 1 })
	-- Epic and up: a flash of the ore's light across the tunnel.
	for _, e in { rig.flash, rig.ring, rig.rays, rig.swirl } do
		e.Brightness = 2.5
	end
	rig.light = Instance.new("PointLight")
	rig.light.Name, rig.light.Brightness, rig.light.Shadows, rig.light.Parent = "Find light", 0, false, at
	-- The purity gleam (Effects:gleam) has its own attachment and emitters, so it never recolours the
	-- break's particles in flight and Vein Miner's extra blocks can't move it off the cut.
	local pure = Instance.new("Attachment")
	pure.Name, pure.Parent = "Purity gleam", workspace.Terrain
	rig.pure = pure
	local function gleamer(name, texture)
		local e = Instance.new("ParticleEmitter")
		e.Name, e.Texture, e.Rate, e.LightEmission, e.LightInfluence, e.Brightness = name, texture, 0, 1, 0, 1.8
		e.Parent = pure
		return e
	end
	-- Glints that spray out of the face and fall like glitter.
	rig.glints = gleamer("Purity glints", textures.star)
	rig.glints.Lifetime, rig.glints.SpreadAngle, rig.glints.Drag = NumberRange.new(0.5, 0.9), Vector2.new(80, 80), 1.5
	rig.glints.Brightness, rig.glints.Acceleration = 1.4, Vector3.new(0, -9, 0)
	rig.glints.Rotation, rig.glints.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-240, 240)
	rig.glints.Transparency = nums({ 0, 0 }, { 0.7, 0.1 }, { 1, 1 })
	-- Pure and up: one soft four-point sparkle that blooms and turns.
	rig.bloom = gleamer("Purity bloom", textures.sparkle)
	rig.bloom.Brightness = 1.6
	rig.bloom.Lifetime, rig.bloom.Speed = NumberRange.new(0.5), NumberRange.new(0)
	rig.bloom.Rotation, rig.bloom.RotSpeed = NumberRange.new(0, 360), NumberRange.new(70, 110)
	rig.bloom.Transparency = nums({ 0, 0.1 }, { 0.6, 0.35 }, { 1, 1 })
	-- Flawless and up: a pale ring; Perfect adds a gold crown of rays.
	rig.halo = gleamer("Purity halo", textures.ring)
	rig.halo.Lifetime, rig.halo.Speed = NumberRange.new(0.45), NumberRange.new(0)
	rig.halo.Transparency = nums({ 0, 0.1 }, { 1, 1 })
	rig.crown = gleamer("Purity crown", textures.rays)
	rig.crown.Lifetime, rig.crown.Speed = NumberRange.new(0.8), NumberRange.new(0)
	rig.crown.Rotation, rig.crown.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-40, 40)
	rig.crown.Transparency = nums({ 0, 0.2 }, { 1, 1 })
	rig.flare = Instance.new("PointLight")
	rig.flare.Name, rig.flare.Brightness, rig.flare.Shadows, rig.flare.Parent = "Purity flare", 0, false, pure
	return rig
end
-- A celebration sound (HarborAudio cues). `pitch` under 1.52 is a crate-spin tick; higher, a reward.
function Effects:chime(pitch)
	if pitch < 1.52 then Audio.tick(pitch) else Audio.reward(pitch) end
end
function Effects:cue(name)
	Audio.cue(name)
end
local function newMarker(brightness)
	local marker = Instance.new("Part")
	marker.Name, marker.Anchored, marker.Transparency = "Selected block", true, 1
	marker.CanCollide, marker.CanTouch, marker.CanQuery, marker.CastShadow = false, false, false, false
	marker.Size = Vector3.one * Config.Cell
	local corners = {}
	for x = 0, 1 do
		for y = 0, 1 do
			for z = 0, 1 do
				local index = Vector3.new(x, y, z)
				local corner = Instance.new("Attachment")
				-- Sit just outside the faces so the front rim stays visible against flush rock.
				corner.Position = (index - Vector3.one * 0.5) * (Config.Cell + 0.04)
				corner.Parent, corners[index] = marker, corner
			end
		end
	end
	for index, corner in corners do
		for _, axis in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } do
			local neighbor = corners[index + axis]
			if neighbor then
				local edge = Instance.new("Beam")
				edge.Name, edge.Attachment0, edge.Attachment1 = "Rim", corner, neighbor
				edge.FaceCamera, edge.Segments, edge.LightInfluence = true, 1, 0
				edge.LightEmission, edge.Brightness = 0.65, brightness
				edge.Color = ColorSequence.new(Color3.fromRGB(94, 238, 205))
				edge.Width0, edge.Width1 = 0.085, 0.085
				edge.Transparency = NumberSequence.new(0.04)
				edge.Parent = marker
			end
		end
	end
	return marker
end

local function surveyLight(name)
	local mount = Instance.new("Attachment")
	mount.Name, mount.Parent = name, workspace.Terrain
	local light = Instance.new("PointLight")
	light.Brightness, light.Shadows, light.Enabled, light.Parent = 1, true, false, mount
	return mount, light
end

function Effects:oreLight(point, constellation)
	self.oreLights = self.oreLights or {}
	local limit = if constellation then 8 else 4
	if #self.oreLights >= limit then
		table.remove(self.oreLights, 1):Destroy()
	end
	local mount, light = surveyLight("Miner’s firefly")
	mount.WorldPosition = point
	light.Color, light.Range, light.Enabled = Color3.fromRGB(130, 242, 208), 12, true
	table.insert(self.oreLights, mount)
	task.delay(if constellation then 30 else 15, function()
		local i = table.find(self.oreLights, mount)
		if i then
			table.remove(self.oreLights, i)
			mount:Destroy()
		end
	end)
end

function Effects:clearOreLights()
	for _, mount in self.oreLights or {} do
		mount:Destroy()
	end
	self.oreLights = {}
end

function Effects:setMiningLight(facePoint, range, tint)
	local active = facePoint ~= nil
	if active ~= (self.faceLamp ~= nil and self.faceLamp.Enabled) then
		-- Keep the edge readable without a cyan bloom over the lantern's pool.
		for _, marker in self.markers do
			for _, edge in marker:GetChildren() do
				if edge:IsA("Beam") then edge.Brightness = if active then workingRim else idleRim end
			end
		end
	end
	if facePoint then
		if not self.faceLamp then
			self.faceMount, self.faceLamp = surveyLight("Face lantern")
		end
		self.faceMount.WorldPosition = facePoint
		self.faceLamp.Range, self.faceLamp.Color, self.faceLamp.Enabled = range, tint, true
	elseif self.faceLamp then
		self.faceLamp.Enabled = false
	end
end

function Effects:aim(cells)
	local count = if cells then #cells else 0
	for i = count + 1, self.visibleCount or 0 do
		self.markers[i].Parent = nil
	end
	self.visibleCount = count
	if cells then
		for i, center in cells do
			local marker = self.markers[i]
			if not marker then
				marker = newMarker(if self.faceLamp and self.faceLamp.Enabled then workingRim else idleRim)
				self.markers[i] = marker
			end
			if marker.Position ~= center then
				marker.Position = center
			end
			if not marker.Parent then
				marker.Parent = self.preview
			end
		end
	end
end
-- A five-print fracture atlas. Each point names its parent joint. Off-centre
-- spines split into finer veins; only complete strokes appear on an impact.
local joints = {
	{ 62, 66, 0, 0 },
	{ 54, 56, 1, 1 },
	{ 73, 60, 1, 1 },
	{ 59, 76, 1, 1 },
	{ 46, 47, 2, 2 },
	{ 48, 61, 2, 2 },
	{ 86, 59, 3, 2 },
	{ 75, 49, 3, 2 },
	{ 55, 87, 4, 2 },
	{ 69, 82, 4, 2 },
	{ 42, 33, 5, 3 },
	{ 33, 42, 5, 3 },
	{ 36, 68, 6, 3 },
	{ 94, 48, 7, 3 },
	{ 98, 65, 7, 3 },
	{ 78, 35, 8, 3 },
	{ 65, 42, 8, 3 },
	{ 41, 96, 9, 3 },
	{ 54, 103, 9, 3 },
	{ 77, 95, 10, 3 },
	{ 32, 19, 11, 4 },
	{ 46, 22, 11, 4 },
	{ 15, 30, 12, 4 },
	{ 21, 68, 13, 4 },
	{ 28, 80, 13, 4 },
	{ 105, 33, 14, 4 },
	{ 115, 58, 15, 4 },
	{ 104, 77, 15, 4 },
	{ 79, 18, 16, 4 },
	{ 92, 24, 16, 4 },
	{ 57, 29, 17, 4 },
	{ 27, 111, 18, 4 },
	{ 24, 96, 18, 4 },
	{ 51, 117, 19, 4 },
	{ 90, 105, 20, 4 },
	{ 79, 112, 20, 4 },
	{ 24, 0, 21, 5 },
	{ 50, 12, 22, 5 },
	{ 0, 24, 23, 5 },
	{ 0, 73, 24, 5 },
	{ 15, 89, 25, 5 },
	{ 128, 24, 26, 5 },
	{ 128, 51, 27, 5 },
	{ 117, 91, 28, 5 },
	{ 75, 0, 29, 5 },
	{ 104, 0, 30, 5 },
	{ 56, 15, 31, 5 },
	{ 24, 128, 32, 5 },
	{ 0, 104, 33, 5 },
	{ 48, 128, 34, 5 },
	{ 104, 128, 35, 5 },
	{ 83, 125, 36, 5 },
}
local function inkLine(gui, from, to, stage, name)
	local delta = to - from
	local bar = Instance.new("Frame")
	bar.Name, bar.BackgroundColor3, bar.BorderSizePixel = name, Color3.fromRGB(45, 33, 38), 0
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromOffset((from.X + to.X) / 2, (from.Y + to.Y) / 2)
	bar.Size = UDim2.fromOffset(delta.Magnitude + 0.8, 3.5 - stage * 0.43)
	bar.Rotation = math.deg(math.atan2(delta.Y, delta.X))
	bar.BackgroundTransparency = 0.04 + stage * 0.025
	bar.Visible, bar.Parent = false, gui
	return bar
end
local function facePrint(part, face, group, turn)
	local gui = Instance.new("SurfaceGui")
	gui.Name, gui.Face, gui.Adornee = face.Name, face, part
	gui.SizingMode, gui.CanvasSize = Enum.SurfaceGuiSizingMode.FixedSize, Vector2.new(128, 128)
	gui.AlwaysOnTop, gui.LightInfluence, gui.ZOffset = false, 1, 0
	gui.Parent = group
	local positions, strokes = {}, {}
	for i, j in joints do
		local x, y = j[1], j[2]
		for _ = 1, turn do
			x, y = 128 - y, x
		end
		local point = Vector2.new(x, y)
		positions[i] = point
		if i == 1 then
			continue
		end
		local from = positions[j[3]]
		local delta = point - from
		local tip
		if delta.Magnitude > 11 and i % 4 ~= 0 then
			local across = Vector2.new(-delta.Y, delta.X)
			local bend = from + delta * (0.35 + 0.1 * (i % 3)) + across * (if i % 2 == 0 then 0.17 else -0.15)
			tip = inkLine(gui, bend, point, j[4], "Fracture tip")
			point = bend
		end
		table.insert(strokes, { bar = inkLine(gui, from, point, j[4], "Vein"), tip = tip, stage = j[4] })
	end
	return strokes
end
function Effects:clearDamage()
	if self.fracture then
		self.fracture:Destroy()
	end
	self.fracture, self.cracked, self.inkFaces, self.crackStep = nil, nil, nil, nil
end
function Effects:damage(part, progress)
	if not part or not part.Parent or progress <= 0 then
		self:clearDamage()
		return
	end
	if self.cracked ~= part then
		self:clearDamage()
		local group = Instance.new("Folder")
		group.Name, group.Parent = "Fractures", part
		self.fracture, self.cracked, self.inkFaces = group, part, {}
	end
	local stage = math.min(5, 1 + math.floor(progress * 5.5))
	local mask = part:GetAttribute("OpenFaces") or 0
	if self.crackStep == stage and self.crackMask == mask then
		return
	end
	self.crackStep, self.crackMask = stage, mask
	local cell = (part.Position / Config.Cell):Floor()
	for _, face in Enum.NormalId:GetEnumItems() do
		if not bit32.btest(mask, bit32.lshift(1, face.Value)) then
			continue
		end
		if not self.inkFaces[face] then
			self.inkFaces[face] = facePrint(part, face, self.fracture, (cell.X + cell.Y + cell.Z + face.Value) % 4)
		end
		for _, stroke in self.inkFaces[face] do
			stroke.bar.Visible = stroke.stage <= stage
			if stroke.tip then
				stroke.tip.Visible = stroke.bar.Visible
			end
		end
	end
end
-- One label per ore in a cut, anchored at a cell that actually yielded that ore.
function Effects:labels(finds, loot, normal, distant)
	for name, center in finds do
		local ore = Ores.byName[name]
		local anchor = Instance.new("Attachment")
		anchor.Name, anchor.Parent = "Ore find", workspace.Terrain
		anchor.WorldPosition = center + normal * (Config.Cell * 0.5)
		local gui = Instance.new("BillboardGui")
		gui.Name, gui.Size, gui.MaxDistance, gui.LightInfluence = "Ore popup", UDim2.fromScale(7.4, 5), 64, 0
		-- Your own finds stay in front of the rock around them.
		gui.AlwaysOnTop = not distant
		gui.StudsOffsetWorldSpace = Vector3.new(0, 0.3, 0)
		gui.Parent = anchor
		local label = Instance.new("TextLabel")
		label.Size, label.BackgroundTransparency, label.TextScaled = UDim2.fromScale(1, 0.27), 1, true
		label.Font, label.Text, label.TextColor3 =
			Enum.Font.FredokaOne,
			"+" .. loot[name] .. " " .. (if distant
					and ore.secret
					and not game.Players.LocalPlayer:GetAttribute("Found" .. name)
				then "???"
				else name),
			ore.color:Lerp(Color3.new(1, 1, 1), 0.38)
		local outline = Instance.new("UIStroke")
		outline.Color, outline.Thickness, outline.Parent = Color3.fromRGB(38, 49, 76), 2, label
		label.Parent = gui
		if not distant then self.oreLabels[name] = gui end
		Tween:Create(
			gui,
			TweenInfo.new(1.05, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ StudsOffsetWorldSpace = Vector3.new(0, 1.9, 0) }
		):Play()
		local fade = TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.95)
		Tween:Create(label, fade, { TextTransparency = 1 }):Play()
		Tween:Create(outline, fade, { Transparency = 1 }):Play()
		Debris:AddItem(anchor, 1.42)
	end
end
function Effects:assay(name, grade, quantity, newBest)
	local popup = self.oreLabels[name]
	if not popup or not popup.Parent then return end
	self.oreLabels[name] = nil
	-- One short line each, so none of them is cut off.
	local lines = {
		{ "Purity", Purity.text(grade) .. " pure", if Purity.gleam(grade) >= 5 then Color3.fromRGB(255, 214, 110) else Color3.fromRGB(190, 245, 255) },
		{ "Value", Purity.multiplierText(grade) .. " value", Color3.fromRGB(255, 220, 120) },
	}
	if newBest then table.insert(lines, { "Best", "Personal best!", Color3.fromRGB(150, 255, 140) }) end
	if quantity > 1 then table.insert(lines, { "Bonus", "Bonus ore!", Color3.fromRGB(255, 170, 220) }) end
	for i, line in lines do
		local detail = Instance.new("TextLabel")
		detail.Name, detail.BackgroundTransparency = line[1], 1
		detail.Position, detail.Size = UDim2.fromScale(0, 0.27 + (i - 1) * 0.18), UDim2.fromScale(1, 0.175)
		detail.Font, detail.TextScaled = Enum.Font.FredokaOne, true
		detail.Text, detail.TextColor3 = line[2], line[3]
		local outline = Instance.new("UIStroke")
		outline.Color, outline.Thickness, outline.Parent = Color3.fromRGB(38, 49, 76), 2, detail
		detail.Parent = popup
		local fade = TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.9)
		Tween:Create(detail, fade, { TextTransparency = 1 }):Play()
		Tween:Create(outline, fade, { Transparency = 1 }):Play()
	end
end

-- A ring of force that swells from `point`: the cave pulse, and an enchant power going off (`color`).
function Effects:pulse(point, radius, color)
	local shell = Instance.new("Part")
	shell.Name, shell.Shape, shell.Material = "Cave pulse", Enum.PartType.Ball, Enum.Material.ForceField
	shell.Color, shell.Transparency = color or Color3.fromRGB(98, 217, 230), 0.65
	shell.Size, shell.Position = Vector3.one * 1.5, point
	shell.Anchored, shell.CanCollide, shell.CanTouch, shell.CanQuery, shell.CastShadow = true, false, false, false, false
	shell.Parent = workspace
	Tween:Create(shell, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * (radius * 2), Transparency = 1 }):Play()
	Debris:AddItem(shell, 0.4)
end

function Effects:burst(point, spread, ore, quiet)
	local now = os.clock()
	if now - self.lastBurst < 0.085 then
		return
	end
	self.lastBurst = now
	local camera = workspace.CurrentCamera
	local outward = if camera and (camera.CFrame.Position - point).Magnitude > 0.1
		then (camera.CFrame.Position - point).Unit
		else Vector3.yAxis
	local rank = Ores.rarityRank[ore.rarity] or 1
	local rare = rank >= Ores.rarityRank.Rare
	if rare then
		self.sparkOrigin.WorldPosition = point + outward * (Config.Cell / 2 + 0.5)
		self.glints.Color = ColorSequence.new(ore.color, Color3.new(1, 1, 1))
		self.glints:Emit(math.round((if quiet then 5 else 9 + 3 * (rank - Ores.rarityRank.Rare)) * tune.sparks))
	end
	self:breakFx(point + outward * (Config.Cell / 2 + 0.3), outward, ore, rank, quiet)
	local kind = Audio.familyOf(ore.name)
	local gem = kind == "crystal" or kind == "celestial"
	local motion = not quiet and lively()
	-- A mining streak (Audio.pluck) adds a few more stars to each block of the chain.
	local chain = if quiet or ore.host then 0 else Audio.streakStep()
	if chain >= 3 and not rare then
		self.sparkOrigin.WorldPosition = point + outward * (Config.Cell / 2 + 0.5)
		self.glints.Color = ColorSequence.new(ore.color:Lerp(Color3.new(1, 1, 1), 0.5), Color3.new(1, 1, 1))
		self.glints:Emit(math.round(math.min(chain - 2, 6) * tune.sparks))
	end
	-- The block's own pop: for a blink the whole block glows in its colour and swells, like a bubble
	-- bursting. Barely there for dirt and stone, clear for ore.
	if motion and tune.pop > 0 then
		local pop = Instance.new("Part")
		pop.Name, pop.Anchored, pop.CanCollide, pop.CanTouch, pop.CanQuery, pop.CastShadow = "Block pop", true, false, false, false, false
		pop.Material, pop.Color = Enum.Material.Neon, ore.color:Lerp(Color3.new(1, 1, 1), 0.55)
		pop.Size, pop.CFrame, pop.Transparency = Vector3.one * Config.Cell * 0.98, CFrame.new(point), if ore.host then 0.86 else 0.62
		pop.Parent = workspace
		Tween:Create(pop, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.one * Config.Cell * (1 + 0.16 * tune.pop), Transparency = 1 }):Play()
		Debris:AddItem(pop, 0.2)
	end
	-- Epic and up: a column of the ore's light stands over the find for half a second. Starfall has
	-- its own pillar (Celebrate.starfall).
	if motion and tune.beam > 0 and rank >= Ores.rarityRank.Epic and ore.name ~= "Starfall" then
		local height = (6 + 2 * (rank - Ores.rarityRank.Epic)) * tune.beam
		local beam = Instance.new("Part")
		beam.Name, beam.Anchored, beam.CanCollide, beam.CanTouch, beam.CanQuery, beam.CastShadow = "Find beam", true, false, false, false, false
		beam.Shape, beam.Material, beam.Color = Enum.PartType.Cylinder, Enum.Material.Neon, ore.color:Lerp(Color3.new(1, 1, 1), 0.45)
		beam.Size, beam.Transparency = Vector3.new(0.4, 1.1, 1.1), 0.4
		beam.CFrame = CFrame.new(point) * CFrame.Angles(0, 0, math.rad(90))
		beam.Parent = workspace
		Tween:Create(beam, TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ Size = Vector3.new(height, 0.9, 0.9), CFrame = CFrame.new(point + Vector3.yAxis * height / 2) * CFrame.Angles(0, 0, math.rad(90)) }):Play()
		task.delay(0.24, function()
			Tween:Create(beam, TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1, Size = Vector3.new(height, 0.12, 0.12) }):Play()
		end)
		Debris:AddItem(beam, 0.66)
	end
	for i = 1, math.min(math.round((if rare then 10 else 6) * tune.chips), 28 - self.activeChips) do
		-- What flies out matches what broke: glassy shards off gems, round nuggets off metal, and
		-- studded chunks off rock and earth.
		local chip = Instance.new(if gem then "WedgePart" else "Part")
		chip.Name, chip.Anchored, chip.CanCollide, chip.CanTouch, chip.CanQuery, chip.CastShadow =
			"Ore chip", true, false, false, false, false
		local size = rng:NextNumber(0.55, 1.05) * (if rare then 1.25 else 1)
		if gem then
			chip.Size, chip.Material = Vector3.new(size * 0.55, size * 1.7, size * 0.7), if i % 2 == 0 then Enum.Material.Neon else Enum.Material.Glass
			chip.Color = ore.color:Lerp(Color3.new(1, 1, 1), if i % 2 == 0 then 0.25 else 0)
		elseif kind == "metal" then
			chip.Shape, chip.Size = Enum.PartType.Ball, Vector3.one * size * 0.95
			chip.Material, chip.Color = (if rare and i % 2 == 0 then Enum.Material.Neon else Enum.Material.Metal), ore.color
		else
			chip.Size, chip.Color, chip.Material =
				Vector3.new(size * 1.65, size * 0.72, size),
				ore.color,
				if rare and i % 2 == 0 then Enum.Material.Neon else Enum.Material.Plastic
		end
		chip.TopSurface, chip.BottomSurface = Enum.SurfaceType.Studs, Enum.SurfaceType.Smooth
		local drift = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.3, 1), rng:NextNumber(-1, 1))
		local start = point + outward * (Config.Cell / 2) + drift * math.min(spread * 0.5, 4)
		chip.CFrame = CFrame.new(start) * CFrame.Angles(i, 0, i * 0.7)
		chip.Parent = workspace
		self.activeChips += 1
		chip.Destroying:Once(function()
			self.activeChips -= 1
		end)
		local finish = CFrame.new(start + drift * 3 + outward * 3 + Vector3.yAxis) * CFrame.Angles(i * 0.4, i, i * 0.7)
		Tween:Create(
			chip,
			TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = finish, Size = Vector3.one * 0.09, Transparency = 1 }
		):Play()
		Debris:AddItem(chip, 0.36)
	end
end

-- A block a Reborn talent took along with the cut: the light version of its break, on its own face.
function Effects:veinCut(point, ore, normal)
	local outward = if typeof(normal) == "Vector3" and normal.Magnitude > 0.5 then normal.Unit else Vector3.yAxis
	self:breakFx(point + outward * (Config.Cell / 2 + 0.3), outward, ore, Ores.rarityRank[ore.rarity] or 1, true)
end

-- The rewarding part of a break, layered like the sounds: every block pops with a hit flash and
-- dust in its colour; metal throws hot sparks and gems tinted shards; then each rarity adds more.
-- Rare: a shockwave ring. Epic: a flash of the ore's light down the tunnel. Legendary: light rays.
-- Mythic: a swirl and a second ring. Starfall: all of it, bigger. Other miners' breaks (`quiet`) get
-- a lighter version, and Reduce Motion (or the menu-motion setting) drops the flashes, light and rays.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local stone = Color3.fromRGB(150, 145, 140)
local dustFor = { earth = 12, rock = 8, metal = 4, crystal = 3, celestial = 4 }
function Effects:breakFx(origin, outward, ore, rank, quiet)
	local rig = self.breakRig
	if not rig then return end
	local player = Players.LocalPlayer
	local motion = not quiet and player:GetAttribute("MenuMotion") ~= false and not GuiService.ReducedMotionEnabled
	local kind = Audio.familyOf(ore.name)
	local side = outward:Cross(Vector3.yAxis)
	side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
	rig.at.WorldCFrame = CFrame.fromMatrix(origin, side, outward)
	local color, glow = ore.color, ore.color:Lerp(Color3.new(1, 1, 1), 0.45)
	local amount = if quiet then 0.5 else 1

	if motion and tune.flash > 0 then
		local size = (2.2 + 0.55 * rank) * tune.flash
		rig.flash.Size = nums({ 0, size * 0.6 }, { 1, size })
		rig.flash.Color = ColorSequence.new(glow)
		rig.flash:Emit(1)
	end
	local dust = math.ceil((dustFor[kind] or 4) * amount * tune.dust)
	rig.dust.Color = ColorSequence.new(color:Lerp(stone, if kind == "earth" then 0.15 else 0.45))
	rig.dust.Size = nums({ 0, if kind == "earth" then 1.4 else 1 }, { 1, if kind == "earth" then 3.4 else 2.6 })
	rig.dust:Emit(dust)
	if kind == "metal" then
		rig.sparks:Emit(math.ceil((10 + 2 * rank) * amount * tune.sparks))
	elseif kind == "crystal" or kind == "celestial" then
		rig.shards.Color = ColorSequence.new(glow, color)
		rig.shards:Emit(math.ceil((6 + 2 * rank) * amount * tune.sparks))
	end
	if not ore.host then
		rig.specks.Color = ColorSequence.new(Color3.new(1, 1, 1), glow)
		rig.specks:Emit(math.ceil((3 + rank) * amount * tune.sparks))
	end
	if rank < Ores.rarityRank.Rare then return end

	if motion and tune.ring > 0 then
		local reach = (3 + rank) * tune.ring
		rig.ring.Color = ColorSequence.new(glow, color)
		rig.ring.Size = nums({ 0, 0.6 }, { 1, reach })
		rig.ring:Emit(1)
	end
	if rank >= Ores.rarityRank.Epic and motion then
		rig.light.Color, rig.light.Range = glow, 10 + 2 * rank
		rig.light.Brightness = (2.5 + 0.6 * rank) * tune.light
		Tween:Create(rig.light, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	end
	if rank >= Ores.rarityRank.Legendary and motion and tune.rays > 0 then
		rig.rays.Color = ColorSequence.new(glow, color)
		rig.rays.Size = nums({ 0, 1 }, { 1, (4 + rank) * tune.rays })
		rig.rays:Emit(if rank >= 7 then 2 else 1)
	end
	if rank >= Ores.rarityRank.Mythic and motion then
		if tune.rays > 0 then
			rig.swirl.Color = ColorSequence.new(glow, color)
			rig.swirl.Size = nums({ 0, 1 }, { 1, (2 + rank * 0.6) * tune.rays })
			rig.swirl:Emit(1)
		end
		if tune.ring > 0 then
			task.delay(0.09, function()
				rig.ring.Size = nums({ 0, 0.6 }, { 1, (5 + rank) * tune.ring })
				rig.ring:Emit(1)
			end)
		end
	end
	if rank >= 7 and motion then
		-- Starfall: a second, larger wave of shards and glints after the first.
		task.delay(0.14, function()
			rig.shards:Emit(math.round(18 * tune.sparks))
			self.glints:Emit(math.round(16 * tune.sparks))
		end)
	end
end

-- The purity gleam: a second beat just after the break, when the assay lands. The purer the piece,
-- the more it shines, on a smooth scale from 65% up: more, faster, bigger glints in pale ice-white;
-- from 90% (Pure) a soft sparkle bloom; from 98% (Flawless) a ring and a flash of light; and at a
-- perfect 100% everything turns gold, with a crown of rays and a second wave. It sits apart from the
-- rarity layers, so a common ore at 100% still feels special. Reduce Motion keeps fewer glints only.
local ice, gold = Color3.fromRGB(190, 245, 255), Color3.fromRGB(255, 200, 80)
function Effects:gleam(grade, point)
	local rig = self.breakRig
	local level = Purity.gleam(grade)
	if not rig or level == 0 or typeof(point) ~= "Vector3" or tune.gleam <= 0 then return end
	local motion = Players.LocalPlayer:GetAttribute("MenuMotion") ~= false and not GuiService.ReducedMotionEnabled
	-- 0 at 65%, 1 at 100%, eased so the top of the range climbs fastest.
	local t = math.clamp((grade - Purity.gleams[1]) / (Purity.ceiling - Purity.gleams[1]), 0, 1) ^ 1.5
	local perfect = level >= 5
	local camera = workspace.CurrentCamera
	local outward = if camera and (camera.CFrame.Position - point).Magnitude > 0.1
		then (camera.CFrame.Position - point).Unit
		else Vector3.yAxis
	local side = outward:Cross(Vector3.yAxis)
	side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
	rig.pure.WorldCFrame = CFrame.fromMatrix(point + outward * (Config.Cell / 2 + 0.4), side, outward)
	local tint = if perfect then gold else ice
	task.delay(0.07, function()
		Audio.gleam(level)
		rig.glints.Color = ColorSequence.new(Color3.new(1, 1, 1), tint)
		rig.glints.Size = nums({ 0, 0.25 + 0.2 * t }, { 0.2, 0.35 + 0.3 * t }, { 1, 0 })
		rig.glints.Speed = NumberRange.new(7 + 4 * t, 12 + 10 * t)
		local count = math.round((3 + 13 * t) * tune.gleam)
		rig.glints:Emit(if motion then count else math.ceil(count / 2))
		if not motion then return end
		if level >= 3 then
			rig.bloom.Color = ColorSequence.new(tint)
			rig.bloom.Size = nums({ 0, 1.2 }, { 0.3, 2.5 + 2.5 * t }, { 1, 1.5 + 1.5 * t })
			rig.bloom:Emit(1)
		end
		if level >= 4 then
			rig.halo.Color = ColorSequence.new(Color3.new(1, 1, 1), tint)
			rig.halo.Size = nums({ 0, 0.8 }, { 1, if perfect then 9 else 6 })
			rig.halo:Emit(1)
			rig.flare.Color, rig.flare.Range = tint, if perfect then 20 else 14
			rig.flare.Brightness = (if perfect then 5 else 3) * tune.gleam
			Tween:Create(rig.flare, TweenInfo.new(if perfect then 0.9 else 0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
		end
		if perfect then
			rig.crown.Color = ColorSequence.new(Color3.fromRGB(255, 250, 225), gold)
			rig.crown.Size = nums({ 0, 1.5 }, { 0.4, 8 }, { 1, 9 })
			rig.crown:Emit(1)
			task.delay(0.16, function()
				rig.halo.Size = nums({ 0, 0.8 }, { 1, 12 })
				rig.halo:Emit(1)
				rig.glints:Emit(10)
			end)
		end
	end)
end

return Effects
