-- The boards nailed over the mine doorway while the mine renews: timber planks across the opening
-- between the pit props, a sign that counts down to reopening, and an unseen wall behind them so
-- nobody squeezes through. Positions are measured from the mine's origin (the map's pivot).
local Debris = game:GetService("Debris")
local Boards = {}

local timber = { Color3.fromRGB(196, 139, 80), Color3.fromRGB(160, 104, 60), Color3.fromRGB(124, 77, 44) }
-- The opening: the pit props stand at X ±8.3, the cap beam's underside is at Y 10.9, and the props'
-- outer face is at Z -0.75.
local halfWidth, top, face = 9.2, 10.9, -0.5
Boards.doorway = Vector3.new(0, top / 2, -1.4)

local function plank(model, name, size, cframe, color)
	local part = Instance.new("Part")
	part.Name, part.Size, part.CFrame, part.Color = name, size, cframe, color
	part.Material, part.Anchored = Enum.Material.Plastic, true
	for _, side in { "Top", "Bottom", "Left", "Right", "Front", "Back" } do
		(part :: any)[side .. "Surface"] = Enum.SurfaceType.Studs
	end
	part.Parent = model
	return part
end

-- Boards over the doorway of the mine whose origin is `origin`, saying it opens in `seconds`.
function Boards.build(origin: Vector3, parent: Instance, seconds: number)
	local model = Instance.new("Model")
	model.Name = "Mine boards"
	local at = CFrame.new(origin)
	local wall = Instance.new("Part")
	wall.Name, wall.Size, wall.CFrame = "Closed doorway", Vector3.new(halfWidth * 2, top + 0.4, 1.4), at * CFrame.new(Boards.doorway)
	wall.Transparency, wall.Anchored, wall.CanCollide, wall.CanQuery = 1, true, true, false
	wall.Parent = model
	-- Six boards across, none quite level, as if nailed up in a hurry.
	local heights = { 1.2, 3.0, 4.9, 6.8, 8.6, 10.1 }
	local tilts = { 2, -3, 1.5, -2.5, 3, -1 }
	for i, height in heights do
		plank(model, "Board", Vector3.new(halfWidth * 2 + (i % 2) * 0.8, 1.45, 0.45),
			at * CFrame.new(0, height, face + (i % 3) * 0.06) * CFrame.Angles(0, 0, math.rad(tilts[i])), timber[i % 2 + 1])
	end
	-- Two long braces crossed over them.
	for i, lean in { 28, -28 } do
		plank(model, "Brace", Vector3.new(20.4, 1.25, 0.4),
			at * CFrame.new(0, top / 2, face + 0.42 + i * 0.05) * CFrame.Angles(0, 0, math.rad(lean)), timber[3])
	end
	local sign = plank(model, "Renewal sign", Vector3.new(11.5, 3.6, 0.4), at * CFrame.new(0, top / 2 + 0.2, face + 0.95), Color3.fromRGB(44, 39, 72))
	local gui = Instance.new("SurfaceGui")
	-- A part's Back face looks along +Z, out of the mine.
	gui.Name, gui.Face, gui.SizingMode, gui.PixelsPerStud = "Notice", Enum.NormalId.Back, Enum.SurfaceGuiSizingMode.PixelsPerStud, 40
	gui.LightInfluence, gui.Brightness, gui.Parent = 0, 1.4, sign
	local title = Instance.new("TextLabel")
	title.Name, title.Text, title.Font, title.TextScaled = "Title", "MINE RENEWING", Enum.Font.FredokaOne, true
	title.Size, title.Position, title.BackgroundTransparency = UDim2.fromScale(0.94, 0.5), UDim2.fromScale(0.03, 0.04), 1
	title.TextColor3, title.Parent = Color3.fromRGB(255, 196, 74), gui
	local count = Instance.new("TextLabel")
	count.Name, count.Font, count.TextScaled = "Count", Enum.Font.FredokaOne, true
	count.Size, count.Position, count.BackgroundTransparency = UDim2.fromScale(0.94, 0.4), UDim2.fromScale(0.03, 0.55), 1
	count.TextColor3, count.Parent = Color3.fromRGB(255, 253, 240), gui
	model.Parent = parent
	Boards.count(model, seconds)
	return model
end

-- The sign's countdown.
function Boards.count(model: Model, seconds: number)
	local sign = model:FindFirstChild("Renewal sign")
	local label = sign and sign.Notice:FindFirstChild("Count")
	if label then
		local left = math.max(1, math.ceil(seconds))
		label.Text = string.format("New ore · opens in %d", left)
	end
	model:SetAttribute("OpensIn", math.max(0, math.ceil(seconds)))
end

-- The mine reopens: the way is clear at once, and the boards fall away.
function Boards.open(model: Model)
	local wall = model:FindFirstChild("Closed doorway")
	if wall then wall:Destroy() end
	model.Name = "Mine boards falling"
	for i, part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.CanCollide, part.Anchored = false, false
			part.AssemblyLinearVelocity = Vector3.new((i % 5 - 2) * 3, 6 + i % 3 * 2, 9 + i % 4)
			part.AssemblyAngularVelocity = Vector3.new(i % 3 - 1, 0, (i % 2) * 2 - 1) * 3
		end
	end
	Debris:AddItem(model, 1.6)
end

return Boards
