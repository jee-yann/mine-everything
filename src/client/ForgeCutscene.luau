-- The forge: buying a Pickaxe upgrade (Power, which brings its speed with it) forges the new pick. About seven seconds, and it can be skipped.
--
-- A forge room, built in the sky for the scene and gone after it, in the island's own blocks: a
-- glowing hearth, an anvil, and the miner's pick lying on it. A hammer comes down three times
-- (sparks, a shake, a bell note climbing with each blow, the steel glowing hotter), then once more,
-- hardest: a flash, a shockwave, and the pick turns into the new one and rises, spinning, in a
-- column of light. The words then say what it's for: its name and Power, the rock it cuts and how
-- deep that lets the miner dig, the ores it opens, and the next pick with a bar of the gold it
-- takes. A row of pips shows how far along the picks they are.
--
-- The pick is built from Shared.PickLooks, the same pieces and colours the miner's own pick is made
-- of (server/Pickaxe), so the one forged here is the one they then hold.
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local Prompts = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Shared = game:GetService("ReplicatedStorage").Shared
local Upgrades, Config, PickLooks = require(Shared.Upgrades), require(Shared.GameConfig), require(Shared.PickLooks)
local W = require(script.Parent.Widgets)
local Audio = require(script.Parent.HarborAudio)
local Burst = require(script.Parent.Burst)

local Forge = {}
local rgb = Color3.fromRGB
local gold, ember, hot, white = rgb(255, 214, 90), rgb(255, 128, 48), rgb(255, 196, 120), rgb(255, 250, 236)
-- When things happen, in seconds from the start. The light in the room takes a moment to settle after
-- the camera arrives, so the scene opens close on the hearth's glowing coals (bright whatever the
-- light) and sweeps to the anvil at `sweep`.
Forge.lit = 0.1
Forge.sweep = { 1.1, 1.5 }
Forge.strikes = { 1.75, 2.55, 3.35 }
Forge.finale = 4.25 -- the last, hardest blow: the new pick
Forge.rise = { 4.4, 5.3 } -- it lifts off the anvil and stands up
Forge.words = 4.7 -- the new name
Forge.canLeave = 6.1 -- from here a tap moves on
Forge.length = 10.2
-- Where the room is built: high in the sky over the island, out of sight.
Forge.stage = CFrame.new(0, 2600, 0)
local pickScale = 2.4

local function ease(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function easeOut(t)
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end
local function easeIn(t)
	t = math.clamp(t, 0, 1)
	return t * t * t
end
local function tween(obj, seconds, goal, style, direction)
	local t = TweenService:Create(obj, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

-- What a new pick is for: its name, the lines that say what it does, and what comes next.
function Forge.details(level, rebirths, goldNow)
	local name = Upgrades.pickNames[level]
	local grade = Config.StoneGrades[level]
	local following = Config.StoneGrades[level + 1]
	local lines = {}
	table.insert(lines, if following
		then string.format("⛏  Cuts %s  ·  dig down to block %d", grade.name, following.depth - 1)
		else string.format("⛏  Cuts %s  ·  every stone in the mine", grade.name))
	local _, ores = Upgrades.unlocks(level)
	if #ores > 0 then
		local shown = table.move(ores, 1, math.min(#ores, 4), 1, {})
		local more = if #ores > 4 then string.format(" +%d", #ores - 4) else ""
		table.insert(lines, "✦  New ores: " .. table.concat(shown, ", ") .. more)
	end
	-- Regions this pick reaches that the last one didn't.
	local from, to = grade.depth, if following then following.depth else math.huge
	local regions = {}
	for _, layer in Config.Layers do
		if layer.depthBlocks > 0 and layer.depthBlocks >= from and layer.depthBlocks < to and (layer.rebirths or 0) <= rebirths then
			table.insert(regions, layer.name)
		end
	end
	if #regions > 0 then table.insert(lines, "🗺  Opens " .. table.concat(regions, ", ")) end
	local nextUp
	if level < #Upgrades.pickNames then
		local price = Upgrades.price("Power", level)
		local need = Upgrades.rebirthsFor("Power", level + 1)
		nextUp = {
			name = Upgrades.pickNames[level + 1], power = level + 1, price = price,
			grade = Config.StoneGrades[level + 1].name,
			rebirths = if need > rebirths then need else nil,
			progress = if price and price > 0 then math.clamp((goldNow or 0) / price, 0, 1) else 0,
		}
	end
	return { name = name, power = level, lines = lines, nextUp = nextUp, total = #Upgrades.pickNames }
end

-- One block of the room. Plain plastic with studs on every face, like the island; metal, glass and
-- neon stay smooth.
local studFaces = { "TopSurface", "BottomSurface", "FrontSurface", "BackSurface", "LeftSurface", "RightSurface" }
local function block(parent, name, size, cf, color, material, class)
	local p = Instance.new(class or "Part")
	p.Name, p.Size, p.CFrame, p.Color = name, size, cf, color
	p.Material = material or Enum.Material.Plastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	local studs = p.Material == Enum.Material.Plastic
	for _, face in studFaces do
		(p :: any)[face] = if studs then Enum.SurfaceType.Studs else Enum.SurfaceType.Smooth
	end
	p.Parent = parent
	return p
end

-- An invisible box: a place to hang a light.
local function emitter(parent, name, size, cf)
	local box = block(parent, name, size, cf, white)
	box.Transparency, box.CastShadow = 1, false
	return box
end

-- The hearth's fire, built from blocks like everything else (no particle textures): flame tongues of
-- stacked neon cubes, a see-through orange shell over a solid yellow heart, that flicker, sway and
-- turn; glowing cube sparks that spit up and fall back; and studded grey cubes of smoke rising into
-- the hood. `base` is the middle of the fire bed. `step` moves it all every frame; `flare` makes it
-- leap and spit (the hammer blows).
local function blockFire(set, base)
	local model = Instance.new("Model")
	model.Name, model.Parent = "Block fire", set
	local fx = { boost = 0, sparkDebt = 0, smokeDebt = 0, rng = Random.new(11) }
	-- Each layer: width, colour, height (times how tall the tongue burns right now).
	local shell = { { 1.15, rgb(232, 62, 24), 1 }, { 0.86, rgb(255, 112, 32), 0.85 }, { 0.58, rgb(255, 160, 48), 0.7 } }
	local heart = { { 0.62, rgb(255, 214, 84), 0.8 }, { 0.38, rgb(255, 246, 190), 0.6 } }
	-- Where each tongue stands on the bed (x, z) and how tall it burns.
	local spots = { { -1.9, 0.15, 0.85 }, { -1.15, -0.3, 1.15 }, { -0.35, 0.2, 1.4 }, { 0.45, -0.2, 1.3 },
		{ 1.25, 0.25, 1.1 }, { 1.95, -0.1, 0.8 }, { -0.75, -0.65, 0.95 }, { 0.85, 0.6, 0.85 } }
	fx.tongues = {}
	for i, spot in spots do
		local tongue = { x = spot[1], z = spot[2], scale = spot[3], phase = i * 1.73, shell = {}, heart = {} }
		for j, layer in shell do
			local cube = block(model, "Flame", Vector3.one, base, layer[2], Enum.Material.Neon)
			cube.Transparency, cube.CastShadow = 0.3, false
			tongue.shell[j] = cube
		end
		for j, layer in heart do
			local cube = block(model, "Flame heart", Vector3.one, base, layer[2], Enum.Material.Neon)
			cube.CastShadow = false
			tongue.heart[j] = cube
		end
		fx.tongues[i] = tongue
	end
	fx.sparks, fx.smoke = {}, {}
	for i = 1, 40 do
		local cube = block(model, "Spark", Vector3.one * 0.2, base, rgb(255, 224, 130), Enum.Material.Neon)
		cube.Transparency, cube.CastShadow = 1, false
		fx.sparks[i] = { part = cube, age = 0, life = 0 }
	end
	for i = 1, 8 do
		local cube = block(model, "Smoke", Vector3.one, base, rgb(84, 72, 74))
		cube.Transparency, cube.CastShadow = 1, false
		fx.smoke[i] = { part = cube, age = 0, life = 0 }
	end
	local hot, cool = rgb(255, 236, 150), rgb(255, 84, 30)
	local function spark(strong)
		for _, s in fx.sparks do
			if s.age >= s.life then
				local r = fx.rng
				s.age, s.life = 0, r:NextNumber(0.8, 1.5)
				s.pos = Vector3.new(r:NextNumber(-2.1, 2.1), 0.6, r:NextNumber(-0.6, 0.6))
				s.vel = Vector3.new(r:NextNumber(-1.3, 1.3), r:NextNumber(4, 7) * (if strong then 1.35 else 1), r:NextNumber(-0.6, 1.4))
				s.spin = r:NextNumber(0, 6)
				s.part.Size = Vector3.one * r:NextNumber(0.13, 0.24)
				return
			end
		end
	end
	local function puff()
		for _, s in fx.smoke do
			if s.age >= s.life then
				local r = fx.rng
				s.age, s.life = 0, r:NextNumber(1.4, 2)
				s.pos = Vector3.new(r:NextNumber(-1, 1), 2.4, r:NextNumber(-0.5, 0.2))
				s.spin = r:NextNumber(0, 6)
				return
			end
		end
	end
	function fx.step(t, dt)
		fx.boost = math.max(0, fx.boost - dt * 1.4)
		local lift = 1 + fx.boost
		for _, tongue in fx.tongues do
			local flick = 0.8 + math.noise(t * 2.4, tongue.phase) * 0.8 + 0.1 * math.sin(t * 11 + tongue.phase)
			local tall = math.clamp(tongue.scale * flick * lift, 0.3, 2)
			local turn = tongue.phase + t * 0.7
			local function stack(cubes, layers, bottom)
				local y = bottom
				for j, cube in cubes do
					local width = layers[j][1] * tongue.scale * (0.92 + 0.08 * math.sin(t * 8 + j * 2 + tongue.phase))
					local height = layers[j][3] * tall
					local sway = math.sin(t * 4.2 + tongue.phase + j) * 0.09 * j * lift
					cube.Size = Vector3.new(width, height, width)
					cube.CFrame = base * CFrame.new(tongue.x + sway, y + height / 2, tongue.z) * CFrame.Angles(0, turn + j * 0.4, sway * 0.6)
					y += height * 0.82
				end
			end
			stack(tongue.shell, shell, 0)
			stack(tongue.heart, heart, 0.05)
		end
		-- Sparks: a few a second, many when the fire flares; up, then falling, cooling as they go.
		fx.sparkDebt += dt * (7 + fx.boost * 40)
		while fx.sparkDebt >= 1 do
			fx.sparkDebt -= 1
			spark(fx.boost > 0.2)
		end
		for _, s in fx.sparks do
			if s.age < s.life then
				s.age += dt
				s.vel += Vector3.new(0, -5 * dt, 0)
				s.pos += s.vel * dt
				local k = math.clamp(s.age / s.life, 0, 1)
				s.part.CFrame = base * CFrame.new(s.pos) * CFrame.Angles(s.spin + t * 3, s.spin, 0)
				s.part.Color = hot:Lerp(cool, k)
				s.part.Transparency = if k < 0.6 then 0 else (k - 0.6) / 0.4
			else
				s.part.Transparency = 1
			end
		end
		-- Smoke: a slow drift of studded grey cubes into the hood, growing as they fade.
		fx.smokeDebt += dt * 2.2
		while fx.smokeDebt >= 1 do
			fx.smokeDebt -= 1
			puff()
		end
		for _, s in fx.smoke do
			if s.age < s.life then
				s.age += dt
				local k = math.clamp(s.age / s.life, 0, 1)
				local size = 0.6 + k * 1.1
				s.part.Size = Vector3.one * size
				s.part.CFrame = base * CFrame.new(s.pos + Vector3.new(0, k * 1.6, -k * 0.4)) * CFrame.Angles(s.spin, s.spin + k, 0)
				s.part.Transparency = 0.35 + 0.65 * k
			else
				s.part.Transparency = 1
			end
		end
	end
	-- The fire leaps (`amount`, up to about 1.5) and spits `sparks` at once.
	function fx.flare(amount, sparks)
		fx.boost = math.min(1.5, fx.boost + amount)
		for _ = 1, sparks do spark(true) end
	end
	fx.step(0, 0)
	return fx
end

-- The room, the anvil and the hammer, around `stage` (the anvil's foot). Returns the parts the scene moves.
local function buildRoom(set, stage)
	local function at(x, y, z) return stage * CFrame.new(x, y, z) end
	local stone, wall, iron = rgb(64, 52, 54), rgb(74, 58, 66), rgb(74, 78, 92)
	local wood, darkWood = rgb(150, 96, 56), rgb(110, 68, 40)
	local brickA, brickB, brickLight = rgb(158, 72, 48), rgb(128, 56, 40), rgb(186, 98, 62)
	block(set, "Floor", Vector3.new(30, 1, 30), at(0, -0.5, 0), stone)
	block(set, "Back wall", Vector3.new(30, 18, 1), at(0, 8.5, -10.5), wall)
	block(set, "Front wall", Vector3.new(30, 18, 1), at(0, 8.5, 16), wall)
	block(set, "Left wall", Vector3.new(1, 18, 30), at(-12.5, 8.5, 2), wall)
	block(set, "Right wall", Vector3.new(1, 18, 30), at(12.5, 8.5, 2), wall)
	block(set, "Ceiling", Vector3.new(30, 1, 30), at(0, 17.5, 2), wall)
	-- A darker stone skirting round the walls, and stone pillars in the back corners.
	local skirt = rgb(54, 44, 50)
	block(set, "Skirting", Vector3.new(24, 2.4, 0.8), at(0, 1.2, -9.7), skirt)
	block(set, "Skirting", Vector3.new(0.8, 2.4, 26), at(-11.7, 1.2, 3), skirt)
	block(set, "Skirting", Vector3.new(0.8, 2.4, 26), at(11.7, 1.2, 3), skirt)
	for _, x in { -11, 11 } do
		block(set, "Pillar", Vector3.new(2.2, 17, 2.2), at(x, 8.5, -9.2), rgb(96, 80, 84))
		block(set, "Pillar cap", Vector3.new(2.8, 1, 2.8), at(x, 16.5, -9.2), rgb(120, 100, 100))
		block(set, "Pillar foot", Vector3.new(2.8, 1, 2.8), at(x, 0.5, -9.2), rgb(120, 100, 100))
	end
	-- Timber beams across the walls, as in the hall.
	for _, x in { -8, 8 } do
		block(set, "Beam post", Vector3.new(1, 17, 1), at(x, 8.5, -9.6), darkWood)
	end
	block(set, "Beam", Vector3.new(24, 1, 1), at(0, 12.5, -9.6), wood)

	-- The hearth on the back wall, off to the left so the new pick has plain wall behind it: a brick
	-- firebox laid in courses, an arch with a keystone, a hood and a chimney, and a real fire in it.
	local hx = -7.2
	block(set, "Hearth plinth", Vector3.new(9.6, 1.2, 4.4), at(hx, 0.6, -8.2), rgb(100, 92, 96))
	block(set, "Hearth bed", Vector3.new(6.4, 0.5, 3), at(hx, 1.45, -8.5), rgb(34, 26, 26))
	block(set, "Firebox back", Vector3.new(6.4, 4.2, 0.5), at(hx, 3.3, -9.75), rgb(32, 22, 22))
	for course = 0, 3 do
		for _, side in { -1, 1 } do
			local color = if (course + (if side < 0 then 0 else 1)) % 2 == 0 then brickA else brickB
			local nudge = if course % 2 == 0 then 0.06 else -0.06
			block(set, "Hearth brick", Vector3.new(1.5, 0.96, 3.8), at(hx + side * (3.95 + nudge), 1.7 + course, -8.3), color)
		end
	end
	block(set, "Hearth arch", Vector3.new(9.4, 1.1, 4.1), at(hx, 5.75, -8.3), brickA)
	block(set, "Keystone", Vector3.new(1.5, 1.5, 4.3), at(hx, 5.85, -8.25), brickLight)
	block(set, "Hearth hood", Vector3.new(10, 1.2, 4.6), at(hx, 6.9, -8.4), rgb(96, 50, 40))
	block(set, "Hood step", Vector3.new(8, 1.2, 4), at(hx, 8.1, -8.7), rgb(112, 58, 44))
	block(set, "Chimney", Vector3.new(4.6, 9, 3), at(hx, 13.2, -8.9), brickB)
	for y = 9.6, 16.6, 2 do
		block(set, "Chimney band", Vector3.new(4.9, 0.4, 3.2), at(hx, y, -8.9), brickLight)
	end
	-- The fire: two logs, charcoal heaped round them, embers glowing between the lumps.
	local log1 = block(set, "Log", Vector3.new(5, 0.9, 0.9), at(hx, 2.15, -8.1) * CFrame.Angles(0, math.rad(12), 0), darkWood)
	log1.Shape = Enum.PartType.Cylinder
	local log2 = block(set, "Log", Vector3.new(4.4, 0.8, 0.8), at(hx + 0.3, 2.6, -8.7) * CFrame.Angles(0, math.rad(-18), math.rad(6)), wood)
	log2.Shape = Enum.PartType.Cylinder
	local rng = Random.new(7)
	for _ = 1, 12 do
		local size = rng:NextNumber(0.6, 1.1)
		block(set, "Charcoal", Vector3.new(size, size * 0.75, size), at(hx + rng:NextNumber(-2.7, 2.7), 1.9 + rng:NextNumber(0, 0.3), -8.4 + rng:NextNumber(-1.1, 1.1))
			* CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 3), 0), if rng:NextNumber() < 0.5 then rgb(38, 32, 32) else rgb(58, 44, 40))
	end
	local coals = {}
	for i = 1, 10 do
		local size = rng:NextNumber(0.3, 0.5)
		local coal = block(set, "Ember", Vector3.new(size, size * 0.8, size), at(hx + rng:NextNumber(-2.4, 2.4), 2.1 + rng:NextNumber(0, 0.35), -8.4 + rng:NextNumber(-0.9, 0.9))
			* CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 3), 0), if i % 3 == 0 then rgb(240, 100, 34) else rgb(210, 60, 22), Enum.Material.Neon)
		coal.CastShadow = false
		coal:SetAttribute("Glow", coal.Color)
		coals[i] = coal
	end
	-- The fire itself: blocks, not particles (blockFire).
	local fireFx = blockFire(set, at(hx, 2.25, -8.4))
	-- The firelight sits at the mouth of the firebox, without shadows: inside it, the bricks, logs and
	-- charcoal kept it from the room.
	local mouth = emitter(set, "Firelight", Vector3.one * 0.2, at(hx, 3.6, -6.4))
	local fire = Instance.new("PointLight")
	fire.Color, fire.Range, fire.Brightness, fire.Shadows = ember, 30, 2.6, false
	fire.Parent = mouth

	-- Lanterns on the side walls, so the corners of the room glow too.
	for _, side in { -1, 1 } do
		local x = side * 11.6
		block(set, "Lantern bracket", Vector3.new(1.2, 0.3, 0.3), at(x - side * 0.6, 9.4, 4), iron, Enum.Material.Metal)
		block(set, "Lantern cap", Vector3.new(1.3, 0.4, 1.3), at(x - side * 1.3, 9.1, 4), darkWood)
		local glass = block(set, "Lantern", Vector3.new(0.9, 1.2, 0.9), at(x - side * 1.3, 8.3, 4), rgb(255, 196, 110), Enum.Material.Neon)
		glass.CastShadow = false
		block(set, "Lantern base", Vector3.new(1.3, 0.3, 1.3), at(x - side * 1.3, 7.55, 4), darkWood)
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = rgb(255, 196, 130), 14, 1.1
		light.Parent = glass
	end
	-- A rack of tools by the right wall, the quench barrel, and a crate of ore by the hearth: the
	-- miner's finds, waiting to be forged.
	block(set, "Rack", Vector3.new(0.6, 5, 6), at(11.7, 4.5, -3), darkWood)
	for i = 0, 2 do
		block(set, "Tongs", Vector3.new(0.3, 3.4, 0.3), at(11.2, 4.8, -5 + i * 2) * CFrame.Angles(0, 0, math.rad(8)), iron, Enum.Material.Metal)
	end
	local barrel = block(set, "Barrel", Vector3.new(3.2, 3, 3), at(9.2, 1.6, 2) * CFrame.Angles(0, 0, math.rad(90)), wood)
	barrel.Shape = Enum.PartType.Cylinder
	for _, y in { 0.7, 2.5 } do
		local hoop = block(set, "Barrel hoop", Vector3.new(0.3, 3.15, 3.15), at(9.2, y, 2) * CFrame.Angles(0, 0, math.rad(90)), iron, Enum.Material.Metal)
		hoop.Shape = Enum.PartType.Cylinder
	end
	local water = block(set, "Water", Vector3.new(0.12, 2.7, 2.7), at(9.2, 3.12, 2) * CFrame.Angles(0, 0, math.rad(90)), rgb(88, 170, 230), Enum.Material.Glass)
	water.Shape, water.Transparency = Enum.PartType.Cylinder, 0.2
	block(set, "Ore crate", Vector3.new(2.8, 1.8, 2.8), at(5.2, 0.9, -7.6), wood)
	block(set, "Crate rim", Vector3.new(3, 0.3, 3), at(5.2, 1.65, -7.6), darkWood)
	local oreColors = { rgb(214, 120, 64), rgb(190, 192, 204), rgb(255, 204, 64), rgb(70, 210, 130), rgb(176, 104, 236), rgb(80, 170, 255) }
	for i, color in oreColors do
		local size = rng:NextNumber(0.6, 0.9)
		local chunk = block(set, "Ore", Vector3.one * size, at(5.2 + rng:NextNumber(-0.9, 0.9), 2 + (i % 2) * 0.35, -7.6 + rng:NextNumber(-0.9, 0.9))
			* CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 3), rng:NextNumber(0, 1)), color)
		chunk.Reflectance = 0.08
	end

	-- The anvil: a flared foot, a waist and a wide face, with its horn to the left, on a stump.
	block(set, "Stump", Vector3.new(4.4, 0.6, 3.2), at(0, -0.1, 0), darkWood)
	block(set, "Anvil foot", Vector3.new(3.8, 0.5, 2.6), at(0, 0.25, 0), iron, Enum.Material.Metal)
	block(set, "Anvil base", Vector3.new(3, 0.9, 2), at(0, 0.95, 0), iron, Enum.Material.Metal)
	block(set, "Anvil waist", Vector3.new(1.6, 1.3, 1.3), at(0, 2.05, 0), rgb(64, 68, 80), Enum.Material.Metal)
	block(set, "Anvil face", Vector3.new(4.6, 0.9, 2), at(0, 3.15, 0), iron, Enum.Material.Metal)
	block(set, "Anvil horn", Vector3.new(2, 0.9, 1.6), at(-3.3, 3.15, 0) * CFrame.Angles(0, math.rad(-90), 0), iron, Enum.Material.Metal, "WedgePart")
	local top = 3.6 -- the anvil's face
	-- Light on the anvil from above, warm.
	local lamp = block(set, "Lamp", Vector3.new(1, 0.4, 1), at(0, 16.8, 2), rgb(255, 220, 160), Enum.Material.Neon)
	local spot = Instance.new("SpotLight")
	spot.Face, spot.Angle, spot.Range, spot.Brightness, spot.Color = Enum.NormalId.Bottom, 70, 26, 5, rgb(255, 236, 205)
	spot.Parent = lamp
	-- A soft warm fill from where the camera stands, so the anvil and the pick read from the start.
	local fillPoint = block(set, "Fill light", Vector3.one * 0.2, at(0, 8, 9), white)
	fillPoint.Transparency = 1
	local fill = Instance.new("PointLight")
	fill.Color, fill.Range, fill.Brightness, fill.Parent = rgb(255, 222, 190), 30, 1.4, fillPoint
	-- The hammer, swinging from a point to the right of the anvil: a shaft and a heavy head.
	local hammer = Instance.new("Model")
	hammer.Name, hammer.Parent = "Hammer", set
	local shaft = block(hammer, "Shaft", Vector3.new(3.4, 0.45, 0.45), CFrame.identity, rgb(150, 92, 52))
	local head = block(hammer, "Head", Vector3.new(1.3, 1.1, 2.2), CFrame.identity, rgb(70, 74, 90), Enum.Material.Metal)
	local band = block(hammer, "Band", Vector3.new(1.36, 0.32, 2.26), CFrame.identity, gold, Enum.Material.Metal)
	return {
		stage = stage, top = top, fire = fire, coals = coals, fireFx = fireFx,
		hammer = { shaft = shaft, head = head, band = band },
	}
end

-- Where the hammer's parts are when its arm is at `angle` (0 lies along the anvil, head on the pick;
-- negative lifts it).
local function placeHammer(room, hinge, angle, out)
	local arm = hinge * CFrame.Angles(0, 0, angle)
	local h = room.hammer
	h.shaft.CFrame = arm * CFrame.new(-1.7, 0, 0)
	h.head.CFrame = arm * CFrame.new(-3.4, 0.05, 0)
	h.band.CFrame = arm * CFrame.new(-3.4, 0.3, 0)
	if out then
		for _, part in h do part.Transparency = out end
	end
end

-- The hammer's arm at time `t`: lifted, then down hard at each blow, a little bounce, resting between.
local function hammerAngle(t)
	local rest = math.rad(-28)
	local blows = table.clone(Forge.strikes)
	table.insert(blows, Forge.finale)
	for i, s in blows do
		local high = math.rad(if i == #blows then -115 else -88)
		if t >= s - 0.55 and t < s - 0.1 then
			local from = if i == 1 then rest else math.rad(-14)
			return from + (high - from) * easeOut((t - (s - 0.55)) / 0.45)
		elseif t >= s - 0.1 and t < s then
			return high * (1 - easeIn((t - (s - 0.1)) / 0.1))
		elseif t >= s and t < s + 0.3 then
			return math.rad(-14) * math.sin(math.pi * 0.5 * (t - s) / 0.3)
		end
	end
	return if t < Forge.strikes[1] then rest else math.rad(-14)
end

-- The words: bars, a flash, the title at the top, what it does at the bottom, and Skip.
local function compose(player)
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.IgnoreGuiInset, gui.ResetOnSpawn, gui.DisplayOrder = "Forge cutscene", true, false, 60
	-- Each card's words draw with their card, over the fade and the flash's place.
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets, gui.SafeAreaCompatibility = Enum.ScreenInsets.None, Enum.SafeAreaCompatibility.None
	gui.Parent = player.PlayerGui
	local ui = { gui = gui, bars = {} }
	for i, side in { "Top", "Bottom" } do
		local bar = W.frame(gui, side .. " bar", 0, 0, 0, 0, rgb(14, 10, 12))
		bar.Size, bar.AnchorPoint, bar.Position = UDim2.fromScale(1, 0), Vector2.new(0, i - 1), UDim2.fromScale(0, i - 1)
		ui.bars[i] = bar
	end
	local fade = W.frame(gui, "Fade", 0, 0, 0, 0, rgb(10, 8, 10))
	fade.Size, fade.BackgroundTransparency, fade.ZIndex = UDim2.fromScale(1, 1), 0, 6
	ui.fade = fade
	local flash = W.frame(gui, "Flash", 0, 0, 0, 0, white)
	flash.Size, flash.BackgroundTransparency, flash.ZIndex = UDim2.fromScale(1, 1), 1, 5
	ui.flash = flash
	local function card(name, height, anchorY, y)
		local frame = W.frame(gui, name, 0, 0, 780, height, W.white)
		frame.BackgroundTransparency, frame.AnchorPoint, frame.Position = 1, Vector2.new(0.5, anchorY), UDim2.fromScale(0.5, y)
		frame.ZIndex = 3
		return frame, W.scale(frame)
	end
	local top, topFit = card("Title", 150, 0, 0.05)
	local bottom, bottomFit = card("What it does", 250, 1, 0.95)
	local function size()
		local view = gui.AbsoluteSize
		local s = math.clamp(math.min(view.X / 900, view.Y / 640), 0.42, 1.25)
		topFit.Scale, bottomFit.Scale = s, s
	end
	size()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(size)
	ui.kicker = W.title(top, "THE FORGE", 0, 0, 780, 36, 28, gold)
	W.navyText(ui.kicker, 3)
	ui.title = W.title(top, "", 0, 32, 780, 80, 66, W.white)
	W.navyText(ui.title, 6)
	ui.shine = Instance.new("UIGradient")
	ui.shine.Rotation, ui.shine.Parent = 90, ui.title
	ui.power = W.title(top, "", 0, 110, 780, 36, 28, hot)
	W.navyText(ui.power, 3.4)
	ui.lines = {}
	for i = 1, 3 do
		local line = W.title(bottom, "", 0, (i - 1) * 38, 780, 36, 27, W.white)
		W.navyText(line, 3)
		ui.lines[i] = line
	end
	-- What's next: a panel with the next pick's name, a bar of the gold it takes, and the pips.
	local nextPanel = W.frame(bottom, "Next", 90, 118, 600, 82, rgb(24, 20, 40), 16)
	nextPanel.BackgroundTransparency = 0.25
	W.stroke(nextPanel, gold, 2.5).Transparency = 0.2
	ui.nextPanel = nextPanel
	ui.nextName = W.title(nextPanel, "", 16, 6, 568, 30, 24, gold, true)
	W.navyText(ui.nextName, 2.6)
	local track = W.frame(nextPanel, "Track", 16, 42, 400, 24, rgb(56, 50, 84), 12)
	ui.barFill = W.frame(track, "Fill", 0, 0, 0, 24, gold, 12)
	ui.barFill.Size = UDim2.new(0, 0, 1, 0)
	ui.barText = W.title(track, "", 0, 0, 400, 24, 17, W.white)
	W.navyText(ui.barText, 2)
	ui.nextNote = W.title(nextPanel, "", 426, 40, 160, 28, 18, rgb(220, 214, 255), true)
	W.navyText(ui.nextNote, 2)
	local pips = W.frame(bottom, "Picks", 0, 210, 780, 36, W.white)
	pips.BackgroundTransparency = 1
	ui.pipRow, ui.pips = pips, {}
	ui.pipLabel = W.title(pips, "", 0, 0, 180, 36, 20, W.white, true)
	W.navyText(ui.pipLabel, 2.4)
	for _, label in { ui.kicker, ui.title, ui.power, table.unpack(ui.lines) } do
		label.TextTransparency, label.UIStroke.Transparency = 1, 1
	end
	nextPanel.Visible, pips.Visible = false, false
	local skip = W.title(gui, "Skip  ▸", 0, 0, 200, 44, 26, W.white)
	skip.AnchorPoint, skip.Position, skip.TextTransparency, skip.ZIndex = Vector2.new(1, 1), UDim2.new(1, -24, 1, -18), 1, 7
	W.navyText(skip, 2.6).Transparency = 1
	local skipButton = Instance.new("TextButton")
	skipButton.Name, skipButton.Text, skipButton.BackgroundTransparency, skipButton.ZIndex = "Skip", "", 1, 7
	skipButton.Size, skipButton.Parent = UDim2.fromScale(1, 1), skip
	ui.skip, ui.skipButton = skip, skipButton
	return ui
end

local function show(label, seconds)
	tween(label, seconds, { TextTransparency = 0 })
	tween(label.UIStroke, seconds, { Transparency = 0 })
end

-- The pips: one per pick, gold up to this one, the next one outlined.
local function fillPips(ui, info)
	local size, gap = 20, 6
	local width = info.total * (size + gap) - gap
	local left = (780 - width) / 2 + 80
	ui.pipLabel.Text = string.format("PICK %d / %d", info.power, info.total)
	ui.pipLabel.Position = UDim2.fromOffset(left - 190, 0)
	ui.pipLabel.TextXAlignment = Enum.TextXAlignment.Right
	for i = 1, info.total do
		local pip = W.frame(ui.pipRow, "Pip " .. i, left + (i - 1) * (size + gap), 8, size, size, rgb(70, 64, 100), 5)
		if i <= info.power then
			pip.BackgroundColor3 = if i == info.power then white else gold
		end
		-- The next pick's pip is ringed in gold: the one to work for.
		W.stroke(pip, if i == info.power + 1 then gold else rgb(20, 16, 34), if i == info.power + 1 then 2.5 else 1.5)
		ui.pips[i] = pip
	end
end

local hud, player, playing, room
-- The Hud (client/Hud) the scene hides while it plays; set once by the client at the start. The room
-- is built then too and stays, out of sight: the lighting around a room that has only just been built
-- takes a moment to come up, and the forge should be lit from its first frame.
function Forge.start(owner, theHud)
	player, hud = owner, theHud
	if not room then
		local folder = Instance.new("Folder")
		folder.Name, folder.Parent = "Forge room", workspace
		room = buildRoom(folder, Forge.stage)
	end
end

function Forge.skip()
	if playing then playing.ended = true end
end
function Forge.playing()
	return playing ~= nil
end

-- Forges the pick for Power `level` (the one just bought). Returns false when the scene can't play
-- (another scene is on, no camera, or motion is turned off); `done` is called when it has finished.
-- `gold`: the gold left after buying it, when the scene starts before the server has said (the
-- Gold attribute still holds the price then).
function Forge.play(level, done, gold)
	local camera = workspace.CurrentCamera
	if not hud or not player or playing or hud.inOpening or not camera or not Burst.allowed(player) then
		return false
	end
	local state = { ended = false, gold = gold }
	playing = state
	task.spawn(function()
		local ok, problem = pcall(Forge.run, state, level, camera)
		if not ok then warn("The forge scene stopped:", problem) end
		playing = nil
		if done then done() end
	end)
	return true
end

function Forge.run(state, level, camera)
	local info = Forge.details(level, player:GetAttribute("Rebirths") or 0, state.gold or player:GetAttribute("Gold") or 0)
	hud.inOpening = true
	local hudVisible, promptsOn = hud.root.Visible, Prompts.Enabled
	hud.root.Visible, Prompts.Enabled = false, false
	local controls
	local module = player.PlayerScripts:FindFirstChild("PlayerModule")
	if module then
		local ok, found = pcall(function() return require(module):GetControls() end)
		if ok and found then
			controls = found
			controls:Disable()
		end
	end
	local oldType, oldSubject, oldFov = camera.CameraType, camera.CameraSubject, camera.FieldOfView
	local set = Instance.new("Folder")
	set.Name, set.Parent = "Forge set", workspace
	-- A warm grade and a soft glow on the neon while the scene is on.
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name, grade.TintColor, grade.Contrast, grade.Saturation, grade.Brightness = "Forge grade", rgb(255, 238, 222), 0.12, 0.15, -0.02
	grade.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Name, bloom.Intensity, bloom.Size, bloom.Threshold = "Forge glow", 0.35, 24, 0.95
	bloom.Parent = Lighting
	local ui = compose(player)
	local cleanup = {}
	local function finish()
		for _, bar in ui.bars do tween(bar, 0.35, { Size = UDim2.fromScale(1, 0) }) end
		ui.fade.BackgroundTransparency = 0.2
		tween(ui.fade, 0.4, { BackgroundTransparency = 1 })
		for _, label in { ui.kicker, ui.title, ui.power, ui.skip, table.unpack(ui.lines) } do
			tween(label, 0.3, { TextTransparency = 1 })
			if label:FindFirstChild("UIStroke") then tween(label.UIStroke, 0.3, { Transparency = 1 }) end
		end
		ui.nextPanel.Visible, ui.pipRow.Visible = false, false
		if ui.rays then ui.rays:Destroy() end
		for _, item in cleanup do item:Disconnect() end
		set:Destroy()
		grade:Destroy()
		bloom:Destroy()
		camera.CameraType, camera.FieldOfView = oldType, oldFov
		local human = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		camera.CameraSubject = if oldSubject and oldSubject:IsDescendantOf(workspace) then oldSubject else human
		if controls then controls:Enable() end
		hud.root.Visible, Prompts.Enabled = hudVisible, promptsOn
		hud.inOpening = false
		task.delay(0.5, function() ui.gui:Destroy() end)
	end
	local ok, problem = pcall(function()
		local stage = Forge.stage
		local face = room.top
		-- The room as it was: the coals at their own glow, the hammer in hand.
		for _, coal in room.coals do coal.Color = coal:GetAttribute("Glow") end
		for _, part in room.hammer do part.Transparency = 0 end
		-- The old pick, lying flat on the anvil: shaft toward the camera, head across the face.
		local pick = PickLooks.build(math.max(1, level - 1))
		pick:ScaleTo(pickScale)
		pick.Parent = set
		local reach = 0.95 * pickScale -- from the shaft's middle to the head
		local lying = stage * CFrame.fromMatrix(Vector3.new(0, face + 0.45, -0.2 + reach), Vector3.xAxis, -Vector3.zAxis)
		local standing = stage * CFrame.new(0, 5.4, -0.2)
		pick:PivotTo(lying)
		local heat = Instance.new("Highlight")
		heat.FillColor, heat.OutlineColor, heat.FillTransparency, heat.OutlineTransparency = ember, hot, 1, 1
		heat.DepthMode, heat.Adornee, heat.Parent = Enum.HighlightDepthMode.Occluded, pick, set
		local headPart = pick:FindFirstChild("Steel")
		local glow = Instance.new("PointLight")
		glow.Color, glow.Range, glow.Brightness, glow.Parent = ember, 10, 0, headPart
		-- Sparks off the blow: stars from an attachment on the head, and chunky embers that tumble.
		local strikePoint = stage.Position + Vector3.new(0, face + 0.9, -0.2)
		local anchor = block(set, "Spark point", Vector3.one * 0.2, CFrame.new(strikePoint), white)
		anchor.Transparency = 1
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name, sparks.Texture, sparks.Enabled = "Sparks", "rbxassetid://4963436775", false
		sparks.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, white), ColorSequenceKeypoint.new(0.4, hot), ColorSequenceKeypoint.new(1, ember) })
		sparks.LightEmission, sparks.Lifetime, sparks.Speed = 1, NumberRange.new(0.35, 0.9), NumberRange.new(14, 30)
		sparks.SpreadAngle, sparks.Acceleration, sparks.Drag = Vector2.new(75, 75), Vector3.new(0, -45, 0), 1.5
		sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
		sparks.EmissionDirection, sparks.Parent = Enum.NormalId.Top, anchor
		local flying = {}
		local function embers(count, power)
			for _ = 1, count do
				local direction = Vector3.new(math.random() * 2 - 1, 0.4 + math.random(), math.random() * 2 - 1).Unit
				local size = 0.2 + math.random() * 0.25
				local piece = block(set, "Ember", Vector3.one * size, CFrame.new(strikePoint), if math.random() < 0.4 then white else hot, Enum.Material.Neon)
				table.insert(flying, { part = piece, velocity = direction * (10 + math.random() * 14) * power, born = os.clock() })
			end
		end
		local hinge = stage * CFrame.new(3.4 + 0.2, face + 1.45, -0.2)
		placeHammer(room, hinge, hammerAngle(0))

		-- Begin: bars in, the fade lifts on the forge.
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = 50
		-- The anvil sits low in the shot, under the title; the new pick between the title and the words.
		-- First the fire: close on the coals, drifting in.
		local hearthFrom = stage * CFrame.lookAt(Vector3.new(-4.2, 4.2, -1.5), Vector3.new(-7.2, 2.6, -8.4))
		local hearthTo = stage * CFrame.lookAt(Vector3.new(-5.2, 3.9, -3.6), Vector3.new(-7.2, 2.6, -8.4))
		local wide = stage * CFrame.lookAt(Vector3.new(0, 10, 12), Vector3.new(0, 5.2, -0.6))
		local near = stage * CFrame.lookAt(Vector3.new(1.2, 8.2, 8.2), Vector3.new(0, 5.4, -0.4))
		local close = stage * CFrame.lookAt(Vector3.new(1.6, 6.6, 5.6), Vector3.new(0, 4.8, -0.2))
		local reveal = stage * CFrame.lookAt(Vector3.new(0, 5.8, 16), Vector3.new(0, 4.7, -0.2))
		camera.CFrame = hearthFrom
		for _, bar in ui.bars do
			tween(bar, 0.45, { Size = UDim2.fromScale(1, if ui.gui.AbsoluteSize.Y < 500 then 0.045 else 0.09) })
		end
		task.delay(Forge.lit, function()
			if ui.fade.Parent and not state.ended then tween(ui.fade, 0.45, { BackgroundTransparency = 1 }) end
		end)
		-- A miner's first pick (Copper, before any rebirth) is always forged in full: no Skip, only
		-- Continue once the new pick is up.
		local firstPick = level == 2 and (player:GetAttribute("Rebirths") or 0) == 0
		local function mayLeave()
			return not firstPick or (state.started ~= nil and os.clock() - state.started > Forge.canLeave)
		end
		if not firstPick then
			tween(ui.skip, 0.4, { TextTransparency = 0.15 })
			tween(ui.skip.UIStroke, 0.4, { Transparency = 0.15 })
		end
		ui.title.Text = Upgrades.pickNames[math.max(1, level - 1)]
		ui.power.Text = string.format("POWER %d  →  %d", math.max(1, level - 1), level)
		ui.shine.Color = ColorSequence.new(white, rgb(220, 220, 230))
		table.insert(cleanup, ui.skipButton.Activated:Connect(function()
			if mayLeave() then state.ended = true end
		end))
		table.insert(cleanup, Input.InputBegan:Connect(function(input, processed)
			local key = input.KeyCode
			if (key == Enum.KeyCode.Space or key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonA) and mayLeave() then
				state.ended = true
			elseif not processed and state.started and os.clock() - state.started > Forge.canLeave
				and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				state.ended = true
			end
		end))

		local start = os.clock()
		state.started = start
		local shake, kick, done = 0, 0, {}
		local strikesHit, flickerSeed = 0, math.random() * 10
		local beam, ring
		while not state.ended and os.clock() - start < Forge.length do
			local dt = Run.RenderStepped:Wait()
			local t = os.clock() - start
			state.t = t
			-- The hearth breathes.
			room.fire.Brightness = 2.4 + math.noise(t * 3, flickerSeed) * 0.9 + room.fireFx.boost * 1.5
			room.fireFx.step(t, dt)
			-- The hammer, until the last blow lands; then it's lifted away.
			if t < Forge.finale + 0.3 then
				placeHammer(room, hinge, hammerAngle(t))
			elseif not done.hammerGone then
				done.hammerGone = true
				for _, part in room.hammer do tween(part, 0.35, { Transparency = 1 }) end
			end
			-- The three blows.
			for i, s in Forge.strikes do
				if t >= s and strikesHit < i then
					strikesHit = i
					Audio.anvil(i, false)
					sparks:Emit(28 + i * 10)
					embers(6 + i * 2, 1)
					-- The fire answers the hammer: a gust of flame and a spray of sparks up the flue.
					room.fireFx.flare(0.35 + i * 0.15, 6 + i * 3)
					shake, kick = 0.35 + i * 0.1, 3 + i
					heat.FillTransparency = 1 - (0.12 + i * 0.11)
					heat.OutlineTransparency = 1 - (0.3 + i * 0.18)
					glow.Brightness = 1.5 + i
					tween(glow, 0.5, { Brightness = 0.6 + i * 0.6 })
					ui.flash.BackgroundColor3, ui.flash.BackgroundTransparency = hot, 0.8
					tween(ui.flash, 0.25, { BackgroundTransparency = 1 })
					Burst.pop(W.scale(ui.power), 1, 1.12)
				end
			end
			-- Words come up with the first blow.
			if t > 0.15 and not done.kicker then
				done.kicker = true
				show(ui.kicker, 0.35)
				show(ui.title, 0.35)
				show(ui.power, 0.35)
			end
			-- The last blow: a flash, a shockwave, and the new pick.
			if t >= Forge.finale and not done.finale then
				done.finale = true
				Audio.anvil(4, true)
				sparks:Emit(110)
				embers(24, 1.5)
				room.fireFx.flare(1.3, 30)
				shake, kick = 1.1, 9
				ui.flash.BackgroundColor3, ui.flash.BackgroundTransparency = white, 0
				tween(ui.flash, 0.45, { BackgroundTransparency = 1 })
				PickLooks.paint(pick, level)
				heat.FillColor, heat.OutlineColor = white, gold
				heat.FillTransparency, heat.OutlineTransparency = 0.05, 0
				tween(heat, 0.9, { FillTransparency = 1, OutlineTransparency = 0.6 })
				glow.Color, glow.Brightness, glow.Range = PickLooks.tint(level):Lerp(white, 0.4), 5, 16
				tween(glow, 1.2, { Brightness = 2 })
				ring = block(set, "Shockwave", Vector3.new(0.3, 2, 2), CFrame.new(strikePoint) * CFrame.Angles(0, 0, math.rad(90)), hot, Enum.Material.Neon)
				ring.Shape, ring.Transparency, ring.CastShadow = Enum.PartType.Cylinder, 0.2, false
				tween(ring, 0.7, { Size = Vector3.new(0.3, 26, 26), Transparency = 1 })
				for _, coal in room.coals do
					coal.Color = coal.Color:Lerp(white, 0.3)
				end
			end
			-- It lifts off the anvil, stands up and turns in a column of light.
			if t >= Forge.rise[1] then
				local k = easeOut((t - Forge.rise[1]) / (Forge.rise[2] - Forge.rise[1]))
				local spin = math.max(0, t - Forge.rise[1]) * 1.6
				local bob = math.sin(t * 2.2) * 0.12 * k
				-- Held up at a slant, as a hero holds it, turning slowly.
				local upright = standing * CFrame.new(0, bob, 0) * CFrame.Angles(0, spin, 0) * CFrame.Angles(0, 0, math.rad(-35 + 5 * math.sin(t * 1.3)))
				pick:ScaleTo(pickScale + 0.45 * k)
				pick:PivotTo(lying:Lerp(upright, k))
				if not beam then
					beam = block(set, "Light column", Vector3.new(18, 0.3, 0.3), stage * CFrame.new(0, 7.5, -4.5) * CFrame.Angles(0, 0, math.rad(90)),
						PickLooks.tint(level):Lerp(white, 0.5), Enum.Material.Neon)
					beam.Shape, beam.Transparency, beam.CastShadow = Enum.PartType.Cylinder, 0.82, false
					tween(beam, 0.6, { Size = Vector3.new(18, 2.6, 2.6) })
					-- A soft disc of the pick's own colour behind it, so it stands out from the wall.
					local halo = block(set, "Halo", Vector3.new(0.2, 1, 1), standing * CFrame.new(0, 0.9, -2.4) * CFrame.Angles(0, math.rad(90), 0),
						PickLooks.tint(level):Lerp(white, 0.35), Enum.Material.Neon)
					halo.Shape, halo.Transparency, halo.CastShadow = Enum.PartType.Cylinder, 0.84, false
					tween(halo, 0.7, { Size = Vector3.new(0.2, 7.5, 7.5) }, Enum.EasingStyle.Back)
				end
			end
			-- The name, then what it does, one line at a time.
			if t >= Forge.words and not done.name then
				done.name = true
				ui.kicker.Text = "NEW PICK FORGED"
				ui.title.Text = string.upper(info.name)
				-- Speed comes with the pick: how much faster this one swings than the last.
				ui.power.Text = if info.power > 1 then string.format("POWER %d  ·  +%d%% SPEED", info.power, Upgrades.speedGain(info.power))
					else "POWER " .. info.power
				local tint = PickLooks.tint(level)
				ui.shine.Color = ColorSequence.new(white, tint:Lerp(white, 0.2))
				Burst.pop(W.scale(ui.title), 1, 1.6)
				Audio.unlock(true)
				local view = ui.gui.AbsoluteSize
				for _, side in { 0.22, 0.78 } do
					Burst.confetti(ui.gui, view.X * side, view.Y * 0.34, 30, { gold, hot, white, tint }, 1.15)
				end
				ui.rays = Burst.rays(ui.gui, view.X / 2, view.Y * 0.47, math.max(view.X, view.Y) * 0.45, 10, tint:Lerp(white, 0.6), 0.93)
			end
			for i, text in info.lines do
				if t >= Forge.words + 0.45 + (i - 1) * 0.35 and not done["line" .. i] and ui.lines[i] then
					done["line" .. i] = true
					ui.lines[i].Text = text
					show(ui.lines[i], 0.25)
					Burst.pop(W.scale(ui.lines[i]), 1, 1.25)
					Audio.reward(1.1 + i * 0.08)
				end
			end
			if t >= Forge.words + 0.5 + #info.lines * 0.35 and not done.nextUp then
				done.nextUp = true
				local nextUp = info.nextUp
				-- Under the lines: what's next, and the row of picks.
				local below = math.min(#info.lines, 3) * 38 + 4
				ui.nextPanel.Position = UDim2.fromOffset(90, below)
				ui.pipRow.Position = UDim2.fromOffset(0, below + 90)
				if nextUp then
					ui.nextName.Text = string.format("NEXT  ·  %s  ·  cuts %s", nextUp.name, nextUp.grade)
					ui.barText.Text = if nextUp.price then string.format("%s / %s G", W.goldAmount(math.floor(nextUp.progress * nextUp.price + 0.5)), W.goldAmount(nextUp.price)) else ""
					ui.nextNote.Text = if nextUp.rebirths then "Needs Rebirth " .. nextUp.rebirths else "Power " .. nextUp.power
					ui.barFill.Size = UDim2.new(0, 0, 1, 0)
					tween(ui.barFill, 0.9, { Size = UDim2.new(nextUp.progress, 0, 1, 0) }, Enum.EasingStyle.Quart)
				else
					ui.nextName.Text = "The finest pick there is"
					ui.barText.Text, ui.nextNote.Text = "", ""
					ui.barFill.Size = UDim2.new(1, 0, 1, 0)
				end
				fillPips(ui, info)
				ui.nextPanel.Visible, ui.pipRow.Visible = true, true
				Burst.pop(W.scale(ui.nextPanel), 1, 1.15)
			end
			if t >= Forge.canLeave and not done.leave then
				done.leave = true
				ui.skip.Text = "Continue  ▸"
				if firstPick then
					tween(ui.skip, 0.4, { TextTransparency = 0.15 })
					tween(ui.skip.UIStroke, 0.4, { Transparency = 0.15 })
				end
			end
			-- Flying embers fall and fade.
			for i = #flying, 1, -1 do
				local e = flying[i]
				local age = os.clock() - e.born
				e.velocity = e.velocity * 0.96 - Vector3.yAxis * 1.1
				e.part.CFrame = CFrame.new(e.part.Position + e.velocity * dt) * CFrame.Angles(age * 5, age * 4, 0)
				e.part.Transparency = math.clamp((age - 0.5) / 0.6, 0, 1)
				if age > 1.2 then
					e.part:Destroy()
					table.remove(flying, i)
				end
			end
			-- The camera: a slow push in through the blows, close on the last one, then back to watch
			-- the pick turn. Every blow shakes it and pulls the view in a little.
			local cf
			if t < Forge.sweep[1] then
				cf = hearthFrom:Lerp(hearthTo, ease(t / Forge.sweep[1]))
			elseif t < Forge.sweep[2] then
				cf = hearthTo:Lerp(wide, ease((t - Forge.sweep[1]) / (Forge.sweep[2] - Forge.sweep[1])))
			elseif t < Forge.finale - 0.15 then
				cf = wide:Lerp(near, ease((t - Forge.sweep[2]) / (Forge.finale - 0.15 - Forge.sweep[2])))
			elseif t < Forge.rise[1] + 0.1 then
				cf = near:Lerp(close, easeOut((t - (Forge.finale - 0.15)) / 0.25))
			else
				local k = ease((t - Forge.rise[1] - 0.1) / 1.1)
				local orbit = CFrame.Angles(0, math.rad(6 * math.sin(t * 0.5)), 0)
				cf = close:Lerp(reveal * orbit, k)
			end
			shake = math.max(0, shake - dt * 2.6)
			kick = math.max(0, kick - dt * 22)
			local jitter = Vector3.new(math.noise(t * 40, 1), math.noise(t * 40, 2), 0) * shake * 0.6
			camera.CFrame = cf * CFrame.new(jitter)
			camera.FieldOfView = 50 - kick
		end
	end)
	if not ok then warn("The forge scene broke off:", problem) end
	finish()
end

return Forge
