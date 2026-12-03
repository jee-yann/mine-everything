local Shared = game:GetService("ReplicatedStorage").Shared
local Config, Ores = require(Shared.GameConfig), require(Shared.Ores)
local Art = require(Shared.MineralRelief)
local Physics = game:GetService("PhysicsService")
local Geology = require(script.Parent.Geology)
local Details = require(script.Parent.CaveDetails)
local Decor = require(script.Parent.MineDecor)
local Caves = require(Shared.Caves)
local Blocks = {}
Blocks.__index = Blocks
local edge, cell = Config.Chunk, Config.Cell
-- Order matches Enum.NormalId so the client can paint only uncovered faces.
local directions = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis, -Vector3.xAxis, -Vector3.yAxis, -Vector3.zAxis }
local air = Enum.Material.Air
for _, name in { "MineRock", "MinerHead" } do
	if not Physics:IsCollisionGroupRegistered(name) then
		Physics:RegisterCollisionGroup(name)
	end
end
for _, group in Physics:GetRegisteredCollisionGroups() do
	Physics:CollisionGroupSetCollidable("MinerHead", group.name, group.name == "MineRock")
end
function Blocks.new(origin, parent)
	local folder = Instance.new("Folder")
	folder.Name = "MineBlocks"
	folder:AddTag(Config.MineBlockTag)
	folder.Parent = parent
	return setmetatable({ folder = folder, top = origin + Vector3.yAxis * Config.FloorY, chunks = {} }, Blocks)
end
-- `theme` (optional, a MineThemes entry) sets the rock tint, the cave decor and the ore odds.
-- `caves` opens the big caves through the mine (Shared.Caves), in this seed's shapes.
function Blocks:reset(seed, theme, caves)
	self.folder:ClearAllChildren()
	self.chunks = {}
	self.planted = {}
	-- Cave air found but not opened yet, too far from any miner (see openNeighbours): cells by chunk.
	self.waiting = {}
	self.seed, self.theme = seed, theme
	self.geology = Geology.new(seed, theme, caves)
end
-- What a cell is made of: its rock, unless something was planted there.
function Blocks:material(p)
	local planted = self.planted and self.planted[p]
	return if planted then planted.material else self.geology:material(p)
end
-- Puts `ore` in cell `p`, replacing a block already shown there. A practice block takes any pick.
function Blocks:plant(p, ore, practice)
	self.planted[p] = { material = ore.material, practice = practice }
	local chunk, i = self:slot(p, false)
	local part = chunk and chunk[i]
	if part then
		local faces = part:GetAttribute("OpenFaces") or 0
		part:Destroy()
		chunk[i] = nil
		for face = 0, 5 do
			if bit32.btest(faces, 2 ^ face) then self:expose(p, face, {}) end
		end
	end
end
-- Puts `ore` back into a mined-out cell (the Studio ore range grows back), showing the faces that
-- look onto open space. Returns false, and does nothing, if the cell is not empty.
function Blocks:refill(p, ore, practice)
	local chunk, i = self:slot(p, true)
	if chunk[i] ~= false then return false end
	chunk[i] = nil
	self.planted[p] = { material = ore.material, practice = practice }
	for j, delta in directions do
		local q = p + delta
		local beside, k = self:slot(q, false)
		if q.Y >= 0 or (beside and beside[k] == false) then self:expose(p, j - 1, {}) end
	end
	return true
end
function Blocks:practice(p)
	local planted = self.planted and self.planted[p]
	return planted ~= nil and planted.practice == true
end
function Blocks:cellAt(point)
	return ((point - self.top) / cell):Floor()
end
function Blocks:center(p)
	return self.top + (p + Vector3.one * 0.5) * cell
end
-- Each chunk stores just explored air (false) and exposed solids (Parts).
-- Buried and distant cells cost no instances or per-cell storage.
function Blocks:slot(p, create)
	local key = (p / edge):Floor()
	local chunk = self.chunks[key]
	if not chunk and create then
		chunk = {}
		self.chunks[key] = chunk
	end
	local i = p - key * edge
	return chunk, 1 + i.X + edge * (i.Z + edge * i.Y)
end
-- Whether cell `p` is open air (mined, or a cave that has been opened).
function Blocks:isOpen(p)
	local chunk, i = self:slot(p, false)
	return chunk ~= nil and chunk[i] == false
end
function Blocks:oreAt(p)
	local chunk, index = self:slot(p, false)
	local value = chunk and chunk[index]
	if value == false or p.Y >= 0 then
		return nil
	end
	if value then
		return Ores.byName[value.Name]
	end
	return Ores.byMaterial[self:material(p)]
end

local oreIds = {}
for index, ore in Ores.list do
	if not ore.host then oreIds[ore] = index end
end

-- One four-byte record per ore: signed offsets in cells, followed by its Ores.list index.
function Blocks:scanOres(center)
	local radius = Config.OreVisionRadius
	if center.Y >= radius then return buffer.create(0) end
	local hits = buffer.create((2 * radius + 1) ^ 3 * 4)
	local length = 0
	for y = -radius, math.min(radius, -1 - center.Y) do
		local slice = radius ^ 2 - y ^ 2
		local zLimit = math.floor(math.sqrt(slice))
		for z = -zLimit, zLimit do
			local xLimit = math.floor(math.sqrt(slice - z ^ 2))
			for x = -xLimit, xLimit do
				local id = oreIds[self:oreAt(center + Vector3.new(x, y, z))]
				if id then
					buffer.writei8(hits, length, x)
					buffer.writei8(hits, length + 1, y)
					buffer.writei8(hits, length + 2, z)
					buffer.writeu8(hits, length + 3, id)
					length += 4
				end
			end
		end
	end
	local result = buffer.create(length)
	buffer.copy(result, 0, hits, 0, length)
	return result
end

-- Each ore's place in Ores.list, as the look-ahead (Blocks:peek) names it.
local listIndex = {}
for index, ore in Ores.list do listIndex[ore.name] = index end
-- How the block of `material` in cell `p` looks: its name and its colour.
function Blocks:look(p, material)
	local ore = Ores.byMaterial[material]
	local name = if ore then ore.name else "Packed earth"
	local strength = Config.strength(Config.FloorY + (p.Y + 0.5) * cell)
	-- Ink & Facet (OreLooks): flat rock in the stone grade's colour. Ores sit in that same rock.
	local tint = if ore then Art.rockColor(ore.name, Config.StoneGrades[strength].color) else Color3.fromRGB(111, 77, 59)
	if material == Enum.Material.Ice then
		tint = Config.layer((-p.Y - 0.5) * cell).color
	end
	local theme = self.theme
	if theme then
		-- The theme's hue, then an irregular per-block shade (and the odd darker block) so walls read as
		-- weathered rock rather than a tiled grid.
		tint = tint:Lerp(theme.hue, theme.mix)
		local h = Geology.hash(self.seed or 0, p.X, p.Y, p.Z)
		local shade = ((h % 1000) / 1000 - 0.5) * 2 * theme.noise
		if h % 9 == 0 then shade -= theme.noise * 0.8 end
		return name, tint:Lerp(if shade < 0 then Color3.new(0, 0, 0) else Color3.new(1, 1, 1), math.abs(shade))
	end
	local grain = (p.X * 7 + p.Y * 3 + p.Z * 11) % 5
	return name, tint:Lerp(if grain < 2 then Color3.new(0, 0, 0) else Color3.new(1, 1, 1), math.abs(grain - 2) * 0.016)
end
local function brick(self, p, material)
	local ore = Ores.byMaterial[material]
	local part = Instance.new("Part")
	part.Name, part.Color = self:look(p, material)
	local strength = Config.strength(Config.FloorY + (p.Y + 0.5) * cell)
	-- Every block is smooth plastic in its cartoon colour. If the drawn faces are slow to load (or
	-- can't, on a device short of memory), the client's own ink outline, raised ore pieces and
	-- crystals carry the look until they do, never Roblox's realistic rock textures.
	part.Material = Enum.Material.SmoothPlastic
	local face = Enum.SurfaceType.Smooth
	part.TopSurface, part.BottomSurface, part.LeftSurface, part.RightSurface, part.FrontSurface, part.BackSurface =
		face, face, face, face, face, face
	-- Only the dig floor casts shadows: no sun reaches below it, and every shadow caster costs each
	-- client a draw in the shadow pass.
	part.Anchored, part.CanTouch, part.CastShadow = true, false, p.Y >= -1
	part.CollisionGroup = "MineRock"
	part.Size, part.Position = Vector3.one * cell, self:center(p)
	if ore then
		part:SetAttribute("Hardness", strength)
	end
	return part
end
function Blocks:expose(p, face, open)
	if p.Y >= 0 then
		return
	end
	local chunk, i = self:slot(p, true)
	local part = chunk[i]
	if part == false then
		return
	end
	if not part then
		local material = self:material(p)
		if material == air then
			chunk[i] = false
			table.insert(open, p)
			return
		end
		part = brick(self, p, material)
		if self:practice(p) then part:SetAttribute("Practice", true) end
		chunk[i] = part
	end
	local old = part:GetAttribute("OpenFaces") or 0
	local mask = bit32.bor(old, bit32.lshift(1, face))
	if old == mask then
		return
	end
	part:SetAttribute("OpenFaces", mask)
	local ceiling = face == Enum.NormalId.Bottom.Value
		and (p.X + p.Z) % 3 == 0
		and (self.geology:isCave(p - Vector3.yAxis) or self.geology:inBigCave(p - Vector3.yAxis))
	if ceiling and part.Name == "Stone" then
		part:SetAttribute("CalciteFaces", bit32.bor(part:GetAttribute("CalciteFaces") or 0, 2^face))
		if self.theme and Geology.hash((self.seed or 0) + 31, p.X, p.Y, p.Z) % 3 == 0 then
			Decor.ceiling(part, self.theme, Geology.hash((self.seed or 0) + 57, p.X, p.Y, p.Z))
		end
	end
	if face == Enum.NormalId.Top.Value and p.Y < -3 then
		local feature = self.geology:feature(p + Vector3.yAxis)
		if feature then
			Details.place(self, part, feature)
		end
	end
	-- The big caves' walls grow glowing crystals, in their stone grade's colour, and their floors rocks
	-- rising to points and the odd lost miner's chest.
	if self.geology.caves and p.Y < -3 and face ~= Enum.NormalId.Bottom.Value then
		local normal = directions[face + 1]
		local h = Geology.hash((self.seed or 0) + 101, p.X, p.Y, p.Z)
		if face == Enum.NormalId.Top.Value then
			if (h // 7) % 90 == 0 and not part:FindFirstChild(Details.chestName) and self.geology:inBigCave(p + normal) then
				-- Now and then a lost miner's chest on a cave floor (Shared.CaveCaches).
				Details.place(self, part, "Cache")
			elseif self.theme and h % 6 == 0 and self.geology:inBigCave(p + normal) then
				Decor.spire(part, self.theme, h // 6)
			end
		elseif h % Caves.crystalEvery == 0 and self.geology:inBigCave(p + normal) then
			Decor.glow(part, normal, Caves.glow(Config.strength(Config.FloorY + (p.Y + 0.5) * cell)), h // Caves.crystalEvery)
		end
	end
	if not part.Parent then
		part.Parent = self.folder
	end
end
-- Shows what lies round each open cell in `open`: rock gets its faces, and air (a cave) is opened in
-- turn. The big caves (Shared.Caves) open only as far as Caves.reveal blocks from `near` (the cell just
-- mined); their air past that waits (Blocks.waiting) until a miner comes near (revealNear). Without
-- `near` (making the mine) the big caves wait. The small caves of old (Geology:isCave) always open
-- whole.
function Blocks:openNeighbours(open, near)
	local reach = Caves.reveal * Caves.reveal
	local big = self.geology.caves ~= nil
	local n = 1
	while n <= #open do
		local p = open[n]
		local go = true
		if big then
			if near then
				local d = p - near
				go = d.X * d.X + d.Y * d.Y + d.Z * d.Z <= reach or not self.geology:inBigCave(p)
			else
				go = not self.geology:inBigCave(p)
			end
		end
		if go then
			for j, delta in directions do
				self:expose(p + delta, (j + 2) % 6, open)
			end
		else
			local key = (p / edge):Floor()
			local waiting = self.waiting[key]
			if not waiting then
				waiting = {}
				self.waiting[key] = waiting
			end
			waiting[p] = true
		end
		n += 1
	end
end
-- Opens the cave air waiting within Caves.reveal blocks of cell `center` (a miner's), and on from it as
-- far. Returns how many waiting cells it opened.
function Blocks:revealNear(center)
	local r = Caves.reveal
	local low, high = ((center - Vector3.one * r) / edge):Floor(), ((center + Vector3.one * r) / edge):Floor()
	local open, reach = {}, r * r
	for x = low.X, high.X do
		for y = low.Y, high.Y do
			for z = low.Z, high.Z do
				local key = Vector3.new(x, y, z)
				local waiting = self.waiting[key]
				if waiting then
					for p in waiting do
						local d = p - center
						if d.X * d.X + d.Y * d.Y + d.Z * d.Z <= reach then
							waiting[p] = nil
							table.insert(open, p)
						end
					end
					if next(waiting) == nil then self.waiting[key] = nil end
				end
			end
		end
	end
	if #open > 0 then self:openNeighbours(open, center) end
	return #open
end
-- The look-ahead (client/StandIns): what the rock not yet built round cell `center` holds, for a
-- miner's client to show before the server builds it: within `radius` cells of it, and on along `into`
-- (the way the miner is digging) `reach` cells, three wide. Cells in `sent` (cell -> true, with a
-- count) are left out, and those sent now are added. Ten bytes a cell: its x, y and z (i16), the
-- index of its ore in Ores.list (u8; 0 for open air, 255 for the island's packed earth), and its
-- colour (three u8).
function Blocks:peek(center, radius, sent, into, reach)
	local cells, seen = {}, {}
	local function consider(p)
		if p.Y < 0 and not sent.cells[p] and not seen[p] then
			seen[p] = true
			local chunk, i = self:slot(p, false)
			if not (chunk and chunk[i] ~= nil) then table.insert(cells, p) end
		end
	end
	for x = -radius, radius do
		for y = -radius, radius do
			for z = -radius, radius do
				consider(center + Vector3.new(x, y, z))
			end
		end
	end
	if into and reach then
		-- Two directions square to `into`, for the tunnel's width.
		local a = if math.abs(into.X) > 0.5 then Vector3.yAxis else Vector3.xAxis
		local b = into:Cross(a)
		for d = radius + 1, reach do
			for u = -1, 1 do
				for v = -1, 1 do
					consider(center + into * d + a * u + b * v)
				end
			end
		end
	end
	sent.count += #cells
	for _, p in cells do
		sent.cells[p] = true
	end
	return self:describe(cells)
end
-- The look-ahead's ten bytes a cell (see Blocks:peek) for any cells, built or not: what each holds now.
function Blocks:describe(cells)
	local data = buffer.create(#cells * 10)
	for n, p in cells do
		local at = (n - 1) * 10
		buffer.writei16(data, at, p.X)
		buffer.writei16(data, at + 2, p.Y)
		buffer.writei16(data, at + 4, p.Z)
		local chunk, i = self:slot(p, false)
		local value = chunk and chunk[i]
		local material = if value == nil then self:material(p) else nil
		if value == false or material == air or p.Y >= 0 then
			buffer.writeu8(data, at + 6, 0)
		else
			local name, color
			if value then
				name, color = value.Name, value.Color
			else
				name, color = self:look(p, material)
			end
			buffer.writeu8(data, at + 6, listIndex[name] or 255)
			-- As a part keeps its colour: in whole steps of 1/255, rounded down.
			buffer.writeu8(data, at + 7, math.floor(color.R * 255 + 1e-4))
			buffer.writeu8(data, at + 8, math.floor(color.G * 255 + 1e-4))
			buffer.writeu8(data, at + 9, math.floor(color.B * 255 + 1e-4))
		end
	end
	return data
end
function Blocks:openHall()
	local open = {}
	for x = -Config.HallHalfWidth / cell, Config.HallHalfWidth / cell - 1 do
		for z = Config.HallBack / cell, Config.HallFront / cell - 1 do
			self:expose(Vector3.new(x, -1, z), Enum.NormalId.Top.Value, open)
		end
	end
	self:openNeighbours(open)
end
function Blocks:take(p)
	local chunk, i = self:slot(p, false)
	local part = chunk and chunk[i]
	local ore = if part then Ores.byName[part.Name] else nil
	if not ore then
		return nil
	end
	chunk[i] = false
	if self.journal then table.insert(self.journal, p) end
	if self.planted then self.planted[p] = nil end
	part:Destroy()
	self:openNeighbours({ p }, p)
	return ore
end
-- Opens one buried (or shown) cell, as if it had been mined out, without giving its ore. Used to
-- make room for a miner who goes back down after the mine renews.
function Blocks:hollow(p)
	if p.Y >= 0 then return end
	local chunk, i = self:slot(p, true)
	local part = chunk[i]
	if part == false then return end
	if part then part:Destroy() end
	chunk[i] = false
	if self.journal then table.insert(self.journal, p) end
	if self.planted then self.planted[p] = nil end
	self:openNeighbours({ p }, p)
end
-- Opens many cells at once (an enchant power's blast), buried ones too, without giving their ore:
-- the caller has already read what each held. The cells all go before any neighbour is shown, so
-- rock inside the blast is never built just to be destroyed.
function Blocks:hollowMany(cells)
	local open = {}
	for _, p in cells do
		if p.Y < 0 then
			local chunk, i = self:slot(p, true)
			local part = chunk[i]
			if part ~= false then
				if part then part:Destroy() end
				chunk[i] = false
				if self.journal then table.insert(self.journal, p) end
				if self.planted then self.planted[p] = nil end
				table.insert(open, p)
			end
		end
	end
	self:openNeighbours(open, open[1])
	return #open
end
return Blocks
