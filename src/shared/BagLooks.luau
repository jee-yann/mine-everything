-- Bag skins: what each one looks like, built from plain parts so the same recipe draws the miner's
-- back (server/ProspectorKit), the Inventory preview and Try On. `build(id, scale)` returns a Model
-- whose PrimaryPart is "Bag root", centred where the default field pack sits, facing -Z (out of the
-- miner's back is +Z in the torso's space, so the model is welded with the pack's C0).
local Looks = {}
local rgb = Color3.fromRGB

local function part(model, name, size, cframe, color, material, transparency, shape)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color = name, size, cframe, color
	p.Material, p.Transparency = material or Enum.Material.SmoothPlastic, transparency or 0
	if shape then p.Shape = shape end
	p.CanCollide, p.CanTouch, p.CanQuery, p.Massless, p.Anchored = false, false, false, true, true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end
local function at(x, y, z, rx, ry, rz)
	return CFrame.new(x, y, z) * CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
end

-- Each recipe draws into `m` at scale 1, centred on the origin, the back of the bag at z = -0.38.
local recipes = {}

recipes.GoldfishJar = function(m)
	part(m, "Jar", Vector3.new(1.3, 1.5, 0.9), at(0, -0.05, 0.05), rgb(190, 235, 255), Enum.Material.Glass, 0.55)
	part(m, "Water", Vector3.new(1.18, 1.05, 0.78), at(0, -0.22, 0.05), rgb(80, 170, 235), Enum.Material.Glass, 0.45)
	part(m, "Lid", Vector3.new(1.0, 0.22, 0.75), at(0, 0.78, 0.05), rgb(200, 70, 60))
	part(m, "Fish", Vector3.new(0.42, 0.26, 0.16), at(-0.05, -0.15, 0.2), rgb(255, 140, 40))
	part(m, "Fish tail", Vector3.new(0.16, 0.26, 0.08), at(0.24, -0.15, 0.2, 0, 0, 45), rgb(255, 170, 70))
	part(m, "Bubble", Vector3.new(0.12, 0.12, 0.12), at(-0.3, 0.2, 0.25), rgb(230, 250, 255), Enum.Material.Glass, 0.3, Enum.PartType.Ball)
	part(m, "Pebbles", Vector3.new(1.1, 0.18, 0.7), at(0, -0.72, 0.05), rgb(150, 120, 90))
end

recipes.HotDog = function(m)
	-- Cylinders run along X, so each is turned upright.
	part(m, "Bun", Vector3.new(1.9, 0.8, 0.8), at(0, 0, -0.05, 0, 0, 90), rgb(222, 160, 80), nil, nil, Enum.PartType.Cylinder)
	part(m, "Sausage", Vector3.new(2.2, 0.45, 0.45), at(0, 0, 0.28, 0, 0, 90), rgb(196, 70, 50), nil, nil, Enum.PartType.Cylinder)
	for i = -2, 2 do
		part(m, "Mustard", Vector3.new(0.12, 0.42, 0.06), at(0.12 * ((i % 2 == 0) and 1 or -1), i * 0.36, 0.48, 0, 0, 30 * ((i % 2 == 0) and 1 or -1)), rgb(255, 214, 40))
	end
end

recipes.NinjaScroll = function(m)
	part(m, "Scroll", Vector3.new(2.0, 0.62, 0.62), at(0, 0.05, 0, 0, 0, -18), rgb(238, 222, 180), nil, nil, Enum.PartType.Cylinder)
	for _, x in { -1.05, 1.05 } do
		part(m, "Roller", Vector3.new(0.18, 0.78, 0.78), CFrame.new() * at(0, 0.05, 0, 0, 0, -18) * CFrame.new(x, 0, 0), rgb(120, 60, 40), nil, nil, Enum.PartType.Cylinder)
	end
	part(m, "Band", Vector3.new(0.28, 0.66, 0.66), at(0, 0.05, 0, 0, 0, -18), rgb(190, 40, 50), nil, nil, Enum.PartType.Cylinder)
	part(m, "Seal", Vector3.new(0.3, 0.3, 0.08), at(0, 0.05, 0.36, 0, 0, 45), rgb(160, 20, 30))
	part(m, "Strap", Vector3.new(0.12, 1.6, 0.08), at(0, 0, -0.3), rgb(70, 50, 40))
end

recipes.FishBucket = function(m)
	part(m, "Bucket", Vector3.new(1.3, 1.3, 1.0), at(0, -0.1, 0.05), rgb(150, 160, 172), Enum.Material.Metal)
	part(m, "Rim", Vector3.new(1.4, 0.14, 1.1), at(0, 0.58, 0.05), rgb(110, 118, 130), Enum.Material.Metal)
	part(m, "Water", Vector3.new(1.2, 0.08, 0.9), at(0, 0.5, 0.05), rgb(80, 160, 230), Enum.Material.Glass, 0.25)
	part(m, "Fish", Vector3.new(0.34, 0.7, 0.18), at(0.1, 0.82, 0.1, 0, 0, -18), rgb(120, 175, 120))
	part(m, "Fish tail", Vector3.new(0.4, 0.14, 0.12), at(0.2, 1.2, 0.1, 0, 0, -18), rgb(100, 155, 100))
	part(m, "Handle", Vector3.new(1.3, 0.08, 0.08), at(0, 0.95, 0.05), rgb(80, 84, 92), Enum.Material.Metal)
end

recipes.ShrineBox = function(m)
	part(m, "Box", Vector3.new(1.4, 1.9, 0.85), at(0, 0, 0), rgb(120, 70, 40), Enum.Material.WoodPlanks)
	part(m, "Frame", Vector3.new(1.5, 0.16, 0.92), at(0, 0.88, 0), rgb(60, 36, 24))
	part(m, "Frame", Vector3.new(1.5, 0.16, 0.92), at(0, -0.88, 0), rgb(60, 36, 24))
	part(m, "Lattice", Vector3.new(0.9, 0.5, 0.05), at(0, 0.45, 0.44), rgb(40, 24, 18))
	part(m, "Eye glow", Vector3.new(0.14, 0.1, 0.04), at(-0.16, 0.45, 0.46), rgb(255, 120, 170), Enum.Material.Neon)
	part(m, "Eye glow", Vector3.new(0.14, 0.1, 0.04), at(0.16, 0.45, 0.46), rgb(255, 120, 170), Enum.Material.Neon)
	part(m, "Charm", Vector3.new(0.3, 0.6, 0.03), at(0.38, -0.25, 0.44, 0, 0, 6), rgb(245, 235, 210))
	part(m, "Charm ink", Vector3.new(0.06, 0.4, 0.02), at(0.38, -0.25, 0.46, 0, 0, 6), rgb(170, 30, 30))
	part(m, "Rope", Vector3.new(1.45, 0.1, 0.9), at(0, -0.2, 0, 0, 0, 0), rgb(220, 190, 120))
end

recipes.TreasureChest = function(m)
	part(m, "Chest", Vector3.new(1.6, 1.0, 0.9), at(0, -0.3, 0), rgb(150, 92, 48), Enum.Material.WoodPlanks)
	part(m, "Lid", Vector3.new(1.66, 0.5, 0.96), at(0, 0.38, -0.08, -18, 0, 0), rgb(130, 78, 40), Enum.Material.WoodPlanks)
	for _, x in { -0.62, 0.62 } do
		part(m, "Band", Vector3.new(0.14, 1.05, 0.95), at(x, -0.3, 0), rgb(230, 180, 60), Enum.Material.Metal)
	end
	part(m, "Lock", Vector3.new(0.26, 0.3, 0.1), at(0, 0.0, 0.48), rgb(240, 200, 80), Enum.Material.Metal)
	for i = 1, 5 do
		part(m, "Coin", Vector3.new(0.08, 0.3, 0.3), at(-0.5 + i * 0.18, 0.25 + (i % 2) * 0.06, 0.22, 0, 90, 0), rgb(255, 210, 60), Enum.Material.Neon, nil, Enum.PartType.Cylinder)
	end
end

recipes.StarfallSatchel = function(m)
	part(m, "Satchel", Vector3.new(1.58, 1.62, 0.75), at(0, 0, 0), rgb(70, 50, 120))
	part(m, "Flap", Vector3.new(1.62, 0.54, 0.8), at(0, 0.59, 0.02), rgb(46, 32, 88))
	part(m, "Star", Vector3.new(0.5, 0.5, 0.16), at(0, -0.05, 0.42, 0, 0, 45), rgb(214, 180, 255), Enum.Material.Neon)
	part(m, "Star", Vector3.new(0.3, 0.3, 0.18), at(0, -0.05, 0.43), rgb(255, 245, 255), Enum.Material.Neon)
	part(m, "Trim", Vector3.new(1.64, 0.08, 0.82), at(0, 0.3, 0.02), rgb(240, 200, 90))
	local glow = Instance.new("PointLight")
	glow.Color, glow.Range, glow.Brightness, glow.Shadows = rgb(190, 150, 255), 6, 0.6, false
	glow.Parent = m:FindFirstChild("Star")
end

-- A model of skin `id` at `scale`, or nil. The PrimaryPart "Bag root" sits at its centre.
function Looks.build(id, scale)
	local recipe = recipes[id]
	if not recipe then return nil end
	local m = Instance.new("Model")
	m.Name = "Bag skin"
	recipe(m)
	local root = part(m, "Bag root", Vector3.new(0.2, 0.2, 0.2), CFrame.new(), Color3.new(), nil, 1)
	m.PrimaryPart = root
	if scale and scale ~= 1 then m:ScaleTo(scale) end
	return m
end

Looks.recipes = recipes
return Looks
