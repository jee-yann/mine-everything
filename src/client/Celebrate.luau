-- Big-moment effects in the world, on this client: a level-up rising around your miner, sparks
-- circling you when you upgrade, a pillar of light where you unearth a Starfall, coins off the Sell
-- counter and off your miner when you sell, a pulse underfoot in a new region, and dust and splinters at the mine doorway when it is
-- boarded up for a renewal and when it reopens. Everything is
-- made on the spot and cleans itself up. With menu motion off or Reduce Motion on, the flashes and
-- the pillar are left out and only a few sparkles show.
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local Tween = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local textures = require(game:GetService("ReplicatedStorage").Shared.CosmeticLooks).textures
local Celebrate = {}

local function motion()
	return Players.LocalPlayer:GetAttribute("MenuMotion") ~= false and not GuiService.ReducedMotionEnabled
end
local function nums(...)
	local points = {}
	for i, pair in { ... } do points[i] = NumberSequenceKeypoint.new(pair[1], pair[2]) end
	return NumberSequence.new(points)
end
local function anchor(at, life)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency = "Celebration", true, false, false, false, 1
	p.Size, p.CFrame = Vector3.one * 0.2, at
	p.Parent = workspace
	Debris:AddItem(p, life)
	return p
end
local function emitter(parent, texture, color, light)
	local e = Instance.new("ParticleEmitter")
	e.Texture, e.Color, e.Rate, e.LightEmission, e.LightInfluence = texture, color, 0, light or 1, 0
	e.Parent = parent
	return e
end
local function root()
	local char = Players.LocalPlayer.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- Level up: a golden ring that rises up the miner, a burst of stars and a brief light.
function Celebrate.levelUp()
	local r = root()
	if not r then return end
	local gold = ColorSequence.new(Color3.fromRGB(255, 236, 150), Color3.fromRGB(255, 180, 60))
	local base = anchor(r.CFrame * CFrame.new(0, -2.6, 0), 3)
	local stars = emitter(base, textures.star, gold)
	stars.Size, stars.Lifetime, stars.Speed = nums({ 0, 0.5 }, { 1, 0 }), NumberRange.new(0.6, 1.1), NumberRange.new(4, 9)
	stars.SpreadAngle, stars.Acceleration, stars.RotSpeed = Vector2.new(30, 30), Vector3.new(0, 6, 0), NumberRange.new(-180, 180)
	stars:Emit(if motion() then 26 else 8)
	if not motion() then return end
	local ring = Instance.new("Part")
	ring.Name, ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch = "Level ring", true, false, false, false
	ring.Shape, ring.Material, ring.Color, ring.Transparency = Enum.PartType.Cylinder, Enum.Material.Neon, Color3.fromRGB(255, 214, 90), 0.2
	ring.Size, ring.CFrame = Vector3.new(0.15, 4.2, 4.2), r.CFrame * CFrame.new(0, -2.6, 0) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	Tween:Create(ring, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = ring.CFrame * CFrame.new(5.2, 0, 0), Size = Vector3.new(0.05, 6, 6), Transparency = 1 }):Play()
	Debris:AddItem(ring, 1)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows = Color3.fromRGB(255, 220, 140), 16, 3, false
	light.Parent = base
	Tween:Create(light, TweenInfo.new(1.2), { Brightness = 0 }):Play()
end

-- Upgrade bought: sparks spiral up around the miner in the upgrade's colour.
function Celebrate.upgrade(color)
	local r = root()
	if not r then return end
	local tint = ColorSequence.new(Color3.new(1, 1, 1), color or Color3.fromRGB(120, 220, 255))
	local base = anchor(r.CFrame * CFrame.new(0, -1.5, 0), 2.5)
	local sparks = emitter(base, textures.glint, tint)
	sparks.Shape, sparks.ShapeStyle = Enum.ParticleEmitterShape.Cylinder, Enum.ParticleEmitterShapeStyle.Surface
	sparks.Size, sparks.Lifetime, sparks.Speed = nums({ 0, 0.4 }, { 1, 0 }), NumberRange.new(0.5, 0.9), NumberRange.new(5, 8)
	sparks.EmissionDirection, sparks.RotSpeed = Enum.NormalId.Top, NumberRange.new(-200, 200)
	base.Size = Vector3.new(3.5, 0.2, 3.5)
	sparks:Emit(if motion() then 30 else 10)
end

-- Starfall unearthed: a pillar of violet light rises from the block and fades, with falling stars.
function Celebrate.starfall(point)
	if typeof(point) ~= "Vector3" then return end
	local base = anchor(CFrame.new(point), 6)
	local stars = emitter(base, textures.star, ColorSequence.new(Color3.fromRGB(255, 245, 255), Color3.fromRGB(181, 133, 255)))
	stars.Size, stars.Lifetime, stars.Speed = nums({ 0, 0.7 }, { 1, 0 }), NumberRange.new(1.2, 2), NumberRange.new(6, 14)
	stars.SpreadAngle, stars.Acceleration, stars.RotSpeed = Vector2.new(40, 40), Vector3.new(0, -6, 0), NumberRange.new(-120, 120)
	stars:Emit(if motion() then 40 else 12)
	if not motion() then return end
	local pillar = Instance.new("Part")
	pillar.Name, pillar.Anchored, pillar.CanCollide, pillar.CanQuery, pillar.CanTouch, pillar.CastShadow = "Starfall pillar", true, false, false, false, false
	pillar.Shape, pillar.Material, pillar.Color, pillar.Transparency = Enum.PartType.Cylinder, Enum.Material.Neon, Color3.fromRGB(140, 92, 240), 0.4
	pillar.Size = Vector3.new(0.5, 2.2, 2.2)
	pillar.CFrame = CFrame.new(point) * CFrame.Angles(0, 0, math.rad(90))
	pillar.Parent = workspace
	Tween:Create(pillar, TweenInfo.new(0.7, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		{ Size = Vector3.new(70, 3.2, 3.2), CFrame = CFrame.new(point + Vector3.yAxis * 35) * CFrame.Angles(0, 0, math.rad(90)) }):Play()
	task.delay(1.6, function()
		Tween:Create(pillar, TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1, Size = Vector3.new(70, 0.6, 0.6) }):Play()
	end)
	Debris:AddItem(pillar, 3.6)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows = Color3.fromRGB(196, 160, 255), 30, 4, false
	light.Parent = base
	Tween:Create(light, TweenInfo.new(3.2), { Brightness = 0 }):Play()
end

-- A sale: gold sparks fountain off the Sell counter, more of them the bigger the sale.
function Celebrate.sale(at, gold)
	if typeof(at) ~= "Vector3" then return end
	local base = anchor(CFrame.new(at + Vector3.yAxis * 1.2), 2.5)
	local count = math.clamp(math.floor(6 + 6 * math.log10(math.max(gold or 1, 1))), 6, 42)
	local coins = emitter(base, textures.glint, ColorSequence.new(Color3.fromRGB(255, 244, 190), Color3.fromRGB(255, 190, 60)))
	coins.Size, coins.Lifetime, coins.Speed = nums({ 0, 0.5 }, { 1, 0 }), NumberRange.new(0.5, 0.95), NumberRange.new(9, 17)
	coins.SpreadAngle, coins.Acceleration, coins.RotSpeed = Vector2.new(28, 28), Vector3.new(0, -38, 0), NumberRange.new(-240, 240)
	coins.EmissionDirection = Enum.NormalId.Top
	coins:Emit(if motion() then count else math.ceil(count / 3))
	if not motion() then return end
	local ring = emitter(base, textures.ring, ColorSequence.new(Color3.fromRGB(255, 220, 120)))
	ring.Size, ring.Transparency = nums({ 0, 1 }, { 1, 5 }), nums({ 0, 0.3 }, { 1, 1 })
	ring.Lifetime, ring.Speed = NumberRange.new(0.45), NumberRange.new(0)
	ring:Emit(1)
end

-- Payday: coins burst up off the miner and rain round them, and a gold ring runs out over the
-- ground (Client.SaleReceipt plays the rest on screen).
function Celebrate.payday(gold)
	local r = root()
	if not r then return end
	local base = anchor(CFrame.new(r.Position + Vector3.yAxis * 1.5), 2.5)
	local count = math.clamp(math.floor(8 + 7 * math.log10(math.max(gold or 1, 1))), 8, 40)
	local coins = emitter(base, textures.glint, ColorSequence.new(Color3.fromRGB(255, 244, 190), Color3.fromRGB(255, 190, 60)))
	coins.Size, coins.Lifetime, coins.Speed = nums({ 0, 0.6 }, { 1, 0 }), NumberRange.new(0.7, 1.2), NumberRange.new(14, 24)
	coins.SpreadAngle, coins.Acceleration, coins.RotSpeed = Vector2.new(35, 35), Vector3.new(0, -45, 0), NumberRange.new(-240, 240)
	coins.EmissionDirection = Enum.NormalId.Top
	coins:Emit(if motion() then count else math.ceil(count / 3))
	if not motion() then return end
	local ground = anchor(CFrame.new(r.Position - Vector3.yAxis * 2.7), 2)
	local ring = emitter(ground, textures.ring, ColorSequence.new(Color3.fromRGB(255, 214, 90)))
	ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	ring.Size, ring.Transparency = nums({ 0, 1 }, { 1, 13 }), nums({ 0, 0.2 }, { 1, 1 })
	ring.Lifetime, ring.Speed, ring.EmissionDirection = NumberRange.new(0.6), NumberRange.new(0.01), Enum.NormalId.Top
	ring:Emit(1)
end

-- A region never reached before this visit: a ring spreads over the ground from the miner in the
-- region's colour, and a few glints rise.
function Celebrate.region(color)
	local r = root()
	if not r then return end
	local tint = ColorSequence.new(Color3.new(1, 1, 1), color or Color3.fromRGB(120, 220, 255))
	local base = anchor(CFrame.new(r.Position - Vector3.yAxis * 2.7), 2.5)
	local glints = emitter(base, textures.glint, tint)
	glints.Size, glints.Lifetime, glints.Speed = nums({ 0, 0.45 }, { 1, 0 }), NumberRange.new(0.7, 1.2), NumberRange.new(3, 7)
	glints.SpreadAngle, glints.EmissionDirection = Vector2.new(60, 60), Enum.NormalId.Top
	glints:Emit(if motion() then 16 else 6)
	if not motion() then return end
	local ring = emitter(base, textures.ring, tint)
	ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	ring.Size, ring.Transparency = nums({ 0, 2 }, { 1, 15 }), nums({ 0, 0.35 }, { 1, 1 })
	ring.Lifetime, ring.Speed, ring.EmissionDirection = NumberRange.new(0.9), NumberRange.new(0.01), Enum.NormalId.Top
	ring:Emit(1)
end

-- The mine is boarded up for a renewal: dust comes off the doorway as the planks go on, with a few
-- sparks off the nails. `doorway` is the middle of the opening, looking along -Z into the mine.
function Celebrate.boardsUp(doorway)
	if typeof(doorway) ~= "CFrame" then return end
	local base = anchor(doorway, 3)
	base.Size = Vector3.new(18, 10, 0.4)
	local dust = emitter(base, textures.smoke, ColorSequence.new(Color3.fromRGB(214, 190, 150), Color3.fromRGB(150, 120, 90)), 0)
	dust.Size, dust.Transparency = nums({ 0, 1.2 }, { 1, 3.4 }), nums({ 0, 0.5 }, { 1, 1 })
	dust.Lifetime, dust.Speed, dust.Drag = NumberRange.new(0.7, 1.3), NumberRange.new(3, 7), 3
	dust.EmissionDirection, dust.SpreadAngle = Enum.NormalId.Back, Vector2.new(25, 25)
	dust.Rotation, dust.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-40, 40)
	dust:Emit(if motion() then 22 else 8)
	if not motion() then return end
	local sparks = emitter(base, textures.embers, ColorSequence.new(Color3.fromRGB(255, 230, 160)))
	sparks.Size, sparks.Lifetime, sparks.Speed = nums({ 0, 0.35 }, { 1, 0 }), NumberRange.new(0.25, 0.5), NumberRange.new(6, 12)
	sparks.EmissionDirection, sparks.SpreadAngle, sparks.Acceleration = Enum.NormalId.Back, Vector2.new(50, 50), Vector3.new(0, -30, 0)
	sparks:Emit(14)
end

-- The mine reopens: splinters and dust burst out of the doorway as the boards fall away, with a
-- sweep of aqua light and stars from the new rock behind them.
function Celebrate.mineOpen(doorway)
	if typeof(doorway) ~= "CFrame" then return end
	local base = anchor(doorway, 4)
	base.Size = Vector3.new(18, 10, 0.4)
	local dust = emitter(base, textures.smoke, ColorSequence.new(Color3.fromRGB(226, 204, 168), Color3.fromRGB(150, 120, 90)), 0)
	dust.Size, dust.Transparency = nums({ 0, 1.6 }, { 1, 5 }), nums({ 0, 0.45 }, { 1, 1 })
	dust.Lifetime, dust.Speed, dust.Drag = NumberRange.new(0.9, 1.6), NumberRange.new(8, 16), 2.5
	dust.EmissionDirection, dust.SpreadAngle = Enum.NormalId.Back, Vector2.new(30, 30)
	dust.Rotation, dust.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-60, 60)
	dust:Emit(if motion() then 30 else 10)
	local chips = emitter(base, textures.square, ColorSequence.new(Color3.fromRGB(196, 139, 80), Color3.fromRGB(124, 77, 44)), 0)
	chips.Size, chips.Lifetime, chips.Speed = nums({ 0, 0.34 }, { 1, 0.22 }), NumberRange.new(0.8, 1.4), NumberRange.new(14, 26)
	chips.EmissionDirection, chips.SpreadAngle, chips.Acceleration = Enum.NormalId.Back, Vector2.new(35, 35), Vector3.new(0, -42, 0)
	chips.Rotation, chips.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-360, 360)
	chips:Emit(if motion() then 36 else 10)
	if not motion() then return end
	local stars = emitter(base, textures.star, ColorSequence.new(Color3.fromRGB(214, 255, 248), Color3.fromRGB(90, 220, 220)))
	stars.Size, stars.Lifetime, stars.Speed = nums({ 0, 0.6 }, { 1, 0 }), NumberRange.new(0.9, 1.6), NumberRange.new(6, 14)
	stars.EmissionDirection, stars.SpreadAngle, stars.RotSpeed = Enum.NormalId.Back, Vector2.new(40, 40), NumberRange.new(-120, 120)
	stars:Emit(24)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows = Color3.fromRGB(150, 240, 235), 34, 3.2, false
	light.Parent = base
	Tween:Create(light, TweenInfo.new(1.8), { Brightness = 0 }):Play()
end

return Celebrate
