-- The depths: the first time a new miner steps into the mine, a short scene shows how deep it goes and
-- what waits down there. About fourteen seconds; Skip shows after the first two.
--
-- It starts in the real mine: over the miner's shoulder in the hall, looking at the dig floor. The
-- middle of the floor breaks open with a crash, the camera rises over the hole and drops straight down
-- it, looking down, easing in and speeding up with the wind rushing past, and spinning faster the
-- faster it falls. The cave is carved for the scene right under the hall, in the mine's own blocks:
-- every region a jagged stretch of its own rock with a chamber at its top and patches of its ores in
-- the walls. It's dark down there: a lamp falling with the camera lights the rock close by, and the
-- shapes of the ores glow. A banner names each region and its finds (rarity and worth; ones not yet
-- found stay "???"), a depth counter races and a bell climbs a note with every region. At the bottom
-- of the open mine the camera slows in a cavern whose floor is all ore, heaped with the rarest, then
-- goes straight back up, turning slowly, and out of the hole to the miner: "How deep will you go?"
--
-- The real mine under the hall is hidden from this miner's view while the scene plays (only the faces a
-- miner has dug exist as parts, and the cave takes their place), and comes back as it was. Until a new
-- miner has seen it, client-side dirt covers any holes other miners have left in the dig floor
-- (Depths.cover), so the floor they're about to see break is whole.
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local Prompts = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Tags = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config, Ores = require(Shared.GameConfig), require(Shared.Ores)
local Art, OreLooks = require(Shared.MineralRelief), require(Shared.OreLooks)
local W = require(script.Parent.Widgets)
local Audio = require(script.Parent.HarborAudio)
local Burst = require(script.Parent.Burst)
local Drawn = require(script.Parent.DrawnFaces)

local Depths = {}
local rgb = Color3.fromRGB
local white, gold, violet = rgb(255, 250, 236), rgb(255, 214, 90), rgb(190, 140, 255)
local cell = Config.Cell
-- The cave's top: the dig-floor cell (x, z) in the middle of the hall that breaks open.
Depths.column = Vector2.new(0, -6)
Depths.reach = 7 -- cells either side of the column the cave may use
Depths.rows = { region = 3, crater = 5 } -- rows of blocks per region, and in the cavern at the bottom
-- When things happen, in seconds from the start.
Depths.breakAt = 1.6 -- the floor breaks
Depths.rise = { 1.9, 2.9 } -- the camera rises over the hole
Depths.dive = { 2.9, 9.9 } -- the drop, from over the hole into the cavern at the bottom
Depths.settle = { 9.9, 11.6 } -- drifting down over the heaps of ore on its floor
Depths.rewind = { 11.6, 12.9 } -- back up and out
Depths.length = 14.1
-- How fast the camera turns (radians a second) as it looks down the drop: slowly, and on the way down
-- up to `tornado` more at full speed.
Depths.turn, Depths.tornado = 0.42, 4.8
Depths.canSkip = 2
local rarityColors = {
	Common = rgb(214, 220, 235), Uncommon = rgb(120, 230, 120), Rare = rgb(90, 190, 255), Epic = rgb(200, 130, 255),
	Legendary = rgb(255, 196, 60), Mythic = rgb(255, 96, 130), Celestial = rgb(120, 255, 240), Divine = rgb(255, 226, 120),
}
-- A bell note for each region on the way down, climbing (semitones above C).
local ladder = { 0, 2, 4, 5, 7, 9, 11, 12, 14, 16, 17, 19 }
-- The six neighbours of a cell (rows count down) and the face of a solid cell that looks into an open
-- neighbour on that side.
local sides = {
	{ Vector3.new(1, 0, 0), Enum.NormalId.Right }, { Vector3.new(-1, 0, 0), Enum.NormalId.Left },
	-- (0, -1, 0): the solid cell is the row above, its underside looks down into the open one.
	{ Vector3.new(0, -1, 0), Enum.NormalId.Bottom }, { Vector3.new(0, 1, 0), Enum.NormalId.Top },
	{ Vector3.new(0, 0, 1), Enum.NormalId.Back }, { Vector3.new(0, 0, -1), Enum.NormalId.Front },
}

local function ease(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
-- Eases in and out more gently than `ease`: no jump at either end.
local function smoother(t)
	t = math.clamp(t, 0, 1)
	return t * t * t * (t * (t * 6 - 15) + 10)
end
-- How fast `smoother` moves at `t`, 0 to 1.
local function smootherSpeed(t)
	t = math.clamp(t, 0, 1)
	return 30 * t * t * (1 - t) * (1 - t) / 1.875
end
local function tween(obj, seconds, goal, style, direction)
	local t = TweenService:Create(obj, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end
local function key(x, r, z)
	return x .. "," .. r .. "," .. z
end

-- The regions on the way down, top first, as far as the crater at the bottom of the open mine (the
-- rebirth layers aren't shown): each with its layer, its first row, how many rows and the ores it has
-- (rarest first). Also the cave's row count.
function Depths.regions()
	local regions, row = {}, 0
	for _, layer in Config.Layers do
		if (layer.rebirths or 0) > 0 then continue end
		local shown = {}
		for name, chance in layer.oreChances or {} do
			local ore = Ores.byName[name]
			-- The heaps at the bottom hold the rarest; no single ore is singled out by name.
			if ore and not ore.host and ore.name ~= "Starfall" then table.insert(shown, { ore = ore, chance = chance }) end
		end
		table.sort(shown, function(a, b) return a.chance < b.chance end)
		local ores = {}
		for i, entry in shown do ores[i] = entry.ore end
		-- The crater at the bottom is a tall cavern.
		local rows = if layer == Config.Crater then Depths.rows.crater else Depths.rows.region
		table.insert(regions, { layer = layer, row = row, rows = rows, ores = ores })
		row += rows
	end
	return regions, row
end

-- The rarest ores of the open mine (no rebirth needed), for the heaps at the bottom: Epic and up,
-- Starfall among them, in an order that puts different ones side by side.
function Depths.treasure()
	local list, seen = {}, {}
	for _, layer in Config.Layers do
		if (layer.rebirths or 0) > 0 then continue end
		for name in layer.oreChances or {} do
			local ore = Ores.byName[name]
			if ore and not ore.host and not seen[ore] and (Ores.rarityRank[ore.rarity] or 0) >= 4 then
				seen[ore] = true
				table.insert(list, ore)
			end
		end
	end
	table.sort(list, function(a, b) return a.name < b.name end)
	return list
end

-- How one ore reads in the banner: its name (or ??? while not yet found), rarity and worth.
function Depths.oreLine(ore, player)
	local hidden = ore.secret and not player:GetAttribute("Found" .. ore.name)
	return string.format("%s  ·  %s  ·  %s G", if hidden then "???" else ore.name, ore.rarity, W.goldAmount(ore.value))
end

-- The cave: which cells are open, row by row (row 0 is the dig floor; x and z count from the column).
-- It goes straight down; every region opens into a chamber just under its top, the bottom of the open
-- mine is a cavern, and the walls are jagged. Returns the open cells and the region of each row.
function Depths.carve(regions, rows)
	local open, byRow = {}, {}
	for _, region in regions do
		for r = region.row, region.row + region.rows - 1 do byRow[r] = region end
	end
	for r = 0, rows - 1 do
		local region = byRow[r]
		local into = r - region.row
		local radius = if r == 0 then 1.6
			elseif region.layer == Config.Crater then 4.3
			else 2.1 + (if into == 1 then 1 else 0)
		for x = -Depths.reach, Depths.reach do
			for z = -Depths.reach, Depths.reach do
				local d = Vector2.new(x, z).Magnitude
				local jag = if r == 0 then 0 else math.noise(x * 0.47 + 3.1, r * 0.53, z * 0.47 - 1.7) * 1.5
				-- Never narrower than three blocks across, so the camera never brushes a wall.
				if d < math.max(1.6, radius + jag) then open[key(x, r, z)] = true end
			end
		end
	end
	return open, byRow
end

local function block(parent, name, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color = name, size, cf, color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- The ore's shapes on one face, glowing in the dark: its glow image (the pieces with a neon filling and
-- a halo), or its pieces alone where it has none.
local function glowFace(part, face, name, brightness)
	local image = Drawn.glow(name) or Drawn.pieces(name)
	if not image then return end
	local gui = Instance.new("SurfaceGui")
	gui.Name, gui.Face, gui.LightInfluence, gui.ZOffset, gui.Brightness = "Glow", face, 0, 0.02, brightness
	gui.SizingMode, gui.CanvasSize = Enum.SurfaceGuiSizingMode.FixedSize, Vector2.new(256, 256)
	local label = Instance.new("ImageLabel")
	label.BackgroundTransparency, label.Size, label.ImageContent = 1, UDim2.fromScale(1, 1), image
	label.Parent = gui
	gui.Parent = part
end
-- One ore block: its rock, its drawing on the given faces, and its shapes glowing on them.
local function oreBlock(parent, ore, cframe, grade, faces, cellAt)
	local part = block(parent, ore.name, Vector3.one * cell, cframe, Art.rockColor(ore.name, grade))
	local rank = Ores.rarityRank[ore.rarity] or 1
	for face in faces do
		local drawKey = Drawn.key(ore.name, cellAt, face.Value)
		if drawKey then Drawn.apply(part, face, drawKey) end
		glowFace(part, face, ore.name, 1.15 + 0.15 * rank)
	end
	return part
end

local hud, player, origin, playing
-- The Hud (client/Hud) the scene hides, and the mine's origin; set once by the client at the start.
function Depths.start(owner, theHud, theOrigin)
	player, hud, origin = owner, theHud, theOrigin
end
function Depths.skip()
	if playing then playing.ended = true end
end

-- The world position of cave cell (x, row, z), x and z counted from the column.
local function cellCenter(x, r, z)
	return Vector3.new(
		origin.X + (Depths.column.X + x + 0.5) * cell,
		origin.Y + Config.FloorY - (r + 0.5) * cell,
		origin.Z + (Depths.column.Y + z + 0.5) * cell
	)
end

-- The cover: until a new miner has seen the scene, dirt fills any hole other miners have left in the
-- dig floor (on this miner's screen only; it can be walked on, not mined), so the floor is whole when
-- it breaks. `Depths.cover(true)` keeps it up to date (holes come and go), `Depths.cover(false)` takes it
-- away.
local coverFolder
local coverBlocks = {}
local function hallCells()
	local cells = {}
	for x = -Config.HallHalfWidth / cell, Config.HallHalfWidth / cell - 1 do
		for z = Config.HallBack / cell, Config.HallFront / cell - 1 do table.insert(cells, Vector2.new(x, z)) end
	end
	return cells
end
function Depths.cover(on)
	if not on then
		if coverFolder then coverFolder:Destroy() end
		coverFolder = nil
		table.clear(coverBlocks)
		return
	end
	if not origin then return end
	if not coverFolder then
		coverFolder = Instance.new("Folder")
		coverFolder.Name, coverFolder.Parent = "Floor cover", workspace
	end
	local floorY = origin.Y + Config.FloorY
	local present, sample = {}, nil
	for _, folder in Tags:GetTagged(Config.MineBlockTag) do
		for _, part in folder:GetChildren() do
			if part:IsA("BasePart") then
				local p = part.Position
				if p.Y > floorY - cell and p.Y < floorY then
					present[math.floor((p.X - origin.X) / cell) .. "," .. math.floor((p.Z - origin.Z) / cell)] = true
					sample = sample or part
				end
			end
		end
	end
	if not sample then return end -- the hall hasn't streamed in yet
	for _, at in hallCells() do
		local name = at.X .. "," .. at.Y -- (Vector2s don't work as table keys: each is its own)
		local have = coverBlocks[name]
		if present[name] then
			if have then
				have:Destroy()
				coverBlocks[name] = nil
			end
		elseif not have then
			local center = Vector3.new(origin.X + (at.X + 0.5) * cell, floorY - cell / 2, origin.Z + (at.Y + 0.5) * cell)
			local dirt = block(coverFolder, sample.Name, Vector3.one * cell, CFrame.new(center), sample.Color)
			dirt.CanCollide = true
			local drawKey = Drawn.key(sample.Name, Vector3.new(at.X, -1, at.Y), Enum.NormalId.Top.Value)
			if drawKey then Drawn.apply(dirt, Enum.NormalId.Top, drawKey) end
			coverBlocks[name] = dirt
		end
	end
end

-- Builds the cave into `set`: every solid cell beside an open one, its open faces drawn; patches of each
-- region's ores in its walls; at the bottom, a cavern whose floor is all ore, heaped with more.
-- `realAt(x, r, z)` says whether the real mine (or the cover) already has a block there (the dig floor
-- round the hole stays as it is).
local function buildCave(set, regions, open, byRow, rows, realAt, yield)
	local shell = {}
	for k in open do
		local x, r, z = string.match(k, "(-?%d+),(-?%d+),(-?%d+)")
		x, r, z = tonumber(x), tonumber(r), tonumber(z)
		for _, side in sides do
			local d = side[1]
			local nx, nr, nz = x - d.X, r + d.Y, z - d.Z -- the solid cell on that side of the open one
			local nk = key(nx, nr, nz)
			if nr >= 0 and not open[nk] then
				local entry = shell[nk]
				if not entry then
					entry = { x = nx, r = nr, z = nz, faces = {} }
					shell[nk] = entry
				end
				entry.faces[side[2]] = true
			end
		end
	end
	local function gradeAt(r)
		local region = byRow[math.min(r, rows - 1)]
		local depth = region.layer.depthBlocks + (r - region.row) * 9
		return Config.StoneGrades[Config.strength(Config.FloorY - (depth + 0.5) * cell)].color, region
	end
	-- Patches of each region's ores in its walls: the rarest a big one (named where it sits), the next
	-- smaller ones, the commonest a couple of little ones. The cavern at the bottom gets clusters of the
	-- rarest ores in its walls, every one different from those it touches.
	local rng = Random.new(550)
	local treasure = Depths.treasure()
	local oreOf, named = {}, {} -- the ore at each cell (walls and heaps)
	-- A rare ore for cell (x, r, z) that looks least like any ore already beside it, so a heap or a
	-- cluster is all different ores side by side.
	local turn = 0
	local function mixedAt(x, r, z)
		turn += 1
		local best, bestScore = nil, -1
		for offset = 0, #treasure - 1 do
			local ore = treasure[(turn + offset) % #treasure + 1]
			local score = 2
			for dx = -1, 1 do
				for dr = -1, 1 do
					for dz = -1, 1 do
						local beside = oreOf[key(x + dx, r + dr, z + dz)]
						if beside then
							local a, b = beside.color, ore.color
							local apart = if beside == ore then 0 else Vector3.new(a.R - b.R, a.G - b.G, a.B - b.B).Magnitude
							score = math.min(score, apart)
						end
					end
				end
			end
			if score > bestScore + 0.05 then best, bestScore = ore, score end
		end
		return best
	end
	local regionCells = {}
	for k, entry in shell do
		if entry.r < rows then
			local region = byRow[entry.r]
			regionCells[region] = regionCells[region] or {}
			table.insert(regionCells[region], k)
		end
	end
	for _, region in regions do
		local cells = regionCells[region] or {}
		table.sort(cells)
		local plan = {}
		if region.layer == Config.Crater then
			for _ = 1, 6 do table.insert(plan, { mixed = true, size = 4 }) end
		else
			for i, ore in region.ores do
				if i <= 3 then
					table.insert(plan, { ore = ore, size = if i == 1 then 5 else 3, named = i == 1 })
				elseif i >= #region.ores - 1 then
					table.insert(plan, { ore = ore, size = 3 })
					table.insert(plan, { ore = ore, size = 2 })
				end
			end
		end
		for _, patch in plan do
			if #cells == 0 then break end
			local seed
			for _ = 1, 16 do
				local k = cells[rng:NextInteger(1, #cells)]
				if not oreOf[k] then
					seed = k
					break
				end
			end
			if not seed then continue end
			local grown, frontier = { seed }, { seed }
			local function give(k)
				if patch.mixed then
					local at = shell[k]
					oreOf[k] = mixedAt(at.x, at.r, at.z)
				else
					oreOf[k] = patch.ore
				end
			end
			give(seed)
			while #grown < patch.size and #frontier > 0 do
				local from = shell[table.remove(frontier, rng:NextInteger(1, #frontier))]
				for _, side in sides do
					local nk = key(from.x + side[1].X, from.r + side[1].Y, from.z + side[1].Z)
					if shell[nk] and not oreOf[nk] and #grown < patch.size and rng:NextNumber() < 0.75 then
						give(nk)
						table.insert(grown, nk)
						table.insert(frontier, nk)
					end
				end
			end
			if patch.named then table.insert(named, { ore = patch.ore, at = seed }) end
		end
	end
	-- The cavern's floor: a heap of the rarest ores, one or two blocks high, over a floor that is all ore
	-- where the heap leaves it bare. Every block is a different ore from those it touches.
	local last = rows - 1 -- the cavern's lowest row
	local height, heaped = {}, {}
	for k in open do
		local x, r, z = string.match(k, "(-?%d+),(-?%d+),(-?%d+)")
		x, r, z = tonumber(x), tonumber(r), tonumber(z)
		if r == last then
			local lump = math.noise(x * 0.55 + 7.3, z * 0.55 - 2.1, 4.4) * 2.6 + rng:NextNumber(-0.45, 0.45)
			height[x .. "," .. z] = math.clamp(math.floor(1.15 + lump), 0, 2)
		end
	end
	local function heightAt(x, z)
		return height[x .. "," .. z] or 99 -- outside the floor: the cavern's wall
	end
	for xz, h in height do
		local x, z = string.match(xz, "(-?%d+),(-?%d+)")
		x, z = tonumber(x), tonumber(z)
		for level = 1, h do
			local r = last - level + 1
			oreOf[key(x, r, z)] = mixedAt(x, r, z)
			table.insert(heaped, { x = x, r = r, z = z, level = level })
		end
	end
	for k, entry in shell do
		if entry.r == rows and heightAt(entry.x, entry.z) == 0 then oreOf[k] = mixedAt(entry.x, entry.r, entry.z) end
	end
	-- The walls.
	local built, parts = 0, {}
	local lightFor = {} -- one light per patch of a kind, so the glow spills onto the rock
	local function lightUp(part, ore, r)
		local band = ore.name .. ":" .. math.floor(r / 2)
		if lightFor[band] then return end
		lightFor[band] = true
		local rank = Ores.rarityRank[ore.rarity] or 1
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness, light.Shadows = ore.color, 6 + rank / 2, 0.3 + 0.06 * rank, false
		light.Parent = part
	end
	for k, entry in shell do
		if entry.r == 0 and realAt(entry.x, entry.r, entry.z) then continue end
		-- Floor under the heap doesn't show.
		if entry.r == rows and heightAt(entry.x, entry.z) > 0 then continue end
		local grade = gradeAt(entry.r)
		local cframe = CFrame.new(cellCenter(entry.x, entry.r, entry.z))
		local cellAt = Vector3.new(entry.x, -entry.r - 1, entry.z)
		local ore = oreOf[k]
		local part
		if ore then
			part = oreBlock(set, ore, cframe, grade, entry.faces, cellAt)
			lightUp(part, ore, entry.r)
		else
			local shade = 1 + rng:NextNumber(-0.08, 0.05)
			local color = Color3.new(math.clamp(grade.R * shade, 0, 1), math.clamp(grade.G * shade, 0, 1), math.clamp(grade.B * shade, 0, 1))
			part = block(set, "Stone", Vector3.one * cell, cframe, color)
			for face in entry.faces do
				local drawKey = Drawn.key("Stone", cellAt, face.Value)
				if drawKey then Drawn.apply(part, face, drawKey) end
			end
		end
		parts[k] = part
		built += 1
		if built % 80 == 0 then yield() end
	end
	-- The heap: each block shows its top if nothing is on it, and a side where the heap beside it is lower.
	local grade = gradeAt(last)
	local sparkles = 0
	for i, spot in heaped do
		local faces = {}
		if spot.level == heightAt(spot.x, spot.z) then faces[Enum.NormalId.Top] = true end
		for _, side in sides do
			local d = side[1]
			if d.Y == 0 and heightAt(spot.x + d.X, spot.z + d.Z) < spot.level then faces[side[2]] = true end
		end
		if next(faces) == nil then continue end
		local ore = oreOf[key(spot.x, spot.r, spot.z)]
		local part = oreBlock(set, ore, CFrame.new(cellCenter(spot.x, spot.r, spot.z)), grade, faces, Vector3.new(spot.x, -spot.r - 1, spot.z))
		lightUp(part, ore, spot.r)
		-- A few of the tops sparkle.
		if faces[Enum.NormalId.Top] and sparkles < 6 and i % 5 == 0 then
			sparkles += 1
			local sparkle = Instance.new("ParticleEmitter")
			sparkle.Texture, sparkle.Color, sparkle.LightEmission = "rbxassetid://4963436775", ColorSequence.new(white, ore.color), 1
			sparkle.Rate, sparkle.Lifetime, sparkle.Speed = 10, NumberRange.new(0.6, 1.3), NumberRange.new(0.6, 2)
			sparkle.Size, sparkle.SpreadAngle = NumberSequence.new(0.4, 0), Vector2.new(180, 180)
			sparkle.Shape, sparkle.Parent = Enum.ParticleEmitterShape.Box, part
		end
		built += 1
		if built % 80 == 0 then yield() end
	end
	-- The rarest find of each region, named where it sits.
	for _, find in named do
		local part = parts[find.at]
		if not part then continue end
		local ore = find.ore
		local hidden = ore.secret and not player:GetAttribute("Found" .. ore.name)
		local tag = Instance.new("BillboardGui")
		tag.Name, tag.Size, tag.AlwaysOnTop, tag.MaxDistance, tag.LightInfluence = "Find", UDim2.fromOffset(230, 56), true, 34, 0
		local title = W.title(tag, "✦ " .. (if hidden then "???" else string.upper(ore.name)), 0, 0, 230, 30, 24, W.white)
		W.navyText(title, 2.6)
		local rarity = W.title(tag, ore.rarity .. "  ·  " .. W.goldAmount(ore.value) .. " G", 0, 28, 230, 24, 18, rarityColors[ore.rarity] or W.white)
		W.navyText(rarity, 2.2)
		tag.Adornee, tag.Parent = part, set
	end
end

local function compose()
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.IgnoreGuiInset, gui.ResetOnSpawn, gui.DisplayOrder = "Depths cutscene", true, false, 60
	gui.ScreenInsets, gui.SafeAreaCompatibility = Enum.ScreenInsets.None, Enum.SafeAreaCompatibility.None
	-- Each card's words draw with their card, over the colour wash.
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player.PlayerGui
	local ui = { gui = gui, bars = {} }
	for i, side in { "Top", "Bottom" } do
		local bar = W.frame(gui, side .. " bar", 0, 0, 0, 0, rgb(8, 6, 14))
		bar.Size, bar.AnchorPoint, bar.Position = UDim2.fromScale(1, 0), Vector2.new(0, i - 1), UDim2.fromScale(0, i - 1)
		ui.bars[i] = bar
	end
	ui.wash = W.frame(gui, "Wash", 0, 0, 0, 0, white)
	ui.wash.Size, ui.wash.BackgroundTransparency, ui.wash.ZIndex = UDim2.fromScale(1, 1), 1, 4
	ui.flash = W.frame(gui, "Flash", 0, 0, 0, 0, white)
	ui.flash.Size, ui.flash.BackgroundTransparency, ui.flash.ZIndex = UDim2.fromScale(1, 1), 1, 8
	local scales = {}
	local function card(name, w, h, anchor, position, z)
		local frame = W.frame(gui, name, 0, 0, w, h, W.white)
		frame.BackgroundTransparency, frame.AnchorPoint, frame.Position, frame.ZIndex = 1, anchor, position, z or 5
		table.insert(scales, W.scale(frame))
		return frame
	end
	local function label(parent, text, y, h, size, color, align)
		local l = W.title(parent, text, 0, y, parent.Size.X.Offset, h, size, color or W.white, align == "left")
		if align == "right" then l.TextXAlignment = Enum.TextXAlignment.Right end
		W.navyText(l, math.max(2, size / 10))
		l.TextTransparency, l.UIStroke.Transparency = 1, 1
		return l
	end
	-- The banner for each region, on the left.
	local banner = card("Region", 540, 220, Vector2.new(0, 0.5), UDim2.new(0, 40, 0.52, 0))
	ui.regionDepth = label(banner, "", 0, 30, 24, rgb(255, 240, 150), "left")
	ui.regionName = label(banner, "", 30, 62, 52, W.white, "left")
	ui.regionPop = W.scale(ui.regionName)
	ui.oreLines = {}
	for i = 1, 3 do ui.oreLines[i] = label(banner, "", 96 + (i - 1) * 38, 36, 26, W.white, "left") end
	-- The depth counter, on the right.
	local counter = card("Depth", 320, 140, Vector2.new(1, 0.5), UDim2.new(1, -40, 0.5, 0))
	ui.depthLabel = label(counter, "DEPTH", 0, 34, 26, gold, "right")
	ui.depthNumber = label(counter, "0", 32, 80, 78, W.white, "right")
	ui.depthPop = W.scale(ui.depthNumber)
	ui.blocks = label(counter, "BLOCKS", 108, 30, 22, rgb(220, 214, 255), "right")
	-- The big words, at the top.
	local middle = card("Words", 900, 230, Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.09), 6)
	ui.bigKicker = label(middle, "", 0, 40, 30, gold)
	ui.big = label(middle, "", 40, 100, 80)
	ui.bigPop = W.scale(ui.big)
	ui.bigLine = label(middle, "", 140, 44, 30, W.white)
	ui.shine = Instance.new("UIGradient")
	ui.shine.Rotation, ui.shine.Parent = 90, ui.big
	local function fit()
		local view = gui.AbsoluteSize
		local s = math.clamp(math.min(view.X / 980, view.Y / 620), 0.42, 1.3)
		for _, scale in scales do scale.Scale = s end
	end
	fit()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local skip = W.title(gui, "Skip  ▸", 0, 0, 200, 44, 26, W.white)
	skip.AnchorPoint, skip.Position, skip.TextTransparency, skip.ZIndex = Vector2.new(1, 1), UDim2.new(1, -24, 1, -18), 1, 9
	W.navyText(skip, 2.6).Transparency = 1
	local button = Instance.new("TextButton")
	button.Name, button.Text, button.BackgroundTransparency, button.ZIndex = "Skip", "", 1, 9
	button.Size, button.Parent = UDim2.fromScale(1, 1), skip
	ui.skip, ui.skipButton = skip, button
	return ui
end

local function show(label, seconds, hide)
	tween(label, seconds, { TextTransparency = if hide then 1 else 0 })
	tween(label.UIStroke, seconds, { Transparency = if hide then 1 else 0 })
end
-- The big words: a kicker, the line itself in a shine, and a line under it.
local function big(ui, kicker, text, line, shine, lineColor)
	ui.bigKicker.Text, ui.big.Text, ui.bigLine.Text = kicker, text, line or ""
	ui.shine.Color = ColorSequence.new(white, shine)
	ui.bigLine.TextColor3 = lineColor or W.white
	for _, l in { ui.bigKicker, ui.big, ui.bigLine } do show(l, 0.3) end
	Burst.pop(ui.bigPop, 1, 1.5)
end

-- Plays the scene. False when it can't (another scene on, no camera, motion off); `done` is called
-- when it has finished.
function Depths.play(done)
	local camera = workspace.CurrentCamera
	if not hud or not player or not origin or playing or hud.inOpening or not camera or not Burst.allowed(player) then
		return false
	end
	local state = { ended = false }
	playing = state
	task.spawn(function()
		local ok, problem = pcall(Depths.run, state, camera)
		if not ok then warn("The depths scene stopped:", problem) end
		playing = nil
		if done then done() end
	end)
	return true
end

function Depths.run(state, camera)
	local regions, rows = Depths.regions()
	local open, byRow = Depths.carve(regions, rows)
	hud.inOpening = true
	OreLooks.paused = true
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
	local oldType, oldSubject, oldFov, oldCFrame = camera.CameraType, camera.CameraSubject, camera.FieldOfView, camera.CFrame
	local oldAmbient, oldOutdoor = Lighting.Ambient, Lighting.OutdoorAmbient
	local oldDiffuse, oldSpecular, oldSun = Lighting.EnvironmentDiffuseScale, Lighting.EnvironmentSpecularScale, Lighting.Brightness
	local set = Instance.new("Folder")
	set.Name = "Depths set"
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name, grade.Contrast, grade.Saturation, grade.Brightness = "Depths grade", 0.12, 0.1, -0.04
	grade.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Name, bloom.Intensity, bloom.Size, bloom.Threshold = "Depths glow", 0.3, 24, 0.95
	bloom.Parent = Lighting
	-- Motion blur, as much as the speed of the fall.
	local blur = Instance.new("BlurEffect")
	blur.Name, blur.Size, blur.Parent = "Depths blur", 0, Lighting
	local wind = Audio.fall()
	local ui = compose()
	local cleanup, hiddenParts, hiddenGuis = {}, {}, {}
	-- The real mine (and the cover) in the cave's space, hidden from this miner while it plays.
	local floorY = origin.Y + Config.FloorY
	local low = cellCenter(-Depths.reach, rows, -Depths.reach) - Vector3.one * (cell / 2 + 0.1)
	local high = cellCenter(Depths.reach, 0, Depths.reach) + Vector3.one * (cell / 2 + 0.1)
	local function inCave(position)
		if position.X < low.X or position.X > high.X or position.Z < low.Z or position.Z > high.Z or position.Y < low.Y then return false end
		if position.Y < floorY - cell then return true end
		-- On the dig floor, only the hole.
		if position.Y > floorY then return false end
		local x = math.floor((position.X - origin.X) / cell) - Depths.column.X
		local z = math.floor((position.Z - origin.Z) / cell) - Depths.column.Y
		return open[key(x, 0, z)] == true
	end
	local function hide(item)
		if item:IsA("BasePart") then
			if item.LocalTransparencyModifier < 1 then
				hiddenParts[item] = true
				item.LocalTransparencyModifier = 1
			end
		elseif item:IsA("Decal") or item:IsA("Texture") then
			if pcall(function() item.LocalTransparencyModifier = 1 end) then hiddenParts[item] = true end
		elseif item:IsA("SurfaceGui") or item:IsA("BillboardGui") then
			if item.Enabled then
				hiddenGuis[item] = true
				item.Enabled = false
			end
		end
	end
	local function hideAll(item)
		hide(item)
		for _, child in item:GetDescendants() do hide(child) end
	end
	local function unhide()
		for item in hiddenParts do
			if item.Parent then pcall(function() item.LocalTransparencyModifier = 0 end) end
		end
		for gui in hiddenGuis do
			if gui.Parent then gui.Enabled = true end
		end
		table.clear(hiddenParts)
		table.clear(hiddenGuis)
	end
	-- The containers of the real floor and the mine under it: the mine's block folders and the cover.
	local function containers()
		local list = Tags:GetTagged(Config.MineBlockTag)
		if coverFolder then table.insert(list, coverFolder) end
		return list
	end
	-- Which dig-floor cells round the hole already have a block (their own floor is kept there).
	local realFloor = {}
	for _, folder in containers() do
		for _, part in folder:GetChildren() do
			if part:IsA("BasePart") then
				local p = part.Position
				if p.Y > floorY - cell and p.Y < floorY and p.X > low.X and p.X < high.X and p.Z > low.Z and p.Z < high.Z then
					local x = math.floor((p.X - origin.X) / cell) - Depths.column.X
					local z = math.floor((p.Z - origin.Z) / cell) - Depths.column.Y
					realFloor[key(x, 0, z)] = true
				end
			end
		end
	end
	local ok, problem = pcall(function()
		local hole = cellCenter(0, 0, 0) + Vector3.yAxis * (cell / 2)
		local line = hole -- the straight line the camera drops down, from the dig floor's top
		-- Over the miner's shoulder, looking at the floor that will break.
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local stand = if root then root.Position else hole + Vector3.new(0, 3, 26)
		local toHole = (hole - stand) * Vector3.new(1, 0, 1)
		toHole = if toHole.Magnitude > 1 then toHole.Unit else -Vector3.zAxis
		local shoulder = CFrame.lookAt(stand - toHole * 7 + Vector3.new(0, 5.5, 0) + toHole:Cross(Vector3.yAxis) * 2.2, hole + Vector3.new(0, 1, 0))
		-- Looking down the drop: tilted a little and turning, faster as it falls faster.
		local overHeight = 10
		local tilt = 0.4
		local spin = math.atan2(toHole.X, toHole.Z)
		local function downView(eyeY)
			local eye = line + Vector3.yAxis * eyeY
			return CFrame.lookAt(eye, eye + Vector3.new(math.sin(spin) * tilt, -1, math.cos(spin) * tilt))
		end
		camera.CameraType = Enum.CameraType.Scriptable
		local fov0 = camera.FieldOfView
		for _, bar in ui.bars do
			tween(bar, 0.4, { Size = UDim2.fromScale(1, if ui.gui.AbsoluteSize.Y < 500 then 0.04 else 0.08) })
		end
		big(ui, "YOUR MINE", "HOW DEEP DOES IT GO?", nil, rgb(220, 220, 235))
		Audio.unlock(false)
		local start = os.clock()
		table.insert(cleanup, ui.skipButton.Activated:Connect(function()
			if os.clock() - start > Depths.canSkip then state.ended = true end
		end))
		table.insert(cleanup, Input.InputBegan:Connect(function(input)
			local k = input.KeyCode
			if (k == Enum.KeyCode.Space or k == Enum.KeyCode.Return or k == Enum.KeyCode.ButtonA) and os.clock() - start > Depths.canSkip then
				state.ended = true
			end
		end))
		-- The cave is built while the miner looks at the floor, out of the workspace until it breaks.
		local building = true
		task.spawn(function()
			local okBuild, buildProblem = pcall(function()
				buildCave(set, regions, open, byRow, rows, function(x, r, z) return realFloor[key(x, r, z)] == true end, function()
					Run.Heartbeat:Wait()
				end)
			end)
			if not okBuild then warn("The depths cave wasn't built:", buildProblem) end
			building = false
		end)
		-- A lamp that comes down with the camera, lighting the rock close by (further off it's dark), and
		-- the dust that rushes up past it.
		local lampPart = block(set, "Lamp", Vector3.one * 0.2, CFrame.new(hole), white)
		lampPart.Transparency = 1
		local lamp = Instance.new("PointLight")
		lamp.Color, lamp.Range, lamp.Brightness, lamp.Shadows, lamp.Parent = rgb(255, 226, 190), 20, 1.5, false, lampPart
		local streakPart = block(set, "Streaks", Vector3.new(10, 0.2, 10), CFrame.new(hole), white)
		streakPart.Transparency = 1
		local streaks = Instance.new("ParticleEmitter")
		streaks.Texture, streaks.LightEmission = "rbxassetid://4963436775", 1
		streaks.Color = ColorSequence.new(rgb(255, 240, 220), rgb(200, 190, 255))
		streaks.Speed, streaks.Lifetime, streaks.Rate = NumberRange.new(60, 85), NumberRange.new(0.25, 0.4), 0
		streaks.Size, streaks.Squash = NumberSequence.new(0.14, 0.04), NumberSequence.new(-2.4)
		streaks.Transparency = NumberSequence.new(0.5, 1)
		streaks.Shape, streaks.EmissionDirection, streaks.Parent = Enum.ParticleEmitterShape.Box, Enum.NormalId.Top, streakPart

		local crater
		for _, region in regions do
			if region.layer == Config.Crater then crater = region end
		end
		-- Heights of the camera's eye, in studs over the dig floor's top: in the cavern at the bottom, over
		-- the heap on its floor (two blocks high at most), then drifting a little lower.
		local hover = -(rows - 4.2) * cell
		local settled = -(rows - 3.5) * cell
		local done, current, shake, kick, lastSpeed = {}, 0, 0, 0, 0
		local eyeY = overHeight
		while not state.ended and os.clock() - start < Depths.length do
			local dt = Run.RenderStepped:Wait()
			local t = os.clock() - start
			-- The floor breaks: the hole's blocks fall away, the cave goes in under them.
			if t >= Depths.breakAt and not done.broken then
				while building do Run.Heartbeat:Wait() end
				done.broken = true
				for _, folder in containers() do
					for _, part in folder:GetChildren() do
						if part:IsA("BasePart") and part.Position.Y > floorY - cell and inCave(part.Position) then
							-- A copy of each of the hole's blocks tumbles into the dark.
							local chunk = part:Clone()
							for _, item in chunk:GetChildren() do
								if not item:IsA("Decal") then item:Destroy() end
							end
							chunk.Anchored, chunk.CanCollide, chunk.CanQuery = true, false, false
							chunk.Parent = workspace
							table.insert(cleanup, { Disconnect = function() chunk:Destroy() end })
							local turn = CFrame.Angles(math.random() * 2 - 1, math.random() * 2 - 1, math.random() * 2 - 1)
							tween(chunk, 1.1 + math.random() * 0.4, { CFrame = chunk.CFrame * turn - Vector3.yAxis * (55 + math.random() * 20) },
								Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Connect(function() chunk:Destroy() end)
						end
						if part:IsA("BasePart") and inCave(part.Position) then hideAll(part) end
					end
					if folder ~= coverFolder then
						table.insert(cleanup, folder.ChildAdded:Connect(function(part)
							if part:IsA("BasePart") and inCave(part.Position) then hideAll(part) end
						end))
					end
				end
				-- The miner's own pick floor (client/MineGuards) would cut across the cave: it's taken out
				-- while the scene plays (a ForceField doesn't hide with LocalTransparencyModifier).
				local guards = workspace:FindFirstChild("Mine guards")
				for _, name in { "Pick floor", "Pick floor sign" } do
					local item = guards and guards:FindFirstChild(name)
					if item then
						item.Parent = nil
						table.insert(cleanup, { Disconnect = function()
							if guards.Parent and not item.Parent then item.Parent = guards end
						end })
					end
				end
				set.Parent = workspace
				shake, kick = 1.3, 6
				Audio.groundBreak()
				ui.flash.BackgroundColor3, ui.flash.BackgroundTransparency = rgb(255, 230, 190), 0.6
				tween(ui.flash, 0.4, { BackgroundTransparency = 1 })
			end
			if t >= Depths.canSkip and not done.skip then
				done.skip = true
				tween(ui.skip, 0.4, { TextTransparency = 0.15 })
				tween(ui.skip.UIStroke, 0.4, { Transparency = 0.15 })
			end
			-- The camera: over the shoulder, up over the hole, then straight down the middle, spinning
			-- faster as it falls faster; and straight back up, turning slowly.
			local cf, speed = nil, 0
			local diveK = (t - Depths.dive[1]) / (Depths.dive[2] - Depths.dive[1])
			if t >= Depths.rise[1] then
				local tornado = if diveK > 0 and diveK < 1 then Depths.tornado * smootherSpeed(diveK) else 0
				spin += dt * (Depths.turn + tornado)
			end
			if t < Depths.rise[1] then
				cf = oldCFrame:Lerp(shoulder, ease(t / 1.2))
				eyeY = overHeight
			elseif t < Depths.rise[2] then
				eyeY = overHeight
				cf = shoulder:Lerp(downView(eyeY), smoother((t - Depths.rise[1]) / (Depths.rise[2] - Depths.rise[1])))
			elseif t < Depths.dive[2] then
				eyeY = overHeight + (hover - overHeight) * smoother(diveK)
				speed = smootherSpeed(diveK)
				cf = downView(eyeY)
			elseif t < Depths.rewind[1] then
				local k = (t - Depths.settle[1]) / (Depths.settle[2] - Depths.settle[1])
				eyeY = hover + (settled - hover) * ease(k)
				cf = downView(eyeY)
			elseif t < Depths.rewind[2] then
				-- Back up the same line and out of the hole, then round to the miner.
				local k = (t - Depths.rewind[1]) / (Depths.rewind[2] - Depths.rewind[1])
				eyeY = settled + (overHeight - settled) * smoother(k)
				speed = smootherSpeed(k)
				cf = downView(eyeY)
				if k > 0.8 then cf = cf:Lerp(shoulder, ease((k - 0.8) / 0.2)) end
			else
				cf = shoulder
			end
			-- Speed: a wider view, blur, dust rushing past and the wind.
			lastSpeed += (speed - lastSpeed) * math.min(1, dt * 6)
			blur.Size = 9 * lastSpeed ^ 1.5
			streaks.Rate = if eyeY < 0 then 260 * lastSpeed else 0
			wind.set(lastSpeed)
			-- Under the floor it's dark: only the ores' shapes glow. The light comes back on the way out.
			local under = eyeY < -2
			if under and not done.dark then
				done.dark = true
				tween(Lighting, 0.5, { Ambient = rgb(3, 3, 5), OutdoorAmbient = rgb(2, 2, 4), EnvironmentDiffuseScale = 0, EnvironmentSpecularScale = 0, Brightness = 0 })
				tween(grade, 0.5, { Contrast = 0.32, Brightness = -0.06 })
				tween(bloom, 0.5, { Intensity = 0.75, Size = 28, Threshold = 0.8 })
				for _, l in { ui.bigKicker, ui.big, ui.bigLine } do show(l, 0.25, true) end
				for _, l in { ui.depthLabel, ui.depthNumber, ui.blocks } do show(l, 0.3) end
			elseif not under and done.dark and not done.light and t > Depths.rewind[1] then
				done.light = true
				tween(Lighting, 0.35, { Ambient = oldAmbient, OutdoorAmbient = oldOutdoor, EnvironmentDiffuseScale = oldDiffuse, EnvironmentSpecularScale = oldSpecular, Brightness = oldSun })
				tween(grade, 0.35, { Contrast = 0.12, Brightness = -0.04 })
				tween(bloom, 0.35, { Intensity = 0.3, Size = 24, Threshold = 0.95 })
				-- Out of the hole into a burst of light (the hall's light catches up behind it).
				ui.flash.BackgroundColor3, ui.flash.BackgroundTransparency = rgb(255, 246, 225), 0
				tween(ui.flash, 1.3, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				wind.stop()
			end
			shake = math.max(0, shake - dt * 2.2)
			kick = math.max(0, kick - dt * 18)
			local jitter = Vector3.new(math.noise(t * 35, 1), math.noise(t * 35, 2), 0) * shake * 0.7
			camera.CFrame = cf * CFrame.new(jitter)
			camera.FieldOfView = (if t < Depths.rise[2] or t >= Depths.rewind[2] then fov0 else 70) + 12 * lastSpeed + kick
			lampPart.CFrame = cf * CFrame.new(0, 0, -2)
			streakPart.CFrame = cf * CFrame.new(0, 0, -16) * CFrame.Angles(math.rad(-90), 0, 0)
			-- Which region the camera is in, and the depth it stands for.
			local depthRow = -eyeY / cell
			if depthRow >= 0 and t < Depths.rewind[1] then
				local region = byRow[math.clamp(math.floor(depthRow), 0, rows - 1)]
				local index = table.find(regions, region)
				if region.layer == Config.Crater or t >= Depths.dive[2] then
					local into = math.clamp((depthRow - crater.row) / crater.rows, 0, 1)
					ui.depthNumber.Text = W.goldAmount(crater.layer.depthBlocks + math.floor(into * 99))
					if current ~= -1 then
						current = -1
						for _, l in { ui.regionDepth, ui.regionName, table.unpack(ui.oreLines) } do show(l, 0.3, true) end
					end
				else
					local into = math.clamp((depthRow - region.row) / region.rows, 0, 1)
					local following = regions[index + 1]
					local span = following.layer.depthBlocks - region.layer.depthBlocks
					ui.depthNumber.Text = W.goldAmount(region.layer.depthBlocks + math.floor(into * span))
					if index ~= current then
						current = index
						local tint = region.layer.color or W.white
						ui.regionDepth.Text = "BLOCK " .. region.layer.depthBlocks
						ui.regionName.Text = string.upper(region.layer.name)
						ui.regionName.TextColor3 = tint:Lerp(W.white, 0.45)
						show(ui.regionDepth, 0.15)
						show(ui.regionName, 0.15)
						Burst.pop(ui.regionPop, 1, 1.3)
						for i, row in ui.oreLines do
							local ore = region.ores[i]
							row.Text = if ore then "✦  " .. Depths.oreLine(ore, player) else ""
							row.TextColor3 = if ore then rarityColors[ore.rarity] or W.white else W.white
							show(row, 0.2)
						end
						-- A wash of the region's colour, a kick, and the next note up.
						ui.wash.BackgroundColor3, ui.wash.BackgroundTransparency = tint, 0.86
						tween(ui.wash, 0.45, { BackgroundTransparency = 1 })
						Audio.bell(ladder[math.min(index, #ladder)], 1, 1)
						Burst.pop(ui.depthPop, 1, 1.2)
						shake = math.max(shake, 0.2)
					end
				end
			end
			-- Over the heaps at the bottom of the open mine.
			if t >= Depths.dive[2] - 0.4 and not done.heaps then
				done.heaps = true
				big(ui, "BLOCK " .. crater.layer.depthBlocks, "THE DEEPEST FINDS",
					string.format("The rarest ores of all  ·  up to %s G each", W.goldAmount(Ores.byName.Starfall.value)), violet, gold)
				Audio.unlock(true)
				Audio.bell(12, 1, 1.6)
				ui.flash.BackgroundColor3, ui.flash.BackgroundTransparency = violet, 0.6
				tween(ui.flash, 0.6, { BackgroundTransparency = 1 })
				local view = ui.gui.AbsoluteSize
				for _, side in { 0.2, 0.8 } do
					Burst.confetti(ui.gui, view.X * side, view.Y * 0.3, 26, { violet, white, gold }, 1.1)
				end
			end
			if t >= Depths.rewind[1] and not done.rewound then
				done.rewound = true
				for _, l in { ui.bigKicker, ui.big, ui.bigLine } do show(l, 0.25, true) end
			end
			-- Back with the miner: the question.
			if t >= Depths.rewind[2] - 0.3 and not done.final then
				done.final = true
				for _, l in { ui.depthLabel, ui.depthNumber, ui.blocks } do show(l, 0.25, true) end
				big(ui, "YOUR DIG STARTS HERE", "HOW DEEP WILL YOU GO?", nil, gold)
				Audio.reward(1.3)
				Audio.unlock(true)
				local view = ui.gui.AbsoluteSize
				for _, side in { 0.25, 0.75 } do
					Burst.confetti(ui.gui, view.X * side, view.Y * 0.32, 24, Burst.party, 1)
				end
			end
			-- The floor is whole again once the camera is out.
			if t >= Depths.rewind[2] - 0.1 and not done.closed then
				done.closed = true
				set.Parent = nil
				unhide()
			end
		end
	end)
	if not ok then warn("The depths scene broke off:", problem) end
	-- Back to play.
	wind.stop()
	ui.flash.BackgroundColor3, ui.flash.BackgroundTransparency = white, if state.ended then 0 else 0.4
	tween(ui.flash, 0.5, { BackgroundTransparency = 1 })
	for _, bar in ui.bars do tween(bar, 0.35, { Size = UDim2.fromScale(1, 0) }) end
	for _, l in ui.gui:GetDescendants() do
		if l:IsA("TextLabel") then
			tween(l, 0.25, { TextTransparency = 1 })
			local stroke = l:FindFirstChildOfClass("UIStroke")
			if stroke then tween(stroke, 0.25, { Transparency = 1 }) end
		end
	end
	for _, item in cleanup do item:Disconnect() end
	unhide()
	set:Destroy()
	grade:Destroy()
	bloom:Destroy()
	blur:Destroy()
	Lighting.Ambient, Lighting.OutdoorAmbient = oldAmbient, oldOutdoor
	Lighting.EnvironmentDiffuseScale, Lighting.EnvironmentSpecularScale, Lighting.Brightness = oldDiffuse, oldSpecular, oldSun
	OreLooks.paused = false
	camera.CameraType, camera.FieldOfView = oldType, oldFov
	local human = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	camera.CameraSubject = if oldSubject and oldSubject:IsDescendantOf(workspace) then oldSubject else human
	if controls then controls:Enable() end
	hud.root.Visible, Prompts.Enabled = hudVisible, promptsOn
	hud.inOpening = false
	task.delay(0.7, function() ui.gui:Destroy() end)
end

return Depths
