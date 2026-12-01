-- Opening a lost miner's chest in a cave: a reel of rewards scrolls past a marker, fast at first and
-- slowing until it settles on what the server already rolled (Shared.CaveCaches), then the reward lights
-- up. Like a crate's reel (client/GeodeReveal) it ticks as each tile passes, higher as it slows.
-- The tiles are drawn from the cache's own list by its real weights, so the reel looks like the odds.
-- It sits high in the middle of the screen and never stops the miner moving; a click on it jumps to
-- the end, and with menu motion off there is no reel, just the reward.
local Run = game:GetService("RunService")
local Tween = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Caches, Materials = require(Shared.CaveCaches), require(Shared.Materials)
local W, Icons = require(script.Parent.Widgets), require(script.Parent.Icons)

local Reel = {}
Reel.__index = Reel
local rgb = Color3.fromRGB
-- Tiles this wide (plus a gap), this many in all, the winner this far along; the window this wide.
local tileW, tileH, gap = 92, 104, 8
local step = tileW + gap
local count, winnerAt, windowW = 34, 28, 520
Reel.spinSeconds, Reel.holdSeconds = 3.2, 2.6
Reel.title = "LOST MINER'S CHEST"

-- A tile's colours and icon, by what it holds.
local tabIcons = {}
for _, tab in Materials.tabs or {} do tabIcons[tab.id] = tab.icon end
local function look(entry)
	if entry.kind == "gold" then
		return rgb(255, 224, 120), rgb(232, 150, 28), if entry.big then "GoldChest" else "Coins"
	elseif entry.kind == "xp" then
		return rgb(166, 245, 140), rgb(52, 170, 70), if entry.big then "Showoff" else "Skills"
	end
	local tab = Materials.supplies[entry.id].tab
	return rgb(150, 205, 255), rgb(70, 110, 230), tabIcons[tab] or "Boosts"
end

local function tile(parent, entry, amount, x)
	local top, bottom, icon = look(entry)
	local frame = W.frame(parent, "Reward", x, 0, tileW, tileH, W.white, 12)
	W.gradient(frame, top, bottom, 90)
	W.stroke(frame, W.navy, 3)
	Icons.draw(frame, icon, (tileW - 52) / 2, 8, 52)
	local label = W.title(frame, Caches.label(entry, amount), 4, tileH - 38, tileW - 8, 32, 17, W.white)
	label.TextWrapped = true
	W.navyText(label, 2)
	W.largest(label, 17, 10)
	return frame
end

function Reel.new(player)
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.DisplayOrder, gui.ResetOnSpawn, gui.Enabled = "Cache reel", 27, false, false
	gui.Parent = player:WaitForChild("PlayerGui")
	local panel = W.frame(gui, "Panel", 0, 0, windowW + 32, tileH + 92, W.navy, 18)
	W.anchor(panel, 0.5, 0, UDim2.new(0.5, 0, 0.12, 0))
	W.stroke(panel, W.white, 3).Transparency = 0.4
	local title = W.title(panel, Reel.title, 0, 8, windowW + 32, 30, 24, W.gold)
	W.navyText(title, 2.4)
	local window = W.frame(panel, "Window", 16, 44, windowW, tileH, W.ink, 10)
	window.ClipsDescendants, window.BackgroundTransparency = true, 0.35
	local strip = W.frame(window, "Strip", 0, 0, count * step, tileH, W.ink)
	strip.BackgroundTransparency = 1
	local marker = W.frame(panel, "Marker", 16 + windowW / 2 - 2, 38, 4, tileH + 12, W.gold, 2)
	marker.ZIndex = 5
	local result = W.title(panel, "", 0, tileH + 52, windowW + 32, 34, 26, W.white)
	W.navyText(result, 2.6)
	local catch = Instance.new("TextButton")
	catch.Name, catch.Text, catch.BackgroundTransparency, catch.Size, catch.ZIndex = "Skip", "", 1, UDim2.fromScale(1, 1), 10
	catch.Parent = panel
	local self = setmetatable({ gui = gui, panel = panel, strip = strip, result = result, player = player }, Reel)
	catch.Activated:Connect(function() self:finish() end)
	return self
end

-- Plays the reel for a chest `depth` rows down that gave reward `index` (CaveCaches.pool) of `amount`.
-- `chime(pitch)` sounds a tick as each tile passes the marker and a chime when it lands.
function Reel:play(index, amount, depth, chime)
	local entry = Caches.pool[index]
	if not entry then return end
	self.token = (self.token or 0) + 1
	local token = self.token
	local strip = self.strip
	strip:ClearAllChildren()
	local choices = Caches.choices(depth)
	local total = 0
	for _, choice in choices do total += choice.weight end
	local rng = Random.new()
	for i = 1, count do
		local pick = entry
		if i ~= winnerAt then
			local roll = rng:NextNumber() * total
			for _, choice in choices do
				roll -= choice.weight
				if roll <= 0 then pick = choice break end
			end
		end
		local shown = tile(strip, pick, Caches.amount(pick, depth), (i - 1) * step)
		if i == winnerAt then self.winner = shown end
	end
	-- Where the strip stops: the winning tile under the marker, a little off its middle.
	local stop = -((winnerAt - 1) * step + tileW / 2 - windowW / 2 + rng:NextNumber(-tileW * 0.3, tileW * 0.3))
	self.stop, self.label, self.chime, self.done = stop, Caches.label(entry, amount), chime, false
	self.result.Text = ""
	self.gui.Enabled = true
	local motion = self.player:GetAttribute("MenuMotion") ~= false and not GuiService.ReducedMotionEnabled
	if not motion then
		self:finish()
		return
	end
	strip.Position = UDim2.fromOffset(0, 0)
	self.spin = Tween:Create(strip, TweenInfo.new(Reel.spinSeconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Position = UDim2.fromOffset(stop, 0) })
	self.spin:Play()
	-- A tick each time a tile passes the marker, rising as the reel slows.
	local last, lastTick = -1, 0
	if self.ticker then self.ticker:Disconnect() end
	self.ticker = Run.RenderStepped:Connect(function()
		local under = math.floor((windowW / 2 - strip.Position.X.Offset) / step)
		if under ~= last then
			last = under
			if chime and os.clock() - lastTick > 0.045 then
				lastTick = os.clock()
				chime(1.1 + math.min(under, winnerAt) / winnerAt * 0.4)
			end
		end
	end)
	task.delay(Reel.spinSeconds, function()
		if self.token == token then self:finish() end
	end)
end

-- Lands the reel (now, if it is still spinning), shows the reward, and puts the reel away shortly.
function Reel:finish()
	if self.done or not self.gui.Enabled then return end
	self.done = true
	local token = self.token
	if self.spin then self.spin:Cancel() end
	if self.ticker then self.ticker:Disconnect() self.ticker = nil end
	self.strip.Position = UDim2.fromOffset(self.stop, 0)
	self.result.Text = self.label
	local edge = self.winner and self.winner:FindFirstChildOfClass("UIStroke")
	if edge then edge.Color, edge.Thickness = W.gold, 5 end
	if self.chime then self.chime(1.65) end
	task.delay(Reel.holdSeconds, function()
		if self.token == token then self.gui.Enabled = false end
	end)
end

return Reel
