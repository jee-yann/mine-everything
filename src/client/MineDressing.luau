-- Dresses the mine's entrance hall for its theme (shared/MineThemes), so it reads as a dug-out mine
-- rather than a tiled room: rock heaped against the walls with loose stones in front of it, the
-- theme's own growth on the walls and the roof, and its particles drifting around you underground.
-- It rebuilds whenever the mine renews. Client-only and decorative: nothing here collides or can be
-- mined.
--
-- Two rules keep it honest with the hall around it:
--   * Nothing touches the hall's fittings (its timbers and lamps). Every part keeps GAP studs clear
--     of them, and a heap stops short of whatever is fixed to the wall above it.
--   * Nothing is left in the air. Whatever stands on the dig floor knows which blocks it stands on,
--     and tumbles into the hole when one of them is mined. The rest is fixed to a wall or the roof,
--     which can't be mined.
local Run = game:GetService("RunService")
local Rep = game:GetService("ReplicatedStorage")
local Tags = game:GetService("CollectionService")
local Tween = game:GetService("TweenService")
local Config = require(Rep.Shared.GameConfig)
local Themes = require(Rep.Shared.MineThemes)
local Dressing = {}

local cell = Config.Cell
local rgb = Color3.fromRGB
local GAP = 0.35 -- clear air kept between the dressing and the hall's fittings
local BED = 0.9 -- how far a rock is set into the wall behind it, so a turned one shows no gap
Dressing.gap = GAP

-- The world-aligned box around a part of `size` at `cframe`: its low and high corners.
local function bounds(cframe, size)
	local half = size / 2
	local x, y, z = cframe.XVector, cframe.YVector, cframe.ZVector
	local reach = Vector3.new(
		math.abs(x.X) * half.X + math.abs(y.X) * half.Y + math.abs(z.X) * half.Z,
		math.abs(x.Y) * half.X + math.abs(y.Y) * half.Y + math.abs(z.Y) * half.Z,
		math.abs(x.Z) * half.X + math.abs(y.Z) * half.Y + math.abs(z.Z) * half.Z
	)
	return cframe.Position - reach, cframe.Position + reach
end
Dressing.bounds = bounds

-- The hall's fittings, each as a box { min, max }: everything fixed in the gallery that a miner walks
-- past rather than into (the map builds its timbers and lamps without collision; the walls and roof
-- are solid), and the Studio ore range's name plates on the floor.
function Dressing.fittings(island)
	local list = {}
	local function take(model)
		if not model then return end
		for _, item in model:GetDescendants() do
			if item:IsA("BasePart") and not item.CanCollide then
				local low, high = bounds(item.CFrame, item.Size)
				table.insert(list, { min = low, max = high })
			end
		end
	end
	take(island and island:FindFirstChild("Working gallery"))
	take(workspace:FindFirstChild("Ore range labels"))
	return list
end

-- Everything the hall is dressed with for `theme` and `seed`: a list of pieces, each
-- { name, parts = { { name, size, cframe, color, material, transparency } }, cells }. `cells` lists
-- the dig-floor cells a piece stands on; a piece without it is fixed to a wall or the roof.
-- `hall` is { origin, fittings (Dressing.fittings), roof = function(x, z) -> the roof's height there, or nil }.
function Dressing.plan(theme, seed, hall)
	local rng = Random.new(seed)
	local origin, fittings = hall.origin, hall.fittings
	local floorY = origin.Y + Config.FloorY
	local halfX, midX = Config.HallHalfWidth, origin.X
	local zBack, zFront = origin.Z + Config.HallBack, origin.Z + Config.HallFront
	local decor = theme.decor
	local shards = decor == "crystal" or decor == "icicle" or decor == "stars"
	local glass = if decor == "icicle" then rgb(190, 232, 255) elseif decor == "stars" then rgb(230, 220, 255) else rgb(196, 150, 255)
	-- Room left over a heap for what grows on top of it.
	local trim = if shards then 1 elseif decor == "moss" then 0.3 else 0
	local pieces, heaps = {}, {}

	local function rockColor()
		return theme.rock[rng:NextInteger(1, #theme.rock)]:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.12))
	end
	local function blocked(low, high)
		for _, f in fittings do
			if low.X - GAP < f.max.X and high.X + GAP > f.min.X
				and low.Y - GAP < f.max.Y and high.Y + GAP > f.min.Y
				and low.Z - GAP < f.max.Z and high.Z + GAP > f.min.Z then
				return true
			end
		end
		return false
	end
	-- Adds a part to `piece` and returns its box, or adds nothing and returns nil where it would
	-- come within GAP of a fitting.
	local function add(piece, name, size, cframe, color, material, transparency)
		local low, high = bounds(cframe, size)
		if blocked(low, high) then return nil end
		table.insert(piece.parts, { name = name, size = size, cframe = cframe, color = color, material = material, transparency = transparency })
		piece.low, piece.high = if piece.low then piece.low:Min(low) else low, if piece.high then piece.high:Max(high) else high
		return low, high
	end
	-- For a piece that is only worth keeping whole: a part that can't be placed spoils it.
	local function must(piece, ...)
		if not add(piece, ...) then piece.spoiled = true end
	end
	-- How high a rock on the floor may reach over the footprint `low`..`high`: under the lowest
	-- fitting above it, and short of the roof.
	local function headroom(low, high)
		local top = (hall.roof((low.X + high.X) / 2, (low.Z + high.Z) / 2) or floorY + 12) - 2
		for _, f in fittings do
			if low.X - GAP < f.max.X and high.X + GAP > f.min.X and low.Z - GAP < f.max.Z and high.Z + GAP > f.min.Z then
				top = math.min(top, f.min.Y - GAP)
			end
		end
		return top
	end
	-- The dig-floor cells under a footprint. An edge that only just crosses into a cell doesn't count.
	local x0, x1 = -halfX / cell, halfX / cell - 1
	local z0, z1 = Config.HallBack / cell, Config.HallFront / cell - 1
	local row = Config.FloorY / cell - 1
	local function cellsUnder(low, high)
		local function span(a, b, at, first, last)
			a, b = a + 0.45, b - 0.45
			if a > b then a, b = (a + b) / 2, (a + b) / 2 end
			return math.clamp(math.floor((a - at) / cell), first, last), math.clamp(math.floor((b - at) / cell), first, last)
		end
		local xa, xb = span(low.X, high.X, origin.X, x0, x1)
		local za, zb = span(low.Z, high.Z, origin.Z, z0, z1)
		local cells = {}
		for x = xa, xb do
			for z = za, zb do
				table.insert(cells, Vector3.new(x, row, z))
			end
		end
		return cells
	end

	-- A loose stone on the floor. A tipped one is sunk until no edge of its underside shows.
	local function stone(at)
		local size = Vector3.new(rng:NextNumber(0.7, 1.7), rng:NextNumber(0.5, 1.1), rng:NextNumber(0.7, 1.7))
		local roll = math.rad(rng:NextNumber(-9, 9))
		local y = floorY + size.Y / 2 * math.cos(roll) - size.X / 2 * math.abs(math.sin(roll)) - 0.03
		local piece = { name = "Rubble", parts = {} }
		local low, high = add(piece, "Rubble", size, CFrame.new(at.X, y, at.Z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), roll), rockColor())
		if low then
			piece.cells = cellsUnder(low, high)
			table.insert(pieces, piece)
		end
	end
	-- What the theme grows on a heap's top rock.
	local function dressTop(piece, top)
		local size, cframe = top.size, top.cframe
		if decor == "moss" then
			add(piece, "Moss cap", Vector3.new(size.X * 1.05, 0.25, size.Z * 0.95), cframe * CFrame.new(0, size.Y / 2 + 0.12, 0), rgb(96, 168, 84))
		elseif decor == "ember" then
			add(piece, "Ember vein", Vector3.new(0.14, size.Y * 0.9, 0.12),
				cframe * CFrame.new(rng:NextNumber(-0.35, 0.35) * size.X, 0, -size.Z / 2 - 0.02) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-25, 25))),
				rgb(255, 120, 50), Enum.Material.Neon)
		elseif shards then
			-- Up to three crystals in a row, as many as the rock is wide enough to carry.
			local apart = math.min(0.7, size.X / 2 - 0.3)
			local first, last = 1, 3
			if apart < 0.25 then first, last = 2, 2 end
			for shard = first, last do
				local long = rng:NextNumber(1.2, 2.4)
				local lean = CFrame.Angles(math.rad(rng:NextNumber(-25, 25)), 0, math.rad((shard - 2) * 20))
				for _ = 1, 3 do
					if add(piece, "Rock crystal", Vector3.new(0.5, long, 0.5), cframe * CFrame.new((shard - 2) * apart, size.Y / 2 + long / 2 - 0.3, 0) * lean, glass, Enum.Material.Neon, 0.2) then
						break
					end
					long *= 0.6 -- a shorter one may fit under what is above
				end
			end
		end
	end
	-- A heap of rock on the floor against a wall, stepping up it: each rock smaller than the one it
	-- sits on, and inside its top. `run` is a stretch of wall: `from` is its start at floor level,
	-- `along` runs with it and `out` points into the hall. `t` is how far along it the heap is.
	-- Returns false where the hall's fittings leave no room for one.
	local function heap(run, t)
		local w, d = rng:NextNumber(3.2, 7), rng:NextNumber(2.2, 3.8)
		local tall, steps = rng:NextNumber(1.8, 3.6), rng:NextInteger(2, 4)
		local yaw = math.rad(rng:NextNumber(-8, 8))
		-- Tried as it is, then narrower, then a little to either side.
		for try = 1, 4 do
			local width = if try % 2 == 0 then w * 0.6 else w
			local spot = math.clamp(t + (if try == 3 then 2.6 elseif try == 4 then -2.6 else 0), width / 2, run.length - width / 2)
			local base = run.from + run.along * spot
			local face = CFrame.lookAt(base, base + run.out)
			local low, high = bounds(face * CFrame.new(0, 0, BED - d / 2) * CFrame.Angles(0, yaw, 0), Vector3.new(width, 0, d))
			-- No taller than it is wide and a half: a heap, not a tower.
			local limit = math.min(headroom(low, high) - trim, floorY + width * 1.5)
			if limit - floorY >= 1.5 then
				local piece = { name = "Rock pile", parts = {} }
				local y, cw, cd, slide = floorY, width, d, 0
				local ch = math.min(tall, (limit - floorY) * rng:NextNumber(0.5, 0.72))
				for step = 1, steps do
					local roll = math.rad(rng:NextNumber(-5, 5))
					local lift = cw / 2 * math.abs(math.sin(roll))
					ch = math.min(ch, (limit - y) / math.cos(roll))
					if ch < 0.8 then break end
					-- Sunk into what it sits on until no edge of its underside shows.
					local centre = y + ch / 2 * math.cos(roll) - lift - 0.03
					local turn = if step == 1 then yaw else yaw + math.rad(rng:NextNumber(-8, 8))
					local rock = face * CFrame.new(slide, centre - floorY, BED - cd / 2) * CFrame.Angles(0, turn, roll)
					local rockLow, rockHigh = add(piece, "Rock pile", Vector3.new(cw, ch, cd), rock, rockColor())
					if not rockLow then break end
					table.insert(heaps, { min = rockLow, max = rockHigh })
					-- The next one sits on the low side of this one's top, and within it.
					y += ch * math.cos(roll) - 2 * lift - 0.03
					local narrower = cw * rng:NextNumber(0.55, 0.8)
					slide += rng:NextNumber(-0.9, 0.9) * (cw - narrower) / 2
					cw, cd, ch = narrower, cd * rng:NextNumber(0.7, 0.9), ch * rng:NextNumber(0.75, 1)
				end
				if #piece.parts > 0 then
					dressTop(piece, piece.parts[#piece.parts])
					piece.cells = cellsUnder(piece.low, piece.high)
					table.insert(pieces, piece)
					-- Stones that have rolled off it.
					for _ = 1, rng:NextInteger(0, 1) do
						local beside = math.clamp(spot + rng:NextNumber(-width / 2 - 1, width / 2 + 1), 1, run.length - 1)
						stone(run.from + run.along * beside + run.out * (d - BED + rng:NextNumber(0.5, 2)))
					end
					return true
				end
			end
		end
		return false
	end

	-- The clear stretches of wall, bottom to top, `t` along `run`: between and above whatever is fixed
	-- to it there. Each is { low, high }, and tall enough to grow something in.
	local function clearSpans(run, t)
		local foot = run.from + run.along * t
		local lid = hall.roof(foot.X + run.out.X * 1.5, foot.Z + run.out.Z * 1.5)
		if not lid then return {} end
		local a, b = foot - run.along * 2, foot + run.along * 2 + run.out * 2
		local low, high = a:Min(b), a:Max(b)
		local spans = { { floorY + 1.8, lid - 0.6 } }
		for _, f in fittings do
			if low.X - GAP < f.max.X and high.X + GAP > f.min.X and low.Z - GAP < f.max.Z and high.Z + GAP > f.min.Z then
				local cut = {}
				for _, span in spans do
					if f.min.Y - GAP > span[1] then table.insert(cut, { span[1], math.min(span[2], f.min.Y - GAP) }) end
					if f.max.Y + GAP < span[2] then table.insert(cut, { math.max(span[1], f.max.Y + GAP), span[2] }) end
				end
				spans = cut
			end
		end
		local tall = {}
		for _, span in spans do
			if span[2] - span[1] >= 2 then table.insert(tall, span) end
		end
		return tall
	end
	-- What the theme grows on a wall, between the heights `lo` and `hi`: a knob of rock with the
	-- theme's trim, or the growth by itself. What hangs is put at the top of the room and what stands
	-- at the bottom. Kept only where every part of it is clear of the fittings and the heaps.
	local function growth(run, t, lo, hi)
		local room = hi - lo
		local function wall(y) -- the wall's face at height `y`: -Z points into the hall
			local base = run.from + run.along * t + Vector3.yAxis * (y - floorY)
			return CFrame.lookAt(base, base + run.out)
		end
		local piece = { name = "Wall growth", parts = {} }
		local function put(...)
			must(piece, ...)
		end
		if decor == "stalactite" or rng:NextNumber() < 0.5 then
			local w, h, d = rng:NextNumber(1.6, 2.8), math.min(rng:NextNumber(0.9, 1.5), room / 2), rng:NextNumber(1.3, 1.9)
			local hangs = decor == "stalactite" or decor == "icicle" or decor == "moss"
			local y = if hangs then hi - h / 2 - 0.45
				elseif shards then lo + h * 0.7 + 0.25
				else rng:NextNumber(lo + h * 0.7 + 0.2, hi - h / 2 - 0.2)
			local knob = wall(y) * CFrame.new(0, 0, 0.6 - d / 2) * CFrame.Angles(0, math.rad(rng:NextNumber(-10, 10)), math.rad(rng:NextNumber(-7, 7)))
			put("Wall rock", Vector3.new(w, h, d), knob, rockColor())
			local side = if rng:NextNumber() < 0.5 then -1 else 1
			put("Wall rock", Vector3.new(w * 0.6, h * 0.7, d * 0.75),
				wall(y) * CFrame.new(side * w * 0.55, -h * 0.35, 0.6 - d * 0.375) * CFrame.Angles(0, math.rad(rng:NextNumber(-12, 12)), math.rad(rng:NextNumber(-9, 9))), rockColor())
			local under, over = y - h / 2 - lo, hi - y - h / 2 -- room below and above the knob
			if decor == "stalactite" then
				for drip = 1, 2 do
					local long = math.min(rng:NextNumber(0.6, 1.2), under)
					if long > 0.4 then
						put("Stalactite", Vector3.new(0.55, long, 0.55), knob * CFrame.new((drip - 1.5) * w * 0.5, -h / 2 - long / 2 + 0.12, -d / 5), rockColor():Lerp(Color3.new(0, 0, 0), 0.08))
					end
				end
			elseif decor == "icicle" then
				put("Frost", Vector3.new(w * 1.04, 0.18, d * 0.9), knob * CFrame.new(0, h / 2 + 0.08, 0), rgb(225, 242, 255))
				for drip = 1, 3 do
					local long = math.min(rng:NextNumber(0.7, 1.6), under)
					if long > 0.4 then
						put("Icicle", Vector3.new(0.32, long, 0.32), knob * CFrame.new((drip - 2) * w * 0.3, -h / 2 - long / 2 + 0.1, -d / 2 + 0.35), rgb(200, 236, 255), Enum.Material.Glass, 0.25)
					end
				end
			elseif decor == "moss" then
				put("Moss cap", Vector3.new(w * 1.05, 0.22, d * 0.95), knob * CFrame.new(0, h / 2 + 0.1, 0), rgb(96, 168, 84))
				for strand = 1, 3 do
					local long = math.min(rng:NextNumber(0.7, 1.8), under + h)
					put("Hanging moss", Vector3.new(0.16, long, 0.16), knob * CFrame.new((strand - 2) * w * 0.32, h / 2 + 0.15 - long / 2, -d / 2 - 0.06), rgb(120, 196, 96))
				end
			elseif decor == "ember" then
				put("Ember vein", Vector3.new(w * 0.8, 0.12, 0.1), knob * CFrame.new(0, rng:NextNumber(-0.2, 0.2) * h, -d / 2 - 0.02) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-20, 20))),
					rgb(255, 120, 50), Enum.Material.Neon)
			else
				-- Crystals out of its top, leaning into the hall.
				for shard = 1, 3 do
					local long = math.min(rng:NextNumber(0.9, 1.8), over)
					if long > 0.5 then
						put("Rock crystal", Vector3.new(0.45, long, 0.45),
							knob * CFrame.new((shard - 2) * w * 0.25, h / 2 - 0.25, -d / 5) * CFrame.Angles(math.rad(-rng:NextNumber(15, 40)), 0, math.rad((shard - 2) * 18)) * CFrame.new(0, long / 2, 0),
							glass, Enum.Material.Neon, 0.2)
					end
				end
			end
		elseif decor == "icicle" then
			-- A shelf of ice with icicles under it.
			local w, y = rng:NextNumber(1.8, 2.8), hi - 0.2
			put("Frost", Vector3.new(w, 0.3, 0.8), wall(y) * CFrame.new(0, 0, -0.3), rgb(225, 242, 255))
			for drip = 1, 3 do
				local long = math.min(rng:NextNumber(0.8, 1.8), y - 0.1 - lo)
				put("Icicle", Vector3.new(0.3, long, 0.3), wall(y) * CFrame.new((drip - 2) * w * 0.3, -0.1 - long / 2, -0.35), rgb(200, 236, 255), Enum.Material.Glass, 0.25)
			end
		elseif decor == "moss" then
			-- A patch of moss with strands hanging from its lower edge.
			local w, h = rng:NextNumber(2, 3.4), math.min(rng:NextNumber(1.3, 2.2), room * 0.6)
			local y = hi - h / 2 - 0.35
			put("Moss", Vector3.new(w, h, 0.22), wall(y) * CFrame.new(0, 0, -0.08) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-10, 10))), rgb(92, 160, 80))
			put("Moss", Vector3.new(w * 0.6, h * 0.6, 0.3), wall(y) * CFrame.new(rng:NextNumber(-0.5, 0.5) * w, rng:NextNumber(-0.3, 0.3) * h, -0.1), rgb(104, 176, 88))
			for strand = 1, 4 do
				local long = math.min(rng:NextNumber(0.8, 2), y - h / 2 + 0.2 - lo)
				if long > 0.4 then
					put("Hanging moss", Vector3.new(0.16, long, 0.16), wall(y) * CFrame.new((strand - 2.5) * w * 0.22, -h / 2 + 0.2 - long / 2, -0.14), rgb(120, 196, 96))
				end
			end
		elseif decor == "ember" then
			for crack = 1, 3 do
				local lean = math.rad(rng:NextNumber(-70, 70))
				local long = math.min(rng:NextNumber(1.2, 2.6), (room - 0.3) / math.max(math.cos(lean), 0.35))
				local y = (lo + hi) / 2 + rng:NextNumber(-1, 1) * math.max(0, room - 0.3 - long * math.cos(lean)) / 2
				put("Ember crack", Vector3.new(0.12, long, 0.1), wall(y) * CFrame.new(rng:NextNumber(-1, 1), 0, -0.03) * CFrame.Angles(0, 0, lean),
					if crack == 2 then rgb(255, 160, 70) else rgb(255, 120, 50), Enum.Material.Neon)
			end
		elseif decor == "crystal" then
			-- A cluster straight out of the wall, pointing into the hall and a little up.
			for shard = 1, 3 do
				local long = rng:NextNumber(1, 2)
				put("Crystal", Vector3.new(0.45, long, 0.45),
					wall(lo + 0.5) * CFrame.new((shard - 2) * 0.5, 0, 0.1) * CFrame.Angles(math.rad(-rng:NextNumber(50, 75)), 0, math.rad((shard - 2) * 18 + rng:NextNumber(-8, 8))) * CFrame.new(0, long / 2, 0),
					glass, Enum.Material.Neon, 0.15)
			end
		else
			for _ = 1, 6 do
				put("Star speck", Vector3.new(0.26, 0.26, 0.06),
					wall((lo + hi) / 2 + rng:NextNumber(-1, 1) * (room / 2 - 0.3)) * CFrame.new(rng:NextNumber(-2, 2), 0, 0) * CFrame.Angles(0, 0, math.rad(45)),
					rgb(255, 245, 210), Enum.Material.Neon)
			end
		end
		if piece.spoiled then return false end
		for _, rock in heaps do
			if piece.low.X < rock.max.X and piece.high.X > rock.min.X and piece.low.Y < rock.max.Y and piece.high.Y > rock.min.Y
				and piece.low.Z < rock.max.Z and piece.high.Z > rock.min.Z then
				return false
			end
		end
		table.insert(pieces, piece)
		return true
	end

	-- What the theme hangs from the roof at `at`. Every part starts at the roof.
	local function hanging(at, scale)
		local piece = { name = "Roof growth", parts = {} }
		local function put(...)
			must(piece, ...)
		end
		local long = rng:NextNumber(1.2, 2.6) * scale
		local spin = CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		if decor == "stalactite" then
			local rock = theme.rock[rng:NextInteger(1, #theme.rock)]
			for step = 0, 2 do
				local w = (1.4 - step * 0.42) * scale
				put("Stalactite", Vector3.new(w, long / 3, w), CFrame.new(at - Vector3.yAxis * (long / 6 + step * long / 3)) * spin, rock:Lerp(Color3.new(0, 0, 0), step * 0.08))
			end
		elseif decor == "icicle" then
			put("Icicle", Vector3.new(0.6 * scale, long * 1.4, 0.6 * scale), CFrame.new(at - Vector3.yAxis * long * 0.7) * spin, rgb(200, 236, 255), Enum.Material.Glass, 0.25)
		elseif decor == "moss" then
			put("Moss", Vector3.new(2.6, 0.2, 2.2) * scale, CFrame.new(at - Vector3.yAxis * 0.1) * spin, rgb(92, 160, 80))
			for _ = 1, 4 do
				local strand = long * rng:NextNumber(0.6, 1.3)
				local off = spin * Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-0.8, 0.8))
				put("Hanging moss", Vector3.new(0.18, strand, 0.18), CFrame.new(at + off - Vector3.yAxis * (strand / 2 - 0.05)), rgb(116, 190, 92))
			end
		elseif decor == "ember" then
			put("Ember crack", Vector3.new(3.2 * scale, 0.1, 0.26), CFrame.new(at - Vector3.yAxis * 0.05) * spin, rgb(255, 124, 52), Enum.Material.Neon)
		elseif decor == "crystal" then
			for _ = 1, 3 do
				local shard = long * rng:NextNumber(0.7, 1.2)
				local tilt = CFrame.Angles(math.rad(rng:NextNumber(-25, 25)), 0, math.rad(rng:NextNumber(-25, 25)))
				put("Crystal", Vector3.new(0.5 * scale, shard, 0.5 * scale), CFrame.new(at) * spin * tilt * CFrame.new(0, 0.2 - shard / 2, 0), glass, Enum.Material.Neon, 0.15)
			end
		else
			for _ = 1, 4 do
				local off = Vector3.new(rng:NextNumber(-2, 2), 0, rng:NextNumber(-2, 2))
				put("Star speck", Vector3.new(0.26, 0.06, 0.26), CFrame.new(at + off - Vector3.yAxis * 0.03) * CFrame.Angles(0, math.rad(45), 0), rgb(255, 245, 210), Enum.Material.Neon)
			end
		end
		if piece.spoiled then return end
		-- Only under level roof: not across the step where the rear ceiling comes down.
		for _, corner in { Vector3.new(piece.low.X, 0, piece.low.Z), Vector3.new(piece.high.X, 0, piece.low.Z), Vector3.new(piece.low.X, 0, piece.high.Z), Vector3.new(piece.high.X, 0, piece.high.Z) } do
			local edge = hall.roof(corner.X, corner.Z)
			if not edge or math.abs(edge - at.Y) > 0.3 then return end
		end
		table.insert(pieces, piece)
	end

	-- The walls, each a different number and spacing of heaps, so the hall is never mirrored: the
	-- two sides, the back, and the returns either side of the doorway.
	local door = 13
	local runs = {
		{ from = Vector3.new(midX - halfX, floorY, zFront), along = -Vector3.zAxis, out = Vector3.xAxis, length = zFront - zBack, growths = 5 },
		{ from = Vector3.new(midX + halfX, floorY, zFront), along = -Vector3.zAxis, out = -Vector3.xAxis, length = zFront - zBack, growths = 5 },
		{ from = Vector3.new(midX - halfX, floorY, zBack), along = Vector3.xAxis, out = Vector3.zAxis, length = 2 * halfX, growths = 4 },
		{ from = Vector3.new(midX - halfX, floorY, zFront), along = Vector3.xAxis, out = -Vector3.zAxis, length = halfX - door, growths = 1 },
		{ from = Vector3.new(midX + door, floorY, zFront), along = Vector3.xAxis, out = -Vector3.zAxis, length = halfX - door, growths = 1 },
	}
	for _, run in runs do
		local t = rng:NextNumber(2, 7)
		while t < run.length - 2 do
			heap(run, t)
			t += rng:NextNumber(7, 14)
		end
		-- Loose stones on the floor near the wall.
		for _ = 1, math.max(1, math.round(run.length / 20)) do
			stone(run.from + run.along * rng:NextNumber(1.5, run.length - 1.5) + run.out * rng:NextNumber(1.5, 4.5))
		end
	end
	for _, run in runs do
		local grown = {}
		for _ = 1, run.growths * 6 do
			if #grown >= run.growths then break end
			local t = rng:NextNumber(2, run.length - 2)
			local spans = clearSpans(run, t)
			if #spans > 0 then
				local span = spans[rng:NextInteger(1, #spans)]
				local lo, hi = span[1], span[2]
				if hi - lo > 3.4 then
					-- A long clear wall: somewhere on it, not always at its top or its foot.
					local room = rng:NextNumber(2.2, 3.4)
					lo = rng:NextNumber(lo, hi - room)
					hi = lo + room
				end
				local apart = true
				for _, other in grown do
					if math.abs(other.X - t) < 4.5 and math.abs(other.Y - (lo + hi) / 2) < 3 then apart = false end
				end
				if apart and growth(run, t, lo, hi) then
					table.insert(grown, Vector2.new(t, (lo + hi) / 2))
				end
			end
		end
	end
	-- The roof's growth, clustered toward the walls so the middle of the hall stays open.
	for _ = 1, rng:NextInteger(14, 20) do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local x, z = midX + side * rng:NextNumber(halfX - 12, halfX - 2.5), rng:NextNumber(zBack + 3, zFront - 3)
		local y = hall.roof(x, z)
		if y then hanging(Vector3.new(x, y, z), 1.3) end
	end
	if decor == "stars" then
		local piece = { name = "Ceiling stars", parts = {} }
		for _ = 1, 40 do
			local x, z = midX + rng:NextNumber(-halfX + 1, halfX - 1), rng:NextNumber(zBack + 1, zFront - 1)
			local y = hall.roof(x, z)
			if y then
				add(piece, "Ceiling star", Vector3.new(0.24, 0.05, 0.24), CFrame.new(x, y - 0.02, z) * CFrame.Angles(0, math.rad(45), 0), rgb(255, 245, 210), Enum.Material.Neon)
			end
		end
		if #piece.parts > 0 then table.insert(pieces, piece) end
	end
	return pieces
end

-- Whether every block `piece` stands on is showing. `present` is keyed by floor cell.
function Dressing.supported(piece, present)
	for _, at in piece.cells do
		if not present[at] then return false end
	end
	return true
end

local function build(parent, spec)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = spec.name, true, false, false, false
	p.Size, p.CFrame, p.Color = spec.size, spec.cframe, spec.color
	p.Material, p.Transparency = spec.material or Enum.Material.SmoothPlastic, spec.transparency or 0
	local face = Enum.SurfaceType.Smooth
	p.TopSurface, p.BottomSurface = face, face
	p.Parent = parent
	return p
end

function Dressing.start(origin)
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "Mine dressing", workspace
	local floor = origin + Vector3.yAxis * Config.FloorY
	-- Drifting motes follow the camera underground: a clear box that emits through its volume.
	local motes = build(workspace, { name = "Mine motes", size = Vector3.new(44, 18, 44), cframe = CFrame.new(origin), color = Color3.new(1, 1, 1), transparency = 1 })
	motes.CastShadow = false
	local emitter = Instance.new("ParticleEmitter")
	emitter.Shape, emitter.ShapeStyle, emitter.LightEmission, emitter.Enabled = Enum.ParticleEmitterShape.Box, Enum.ParticleEmitterShapeStyle.Volume, 1, false
	emitter.Lifetime, emitter.Rotation, emitter.RotSpeed = NumberRange.new(3, 6), NumberRange.new(0, 360), NumberRange.new(-30, 30)
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.35), NumberSequenceKeypoint.new(1, 1) })
	emitter.Parent = motes

	-- Which dig-floor blocks are showing, keyed by cell. A block leaves when it is mined (and when the
	-- mine renews), and arrives as the hall streams in or the new floor is laid.
	local present, moved = {}, true
	local function floorCell(block)
		if not block:IsA("BasePart") then return nil end
		local at = ((block.Position - floor) / cell):Floor()
		return if at.Y == -1 then at else nil
	end
	local function watch(blocks)
		local function arrived(block)
			local at = floorCell(block)
			if at then
				present[at] = (present[at] or 0) + 1
				moved = true
			end
		end
		for _, block in blocks:GetChildren() do
			arrived(block)
		end
		blocks.ChildAdded:Connect(arrived)
		blocks.ChildRemoved:Connect(function(block)
			local at = floorCell(block)
			if at then
				present[at] = if (present[at] or 0) > 1 then present[at] - 1 else nil
				moved = true
			end
		end)
	end
	for _, blocks in Tags:GetTagged(Config.MineBlockTag) do
		watch(blocks)
	end
	Tags:GetInstanceAddedSignal(Config.MineBlockTag):Connect(watch)
	Tags:GetInstanceRemovedSignal(Config.MineBlockTag):Connect(function()
		table.clear(present)
		for _, blocks in Tags:GetTagged(Config.MineBlockTag) do
			for _, block in blocks:GetChildren() do
				local at = floorCell(block)
				if at then present[at] = (present[at] or 0) + 1 end
			end
		end
		moved = true
	end)

	-- A piece on the floor stands while every block under it does. It is put up when they are all
	-- showing, and falls into the hole when one goes.
	local pieces, standing = {}, {}
	local tumble = Random.new()
	local function raise(piece)
		local model = Instance.new("Model")
		model.Name = piece.name
		for _, spec in piece.parts do
			build(model, spec)
		end
		model.Parent = folder
		standing[piece] = model
	end
	local function crumble(piece)
		local model = standing[piece]
		standing[piece] = nil
		model.Name ..= " falling"
		local camera = workspace.CurrentCamera
		if not camera or (camera.CFrame.Position - piece.low).Magnitude > 160 then
			model:Destroy()
			return
		end
		for _, rock in model:GetChildren() do
			local turn = CFrame.Angles(math.rad(tumble:NextNumber(-50, 50)), math.rad(tumble:NextNumber(-40, 40)), math.rad(tumble:NextNumber(-50, 50)))
			Tween:Create(rock, TweenInfo.new(tumble:NextNumber(0.45, 0.7), Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				CFrame = CFrame.new(0, -cell * tumble:NextNumber(0.8, 1.2), 0) * rock.CFrame * turn,
				Transparency = 1,
			}):Play()
		end
		task.delay(0.75, model.Destroy, model)
	end
	local function settle()
		for _, piece in pieces do
			if piece.cells then
				local held = Dressing.supported(piece, present)
				if held and not standing[piece] then
					raise(piece)
				elseif not held and standing[piece] then
					crumble(piece)
				end
			end
		end
	end

	-- The roof's height over a spot: the solid shell of the island, never a lamp or a timber.
	local up = RaycastParams.new()
	up.FilterType, up.RespectCanCollide = Enum.RaycastFilterType.Include, true
	local missed = false
	local function roof(x, z)
		local hit = workspace:Raycast(Vector3.new(x, floor.Y + 4, z), Vector3.yAxis * 14, up)
		if not hit then
			missed = true
			return nil
		end
		return hit.Position.Y
	end

	-- The hall streams in (and is rebuilt on a renewal) a moment after this runs, so a build that
	-- found no roof tries again shortly, a few times, and so does one overtaken by more of the hall
	-- arriving. The layout comes from the mine's seed, so every build of it is the same.
	local rebuild, retries = 0, 0
	local dress
	local function later(seconds)
		rebuild += 1
		local mine = rebuild
		task.delay(seconds, function()
			if rebuild == mine then dress() end
		end)
	end
	function dress()
		folder:ClearAllChildren()
		table.clear(standing)
		pieces = {}
		local theme = Themes.byId[Rep:GetAttribute("MineTheme") or ""]
		if not theme then
			emitter.Enabled = false
			return
		end
		local island = workspace:FindFirstChild("CitrineCove")
		up.FilterDescendantsInstances = { island }
		missed = false
		pieces = Dressing.plan(theme, Rep:GetAttribute("MineThemeSeed") or 1, { origin = origin, fittings = Dressing.fittings(island), roof = roof })
		for _, piece in pieces do
			if not piece.cells then raise(piece) end
		end
		moved = true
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
	dress()
	-- A renewal changes the seed and the theme together, just before the server rebuilds the hall. One
	-- rebuild a moment later sees both new values and the new roof. The old dressing goes at once, so
	-- nothing is left hanging in a hall that is changing.
	local function renewed()
		retries = 0
		folder:ClearAllChildren()
		table.clear(standing)
		pieces = {}
		later(2)
	end
	Rep:GetAttributeChangedSignal("MineThemeSeed"):Connect(renewed)
	Rep:GetAttributeChangedSignal("MineTheme"):Connect(renewed)
	-- More of the hall arriving (or the Studio ore range's plates) means more to keep clear of.
	local function fitted(item)
		if item:IsA("BasePart") and not item.CanCollide then later(1) end
	end
	task.spawn(function()
		local island = workspace:WaitForChild("CitrineCove", 120)
		local gallery = island and island:WaitForChild("Working gallery", 120)
		if gallery then gallery.DescendantAdded:Connect(fitted) end
	end)
	local function plates(child)
		if child.Name == "Ore range labels" then
			child.ChildAdded:Connect(fitted)
			later(1)
		end
	end
	workspace.ChildAdded:Connect(plates)
	for _, child in workspace:GetChildren() do
		plates(child)
	end

	Run.Heartbeat:Connect(function()
		if moved then
			moved = false
			settle()
		end
		local camera = workspace.CurrentCamera
		local at = camera and camera.CFrame.Position
		local inside = at ~= nil and Config.inMine(at - origin) and Rep:GetAttribute("MineTheme") ~= nil
		emitter.Enabled = inside
		if inside then
			motes.CFrame = CFrame.new(at)
		end
	end)
	-- The second value lets a test take the two timed steps itself.
	return folder, { dress = dress, settle = settle }
end

return Dressing
