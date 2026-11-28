-- Big-moment effects in the world, on this client: a level-up rising around your miner, sparks
-- circling you when you upgrade, and a pillar of light where you unearth a Starfall. Everything is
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

return Celebrate
