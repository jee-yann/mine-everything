-- Studio RunScript (edit mode): the entrance hall's theme dressing (Client.MineDressing). For every
-- theme and a spread of seeds, nothing comes near the hall's timbers or lamps and nothing is left in
-- the air; then, with the dressing running over a floor of blocks, what stands on a block falls when
-- that block is mined. Prints DRESSING_TESTS_PASSED. It never waits (--quitAfterExecution ends a run
-- at a script's first wait): it takes the dressing's two timed steps itself.
local Rep = game.ReplicatedStorage
local Config, Themes = require(Rep.Shared.GameConfig), require(Rep.Shared.MineThemes)
local Dressing = require(game.StarterPlayer.StarterPlayerScripts.Client.MineDressing)
local island = workspace.CitrineCove
local origin = island:GetPivot().Position
local cell, gap = Config.Cell, Dressing.gap
local floorY = origin.Y + Config.FloorY
local halfX = Config.HallHalfWidth
local zBack, zFront = origin.Z + Config.HallBack, origin.Z + Config.HallFront
local x0, x1 = -halfX / cell, halfX / cell - 1
local z0, z1 = Config.HallBack / cell, Config.HallFront / cell - 1

local fittings = Dressing.fittings(island)
assert(#fittings >= 50, "the hall's timbers and lamps are found: " .. #fittings)
local up = RaycastParams.new()
up.FilterType, up.RespectCanCollide, up.FilterDescendantsInstances = Enum.RaycastFilterType.Include, true, { island }
local function roof(x, z)
	local hit = workspace:Raycast(Vector3.new(x, floorY + 4, z), Vector3.yAxis * 14, up)
	return hit and hit.Position.Y
end
assert(roof(origin.X, origin.Z - 30), "the hall has a roof")
local hall = { origin = origin, fittings = fittings, roof = roof }

local function boxOf(spec)
	local low, high = Dressing.bounds(spec.cframe, spec.size)
	return { min = low, max = high }
end
-- At least `slack` apart on some axis.
local function apart(a, b, slack)
	return a.min.X - b.max.X >= slack or b.min.X - a.max.X >= slack
		or a.min.Y - b.max.Y >= slack or b.min.Y - a.max.Y >= slack
		or a.min.Z - b.max.Z >= slack or b.min.Z - a.max.Z >= slack
end
-- The dig-floor cells a box is over, as a set of "x,z".
local function cellsOver(box, inset)
	local set = {}
	local function span(a, b, at, first, last)
		a, b = a + inset, b - inset
		if a > b then a, b = (a + b) / 2, (a + b) / 2 end
		return math.clamp(math.floor((a - at) / cell), first, last), math.clamp(math.floor((b - at) / cell), first, last)
	end
	local xa, xb = span(box.min.X, box.max.X, origin.X, x0, x1)
	local za, zb = span(box.min.Z, box.max.Z, origin.Z, z0, z1)
	for x = xa, xb do
		for z = za, zb do
			set[x .. "," .. z] = true
		end
	end
	return set
end
-- Whether a box of a piece is fixed to something that can't be mined: a wall or the roof.
local function fixed(box)
	local middle = (box.min + box.max) / 2
	local lid = roof(middle.X, middle.Z)
	return box.min.X <= origin.X - halfX + 0.05 or box.max.X >= origin.X + halfX - 0.05
		or box.min.Z <= zBack + 0.05 or (box.max.Z >= zFront - 0.05 and math.abs(middle.X - origin.X) > 10)
		or (lid ~= nil and box.max.Y >= lid - 0.05)
end

local function check(theme, seed)
	local label = theme.id .. " " .. seed
	local pieces = Dressing.plan(theme, seed, hall)
	local count = { ["Rock pile"] = 0, Rubble = 0, ["Wall growth"] = 0, ["Roof growth"] = 0, ["Ceiling stars"] = 0 }
	local sides = { [-1] = 0, [1] = 0 }
	for _, piece in pieces do
		assert(count[piece.name] and #piece.parts > 0, label .. ": " .. piece.name)
		count[piece.name] += 1
		local boxes = {}
		for i, spec in piece.parts do
			boxes[i] = boxOf(spec)
			for _, fitting in fittings do
				assert(apart(boxes[i], fitting, gap - 1e-3), string.format("%s: %s (%s) at %s is in a fitting's way", label, spec.name, piece.name, tostring(spec.cframe.Position)))
			end
		end
		-- Every part reaches the floor, a wall or the roof, itself or through the parts it touches.
		local held, waiting = {}, #boxes
		for i, box in boxes do
			if (piece.cells and box.min.Y <= floorY + 0.02) or (not piece.cells and fixed(box)) then
				held[i] = true
				waiting -= 1
			end
		end
		assert(waiting < #boxes, label .. ": " .. piece.name .. " is fixed to nothing")
		local grew = true
		while grew and waiting > 0 do
			grew = false
			for i, box in boxes do
				if not held[i] then
					for j in held do
						if not apart(box, boxes[j], 0.02) then
							held[i], grew = true, true
							waiting -= 1
							break
						end
					end
				end
			end
		end
		assert(waiting == 0, string.format("%s: part of a %s at %s hangs in the air", label, piece.name, tostring(piece.parts[1].cframe.Position)))
		if piece.cells then
			-- It names every block it is over, and only blocks of the hall's floor.
			assert(#piece.cells > 0, label .. ": " .. piece.name .. " stands on nothing")
			local named = {}
			for _, at in piece.cells do
				assert(at.Y == -1 and at.X >= x0 and at.X <= x1 and at.Z >= z0 and at.Z <= z1, label .. ": a cell outside the dig floor")
				named[at.X .. "," .. at.Z] = true
			end
			for _, box in boxes do
				for key in cellsOver(box, 0.5) do
					assert(named[key], label .. ": " .. piece.name .. " is over a block it doesn't stand on")
				end
			end
			if piece.name == "Rock pile" then
				local x = (boxes[1].min.X + boxes[1].max.X) / 2 - origin.X
				local z = (boxes[1].min.Z + boxes[1].max.Z) / 2
				if math.abs(x) > halfX - 3 and z < zFront - 6 and z > zBack + 6 then
					sides[math.sign(x)] += 1
				end
			end
		else
			assert(piece.name ~= "Rock pile" and piece.name ~= "Rubble")
		end
	end
	assert(count["Rock pile"] >= 8 and count.Rubble >= 3, string.format("%s: %d heaps and %d stones", label, count["Rock pile"], count.Rubble))
	assert(sides[-1] >= 2 and sides[1] >= 2, string.format("%s: heaps under the timbers, %d west and %d east", label, sides[-1], sides[1]))
	assert(count["Wall growth"] >= 6 and count["Roof growth"] >= 5, string.format("%s: %d on the walls, %d on the roof", label, count["Wall growth"], count["Roof growth"]))
	assert((count["Ceiling stars"] == 1) == (theme.decor == "stars"), label .. ": ceiling stars")
	return pieces, count
end

local planned = 0
for _, theme in Themes.list do
	local most = { ["Rock pile"] = 0, Rubble = 0, ["Wall growth"] = 0, ["Roof growth"] = 0 }
	for seed = 1, 12 do
		local _, count = check(theme, seed * 7919 + #theme.id)
		for name in most do
			most[name] = math.max(most[name], count[name])
		end
		planned += 1
	end
	print(string.format("PASS %s: up to %d heaps, %d stones, %d on the walls, %d on the roof", theme.name, most["Rock pile"], most.Rubble, most["Wall growth"], most["Roof growth"]))
end
-- The same seed dresses the hall the same way for every miner.
do
	local a, b = Dressing.plan(Themes.byId.Frost, 31337, hall), Dressing.plan(Themes.byId.Frost, 31337, hall)
	assert(#a == #b)
	for i, piece in a do
		assert(#piece.parts == #b[i].parts and piece.parts[1].cframe == b[i].parts[1].cframe)
	end
end
print("PASS the hall's dressing keeps clear of its timbers and lamps, and none of it hangs in the air (" .. planned .. " halls)")

-- Running: the dressing over a floor of blocks, as a client has it.
do
	local blocks = Instance.new("Folder")
	blocks.Name = "MineBlocks"
	blocks:AddTag(Config.MineBlockTag)
	local function lay(at)
		local block = Instance.new("Part")
		block.Name, block.Anchored, block.Size = "Packed earth", true, Vector3.one * cell
		block.Position = origin + Vector3.new((at.X + 0.5) * cell, Config.FloorY + (at.Y + 0.5) * cell, (at.Z + 0.5) * cell)
		block.Parent = blocks
		return block
	end
	local floor = {}
	for x = x0, x1 do
		for z = z0, z1 do
			local at = Vector3.new(x, -1, z)
			floor[at] = lay(at)
		end
	end
	blocks.Parent = island
	local seed = 4242
	Rep:SetAttribute("MineThemeSeed", seed)
	Rep:SetAttribute("MineTheme", "Bloom")
	local folder, running = Dressing.start(origin)
	running.settle()
	local pieces = Dressing.plan(Themes.byId.Bloom, seed, hall)
	local function showing(name)
		local n = 0
		for _, model in folder:GetChildren() do
			if model.Name == name then n += 1 end
		end
		return n
	end
	local function plannedCount(name, without)
		local n = 0
		for _, piece in pieces do
			if piece.name == name and not (without and piece.cells and table.find(piece.cells, without)) then n += 1 end
		end
		return n
	end
	for _, name in { "Rock pile", "Rubble", "Wall growth", "Roof growth" } do
		assert(showing(name) == plannedCount(name), string.format("%s: %d showing of %d", name, showing(name), plannedCount(name)))
	end
	for _, model in folder:GetDescendants() do
		assert(not model:IsA("BasePart") or (model.Anchored and not model.CanCollide and not model.CanQuery and not model.CanTouch), "the dressing is scenery")
	end
	-- Mine the block under a heap: the heap and any stone on that block go, and nothing else does.
	local heap
	for _, piece in pieces do
		if piece.name == "Rock pile" and #piece.cells == 1 then heap = piece break end
	end
	assert(heap, "a heap on a single block")
	local mined = heap.cells[1]
	local walls, lid = showing("Wall growth"), showing("Roof growth")
	-- Watched from the middle of the hall, so the heap tumbles rather than just going.
	workspace.CurrentCamera.CFrame = CFrame.new(origin + Vector3.new(0, 6, (Config.HallBack + Config.HallFront) / 2))
	floor[mined]:Destroy()
	running.settle()
	local falling = plannedCount("Rock pile") - plannedCount("Rock pile", mined)
	assert(falling >= 1 and showing("Rock pile falling") == falling, string.format("the heap is falling into the hole: %d of %d, camera %s", showing("Rock pile falling"), falling, tostring(workspace.CurrentCamera.CFrame.Position)))
	assert(showing("Rock pile") == plannedCount("Rock pile", mined) and showing("Rock pile") < plannedCount("Rock pile"), "the heap over the mined block has gone")
	assert(showing("Rubble") == plannedCount("Rubble", mined), "and the stones on it")
	assert(showing("Wall growth") == walls and showing("Roof growth") == lid, "the walls and the roof keep theirs")
	local key = mined.X .. "," .. mined.Z
	for _, model in folder:GetChildren() do
		if model.Name == "Rock pile" or model.Name == "Rubble" then
			for _, rock in model:GetChildren() do
				local low, high = Dressing.bounds(rock.CFrame, rock.Size)
				assert(not cellsOver({ min = low, max = high }, 0.5)[key], model.Name .. " is left over the hole")
			end
		end
	end
	-- A block back in the hole (the Studio ore range grows its blocks back) and it stands again.
	floor[mined] = lay(mined)
	running.settle()
	assert(showing("Rock pile") == plannedCount("Rock pile") and showing("Rubble") == plannedCount("Rubble"))
	-- A renewal: a new seed and theme, every block replaced. The hall is dressed again for the new one.
	Rep:SetAttribute("MineThemeSeed", seed + 1)
	Rep:SetAttribute("MineTheme", "Ember")
	blocks:ClearAllChildren()
	for at in floor do
		floor[at] = lay(at)
	end
	assert(#folder:GetChildren() == 0, "the old dressing goes at once")
	running.dress()
	running.settle()
	pieces = Dressing.plan(Themes.byId.Ember, seed + 1, hall)
	for _, name in { "Rock pile", "Rubble", "Wall growth", "Roof growth" } do
		assert(showing(name) == plannedCount(name) and showing(name) > 0, string.format("%s after a renewal: %d showing of %d", name, showing(name), plannedCount(name)))
	end
	blocks:Destroy()
	running.settle()
	assert(showing("Rock pile") == 0 and showing("Rubble") == 0 and showing("Wall growth") == plannedCount("Wall growth"), "no floor, nothing standing on it")
	print("PASS a heap falls when the block under it is mined, stands again when the block is back, and the hall is dressed again on a renewal")
end
print("DRESSING_TESTS_PASSED")
