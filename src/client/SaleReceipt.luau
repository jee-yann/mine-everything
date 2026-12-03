-- A sale is payday. The pack's ores burst out of the miner as gems and fly into a big gold total that
-- rolls up as each one lands, each landing a tick higher than the last. Then it punches: the total
-- swells and flashes, its light flares, a ring and a shower of coins burst out of it, the view kicks,
-- and a chord rings (Audio.cashIn). Only then do the coins stream on into the
-- wallet (Client.GoldFlow), so the sale reads first. A first sale and a best yet get a stamp, and a
-- gold bonus (rebirths, Double Gold) a ×2 chip. Coins also burst up off the miner in the world
-- (Celebrate.payday).
-- A sale held at the counter starts the moment the hold completes, from the pack's value on this
-- screen (`early`), without waiting for the server: its word (Receipt:settle) puts the real total in
-- before the punch, or takes the receipt away if the sale wasn't made.
-- In an open shop (selling from the menu) it is smaller and sits above the card, without gems or the
-- kick. With menu motion off the total just shows and goes.
local Run = game:GetService("RunService")
local Tween = game:GetService("TweenService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Ores = require(Shared.Ores)
local Rebirth = require(Shared.Rebirth)
local W = require(script.Parent.Widgets)
local Burst = require(script.Parent.Burst)
local Flow = require(script.Parent.GoldFlow)
local Icons = require(script.Parent.Icons)
local Audio = require(script.Parent.HarborAudio)
local Celebrate = require(script.Parent.Celebrate)
local Receipt = {}
Receipt.__index = Receipt
local rgb = Color3.fromRGB
local rng = Random.new()
local deep, pale, white = rgb(232, 140, 24), rgb(255, 246, 196), Color3.new(1, 1, 1)
-- The most gems, how long each takes to reach the total, and the gap between launches; the total's
-- count-up when there are no gems; how far the view kicks out at the punch (degrees).
Receipt.gems, Receipt.flight, Receipt.stagger, Receipt.count, Receipt.kickDegrees = 14, 0.42, 0.05, 0.65, 5
-- The first trip's steps before its first sale.
local firstTrip = { Dig = true, Ore = true, Sell = true }

function Receipt.new(hud)
	local self = setmetatable({ hud = hud, serial = 0, best = 0, sales = 0, haul = {} }, Receipt)
	local player = hud.player
	-- What the pack holds, kept from before a sale empties it: the gems are its ores.
	local function remember()
		if (player:GetAttribute("Used") or 0) <= 0 then return end
		local haul = {}
		for _, ore in Ores.list do
			local held = player:GetAttribute("Held" .. ore.name)
			if type(held) == "number" and held > 0 then table.insert(haul, { ore = ore, count = held }) end
		end
		self.haul = haul
	end
	player:GetAttributeChangedSignal("Used"):Connect(remember)
	remember()
	-- The first sale ever moves the first trip on from selling to its upgrade.
	local step = player:GetAttribute("ExpeditionStep")
	player:GetAttributeChangedSignal("ExpeditionStep"):Connect(function()
		local now = player:GetAttribute("ExpeditionStep")
		if firstTrip[step] and now == "Upgrade" then self.firstAt = os.clock() end
		step = now
	end)
	return self
end

-- Every text, stroke and fill under `root` fades to nothing.
local function fadeAll(root, seconds)
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, item in root:GetDescendants() do
		if item:IsA("TextLabel") then
			Tween:Create(item, info, { TextTransparency = 1 }):Play()
		elseif item:IsA("UIStroke") then
			Tween:Create(item, info, { Transparency = 1 }):Play()
		end
		if item:IsA("GuiObject") and item.BackgroundTransparency < 1 then
			Tween:Create(item, info, { BackgroundTransparency = 1 }):Play()
		end
	end
end

-- A soft gold disc: rings of fading gold, brightest in the middle.
local function glow(parent, x, y, size)
	local discs = {}
	for i, ring in { { 1, 0.86, deep }, { 0.7, 0.74, W.gold }, { 0.42, 0.62, pale } } do
		local disc = W.frame(parent, "Glow " .. i, 0, 0, size * ring[1], size * ring[1] * 0.62, ring[3])
		W.anchor(disc, 0.5, 0.5, UDim2.fromOffset(x, y))
		disc.BackgroundTransparency = ring[2]
		disc:SetAttribute("Rest", ring[2])
		local corner = Instance.new("UICorner")
		corner.CornerRadius, corner.Parent = UDim.new(0.5, 0), disc
		discs[i] = disc
	end
	return discs
end

-- Light rays turning slowly round (x, y), fading toward their ends.
local function rays(parent, x, y, length, count)
	local hub = W.frame(parent, "Rays", 0, 0, 0, 0, W.gold)
	W.anchor(hub, 0.5, 0.5, UDim2.fromOffset(x, y))
	hub.BackgroundTransparency = 1
	for i = 1, count do
		local ray = W.frame(hub, "Ray", 0, 0, length * 2, 30, if i % 2 == 0 then W.gold else pale)
		W.anchor(ray, 0.5, 0.5, UDim2.fromOffset(0, 0))
		ray.Rotation, ray.BackgroundTransparency = (i - 1) * 180 / count, 0.2
		local fade = Instance.new("UIGradient")
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.45),
			NumberSequenceKeypoint.new(0.5, 0.15), NumberSequenceKeypoint.new(0.7, 0.45), NumberSequenceKeypoint.new(1, 1),
		})
		fade.Parent = ray
	end
	local turn = Tween:Create(hub, TweenInfo.new(9, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = 360 })
	turn:Play()
	hub.Destroying:Once(function() turn:Cancel() end)
	local scale = W.scale(hub)
	scale.Scale = 0.2
	Tween:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	return hub
end

-- A tilted ribbon over the total ("FIRST SALE!"), slammed in.
local function stamp(parent, text, x, y)
	local ribbon = W.frame(parent, "Stamp", 0, 0, 230, 40, white, 10)
	W.anchor(ribbon, 0.5, 0.5, UDim2.fromOffset(x, y))
	ribbon.Rotation, ribbon.ZIndex = -5, 9
	W.gradient(ribbon, rgb(255, 120, 186), rgb(255, 150, 40), 90)
	W.stroke(ribbon, W.navy, 3.5)
	local words = W.title(ribbon, text, 0, 0, 230, 40, 28, white)
	words.ZIndex = 10
	W.navyText(words, 2.6)
	local scale = W.scale(ribbon)
	scale.Scale = 2.6
	Tween:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 1 }):Play()
	return ribbon
end

-- The bonus on every sale, as "×2" (nil without one).
local function bonusText(player)
	local ok, multiplier = pcall(Rebirth.saleMultiplier, player)
	if not ok or type(multiplier) ~= "number" or multiplier <= 1.001 then return nil end
	return "×" .. (if multiplier % 1 == 0 then string.format("%d", multiplier) else string.format("%.1f", multiplier))
end

-- A gold ring that runs out from (x, y) and fades.
local function shockwave(parent, x, y, size)
	local ring = W.frame(parent, "Shockwave", 0, 0, 40, 40, W.gold)
	W.anchor(ring, 0.5, 0.5, UDim2.fromOffset(x, y))
	ring.BackgroundTransparency, ring.ZIndex = 1, 47
	local corner = Instance.new("UICorner")
	corner.CornerRadius, corner.Parent = UDim.new(0.5, 0), ring
	local edge = W.stroke(ring, pale, 7)
	local info = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	Tween:Create(ring, info, { Size = UDim2.fromOffset(size, size) }):Play()
	Tween:Create(edge, info, { Transparency = 1, Thickness = 1 }):Play()
	task.delay(0.55, function() ring:Destroy() end)
end

-- The view kicks out a little and settles.
function Receipt:kick()
	local camera = workspace.CurrentCamera
	if self.hud.inOpening or not camera or camera.CameraType ~= Enum.CameraType.Custom then return end
	local base = self.fov or camera.FieldOfView
	self.fov = base
	camera.FieldOfView = base + Receipt.kickDegrees
	local settle = Tween:Create(camera, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = base })
	settle:Play()
	settle.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed and camera.FieldOfView == base then self.fov = nil end
	end)
end

-- Which ore each gem is: the pack's ores, as many gems each as their share of it.
local function gemOres(haul, ore, count)
	if ore and Ores.byName[ore] then
		local list = {}
		for i = 1, count do list[i] = Ores.byName[ore] end
		return list
	end
	local total = 0
	for _, entry in haul do total += entry.count end
	local list = {}
	for i = 1, count do
		local at, run = (i - 0.5) / count * total, 0
		for _, entry in haul do
			run += entry.count
			if at <= run then list[i] = entry.ore break end
		end
	end
	return list
end

-- One gem of `ore` thrown out of `start`, flying into `target()` after `delay`; `landed()` when it arrives.
function Receipt:gem(ore, start, target, delay, landed)
	local root = self.hud.root
	local size = rng:NextInteger(24, 31)
	local color = if ore then ore.color else W.gold
	local gem = W.frame(root, "Sale gem", start.X, start.Y, size, size, white, 5)
	gem.AnchorPoint, gem.ZIndex, gem.Rotation, gem.Visible = Vector2.one * 0.5, 48, 45, false
	W.gradient(gem, color:Lerp(white, 0.55), color:Lerp(Color3.new(), 0.15), 90)
	W.stroke(gem, W.navy, 2.5)
	W.frame(gem, "Glint", size * 0.2, size * 0.18, size * 0.3, size * 0.18, white, 2).BackgroundTransparency = 0.15
	local angle = math.rad(rng:NextNumber(-160, -20))
	local out = start + Vector2.new(math.cos(angle), math.sin(angle)) * rng:NextNumber(50, 115)
	local spin = rng:NextNumber(-540, 540)
	local began = os.clock() + delay
	local link
	link = Run.RenderStepped:Connect(function()
		if not gem.Parent then link:Disconnect() return end
		local age = os.clock() - began
		if age < 0 then return end
		gem.Visible = true
		local pop = 0.17
		local at
		if age < pop then
			at = start:Lerp(out, 1 - (1 - age / pop) ^ 3)
		else
			local t = math.min(1, (age - pop) / Receipt.flight)
			local finish = target()
			local bend = out:Lerp(finish, 0.5) + Vector2.new(0, -60)
			local ease = t * t
			at = out:Lerp(bend, ease):Lerp(bend:Lerp(finish, ease), ease)
			gem.Size = UDim2.fromOffset(size * (1 - 0.45 * t), size * (1 - 0.45 * t))
			if t >= 1 then
				link:Disconnect()
				gem:Destroy()
				landed()
				return
			end
		end
		gem.Position = UDim2.fromOffset(at.X, at.Y)
		gem.Rotation = 45 + spin * age
	end)
end

function Receipt:show(amount, quantity, _, ore, early)
	self.serial += 1
	local serial = self.serial
	self.live = nil
	local hud = self.hud
	local player = hud.player
	if self.panel then self.panel:Destroy() end
	local motion = Burst.allowed(player)
	local shop = hud.overlay.Visible
	-- The stamp: a first sale, or the best this visit (after a couple of sales, so it means something).
	-- The step may move on before or after the sale's word arrives, so either counts.
	local banner
	local first = firstTrip[player:GetAttribute("ExpeditionStep")] or (self.firstAt ~= nil and os.clock() - self.firstAt < 4)
	if first and os.clock() - (self.firstShown or -60) > 30 then
		banner, self.firstAt, self.firstShown = "FIRST SALE!", nil, os.clock()
	elseif self.sales >= 2 and amount > self.best * 1.1 then
		banner = "NEW BEST!"
	end
	self.best, self.sales = math.max(self.best, amount), self.sales + 1

	local width, height = 460, 170
	local panel = W.frame(hud.root, "Sale receipt", 0, 0, width, height, W.panel)
	panel.BackgroundTransparency, panel.ZIndex = 1, 7
	self.panel = panel
	-- As big as the HUD, but smaller on a short screen (a phone held sideways), so its light leaves
	-- most of the view clear.
	local device = Instance.new("UIScale")
	local fit = math.min(hud.hudScale or 1, hud.root.AbsoluteSize.Y / 560)
	device.Name, device.Scale, device.Parent = "Device scale", math.max(0.55, fit) * (if shop then 0.8 else 1), panel
	local position = if hud.unlocks.playing then UDim2.new(0.5, 0, 0.41, 124) else UDim2.fromScale(0.5, 0.3)
	if shop and hud.menu.modal.Visible then
		local top = hud.menu.modal.AbsolutePosition.Y - hud.root.AbsolutePosition.Y
		position = UDim2.new(0, hud.menu.modal.AbsolutePosition.X - hud.root.AbsolutePosition.X + hud.menu.modal.AbsoluteSize.X / 2,
			0, math.max(70, top - 60))
	end
	W.anchor(panel, 0.5, 0.5, position)
	local centerY = 112
	local discs = {}
	if motion then
		discs = glow(panel, width / 2, centerY, if shop then 320 else 460)
		rays(panel, width / 2, centerY, if shop then 140 else 210, 12)
	end
	local sold = W.title(panel,
		string.upper(string.format("Sold %s %s", W.goldAmount(quantity), ore or (if quantity == 1 then "block" else "blocks"))),
		0, 34, width, 28, 22, white)
	sold.ZIndex = 8
	W.navyText(sold, 2.6)
	local payout = W.title(panel, "+0", 0, centerY - 52, width, 104, 100, W.gold)
	payout.ZIndex, payout.TextScaled = 8, true
	local font = Instance.new("UITextSizeConstraint")
	font.MinTextSize, font.MaxTextSize, font.Parent = 28, 100, payout
	W.navyText(payout, 5)
	local shade = W.gradient(payout, pale, W.gold, 90)
	local payoutScale = W.scale(payout)
	local coin = Icons.draw(panel, "Coins", 0, 0, 72)
	coin.AnchorPoint, coin.ZIndex = Vector2.new(1, 0.5), 8
	for _, item in coin:GetDescendants() do
		if item:IsA("GuiObject") then item.ZIndex = 8 end
	end
	local function show(n)
		payout.Text = "+" .. W.goldAmount(n)
		coin.Position = UDim2.fromOffset(width / 2 - payout.TextBounds.X / 2 - 8, centerY)
	end
	show(if motion then 0 else amount)
	local bonus = bonusText(player)
	local punched = false

	-- How long until the punch, and the coins leave for the wallet a moment after it.
	local gemStart
	if motion and not shop then
		local char = player.Character
		local body = char and char:FindFirstChild("HumanoidRootPart")
		local camera = workspace.CurrentCamera
		if body and camera then
			local projected, seen = camera:WorldToViewportPoint(body.Position + Vector3.yAxis * 1.2)
			-- In first person the miner is out of view: the gems come up from the bottom of the screen.
			gemStart = if seen then Vector2.new(projected.X, projected.Y) + (hud.viewportOffset or Vector2.zero)
				else Vector2.new(hud.root.AbsoluteSize.X / 2, hud.root.AbsoluteSize.Y - 30)
		end
	end
	local gems = if gemStart then math.clamp(quantity, 4, Receipt.gems) else 0
	local punchAt = if not motion then 0
		elseif gems > 0 then 0.17 + Receipt.flight + (gems - 1) * Receipt.stagger + 0.05
		else Receipt.count
	local seconds = Flow.plan(amount)
	hud.goldFlow:hold(punchAt + (if motion then 0.45 else 1.35), payout)

	-- Where the gems fly: the total's middle (where it was, once a newer sale has replaced it).
	local lastCenter
	local function center()
		if payout.Parent then
			lastCenter = payout.AbsolutePosition + payout.AbsoluteSize / 2 - hud.root.AbsolutePosition
		end
		return lastCenter or Vector2.zero
	end
	local function punch()
		if self.serial ~= serial or not payout.Parent then return end
		punched = true
		show(amount)
		if not motion then return end
		payoutScale.Scale = 1.55
		Tween:Create(payoutScale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		shade.Color = ColorSequence.new(white)
		task.delay(0.08, function() shade.Color = ColorSequence.new(pale, W.gold) end)
		local at = center()
		shockwave(hud.root, at.X, at.Y, if shop then 260 else 420)
		Burst.confetti(hud.root, at.X, at.Y, math.clamp(math.floor(12 + 6 * math.log10(math.max(amount, 1))), 12, 34),
			{ W.gold, pale, deep, W.gold }, if shop then 0.8 else 1.15)
		-- The light flares and settles back.
		for _, disc in discs do
			disc.BackgroundTransparency = disc:GetAttribute("Rest") * 0.45
			W.tween(disc, 0.6, { BackgroundTransparency = disc:GetAttribute("Rest") })
		end
		if not shop then self:kick() end
		Audio.cashIn(banner ~= nil)
		if banner then stamp(panel, banner, width / 2, 10) end
		if bonus then
			local chip = W.frame(panel, "Bonus", 0, 0, 74, 44, white, 12)
			-- Under the total, so it never covers the gold amount however wide that grows.
			W.anchor(chip, 0.5, 0, UDim2.fromOffset(width / 2, centerY + 50))
			chip.ZIndex = 9
			W.gradient(chip, rgb(150, 245, 120), rgb(40, 170, 70), 90)
			W.stroke(chip, W.navy, 3)
			local words = W.title(chip, bonus, 0, 0, 74, 44, 30, white)
			words.ZIndex = 10
			W.navyText(words, 2.4)
			local scale = W.scale(chip)
			scale.Scale = 2.2
			Tween:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 1 }):Play()
		end
	end

	if motion then
		Burst.pop(W.scale(sold), 1, 1.4)
		if not shop then Celebrate.payday(amount) end
		if gems > 0 then
			-- Each gem that lands adds its share to the total, a tick higher than the last.
			-- (A gem whose ore isn't known, as when the pack sold itself before it was seen, is gold.)
			local landed = 0
			local gemList = gemOres(self.haul, ore, gems)
			for i = 1, gems do
				self:gem(gemList[i], gemStart, center, 0.02 + (i - 1) * Receipt.stagger, function()
					if self.serial ~= serial then return end
					landed += 1
					if landed >= gems then
						punch()
						return
					end
					show(math.floor(amount * landed / gems))
					payoutScale.Scale = 1.14
					Tween:Create(payoutScale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
					Audio.coin(landed / gems)
				end)
			end
		else
			task.spawn(function()
				local start, ticks, last = os.clock(), 8, 0
				repeat
					local t = math.min((os.clock() - start) / Receipt.count, 1)
					show(math.round(amount * (1 - (1 - t) ^ 3)))
					local tick = math.floor(t * ticks)
					if tick > last then
						last = tick
						Audio.coin(t)
					end
					Run.RenderStepped:Wait()
				until t >= 1 or self.serial ~= serial or not payout.Parent
				punch()
			end)
		end
	end
	if early then
		-- The server's word on this sale: the real total (and count) in its place, or no sale at all.
		self.live = {
			serial = serial,
			at = os.clock(),
			settle = function(real, count)
				amount, quantity = real, count
				self.best = math.max(self.best, real)
				sold.Text = string.upper(string.format("Sold %s %s", W.goldAmount(count), ore or (if count == 1 then "block" else "blocks")))
				if punched or not motion then show(real) end
			end,
		}
	end
	-- The receipt stays while its coins are leaving.
	local stay = punchAt + (if motion then 0.45 + math.max(0.7, seconds * 0.75) else 1.95)
	task.delay(stay, function()
		if self.serial ~= serial then return end
		if motion then W.tween(panel, 0.38, { Position = panel.Position - UDim2.fromOffset(0, 18) }) end
		fadeAll(panel, 0.38)
		task.delay(0.4, function()
			if self.serial == serial then
				panel:Destroy()
				self.panel = nil
			end
		end)
	end)
end
-- The server's word on a sale this screen started early (show's `early`): `amount` gold for
-- `quantity` blocks, or nothing sold (amount nil or 0), when the receipt goes. Returns whether there
-- was such a sale waiting for it.
function Receipt:settle(amount, quantity)
	local live = self.live
	self.live = nil
	if not live or live.serial ~= self.serial or os.clock() - live.at > 4 then return false end
	if amount and amount > 0 then
		live.settle(amount, quantity)
	else
		self.serial += 1
		if self.panel then
			fadeAll(self.panel, 0.2)
			local panel = self.panel
			self.panel = nil
			task.delay(0.25, function() panel:Destroy() end)
		end
	end
	return true
end

return Receipt
