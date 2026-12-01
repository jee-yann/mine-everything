-- Caves all through the mine. Below the first few rows the rock is riddled with them: big lumpy
-- caverns, one to most blocks of rock (Caves.tile), the bigger ones with stone pillars in them, so a
-- miner breaks into one before long whichever way they dig. Most stand on their own; thin winding
-- tunnels join some of them. Each mine has its own (from its seed), so every renewal brings new ones.
--
-- The server's rock (server/Geology) leaves them as air. A cave opens as it is found, but only as far
-- as `Caves.reveal` blocks from a miner; the rest opens as miners come near (server/MineBlocks), so a
-- big cave costs no more than the part of it someone is near. The dark underground hides the rest.
--
-- Everything here is in mine cells: x and z as the grid counts them, and `row` down from the dig floor.
local Caves = {}
-- No cave comes up past this row: the dig floor, and the rock under the island, stay whole.
Caves.top = 8
-- How far (in blocks) from a miner a cave is opened.
Caves.reveal = 12
-- The rock is split into blocks (tiles) `tile` across and `tileRows` deep, and `chance` in a hundred
-- of them hold a cavern, `size` = { least, most half-length or half-width, least, most half-height }
-- blocks, its middle up to `jitter` off the tile's. `tunnel` is how fat the winding tunnels are.
Caves.tile, Caves.tileRows, Caves.chance, Caves.jitter = 22, 20, 90, 2
Caves.size = { 6, 10, 4, 6 }
Caves.tunnel = 0.002
-- One cave wall face in this many grows glowing crystals (server/MineDecor).
Caves.crystalEvery = 18

local noise = math.noise
local Shape = {}
Shape.__index = Shape

local function hash(seed, a, b, c)
	local n = bit32.bxor(seed, a * 73856093, b * 19349663, c * 83492791)
	n = bit32.bxor(n, bit32.rshift(n, 16))
	n = bit32.band(n * 1664525, 0xffffffff)
	n = bit32.bxor(n, bit32.rshift(n, 15))
	n = bit32.band(n * 1597333, 0xffffffff)
	return bit32.bxor(n, bit32.rshift(n, 16))
end

-- The cavern in the block of rock (tile) at tx, ty, tz, or false if it has none: its middle, its three
-- half-sizes, the angle it lies at, and whether it is big enough for pillars.
function Shape:blob(tx, ty, tz)
	local key = Vector3.new(tx, ty, tz)
	local cached = self.blobs[key]
	if cached ~= nil then return cached end
	local h = hash(self.seed, tx, ty, tz)
	local blob = false
	if h % 100 < Caves.chance then
		local t, r, j = Caves.tile, Caves.tileRows, Caves.jitter
		local function bits(shift, n) return bit32.extract(h, shift, n) end
		local size = Caves.size
		blob = {
			x = (tx + 0.5) * t + bits(7, 3) % (2 * j + 1) - j,
			row = Caves.top + (ty + 0.5) * r + bits(10, 2) - 1.5,
			z = (tz + 0.5) * t + bits(12, 3) % (2 * j + 1) - j,
			long = size[1] + bits(15, 3) % (size[2] - size[1] + 1),
			wide = size[1] + bits(18, 3) % (size[2] - size[1] + 1),
			tall = size[3] + bits(21, 2) % (size[4] - size[3] + 1),
			angle = bits(23, 4) / 16 * math.pi,
		}
		blob.pillars = blob.long + blob.wide >= 16
	end
	self.blobs[key] = blob
	return blob
end

-- Whether cell (x, row, z) is in a cavern (not a tunnel). The client asks too (client/MineView).
function Shape:cavern(x, row, z)
	if row < Caves.top then return false end
	local t, r = Caves.tile, Caves.tileRows
	local tx, ty, tz = math.floor(x / t), math.floor((row - Caves.top) / r), math.floor(z / t)
	local blob = self:blob(tx, ty, tz)
	if not blob then return false end
	-- Kept inside its own block of rock, so no two caverns run together.
	local margin = 1
	if x < tx * t + margin or x >= (tx + 1) * t - margin or z < tz * t + margin or z >= (tz + 1) * t - margin
		or row < Caves.top + ty * r + margin or row >= Caves.top + (ty + 1) * r - margin then
		return false
	end
	local dx, dy, dz = x + 0.5 - blob.x, row + 0.5 - blob.row, z + 0.5 - blob.z
	local c, s = math.cos(blob.angle), math.sin(blob.angle)
	local u, v = dx * c + dz * s, dz * c - dx * s
	-- A domed roof, a flatter floor.
	local tall = if dy < 0 then blob.tall else blob.tall * 0.6
	local d = (u / blob.long) ^ 2 + (dy / tall) ^ 2 + (v / blob.wide) ^ 2
	local nx, ny, nz = x + self.ox, row + self.oy, z + self.oz
	local lumps = 0.3 * noise(nx * 0.11, ny * 0.13, nz * 0.11) + 0.15 * noise(nx * 0.25 + 9, ny * 0.25, nz * 0.25)
	if d >= 1 + lumps then return false end
	-- Stone pillars in the bigger ones, floor to roof.
	return not (blob.pillars and noise(nx * 0.14 + 5, ny * 0.03, nz * 0.14) > 0.45)
end

-- Whether cell (x, row, z) is open air in a cave.
function Shape:open(x, row, z)
	if self:cavern(x, row, z) then return true end
	if row < Caves.top + 2 then return false end
	-- Thin winding tunnels, here and there joining one cavern to the next: where two noise surfaces
	-- cross, a tube.
	local nx, ny, nz = x + self.ox, row + self.oy, z + self.oz
	local a = noise(nx * 0.04, ny * 0.07, nz * 0.04 + 40)
	local b = noise(nx * 0.04 + 70, ny * 0.07, nz * 0.04)
	return a * a + b * b < Caves.tunnel
end

-- The glow of the crystals on cave walls, one colour to each stone grade: amber,
-- teal, violet, then rose, lime and ice, round again.
local glows = {
	Color3.fromRGB(255, 186, 84), Color3.fromRGB(80, 232, 208), Color3.fromRGB(176, 118, 255),
	Color3.fromRGB(255, 120, 170), Color3.fromRGB(170, 240, 90), Color3.fromRGB(150, 210, 255),
}
function Caves.glow(grade)
	return glows[(grade - 1) % #glows + 1]
end

local shapes = {}
-- The caves of the mine with this seed (the mine's own, or ReplicatedStorage's MineThemeSeed on a
-- client: the same number modulo 1000003).
function Caves.shape(seed)
	seed = (seed or 0) % 1000003
	local shape = shapes[seed]
	if shape then return shape end
	local rng = Random.new(seed + 7717)
	shape = setmetatable({
		seed = seed, blobs = {}, ox = rng:NextNumber(-600, 600), oy = rng:NextNumber(-600, 600), oz = rng:NextNumber(-600, 600),
	}, Shape)
	shapes[seed] = shape
	return shape
end

return Caves
