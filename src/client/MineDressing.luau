-- Dresses the mine for its theme (shared/MineThemes): rock piles and rubble at irregular spots along
-- the entrance hall's walls, so it reads as a dug-out mine rather than a tiled room, the theme's own
-- growth on the ceiling, and its particles drifting around you underground. It rebuilds
-- whenever the mine renews. Client-only and decorative: nothing here collides or can be mined.
local Run = game:GetService("RunService")
local Rep = game:GetService("ReplicatedStorage")
local Config = require(Rep.Shared.GameConfig)
local Themes = require(Rep.Shared.MineThemes)
local Dressing = {}

local function part(parent, name, size, cframe, color, material, transparency)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = name, true, false, false, false
	p.Size, p.CFrame, p.Color = size, cframe, color
	p.Material, p.Transparency = material or Enum.Material.SmoothPlastic, transparency or 0
	local face = Enum.SurfaceType.Smooth
	p.TopSurface, p.BottomSurface = face, face
	p.Parent = parent
	return p
end

local function hanging(folder, theme, at, rng, scale)
	local kind = theme.decor
	local long = rng:NextNumber(1.2, 2.6) * scale
	local spin = CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	if kind == "stalactite" then
		local rock = theme.rock[rng:NextInteger(1, #theme.rock)]
		for step = 0, 2 do
			local w = (1.4 - step * 0.42) * scale
			part(folder, "Stalactite", Vector3.new(w, long / 3, w), CFrame.new(at - Vector3.yAxis * (long / 6 + step * long / 3)) * spin,
				rock:Lerp(Color3.new(0, 0, 0), step * 0.08))
		end
	elseif kind == "icicle" then
		part(folder, "Icicle", Vector3.new(0.6, long * 1.4, 0.6) * Vector3.new(scale, 1, scale), CFrame.new(at - Vector3.yAxis * long * 0.7) * spin,
			Color3.fromRGB(200, 236, 255), Enum.Material.Glass, 0.25)
	elseif kind == "moss" then
		for strand = 1, 4 do
			local off = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))
			part(folder, "Hanging moss", Vector3.new(0.18, long * rng:NextNumber(0.6, 1.3), 0.18),
				CFrame.new(at + off - Vector3.yAxis * long * 0.4), Color3.fromRGB(116, 190, 92))
		end
		part(folder, "Moss", Vector3.new(2.6, 0.2, 2.2) * scale, CFrame.new(at - Vector3.yAxis * 0.1) * spin, Color3.fromRGB(92, 160, 80))
	elseif kind == "ember" then
		part(folder, "Ember crack", Vector3.new(3.2 * scale, 0.1, 0.26), CFrame.new(at - Vector3.yAxis * 0.05) * spin,
			Color3.fromRGB(255, 124, 52), Enum.Material.Neon)
	elseif kind == "crystal" then
		for shard = 1, 3 do
			local tilt = CFrame.Angles(math.rad(rng:NextNumber(-25, 25)), 0, math.rad(rng:NextNumber(-25, 25)))
			part(folder, "Crystal", Vector3.new(0.5, long * rng:NextNumber(0.7, 1.2), 0.5) * Vector3.new(scale, 1, scale),
				CFrame.new(at) * spin * tilt * CFrame.new(0, -long * 0.45, 0), Color3.fromRGB(196, 150, 255), Enum.Material.Neon, 0.15)
		end
	elseif kind == "stars" then
		for _ = 1, 4 do
			local off = Vector3.new(rng:NextNumber(-2, 2), 0, rng:NextNumber(-2, 2))
			part(folder, "Star speck", Vector3.new(0.26, 0.06, 0.26), CFrame.new(at + off - Vector3.yAxis * 0.03) * CFrame.Angles(0, math.rad(45), 0),
				Color3.fromRGB(255, 245, 210), Enum.Material.Neon)
		end
	end
end

function Dressing.start(origin)
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "Mine dressing", workspace
	local floorY = origin.Y + Config.FloorY
	local ceil = floorY + 12 -- the hall's height: rock piles stop short of it
	local halfX, midX = Config.HallHalfWidth, origin.X
	local zBack, zFront = origin.Z + Config.HallBack, origin.Z + Config.HallFront
	-- Drifting motes follow the camera underground: a clear box that emits through its volume.
	local motes = part(workspace, "Mine motes", Vector3.new(44, 18, 44), CFrame.new(origin), Color3.new(1, 1, 1), nil, 1)
	motes.CastShadow = false
	local emitter = Instance.new("ParticleEmitter")
	emitter.Shape, emitter.ShapeStyle, emitter.LightEmission, emitter.Enabled = Enum.ParticleEmitterShape.Box, Enum.ParticleEmitterShapeStyle.Volume, 1, false
	emitter.Lifetime, emitter.Rotation, emitter.RotSpeed = NumberRange.new(3, 6), NumberRange.new(0, 360), NumberRange.new(-30, 30)
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.35), NumberSequenceKeypoint.new(1, 1) })
	emitter.Parent = motes

	-- The ceiling decor hangs where a raycast finds the hall's roof. The hall streams in (and is rebuilt on
	-- a renewal) a moment after this runs, so a build that found no roof tries again shortly, a few times.
	local rebuild, retries = 0, 0
	local build
	local function later(seconds)
		rebuild += 1
		local mine = rebuild
		task.delay(seconds, function()
			if rebuild == mine then build() end
		end)
	end
	function build()
		folder:ClearAllChildren()
		local theme = Themes.byId[Rep:GetAttribute("MineTheme") or ""]
		if not theme then
			emitter.Enabled = false
			return
		end
		local rng = Random.new(Rep:GetAttribute("MineThemeSeed") or 1)
		local function rockColor()
			return theme.rock[rng:NextInteger(1, #theme.rock)]:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.12))
		end
		-- Rock piles: chunks that sit on the floor against a wall and step up it, each a little smaller and
		-- set back, so the hall's edges read as hewn rock. `out` points away from the wall, `along` runs with it.
		local function pile(base, out, along)
			local w, d, h = rng:NextNumber(3.5, 8), rng:NextNumber(2, 3.6), rng:NextNumber(2, 4)
			local y = floorY
			local steps = rng:NextInteger(2, 4)
			local top
			for step = 1, steps do
				local shift = along * rng:NextNumber(-0.8, 0.8)
				local centre = base + shift + out * (d / 2 - 0.9) + Vector3.new(0, y - base.Y + h / 2, 0)
				local look = CFrame.lookAt(centre, centre + out) * CFrame.Angles(0, math.rad(rng:NextNumber(-8, 8)), math.rad(rng:NextNumber(-6, 6)))
				top = part(folder, "Rock pile", Vector3.new(w, h, d), look, rockColor())
				y += h * 0.82
				w, d, h = w * rng:NextNumber(0.55, 0.8), d * rng:NextNumber(0.7, 0.9), h * rng:NextNumber(0.75, 1)
				if y > ceil - 2 then break end
			end
			if theme.decor == "moss" then
				part(folder, "Moss cap", top.Size * Vector3.new(1.05, 0, 0.95) + Vector3.new(0, 0.25, 0), top.CFrame * CFrame.new(0, top.Size.Y / 2 + 0.12, 0), Color3.fromRGB(96, 168, 84))
			elseif theme.decor == "ember" then
				part(folder, "Ember vein", Vector3.new(0.14, top.Size.Y * 0.9, 0.12), top.CFrame * CFrame.new(rng:NextNumber(-1, 1), 0, -top.Size.Z / 2 - 0.02) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-25, 25))), Color3.fromRGB(255, 120, 50), Enum.Material.Neon)
			elseif theme.decor == "crystal" or theme.decor == "icicle" or theme.decor == "stars" then
				local glass = if theme.decor == "icicle" then Color3.fromRGB(190, 232, 255) elseif theme.decor == "stars" then Color3.fromRGB(230, 220, 255) else Color3.fromRGB(196, 150, 255)
				for shard = 1, 3 do
					part(folder, "Rock crystal", Vector3.new(0.5, rng:NextNumber(1.2, 2.4), 0.5),
						top.CFrame * CFrame.new((shard - 2) * 0.7, top.Size.Y / 2 + 0.4, 0) * CFrame.Angles(math.rad(rng:NextNumber(-25, 25)), 0, math.rad((shard - 2) * 20)),
						glass, Enum.Material.Neon, 0.2)
				end
			end
		end
		for _, side in { -1, 1 } do
			local out, along = Vector3.new(-side, 0, 0), Vector3.zAxis
			-- A different number and spacing on each side, so the hall is never mirrored.
			local z = zFront - rng:NextNumber(3, 9)
			while z > zBack + 3 do
				pile(Vector3.new(midX + side * halfX, floorY, z), out, along)
				z -= rng:NextNumber(7, 16)
			end
			-- Loose rubble on the floor near the wall.
			for _ = 1, rng:NextInteger(3, 6) do
				local size = Vector3.new(rng:NextNumber(0.7, 1.6), rng:NextNumber(0.5, 1.1), rng:NextNumber(0.7, 1.6))
				part(folder, "Rubble", size, CFrame.new(midX + side * (halfX - rng:NextNumber(1.5, 4)), floorY + size.Y / 2 - 0.1, rng:NextNumber(zBack + 2, zFront - 2)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.rad(rng:NextNumber(-12, 12))), rockColor())
			end
		end
		do
			local out, along = Vector3.zAxis, Vector3.xAxis
			local x = -halfX + rng:NextNumber(2, 7)
			while x < halfX - 3 do
				pile(Vector3.new(midX + x, floorY, zBack), out, along)
				x += rng:NextNumber(8, 15)
			end
		end
		-- The theme's ceiling growth, clustered toward the walls so the middle of the hall stays open.
		local up = RaycastParams.new()
		up.FilterType, up.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { folder, motes }
		local missed = false
		local function above(x, z)
			local hit = workspace:Raycast(Vector3.new(x, floorY + 4, z), Vector3.yAxis * 14, up)
			return hit and hit.Position.Y
		end
		-- The roof's height over a spot `reach` studs wide, or nil where it isn't open, level roof: a lamp,
		-- a beam, a brace or a miner is in the way, so nothing is hung from the gallery's own fittings.
		local function roofAt(x, z, reach)
			local y = above(x, z)
			if not y then
				missed = true
				return nil
			end
			for _, corner in { Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
				local edge = above(x + corner.X * reach, z + corner.Z * reach)
				if not edge or math.abs(edge - y) > 0.3 then return nil end
			end
			-- Lower than the open roof along the middle of the hall at this depth: it is a fitting, not the roof.
			for _, dx in { -9, 9 } do
				local open = above(midX + dx, z)
				if open and y < open - 0.5 then return nil end
			end
			return y
		end
		for _ = 1, rng:NextInteger(14, 20) do
			local side = if rng:NextNumber() < 0.5 then -1 else 1
			local x, z = midX + side * rng:NextNumber(halfX - 12, halfX - 2.5), rng:NextNumber(zBack + 3, zFront - 3)
			local y = roofAt(x, z, 1.8)
			if y then hanging(folder, theme, Vector3.new(x, y, z), rng, 1.3) end
		end
		if theme.decor == "stars" then
			for _ = 1, 40 do
				local x, z = midX + rng:NextNumber(-halfX + 1, halfX - 1), rng:NextNumber(zBack + 1, zFront - 1)
				local y = roofAt(x, z, 0.2)
				if y then
					part(folder, "Ceiling star", Vector3.new(0.24, 0.05, 0.24), CFrame.new(x, y - 0.03, z) * CFrame.Angles(0, math.rad(45), 0),
						Color3.fromRGB(255, 245, 210), Enum.Material.Neon)
				end
			end
		end
		local p = theme.particle
		emitter.Texture, emitter.Color = p.texture, ColorSequence.new(p.color)
		emitter.Rate, emitter.Speed = p.rate, NumberRange.new(p.speed * 0.5, p.speed)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, p.size), NumberSequenceKeypoint.new(1, 0) })
		emitter.Acceleration = Vector3.new(0, p.rise, 0)
		if missed and retries < 5 then
			retries += 1
			later(3)
		end
	end
	build()
	-- A renewal changes the seed and the theme together, just before the server rebuilds the hall. One
	-- rebuild a moment later sees both new values and the new roof. The old dressing goes at once, so
	-- nothing is left hanging in a hall that is changing.
	local function renewed()
		retries = 0
		folder:ClearAllChildren()
		later(2)
	end
	Rep:GetAttributeChangedSignal("MineThemeSeed"):Connect(renewed)
	Rep:GetAttributeChangedSignal("MineTheme"):Connect(renewed)

	Run.Heartbeat:Connect(function()
		local camera = workspace.CurrentCamera
		local at = camera and camera.CFrame.Position
		local inside = at ~= nil and Config.inMine(at - origin) and Rep:GetAttribute("MineTheme") ~= nil
		emitter.Enabled = inside
		if inside then
			motes.CFrame = CFrame.new(at)
		end
	end)
	return folder
end

return Dressing
