-- Stand-ins: rock this client shows before the server's real block reaches it.
--
-- A miner mines at their own speed, never waiting on the server. A block breaks on this client the
-- moment its cut finishes (Client init, predictBreak), and each closed side of the hole gets a
-- stand-in at once: a block of the wall's rock in the mine's own folder, so its face is drawn like a
-- real block's and it can be aimed at and cut straight away. A stand-in can be broken in its turn,
-- so a miner digs on through rock the server hasn't built yet; the server makes each cut in order
-- when it catches up (server/MiningService).
--
-- When a real block reaches this client it takes the place of any stand-in in its cell (a cut under
-- way carries on into it), unless this client has already broken that cell and is waiting for the
-- server's cut: then it is kept out of sight until the cut is made, or put back if it isn't.
--
-- Client.GroundGuard also stands rock under a miner falling towards ground that hasn't reached them.
--
-- A stand-in must never outlive the rock it stands for. A miner's own powers and talents (Bore, Nova,
-- Vein Miner, Wide Swing) break rock on the server that a fast miner's screen already shows as
-- stand-ins, deep in the rock ahead, and no real block comes to replace those. A miner stood on one
-- couldn't mine it (the server has nothing there to cut) and it came back each time. So the server
-- names every cell a cut turned to air (Stand.opened), a refused cut on a cell that is already air
-- takes the block away for good, and a stand-in still showing near the miner after a couple of
-- seconds is checked with the server (Stand.start), and goes if the server has air there.
local Tags = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.GameConfig)
local Ores = require(Shared.Ores)

local Stand = {}
-- cell -> the stand-in standing there
local rocks = {}
-- stand-in -> when it went up, and when it was last checked with the server
local born, checked = {}, {}
-- cell -> a hole this client broke there, waiting for the server's cut: { real = the real block }
local gone = {}
-- cell -> until when the server last said it is open air (a cave a cut opened): no stand-in goes there.
local air = {}
-- cell -> what the server says the rock there holds before it builds it (the look-ahead, server/
-- MineBlocks:peek): { name, color }, or false for open air. For this mine (`knownMine`) only.
local known, knownCount, knownMine = {}, 0, nil
local top = Vector3.zero
local swapped

-- The mine cell a point is in (as server/MineBlocks counts them).
function Stand.cell(position)
	return ((position - top) / Config.Cell):Floor()
end

function Stand.isStandIn(part)
	return part ~= nil and rocks[Stand.cell(part.Position)] == part
end

local function arrive(block)
	if not block:IsA("BasePart") or block:GetAttribute("StandIn") then return end
	local cell = Stand.cell(block.Position)
	local rock = rocks[cell]
	if rock then
		rocks[cell] = nil
		born[rock], checked[rock] = nil, nil
		if swapped then swapped(rock, block) end
		rock:Destroy()
	end
	local hole = gone[cell]
	if hole then
		hole.real = block
		-- Not from inside the event that added it.
		task.defer(function()
			if gone[cell] == hole and block.Parent then block.Parent = nil end
		end)
	end
end

-- What the server says the rock holds (server/MineBlocks:peek): ten bytes a cell.
function Stand.learn(mine, data, fresh)
	if game:GetService("ReplicatedStorage"):GetAttribute("MiningTrace") then
		print("MINING_TRACE", string.format("%.2f", os.clock()), "learned", buffer.len(data) // 10, "cells of mine", mine)
	end
	if mine ~= knownMine or fresh or knownCount > 40000 then
		known, knownCount, knownMine = {}, 0, mine
	end
	for at = 0, buffer.len(data) - 10, 10 do
		local cell = Vector3.new(buffer.readi16(data, at), buffer.readi16(data, at + 2), buffer.readi16(data, at + 4))
		local id = buffer.readu8(data, at + 6)
		local told = false
		if id ~= 0 then
			local ore = Ores.list[id]
			told = {
				name = if ore then ore.name else "Packed earth",
				color = Color3.fromRGB(buffer.readu8(data, at + 7), buffer.readu8(data, at + 8), buffer.readu8(data, at + 9)),
			}
		end
		known[cell] = told
		knownCount += 1
		-- A stand-in already showing there (this client dug on before word came) takes the real look,
		-- or goes, if it's open air (a cave).
		local rock = rocks[cell]
		if rock and rock.Parent then
			if not told then
				Stand.remove(rock)
			elseif rock.Name ~= told.name or rock.Color ~= told.color then
				local folder, open = rock.Parent, rock:GetAttribute("OpenFaces")
				rocks[cell] = nil
				rock.Parent = nil
				local fresh = Stand.place(folder, rock.Position, nil, open)
				if fresh then
					if swapped then swapped(rock, fresh, true) end
					Stand.expire(fresh, 10, game:GetService("Players").LocalPlayer)
				end
				rock:Destroy()
			end
		end
	end
end

-- `onSwap(rock, block)`: a real block took a stand-in's place.
function Stand.start(origin, onSwap, net)
	top = origin + Vector3.yAxis * Config.FloorY
	swapped = onSwap
	local peek = net and net:WaitForChild("Peek", 10)
	if not peek then return end
	peek.OnClientEvent:Connect(Stand.learn)
	-- Stand-ins near the miner that have shown a couple of seconds with no real block yet: asked after.
	local player = game:GetService("Players").LocalPlayer
	task.spawn(function()
		while task.wait(1) do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if not root then continue end
			local now, ask = os.clock(), {}
			for rock, at in born do
				if not rock.Parent then
					born[rock], checked[rock] = nil, nil
				elseif now - at > 2 and now - (checked[rock] or 0) > 3
					and (rock.Position - root.Position).Magnitude < Config.Cell * 4 and #ask < 48
				then
					checked[rock] = now
					table.insert(ask, rock.Position)
				end
			end
			if #ask > 0 then peek:FireServer(ask) end
		end
	end)
	local function watch(folder)
		folder.ChildAdded:Connect(arrive)
	end
	Tags:GetInstanceAddedSignal(Config.MineBlockTag):Connect(watch)
	for _, folder in Tags:GetTagged(Config.MineBlockTag) do
		watch(folder)
	end
end

-- Whether a block of the mine (real or stand-in) stands in the cell at `center` on this client.
local function occupied(folder, center)
	local nearby = OverlapParams.new()
	nearby.FilterType, nearby.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { folder }
	for _, part in workspace:GetPartBoundsInBox(CFrame.new(center), Vector3.one * Config.Cell * 0.5, nearby) do
		if part.Parent == folder and (part.Position - center).Magnitude < 0.5 then return true end
	end
	return false
end

-- The rock at a point: its stone grade (GameConfig.StoneGrades), and whether it's in the dirt rows.
local function grade(at)
	return Config.strength(at.Y - (top.Y - Config.FloorY))
end
local function dirtRow(at)
	return Stand.cell(at).Y >= -Config.DirtLayers
end
local function fits(block, at)
	return grade(block.Position) == grade(at) and (block.Name == "Dirt") == dirtRow(at)
end

-- The block of the mine (real or stand-in) in the cell at `center` on this client, or nil.
function Stand.blockAt(folder, center)
	local nearby = OverlapParams.new()
	nearby.FilterType, nearby.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { folder }
	for _, part in workspace:GetPartBoundsInBox(CFrame.new(center), Vector3.one * Config.Cell * 0.5, nearby) do
		if part.Parent == folder and (part.Position - center).Magnitude < 0.5 then return part end
	end
	return nil
end

-- The wall's rock near `at`: the nearest plain rock block within three cells of the same stone grade
-- (no dirt under the dirt rows, nor one grade's colour in the next), or nil.
function Stand.look(folder, at)
	local nearby = OverlapParams.new()
	nearby.FilterType, nearby.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { folder }
	local look, best = nil, math.huge
	for _, other in workspace:GetPartBoundsInRadius(at, Config.Cell * 3, nearby) do
		local ore = other.Parent == folder and Ores.byName[other.Name]
		local gap = (other.Position - at).Magnitude
		if ore and ore.host and gap < best and fits(other, at) then look, best = other, gap end
	end
	return look
end

-- Stands rock in the cell at `center`, looking like `look` (a block, or nil for the depth's stone),
-- with `open` its OpenFaces mask. Nothing at or above the dig floor, nowhere this client has a block
-- already, and never in a hole it broke. Returns the stand-in, or nil.
function Stand.place(folder, center, look, open)
	local cell = Stand.cell(center)
	local told = known[cell]
	if cell.Y >= 0 or told == false or gone[cell] or rocks[cell] or (air[cell] or 0) > os.clock() or occupied(folder, center) then
		return nil
	end
	local strength = grade(center)
	-- A look from another depth (the dirt above, a grade's edge) gives way to the nearest rock here.
	if look and not fits(look, center) then
		look = Stand.look(folder, center)
	end
	local rock = Instance.new("Part")
	rock.Name = if told then told.name elseif look then look.Name else "Stone"
	rock.Anchored, rock.CanTouch, rock.CastShadow = true, false, true
	rock.Size, rock.Position = Vector3.one * Config.Cell, center
	rock.Color = if told then told.color elseif look then look.Color else Config.StoneGrades[strength].color
	rock.Material, rock.CollisionGroup = Enum.Material.SmoothPlastic, "MineRock"
	local smooth = Enum.SurfaceType.Smooth
	rock.TopSurface, rock.BottomSurface, rock.LeftSurface, rock.RightSurface, rock.FrontSurface, rock.BackSurface =
		smooth, smooth, smooth, smooth, smooth, smooth
	rock:SetAttribute("StandIn", true)
	rock:SetAttribute("Hardness", strength)
	rock:SetAttribute("OpenFaces", open)
	rocks[cell] = rock
	born[rock] = os.clock()
	rock.Parent = folder
	return rock
end

-- Takes a stand-in away, if it is still standing (not broken, nor replaced by its real block).
function Stand.remove(rock)
	local cell = Stand.cell(rock.Position)
	if rocks[cell] ~= rock then return false end
	rocks[cell] = nil
	born[rock], checked[rock] = nil, nil
	rock:Destroy()
	return true
end

-- The server says these cells (centres) are open air: any stand-in there goes, and none goes back for
-- a while. Returns how many went.
function Stand.opened(centers)
	local went = 0
	for _, center in centers do
		if typeof(center) ~= "Vector3" then continue end
		local cell = Stand.cell(center)
		air[cell] = os.clock() + 10
		if knownMine then known[cell] = false end
		local rock = rocks[cell]
		if rock and Stand.remove(rock) then went += 1 end
	end
	return went
end

-- Takes `rock` away after `after` seconds if it is still standing then, unless the local miner is
-- within a few blocks of it (it may be what they stand on): then it waits on.
function Stand.expire(rock, after, player)
	task.delay(after, function()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and (root.Position - rock.Position).Magnitude < Config.Cell * 2.5 then
			Stand.expire(rock, 5, player)
		else
			Stand.remove(rock)
		end
	end)
end

-- This client broke `part` (a real block or a stand-in) in `cell`: until the server's cut is made, a
-- real block reaching the cell is kept out of sight. Returns the hole.
function Stand.dig(cell, part)
	if rocks[cell] == part then rocks[cell] = nil end
	local hole = {}
	gone[cell] = hole
	return hole
end

-- The server made the cut: the hole is real now.
function Stand.settle(cell, hole)
	if gone[cell] == hole then gone[cell] = nil end
end

-- A stand-in this client broke stands again (its cut was refused, and its real block hasn't come).
function Stand.restore(rock, folder)
	local cell = Stand.cell(rock.Position)
	if rocks[cell] or gone[cell] or (air[cell] or 0) > os.clock() or occupied(folder, rock.Position) then return false end
	if not pcall(function() rock.Parent = folder end) then return false end
	rocks[cell] = rock
	born[rock], checked[rock] = os.clock(), nil
	return true
end

-- The server refused the cut. Returns the real block kept out of sight, if one arrived, to be put back.
function Stand.fill(cell, hole)
	if gone[cell] ~= hole then return nil end
	gone[cell] = nil
	return hole.real
end

return Stand
