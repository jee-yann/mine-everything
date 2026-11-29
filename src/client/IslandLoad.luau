-- Before the opening film on a first visit: a loading card while the whole island streams in. The
-- film's present-day shots fly over the live island, far from the miner, and the place streams the
-- map around the miner, so on a slow connection the aerial showed half the island as Roblox's
-- low-detail stand-ins and floating outlines. The card waits for the game to finish loading, asks
-- for the island around five points that cover it (GameConfig.SurfaceMin/Max), and gives up after
-- `IslandLoad.limit` seconds, so nobody waits forever. With a good connection it barely shows.
local Gui = game:GetService("GuiService")
local Config = require(game:GetService("ReplicatedStorage").Shared.GameConfig)
local W = require(script.Parent.Widgets)
local IslandLoad = { limit = 10 }

-- Points over the island, from the mine origin, each streamed with the place's own radius.
local function points(origin)
	local low, high = Config.SurfaceMin, Config.SurfaceMax
	local middle = (low + high) / 2
	local spots = { middle }
	for _, x in { 0.25, 0.75 } do
		for _, z in { 0.25, 0.75 } do
			table.insert(spots, Vector3.new(low.X + (high.X - low.X) * x, middle.Y, low.Z + (high.Z - low.Z) * z))
		end
	end
	for i, spot in spots do
		spots[i] = origin + spot
	end
	return spots
end

local function card(player)
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder = "Island loading", false, true, 60
	local back = Instance.new("Frame")
	back.Name, back.Size, back.BorderSizePixel, back.BackgroundColor3 = "Backdrop", UDim2.fromScale(1, 1), 0, W.ink
	back.Parent = gui
	local title = W.title(back, "Citrine Cove", 0, 0, 600, 60, 46, W.gold)
	W.anchor(title, 0.5, 1, UDim2.new(0.5, 0, 0.5, -4))
	W.navyText(title, 3)
	local line = W.text(back, "Loading the island", 0, 0, 600, 30, 22, W.white)
	W.anchor(line, 0.5, 0, UDim2.new(0.5, 0, 0.5, 6))
	gui.Parent = player:WaitForChild("PlayerGui")
	local still = player:GetAttribute("MenuMotion") == false or Gui.ReducedMotionEnabled
	task.spawn(function()
		local dots = 0
		while gui.Parent do
			dots = if still then 3 else dots % 3 + 1
			line.Text = "Loading the island" .. string.rep(".", dots)
			task.wait(0.4)
		end
	end)
	return gui, back, { title, line }
end

-- Shows the card and waits for the island (or the limit). Returns `done`, which fades the card out:
-- call it once the film has started, so the card covers the switch.
function IslandLoad.prepare(player, net)
	local gui, back, words = card(player)
	local started = os.clock()
	local origin = net:GetAttribute("Origin")
	local waiting = 0
	if workspace.StreamingEnabled and origin then
		for _, spot in points(origin) do
			waiting += 1
			task.spawn(function()
				pcall(player.RequestStreamAroundAsync, player, spot, IslandLoad.limit)
				waiting -= 1
			end)
		end
	end
	while (waiting > 0 or not game:IsLoaded()) and os.clock() - started < IslandLoad.limit do
		task.wait(0.1)
	end
	return function()
		if not gui.Parent then return end
		W.tween(back, 0.5, { BackgroundTransparency = 1 })
		for _, label in words do
			W.tween(label, 0.5, { TextTransparency = 1 })
			local stroke = label:FindFirstChildOfClass("UIStroke")
			if stroke then W.tween(stroke, 0.5, { Transparency = 1 }) end
		end
		task.delay(0.55, function() gui:Destroy() end)
	end
end

return IslandLoad
