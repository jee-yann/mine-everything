-- The Enchanting Altar: a round stone dais with a floating crystal, built from code so the authored
-- island file stays as it is. It stands in the open strip behind spawn, on the way to the south
-- shore, clear of the view from spawn to both leaderboards. Miners walk up from any side: the prompt
-- is on the pedestal in the middle.
local Altar = {}
local rgb = Color3.fromRGB
local smooth, neon = Enum.Material.SmoothPlastic, Enum.Material.Neon
-- Studs south of the spawn pad's centre, and the height of the plaza paving under the altar.
Altar.south, Altar.ground = 21, -0.66
Altar.radius = 6

local function part(model, name, size, at, color, material)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color, p.Material = name, size, at, color, material or smooth
	p.Anchored, p.CanTouch, p.CastShadow = true, false, material ~= neon
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end
-- An upright disc: `y` is its underside, `d` its width.
local function disc(model, name, base, y, height, d, color, material)
	local p = part(model, name, Vector3.new(height, d, d), base * CFrame.new(0, y + height / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end
-- A crystal: a cube stood on its corner. The client turns and bobs anything tagged EnchantCrystal.
local function crystal(model, name, base, y, size, color)
	local p = part(model, name, Vector3.one * size, base * CFrame.new(0, y, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35.26)), color, neon)
	p.CanCollide = false
	p:SetAttribute("Rest", p.CFrame)
	p:AddTag("EnchantCrystal")
	return p
end

-- Builds the altar in `plaza`, `south` studs behind `landing` (the spawn pad). `tag` is a station's
-- name tag to copy. Returns the model and its ProximityPrompt.
function Altar.build(plaza, landing, tag)
	local model = Instance.new("Model")
	model.Name = "Enchanting Altar"
	local base = CFrame.new(landing.Position + Vector3.new(0, Altar.ground, Altar.south))
	local stone, stone2, navy = rgb(62, 58, 96), rgb(84, 76, 132), rgb(43, 40, 80)
	local gold, violet = rgb(255, 206, 90), rgb(190, 150, 255)
	local d = Altar.radius * 2
	-- The dais: two steps, a gold band and a ring of runes.
	disc(model, "Dais step", base, 0, 0.75, d, stone)
	disc(model, "Dais band", base, 0.75, 0.1, d - 0.5, gold)
	disc(model, "Dais step", base, 0.85, 0.6, d - 2.6, stone2)
	local ring = disc(model, "Rune ring", base, 1.45, 0.06, d - 3.6, violet, neon)
	ring.CanCollide = false
	disc(model, "Rune floor", base, 1.45, 0.1, d - 4.6, navy).CanCollide = false
	for i = 0, 7 do
		local at = base * CFrame.Angles(0, math.rad(i * 45 + 22.5), 0) * CFrame.new(0, 1.58, -(d - 4.1) / 2 + 1.05)
		local rune = part(model, "Rune", Vector3.new(0.5, 0.08, 1.1), at, if i % 2 == 0 then gold else violet, neon)
		rune.CanCollide = false
	end
	-- The pedestal and the crystal over it.
	local pedestal = disc(model, "Pedestal", base, 1.45, 2.3, 2.8, navy)
	disc(model, "Pedestal foot", base, 1.45, 0.5, 3.6, stone)
	disc(model, "Pedestal top", base, 3.75, 0.35, 3.6, gold)
	disc(model, "Pedestal bowl", base, 4.1, 0.12, 2.6, violet, neon).CanCollide = false
	local heart = crystal(model, "Altar crystal", base, 6.9, 2.1, rgb(214, 160, 255))
	crystal(model, "Altar crystal core", base, 6.9, 1.2, rgb(255, 240, 255))
	local glow = Instance.new("PointLight")
	glow.Color, glow.Range, glow.Brightness, glow.Shadows, glow.Parent = violet, 20, 1.3, false, heart
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(rgb(255, 240, 255), violet)
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	sparks.Lifetime, sparks.Rate, sparks.Speed = NumberRange.new(1.2, 2), 9, NumberRange.new(0.6, 1.6)
	sparks.SpreadAngle, sparks.LightEmission, sparks.Acceleration = Vector2.new(180, 180), 0.8, Vector3.new(0, 1.2, 0)
	sparks.Parent = heart
	local beam = disc(model, "Altar beam", base, 8.6, 22, 0.5, violet, neon)
	beam.CanCollide, beam.Transparency = false, 0.78
	-- Four obelisks, each under a shard in the colour of one of the rebirth layers' ores.
	for i, color in { rgb(255, 96, 40), rgb(255, 128, 232), rgb(140, 206, 255), rgb(255, 240, 176) } do
		local post = base * CFrame.Angles(0, math.rad(i * 90 - 45), 0) * CFrame.new(0, 0, -(Altar.radius - 0.8))
		part(model, "Obelisk foot", Vector3.new(1.5, 0.5, 1.5), post * CFrame.new(0, 1.0, 0), stone2)
		part(model, "Obelisk", Vector3.new(1.0, 3.4, 1.0), post * CFrame.new(0, 2.95, 0), stone)
		part(model, "Obelisk cap", Vector3.new(1.3, 0.25, 1.3), post * CFrame.new(0, 4.78, 0), gold)
		local shard = crystal(model, "Obelisk shard", post, 5.9, 0.75, color)
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness, light.Shadows, light.Parent = color, 8, 0.7, false, shard
	end
	-- Walk up from any side.
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name, prompt.ActionText, prompt.ObjectText = "Service", "Enchant your pick", "Enchanting Altar"
	prompt.MaxActivationDistance, prompt.RequiresLineOfSight, prompt.HoldDuration = Altar.radius + 3.5, false, 0
	prompt.Parent = pedestal
	if tag then
		local sign = tag:Clone()
		sign.CFrame, sign.Anchored = base * CFrame.new(0, 11.2, 0), true
		local title = sign:FindFirstChild("Title", true)
		if title then title.Text, title.TextColor3 = "Enchanting", rgb(226, 196, 255) end
		sign.Parent = model
	end
	model.PrimaryPart = pedestal
	model.Parent = plaza
	return model, prompt
end

return Altar
