-- Two things to stand on in the mine, made by each miner's own client (a character is moved by its
-- own client, so the server never needs them). Neither can be aimed at: the miner's aim leaves out
-- the folder `start` returns (client/init), and the blocks under them are mined as before. (CanQuery
-- off isn't enough: Roblox ignores it on a part you can stand on.)
--   * The pick floor: a barrier on top of the first row of rock the miner's pick can't cut (a harder
--     stone grade, or a rebirth layer they haven't opened). A hole someone else dug deeper can't drop
--     them where they could only climb back out. It moves down as their pick improves. It is a red
--     force field, see-through, with what it takes to pass written across it ("Needs Power 2").
--   * The ledge: a timber walkway, half a block wide, round the walls of the hall at the dig floor,
--     so a miner can walk round a big hole by the doorway to the rock still standing beyond it. It is
--     built like the hall's own timbers (plastic, studs on top) and stands on brackets against the
--     wall, set into the rock under it: they show once that rock is mined.
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Rep = game:GetService("ReplicatedStorage")
local Config = require(Rep.Shared.GameConfig)
local Upgrades = require(Rep.Shared.Upgrades)

local Guards = {}
Guards.ledgeWidth = 3
-- The ledge's top stands this far over the dig floor, so the two never flicker into each other.
Guards.ledgeLift = 0.15

-- The first block row (0 is the dig floor) that a pick of `power` can't cut, or that `rebirths`
-- rebirths haven't opened, and what it takes to pass ("Needs Power 2"); math.huge if there is none.
function Guards.floorRow(power, rebirths)
	local row, need = math.huge, nil
	for tier = 2, #Config.StoneGrades do
		if tier > power then
			row, need = Config.StoneGrades[tier].depth, "Needs Power " .. tier
			break
		end
	end
	for _, layer in Config.Layers do
		if (layer.rebirths or 0) > rebirths then
			if layer.depthBlocks <= row then row, need = layer.depthBlocks, "Needs Rebirth " .. layer.rebirths end
			break
		end
	end
	return row, need
end

Guards.barrierColor = Color3.fromRGB(255, 86, 86)
-- The requirement is written once over every block, each sign inside its block's width, so even a
-- shaft one block wide shows it whole. The signs are on a sheet that follows the miner a block at a
-- time (so the writing never seems to move).
Guards.signEvery = Config.Cell
-- Few and small enough to cost little: 11 × 11 signs (66 studs across) at 14 pixels a stud.
Guards.signTiles = 11
local signPixels = 14 -- per stud

-- The hall's timbers (CitrineCove's Working gallery): the wall rail's brown for the boards, the
-- uprights' darker brown for the brackets.
Guards.boardColor = Color3.fromRGB(160, 104, 60)
Guards.bracketColor = Color3.fromRGB(124, 77, 44)
Guards.bracketEvery = 10

-- The ledge round the hall of the mine at `origin`: its boards, as { size, cframe } (the two sides
-- full length, then the back and the front between them), and the brackets under them.
function Guards.ledge(origin)
	local w, thick = Guards.ledgeWidth, 1
	local top = origin.Y + Config.FloorY + Guards.ledgeLift
	local y = top - thick / 2
	local halfX, midX = Config.HallHalfWidth, origin.X
	local zBack, zFront = origin.Z + Config.HallBack, origin.Z + Config.HallFront
	local length, across = zFront - zBack, 2 * halfX - 2 * w
	local midZ = (zBack + zFront) / 2
	local boards = {
		{ size = Vector3.new(w, thick, length), cframe = CFrame.new(midX - halfX + w / 2, y, midZ) },
		{ size = Vector3.new(w, thick, length), cframe = CFrame.new(midX + halfX - w / 2, y, midZ) },
		{ size = Vector3.new(across, thick, w), cframe = CFrame.new(midX, y, zBack + w / 2) },
		{ size = Vector3.new(across, thick, w), cframe = CFrame.new(midX, y, zFront - w / 2) },
	}
	-- Along each wall: where it starts, which way it runs, how long it is, and which way is out from it.
	local walls = {
		{ Vector3.new(midX - halfX, 0, zBack), Vector3.zAxis, length, Vector3.xAxis },
		{ Vector3.new(midX + halfX, 0, zBack), Vector3.zAxis, length, -Vector3.xAxis },
		{ Vector3.new(midX - halfX, 0, zBack), Vector3.xAxis, 2 * halfX, Vector3.zAxis },
		{ Vector3.new(midX - halfX, 0, zFront), Vector3.xAxis, 2 * halfX, -Vector3.zAxis },
	}
	local brackets, tall, deep = {}, 2.4, w - 0.6
	for _, wall in walls do
		local from, along, span, out = wall[1], wall[2], wall[3], wall[4]
		local count = math.floor(span / Guards.bracketEvery)
		local gap = span / count
		for k = 0, count - 1 do
			local at = from + along * (gap * (k + 0.5)) + out * (deep / 2)
			local size = along:Abs() * 1 + out:Abs() * deep + Vector3.yAxis * tall
			table.insert(brackets, { size = size, cframe = CFrame.new(at.X, top - thick - tall / 2, at.Z) })
		end
	end
	return boards, brackets
end

local function part(name, size, cframe, parent)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = name, true, true, false, false
	p.Size, p.CFrame, p.CastShadow = size, cframe, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function Guards.start(origin)
	local player = Players.LocalPlayer
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "Mine guards", workspace

	local boards, brackets = Guards.ledge(origin)
	for i, piece in boards do
		local p = part("Ledge " .. i, piece.size, piece.cframe, folder)
		p.Material, p.Color, p.TopSurface = Enum.Material.Plastic, Guards.boardColor, Enum.SurfaceType.Studs
		p.CastShadow = true
	end
	local holders = Instance.new("Folder")
	holders.Name, holders.Parent = "Ledge brackets", folder
	for _, piece in brackets do
		local p = part("Ledge bracket", piece.size, piece.cframe, holders)
		p.Material, p.Color, p.CanCollide = Enum.Material.Plastic, Guards.bracketColor, false
	end

	-- Wide enough for any tunnel out of the hall; outside the mine nobody is this deep (the server
	-- sends anyone there back to the landing). Its top is a hair under the rock's, so wherever that
	-- row of rock still stands the rock is what shows; it shows only where the rock has been mined.
	local floor = part("Pick floor", Vector3.new(2048, 4, 2048), CFrame.new(origin), nil)
	floor.Material, floor.Color, floor.Transparency = Enum.Material.ForceField, Guards.barrierColor, 0
	local sink = 0.05
	-- The writing: a clear sheet just over the barrier, under the miner.
	local span = Guards.signEvery * Guards.signTiles
	local sheet = part("Pick floor sign", Vector3.new(span, 0.1, span), CFrame.new(origin), nil)
	sheet.Transparency, sheet.CanCollide = 1, false
	local gui = Instance.new("SurfaceGui")
	gui.Name, gui.Face, gui.LightInfluence = "Requirement", Enum.NormalId.Top, 0
	gui.SizingMode, gui.PixelsPerStud = Enum.SurfaceGuiSizingMode.PixelsPerStud, signPixels
	gui.Parent = sheet
	-- Each sign: a small "🔒 NEEDS" over the big requirement ("POWER 2"), both kept inside its
	-- block so neighbouring signs never run into each other.
	local labels = {}
	local tile = Guards.signEvery * signPixels
	local edge = Guards.barrierColor:Lerp(Color3.new(0, 0, 0), 0.55)
	local function line(sign, y, height, size)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency, label.Font = 1, Enum.Font.FredokaOne
		label.TextColor3, label.TextStrokeColor3, label.TextStrokeTransparency = Color3.new(1, 1, 1), edge, 0
		label.TextTransparency, label.TextScaled = 0.1, true
		label.AnchorPoint, label.Position, label.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, y), UDim2.fromOffset(tile * 0.84, height)
		local most = Instance.new("UITextSizeConstraint")
		most.MaxTextSize, most.Parent = size, label
		label.Parent = sign
		return label
	end
	for i = 0, Guards.signTiles * Guards.signTiles - 1 do
		local sign = Instance.new("Frame")
		sign.BackgroundTransparency, sign.Size = 1, UDim2.fromOffset(tile, tile)
		sign.Position = UDim2.fromOffset((i % Guards.signTiles) * tile, math.floor(i / Guards.signTiles) * tile)
		sign.Parent = gui
		table.insert(labels, { small = line(sign, tile * 0.5 - 22, 15, 14), big = line(sign, tile * 0.5 - 5, 25, 24) })
	end
	local top
	local function place()
		local level = player:GetAttribute("Power") or 1
		local power = Upgrades.items.Power.values[level] or level
		local row, need = Guards.floorRow(power, player:GetAttribute("Rebirths") or 0)
		if row == math.huge then
			floor.Parent, sheet.Parent, top = nil, nil, nil
			return
		end
		top = origin.Y + Config.FloorY - row * Config.Cell - sink
		floor.CFrame = CFrame.new(origin.X, top - floor.Size.Y / 2, origin.Z)
		floor.Parent, sheet.Parent = folder, folder
		local what = string.upper((string.gsub(need, "^Needs ", "")))
		for _, sign in labels do
			sign.small.Text, sign.big.Text = "🔒 NEEDS", what
		end
	end
	-- The sheet keeps under the miner, a whole tile at a time, just over the rock's top.
	Run.Heartbeat:Connect(function()
		local root = top and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root then return end
		local step, half = Guards.signEvery, Config.Cell / 2
		local x = math.floor((root.Position.X - origin.X - half) / step + 0.5) * step + origin.X + half
		local z = math.floor((root.Position.Z - origin.Z - half) / step + 0.5) * step + origin.Z + half
		local at = Vector3.new(x, top + sink + 0.08, z)
		if sheet.Position ~= at then sheet.CFrame = CFrame.new(at) end
	end)
	place()
	player:GetAttributeChangedSignal("Power"):Connect(place)
	player:GetAttributeChangedSignal("Rebirths"):Connect(place)
	return folder
end

return Guards
