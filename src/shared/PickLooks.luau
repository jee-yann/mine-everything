-- How the pick looks at each Power level: the server builds the miner's own pick from these
-- (server/Pickaxe), and the forge cutscene (client/ForgeCutscene) builds one to forge and reveal.
--
-- The pick is a wooden shaft (the Handle) with a steel head and two beaks, a socket where they meet,
-- grip tape near its foot and four crystal tines over the head that show from level 5. Its socket and
-- blades take the colour of the ore its Power level is named for, and from level 5 the blades glow.
local Ores = require(script.Parent.Ores)
local Looks = {}
local rgb = Color3.fromRGB

-- The pick's socket takes the colour of the ore its Power level is named for. The deep picks (levels
-- 15 to 19) take the colour of their rebirth layer's own ore.
Looks.socketOres = { "Coal", "Copper", "Iron", "Gold", "Diamond", "Emerald", "Platinum", "Obsidian", "Ruby",
	"Aquamarine", "Emberglass", "Moonstone", "Adamantite", "Starfall",
	"Magmacore", "Prismheart", "Eclipsite", "Astralite", "Eternium" }
Looks.pale = rgb(211, 234, 241)
Looks.shaft = rgb(176, 106, 56)
Looks.handleSize = Vector3.new(0.19, 1.9, 0.21)
-- Where the grip tape sits on the shaft (the hand holds it there).
Looks.tapeY = -0.54

-- Every piece on the shaft: { name, size, offset from the Handle, colour, facet }. Crystal tines carry
-- their place (1 to 4), which decides when each one shows.
function Looks.pieces()
	local pieces = {
		{ "Steel", Vector3.new(1.05, 0.25, 0.28), CFrame.new(0, 0.95, 0), Looks.pale },
	}
	for _, side in { -1, 1 } do
		table.insert(pieces, { "Beak", Vector3.new(0.54, 0.19, 0.22),
			CFrame.new(side * 0.67, 0.85, 0) * CFrame.Angles(0, 0, math.rad(-side * 25)), Looks.pale })
	end
	table.insert(pieces, { "Socket", Vector3.new(0.34, 0.42, 0.36), CFrame.new(0, 0.90, 0), rgb(255, 201, 72) })
	table.insert(pieces, { "Grip tape", Vector3.new(0.215, 0.48, 0.23), CFrame.new(0, Looks.tapeY, 0), rgb(42, 67, 80) })
	local facet = 0
	for _, side in { -1, 1 } do
		for i = 1, 2 do
			facet += 1
			table.insert(pieces, { "Crystal tine", Vector3.new(0.17, 0.7 - i * 0.08, 0.22),
				CFrame.new(side * (0.26 + i * 0.24), 1.13, 0) * CFrame.Angles(0, 0, -side * (0.25 + i * 0.18)), Looks.pale, facet })
		end
	end
	return pieces
end

-- The colour of a Power level's pick: its ore's colour (the first pick is plain steel).
function Looks.tint(level)
	if level <= 1 then return Looks.pale end
	return Ores.byName[Looks.socketOres[math.min(level, #Looks.socketOres)]].color
end

-- Colours the pieces of `model` (a pick built from Looks.pieces) for Power `level`.
function Looks.paint(model, level)
	local tint = Looks.tint(level)
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") then continue end
		if part.Name == "Socket" then
			part.Color = if level == 1 then rgb(237, 181, 82) else tint
		elseif part.Name == "Steel" or part.Name == "Beak" then
			part.Color = tint
			part.Material = if level >= 5 then Enum.Material.Neon else Enum.Material.Metal
		elseif part.Name == "Crystal tine" then
			local facet = part:GetAttribute("Facet") or 1
			part.Material = Enum.Material.Neon
			part.Transparency = if level >= 5 and (level >= 6 or facet % 2 == 1) then 0 else 1
			part.Color = if level >= 6 and facet % 2 == 0 then rgb(201, 156, 255) else tint:Lerp(Looks.pale, 0.38)
		end
	end
end

-- A pick on its own, anchored, for show: the Handle at `cframe` (its long axis is the Handle's Y,
-- the head toward +Y), painted for `level`. The model's pivot is the Handle.
function Looks.build(level, cframe)
	cframe = cframe or CFrame.identity
	local model = Instance.new("Model")
	model.Name = "Pick"
	local handle = Instance.new("Part")
	handle.Name, handle.Size, handle.Color, handle.CFrame = "Handle", Looks.handleSize, Looks.shaft, cframe
	handle.Material = Enum.Material.Plastic
	handle.Parent = model
	for _, piece in Looks.pieces() do
		local part = Instance.new("Part")
		part.Name, part.Size, part.Color, part.CFrame = piece[1], piece[2], piece[4], cframe * piece[3]
		part.Material = Enum.Material.Plastic
		if piece[5] then part:SetAttribute("Facet", piece[5]) end
		part.Parent = model
	end
	for _, part in model:GetChildren() do
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	end
	model.PrimaryPart = handle
	Looks.paint(model, level)
	return model
end

return Looks
