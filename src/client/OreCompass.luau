-- The ore compass (a Field Supplies craft). Underground, the server finds the best ore within six
-- blocks that the miner's pick can cut, buried or not (the OreCompassAt and OreCompassOre attributes),
-- and a marker names it, with an arrow toward it and how many blocks away it is. In third person the
-- marker hangs over the miner's head; in first person, where that is out of view, it sits just over
-- the pick cursor in the middle of the screen. Only they see it.
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Shared = game.ReplicatedStorage.Shared
local Config, Ores = require(Shared.GameConfig), require(Shared.Ores)

local arrows = { "↑", "↗", "→", "↘", "↓", "↙", "←", "↖" }

-- Which way `delta` lies on the screen of a camera at `view`: ▼ or ▲ with "below" or "above" when it
-- is mostly straight down or up, otherwise an arrow to turn by.
local function direction(view, delta)
	local flat = Vector3.new(delta.X, 0, delta.Z)
	if math.abs(delta.Y) > flat.Magnitude * 1.5 then
		return if delta.Y < 0 then "▼" else "▲", if delta.Y < 0 then " below" else " above"
	end
	-- The screen's top, on the ground: where the camera looks, or (looking straight down) its top edge.
	local ahead = view.LookVector * Vector3.new(1, 0, 1)
	if ahead.Magnitude < 0.2 then ahead = view.UpVector * Vector3.new(1, 0, 1) end
	ahead = ahead.Unit
	local right = ahead:Cross(Vector3.yAxis)
	local angle = math.atan2(flat:Dot(right), flat:Dot(ahead))
	return arrows[(math.floor((angle / (2 * math.pi)) * 8 + 0.5) % 8) + 1], ""
end

local function label(parent)
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency, text.Size, text.TextSize, text.Font = 1, UDim2.fromScale(1, 1), 15, Enum.Font.FredokaOne
	text.TextStrokeTransparency, text.Parent = 0.2, parent
	return text
end

return function(hud, origin)
	local player = Players.LocalPlayer
	local gui = player:WaitForChild("PlayerGui")
	local tag = Instance.new("BillboardGui")
	tag.Name, tag.Size, tag.StudsOffsetWorldSpace, tag.AlwaysOnTop = "Ore compass", UDim2.fromOffset(220, 26), Vector3.yAxis * 3.6, true
	tag.Enabled, tag.MaxDistance, tag.ResetOnSpawn = false, 60, false
	local overHead = label(tag)
	tag.Parent = gui
	-- First person: the same line on the screen, just over the middle where the miner aims.
	local screen = Instance.new("ScreenGui")
	screen.Name, screen.ResetOnSpawn, screen.IgnoreGuiInset, screen.Enabled = "Ore compass (first person)", false, true, false
	local frame = Instance.new("Frame")
	-- Just over the pick cursor in the middle of the screen: the crack meter and the "Mine …" line go
	-- under it, so this never sits on them.
	frame.BackgroundTransparency, frame.AnchorPoint = 1, Vector2.new(0.5, 1)
	frame.Position, frame.Size, frame.Parent = UDim2.new(0.5, 0, 0.5, -22), UDim2.fromOffset(260, 28), screen
	local onScreen = label(frame)
	onScreen.TextSize = 17
	screen.Parent = gui
	Run.RenderStepped:Connect(function()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local at, ore = player:GetAttribute("OreCompassAt"), Ores.byName[player:GetAttribute("OreCompassOre") or ""]
		local on = root and ore and typeof(at) == "Vector3" and not hud.inOpening and player:GetAttribute("OreCompass")
			and Config.inMine(root.Position - origin)
		-- Standing in that block's cell: it's the one just mined, until the next scan.
		if on and (at - root.Position).Magnitude < Config.Cell * 0.75 then on = false end
		if not on then
			tag.Enabled, screen.Enabled = false, false
			return
		end
		local camera = workspace.CurrentCamera
		local head = char:FindFirstChild("Head")
		local firstPerson = head ~= nil and (camera.CFrame.Position - head.Position).Magnitude < 2
		local arrow, where = direction(camera.CFrame, at - root.Position)
		local blocks = math.max(1, math.floor((at - root.Position).Magnitude / Config.Cell + 0.5))
		local secret = ore.secret and not player:GetAttribute("Found" .. ore.name)
		local text = string.format("%s  %s%s · %d %s", arrow, if secret then "Ore" else ore.name, where, blocks,
			if blocks == 1 then "block" else "blocks")
		local color = if secret then Color3.fromRGB(231, 210, 255) else ore.color:Lerp(Color3.new(1, 1, 1), 0.55)
		local shown = if firstPerson then onScreen else overHead
		shown.Text, shown.TextColor3 = text, color
		tag.Adornee = root
		tag.Enabled, screen.Enabled = not firstPerson, firstPerson
	end)
end
