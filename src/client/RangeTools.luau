-- Studio only, while the ore range is on (Server.OreRange): three small buttons for listening.
--   Play pick's limit     the pick's-limit sound on its own (HarborAudio.peak). In the game it plays
--                         under the break of the hardest ore a miner's pick can cut, which the range's
--                         top pick only meets on the deepest ores.
--   Limit on every ore    plays it under every ore broken here, to hear it against each one
--   Footsteps             Off, Quiet, Normal or Loud (the footsteps mix group)
local Players = game:GetService("Players")
local Rep = game:GetService("ReplicatedStorage")
local Audio = require(script.Parent.HarborAudio)

local rgb = Color3.fromRGB
local stepLevels = { { "Normal", 1 }, { "Loud", 1.6 }, { "Off", 0 }, { "Quiet", 0.6 } }

return function()
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "Ore range tools", false, 40, false
	local frame = Instance.new("Frame")
	-- Left of the screen, above the menu buttons, where the HUD is empty.
	frame.Position = UDim2.new(0, 12, 0.2, 0)
	frame.Size, frame.AutomaticSize = UDim2.fromOffset(210, 0), Enum.AutomaticSize.Y
	frame.BackgroundColor3, frame.BackgroundTransparency, frame.BorderSizePixel = rgb(26, 22, 36), 0.1, 0
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 8)
	pad.Parent = frame
	local list = Instance.new("UIListLayout")
	list.Padding, list.SortOrder, list.Parent = UDim.new(0, 6), Enum.SortOrder.LayoutOrder, frame
	frame.Parent = gui

	local order = 0
	local function row(item)
		order += 1
		item.LayoutOrder, item.Parent = order, frame
		return item
	end
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency, title.Size = 1, UDim2.new(1, 0, 0, 18)
	title.Text, title.TextSize, title.Font, title.TextColor3 = "Ore range sound test", 14, Enum.Font.GothamBold, rgb(255, 220, 120)
	row(title)
	local function button(action)
		local b = Instance.new("TextButton")
		b.Size, b.BackgroundColor3 = UDim2.new(1, 0, 0, 32), rgb(62, 54, 86)
		b.TextSize, b.TextColor3, b.Font = 14, Color3.new(1, 1, 1), Enum.Font.GothamMedium
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
		b.Activated:Connect(function() action(b) end)
		return row(b)
	end
	button(function() Audio.peak() end).Text = "▶  Play pick's limit"
	local function showEvery(b)
		b.Text = "Limit on every ore: " .. (if Audio.limit.every then "ON" else "OFF")
		b.BackgroundColor3 = if Audio.limit.every then rgb(64, 140, 92) else rgb(62, 54, 86)
	end
	showEvery(button(function(b)
		Audio.limit.every = not Audio.limit.every
		showEvery(b)
	end))
	local step = 1
	button(function(b)
		step = step % #stepLevels + 1
		Audio.mix.steps.Volume = stepLevels[step][2]
		b.Text = "Footsteps: " .. stepLevels[step][1]
	end).Text = "Footsteps: Normal"

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local function show()
		gui.Enabled = Rep:GetAttribute("OreRange") == true
		if not gui.Enabled then Audio.limit.every = false end
	end
	Rep:GetAttributeChangedSignal("OreRange"):Connect(show)
	show()
end
