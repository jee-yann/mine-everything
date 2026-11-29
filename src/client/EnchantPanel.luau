-- Enchanting: the pick's powers, rolled at the Enchanting Altar. The rules come from Shared.Enchants
-- and the server decides every roll; this card shows Essence, the two slots, the roll and its
-- reveal, and the ores that can be offered. It opens anywhere, but rolling and offering need the
-- altar.
local Gui = game:GetService("GuiService")
local Run = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Enchants, Ores = require(Shared.Enchants), require(Shared.Ores)
local W, Icons, Card = require(script.Parent.Widgets), require(script.Parent.Icons), require(script.Parent.WideCard)
local Audio = require(script.Parent.HarborAudio)
local Panel = {}
Panel.__index = Panel
local rgb = Color3.fromRGB
local violet, slate = { rgb(207, 174, 255), rgb(129, 80, 230) }, { rgb(116, 110, 168), rgb(72, 66, 122) }
local deep = { rgb(92, 84, 150), rgb(52, 46, 98) }
local grey = ColorSequence.new(rgb(150, 154, 176), rgb(98, 102, 128))
local green = ColorSequence.new(rgb(166, 245, 110), rgb(62, 178, 52))
local pale = rgb(236, 220, 255)
local spinSeconds, spinTicks = 1.15, 16

local function tile(parent, name, x, y, w, h, tint, radius)
	local frame = W.frame(parent, name, x, y, w, h, W.white, radius or 16)
	W.enamelPanel(frame, tint[1], tint[2], radius or 16)
	return frame
end
local function words(parent, value, x, y, w, h, size, color, left)
	local label = W.title(parent, value, x, y, w, h, size, color or W.white, left)
	label.ZIndex = 3
	W.navyText(label, math.max(1.6, size / 9))
	return label
end
local function shownName(player, ore)
	return if ore.secret and not player:GetAttribute("Found" .. ore.name) then "???" else ore.name
end

function Panel.new(menu)
	local self = setmetatable({ menu = menu, slot = 1, random = Random.new() }, Panel)
	-- Two tabs: the altar itself, and every power there is to roll, with its numbers.
	local card = Card.new(menu, "Enchanting", "Enchant", "Enchanting", violet, 574)
	self.card = card
	self.tabPaints = card:tabRow({ { "Altar", "Altar", "Enchant" }, { "Powers", "All powers", "Book" } }, function(key)
		self.tab = key
		self:refresh()
	end)
	self.tab = "Altar"
	local body = card.body
	local page = W.frame(body, "Page", 7, 7, 764, 408, W.panel)
	page.BackgroundTransparency = 1
	self.page = page
	self:buildPowers(body)
	body.CanvasSize = UDim2.fromOffset(0, 422)

	-- Left: Essence, the pick's two slots and the roll button.
	local hero = tile(page, "Your pick", 0, 0, 250, 408, violet)
	Icons.draw(hero, "Essence", 14, 10, 46, rgb(214, 160, 255))
	self.essence = words(hero, "0", 68, 6, 172, 36, 31, rgb(255, 244, 170), true)
	words(hero, "Essence", 68, 40, 172, 20, 16, nil, true)
	self.slots = {}
	for i = 1, #Enchants.slots do
		local button = W.clearButton(hero, "Slot " .. i, 12, 70 + (i - 1) * 104, 226, 96, "Select")
		W.round(button, 14)
		local paint, edge = W.enamelPanel(button, deep[1], deep[2], 14)
		local heading = words(button, "Slot " .. i, 12, 5, 200, 18, 14, pale, true)
		local name = words(button, "", 12, 23, 202, 28, 23, nil, true)
		W.largest(name, 23, 15)
		local detail = words(button, "", 12, 51, 202, 40, 14, nil, true)
		detail.TextYAlignment = Enum.TextYAlignment.Top
		W.largest(detail, 14, 10)
		self.slots[i] = { button = button, paint = paint, edge = edge, heading = heading, name = name, detail = detail }
		button.Activated:Connect(function()
			if Enchants.slotOpen(i, menu.player:GetAttribute("Rebirths") or 0) and not self.spinning then
				self.slot = i
				self.reply = nil
				self:refresh()
			end
		end)
	end
	local roll = W.clearButton(hero, "Roll", 18, 284, 214, 62, "Buy")
	W.round(roll, 14)
	self.rollPaint = W.enamelPanel(roll, rgb(150, 154, 176), rgb(98, 102, 128), 14)
	self.rollLabel = words(roll, "", 6, 0, 202, 58, 26)
	W.largest(self.rollLabel, 26, 15)
	self.roll, self.rollScale = roll, W.scale(roll)
	self.note = words(hero, "", 12, 350, 226, 52, 15)
	self.note.TextWrapped = true
	W.largest(self.note, 15, 11)
	roll.Activated:Connect(function() self:press() end)

	-- Right, top: the roll and what it gave.
	local stage = tile(page, "Roll", 264, 0, 500, 140, slate)
	self.rays = Card.rays(stage, 250, 62, 300, 9)
	self.stageTitle = words(stage, "", 10, 7, 480, 24, 18, pale)
	self.stageTitle.RichText = true
	self.stageName = words(stage, "", 10, 31, 480, 44, 36)
	self.stageScale = W.scale(self.stageName)
	self.stageDetail = words(stage, "", 20, 75, 460, 24, 16)
	W.largest(self.stageDetail, 16, 11)
	self.keep = W.button(stage, "Keep", 112, 102, 132, 32, rgb(86, 196, 84), "Keep it", "Buy")
	self.letGo = W.button(stage, "Let go", 256, 102, 132, 32, rgb(150, 154, 176), "Let it go", "Select")
	self.keep.Activated:Connect(function() self:resolve(true) end)
	self.letGo.Activated:Connect(function() self:resolve(false) end)
	self.odds = W.frame(stage, "Odds", 8, 103, 484, 30, W.navy, 8)
	self.odds.BackgroundTransparency = 0.45
	self.oddsLabels = {}
	for i, rarity in Enchants.rarities do
		local label = words(self.odds, "", 2 + (i - 1) * 80, 0, 80, 30, 13, rarity.color)
		W.largest(label, 13, 9)
		self.oddsLabels[rarity.name] = label
	end

	-- Right, middle: ore for Essence.
	W.largest(words(page, "Offer ore for Essence", 268, 146, 196, 24, 19, nil, true), 19, 13)
	self.offerAll = W.button(page, "Offer all", 618, 144, 146, 28, rgb(240, 170, 50), "Offer all", "Buy")
	self.offerAll.TextSize = 15
	self.offerAll.Activated:Connect(function() self:offer("All") end)
	-- Ore offered by mistake comes back, until a roll spends Essence.
	self.takeBack = W.button(page, "Take back", 468, 144, 144, 28, rgb(110, 104, 170), "Take back", "Select")
	self.takeBack.TextSize = 15
	self.takeBack.Activated:Connect(function() self:undo() end)
	self.chips = {}
	for i, name in Enchants.essenceOrder do
		local ore = Ores.byName[name]
		local b = W.clearButton(page, name .. " offering", 264 + ((i - 1) % 6) * 84, 176 + math.floor((i - 1) / 6) * 60, 80, 56, "Select")
		W.round(b, 10)
		local paint = W.enamelPanel(b, deep[1], deep[2], 10)
		local swatch = W.frame(b, "Swatch", 8, 8, 14, 14, ore.color, 4)
		W.stroke(swatch, W.navy, 2)
		local title = words(b, "", 27, 5, 50, 20, 13, nil, true)
		W.largest(title, 13, 8)
		local held = words(b, "", 6, 25, 68, 14, 13, pale)
		local gain = words(b, "", 6, 39, 68, 14, 12, rgb(255, 244, 170))
		self.chips[i] = { ore = ore, button = b, paint = paint, title = title, held = held, gain = gain }
		b.Activated:Connect(function() self:offer(name) end)
	end

	-- Right, bottom: one whole ore for a roll that starts higher.
	words(page, "Offer one whole for a better roll", 268, 298, 300, 24, 19, nil, true)
	-- Selling the whole pack leaves these ores for the altar, unless the miner would sooner have gold.
	self.keepOres = W.button(page, "Keep ores", 574, 296, 190, 26, rgb(110, 104, 170), "", "Select")
	self.keepOres.TextSize = 13
	self.keepOres.Activated:Connect(function()
		local keeping = menu.player:GetAttribute("KeepAltarOres") ~= false
		menu.net.Action:FireServer("Preference", "KeepAltarOres", not keeping)
	end)
	self.wholes = {}
	local order = {}
	for _, name in Enchants.essenceOrder do
		if Enchants.offerings[name] then table.insert(order, name) end
	end
	local width = math.floor((500 - (#order - 1) * 5) / #order)
	for i, name in order do
		local ore, terms = Ores.byName[name], Enchants.offerings[name]
		local b = W.clearButton(page, name .. " roll", 264 + (i - 1) * (width + 5), 326, width, 76, "Buy")
		W.round(b, 12)
		local paint = W.enamelPanel(b, deep[1], deep[2], 12)
		local swatch = W.frame(b, "Swatch", 8, 9, 14, 14, ore.color, 4)
		W.stroke(swatch, W.navy, 2)
		local title = words(b, "", 27, 6, width - 31, 20, 14, nil, true)
		W.largest(title, 14, 9)
		words(b, if terms.min == "Divine" then "Divine" else terms.min .. " +", 4, 28, width - 8, 22, 17, Enchants.rarityColor(terms.min))
		local held = words(b, "", 4, 52, width - 8, 18, 13, pale)
		self.wholes[i] = { ore = ore, button = b, paint = paint, title = title, held = held }
		b.Activated:Connect(function() self:press(name) end)
	end

	Run.RenderStepped:Connect(function()
		if card.modal.Visible then self:animate(os.clock()) end
	end)
	return self
end

-- Every power, a row for each kind: what it does, then each tier in its rarity's colour with its
-- numbers. The rows are sized so all eight fit the card: on most screens its body doesn't scroll.
function Panel:buildPowers(body)
	local list = W.frame(body, "Powers", 7, 7, 764, 0, W.panel)
	list.BackgroundTransparency, list.Visible = 1, false
	self.powersPage, self.powerChips = list, {}
	local intro = words(list, "", 4, 0, 756, 24, 15, pale, true)
	intro.RichText = true
	W.largest(intro, 15, 10)
	self.powersIntro = intro
	local y = 26
	for _, key in Enchants.familyOrder do
		local family = Enchants.families[key]
		local row = tile(list, family.name, 0, y, 764, 43, deep, 10)
		words(row, family.name, 14, 2, 150, 22, 20, nil, true)
		W.largest(words(row, family.about, 14, 23, 150, 16, 11, pale, true), 11, 7)
		local x = 170
		for _, power in Enchants.list do
			if power.family == key then
				local chip = W.frame(row, power.id, x, 5, 114, 33, W.navy, 8)
				chip.BackgroundTransparency = 0.35
				local edge = W.stroke(chip, power.color, 2)
				W.largest(words(chip, power.name, 4, 1, 106, 16, 14, power.color), 14, 10)
				W.largest(words(chip, power.short, 4, 16, 106, 15, 12), 12, 9)
				self.powerChips[power.id] = { chip = chip, edge = edge, color = power.color }
				x += 118
			end
		end
		y += 47
	end
	list.Size = UDim2.fromOffset(764, y)
	self.powersHeight = y
end

function Panel:open()
	self.reply = nil
	local rebirths = self.menu.player:GetAttribute("Rebirths") or 0
	if not Enchants.slotOpen(self.slot, rebirths) then self.slot = 1 end
	self:refresh()
end

-- Whether the miner stands at the altar, where rolls and offerings are made.
function Panel:atAltar()
	local net, character = self.menu.net, self.menu.player.Character
	local at, range = net:GetAttribute("EnchantPosition"), net:GetAttribute("EnchantRange")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return at ~= nil and root ~= nil and (root.Position - at).Magnitude <= (range or 0)
end

function Panel:busy()
	return self.spinning or self.asked ~= nil
end

-- Asks the server for a roll, paid in Essence or with one whole `offering` ore.
function Panel:press(offering)
	local player = self.menu.player
	if self:busy() or player:GetAttribute("EnchantPending") then return end
	self.reply, self.landed = nil, nil
	if not self:atAltar() then
		self.reply = "Visit the Enchanting Altar behind spawn to roll."
	elseif offering and (player:GetAttribute("Held" .. offering) or 0) < 1 then
		self.reply = "You have none to offer. It lies in the rebirth layers."
	elseif not offering and (player:GetAttribute("Essence") or 0) < Enchants.rollCost then
		self.reply = "Not enough Essence. Offer mystery ores to earn it."
	else
		local sent = os.clock()
		self.asked = sent
		self.menu.net.Action:FireServer("EnchantRoll", self.slot, offering)
		task.delay(5, function()
			if self.asked == sent then
				self.asked = nil
				self:refresh()
			end
		end)
	end
	if self.reply then Audio.denied() end
	self:refresh()
end

function Panel:offer(name)
	if self:busy() then return end
	self.reply = nil
	if not self:atAltar() then
		self.reply = "Visit the Enchanting Altar behind spawn to offer ore."
		Audio.denied()
	else
		self.menu.net.Action:FireServer("Infuse", name)
	end
	self:refresh()
end

function Panel:undo()
	if self:busy() then return end
	self.reply = nil
	if not self:atAltar() then
		self.reply = "Visit the Enchanting Altar behind spawn to take ore back."
		Audio.denied()
	else
		self.menu.net.Action:FireServer("InfuseUndo")
	end
	self:refresh()
end

function Panel:resolve(keep)
	if self:busy() or not self.menu.player:GetAttribute("EnchantPending") then return end
	self.landed, self.reply = nil, if keep then "Kept. Your pick has a new power." else "Let go."
	self.menu.net.Action:FireServer("EnchantKeep", keep)
	self:refresh()
end

-- The server's answers.
function Panel:message(text)
	self.asked = nil
	self.reply = text
	self:refresh()
end
function Panel:infused(gained, count)
	self.reply = string.format("+%s Essence from %d ore%s", W.goldAmount(gained), count, if count == 1 then "" else "s")
	self:refresh()
end
-- A roll came back: spin through the powers, then land on it.
function Panel:rolled(id, slot, equipped)
	self.asked = nil
	local power = Enchants.byId[id]
	if not power then return end
	if not self.card.modal.Visible then
		self.landed = { power = power, slot = slot, equipped = equipped }
		return
	end
	self.spinning = true
	self:refresh()
	task.spawn(function()
		for tick = 1, spinTicks do
			local shown = Enchants.list[self.random:NextInteger(1, #Enchants.list)]
			self.stageName.Text, self.stageName.TextColor3 = shown.name, shown.color
			Audio.orb(tick)
			task.wait(spinSeconds / spinTicks * (0.6 + 0.8 * tick / spinTicks))
		end
		self.spinning = false
		self.landed = { power = power, slot = slot, equipped = equipped }
		Audio.reward(1 + 0.12 * Enchants.rank[power.rarity])
		self.stageScale.Scale = 1.25
		W.tween(self.stageScale, 0.3, { Scale = 1 })
		self:refresh()
	end)
end

function Panel:refresh()
	local player = self.menu.player
	local rebirths = player:GetAttribute("Rebirths") or 0
	local essence = player:GetAttribute("Essence") or 0
	local pendingId, pendingSlot = player:GetAttribute("EnchantPending"), player:GetAttribute("EnchantPendingSlot")
	local pending = pendingId and Enchants.byId[pendingId]
	local at = self:atAltar()
	self.essence.Text = W.goldAmount(essence)
	self.card.sub.Text = if at then "Roll powers for your pick with Essence." else "Powers for your pick. Roll at the altar behind spawn."

	-- Offerings.
	local any = false
	for _, chip in self.chips do
		local held = player:GetAttribute("Held" .. chip.ore.name) or 0
		local each = Enchants.essence[chip.ore.name]
		chip.title.Text = shownName(player, chip.ore)
		chip.held.Text = if held > 0 then "×" .. held else "none"
		chip.gain.Text = if held > 0 then "+" .. W.number(each * held) else "+" .. W.number(each) .. " each"
		chip.button.Interactable = held > 0
		chip.paint.Color = if held > 0 then ColorSequence.new(violet[1], violet[2]) else ColorSequence.new(deep[1], deep[2])
		if held > 0 and not Enchants.offerings[chip.ore.name] then any = true end
	end
	self.offerAll.Visible = any
	local back = player:GetAttribute("EssenceOffered") or 0
	self.takeBack.Visible = back > 0 and essence >= back

	-- The tabs. The list of powers marks the ones on the pick.
	local listing = self.tab == "Powers"
	Card.paintTabs(self.tabPaints, self.tab)
	self.page.Visible, self.powersPage.Visible = not listing, listing
	local worn = { [player:GetAttribute("Enchant1") or ""] = true, [player:GetAttribute("Enchant2") or ""] = true }
	for id, chip in self.powerChips do
		chip.edge.Thickness = if worn[id] then 4 else 2
		chip.edge.Color = if worn[id] then rgb(255, 244, 170) else chip.color
		chip.chip.BackgroundTransparency = if worn[id] then 0 else 0.35
	end
	local shares = {}
	for _, rarity in Enchants.rarities do
		table.insert(shares, W.colored(string.format("%s %g%%", rarity.name, rarity.chance), rarity.color))
	end
	self.powersIntro.Text = table.concat(shares, "  ·  ") .. "   ·   bright = on your pick"
	for _, whole in self.wholes do
		local held = player:GetAttribute("Held" .. whole.ore.name) or 0
		whole.title.Text = shownName(player, whole.ore)
		whole.held.Text = if held > 0 then "You have " .. held else "none held"
		whole.button.Interactable = held > 0 and not pending
		whole.paint.Color = if held > 0 then ColorSequence.new(violet[1], violet[2]) else ColorSequence.new(deep[1], deep[2])
	end
	local keeping = player:GetAttribute("KeepAltarOres") ~= false
	self.keepOres.Text = if keeping then "Sell all keeps these: On" else "Sell all keeps these: Off"
	self.keepOres.BackgroundColor3 = if keeping then rgb(86, 196, 84) else rgb(150, 154, 176)
	if self.spinning then
		self.stageTitle.Text, self.stageDetail.Text = "Rolling…", ""
		self.keep.Visible, self.letGo.Visible, self.odds.Visible = false, false, false
		self.rollLabel.Text, self.rollPaint.Color, self.roll.Interactable = "Rolling…", grey, false
		return
	end

	-- The slots. A waiting roll belongs to its slot until it is kept or let go.
	if pendingSlot then self.slot = pendingSlot end
	for i, slot in self.slots do
		local open = Enchants.slotOpen(i, rebirths)
		local power = Enchants.byId[player:GetAttribute("Enchant" .. i) or ""]
		slot.heading.Text = "Slot " .. i .. (if i == self.slot and open then "  ·  selected" else "")
		if not open then
			slot.name.Text, slot.name.TextColor3 = "Locked", rgb(206, 200, 226)
			slot.detail.Text = "A second power. Opens at Rebirth " .. Enchants.slots[i] .. "."
		elseif power then
			slot.name.Text, slot.name.TextColor3 = power.name, power.color
			slot.detail.Text = power.detail
		else
			slot.name.Text, slot.name.TextColor3 = "Empty", W.white
			slot.detail.Text = "Roll to give your pick a power."
		end
		slot.edge.Color = if i == self.slot and open then rgb(255, 226, 120) else W.navy
		slot.paint.Color = if open then ColorSequence.new(deep[1], deep[2]) else grey
	end

	-- The stage.
	local landed = self.landed
	self.keep.Visible, self.letGo.Visible = pending ~= nil, pending ~= nil
	self.odds.Visible = pending == nil
	if pending then
		self.stageTitle.Text = "You rolled  ·  " .. W.colored(pending.rarity, pending.color)
		self.stageName.Text, self.stageName.TextColor3 = pending.name, pending.color
		self.stageDetail.Text = pending.detail
	elseif landed then
		self.stageTitle.Text = "In slot " .. landed.slot .. "  ·  " .. W.colored(landed.power.rarity, landed.power.color)
		self.stageName.Text, self.stageName.TextColor3 = landed.power.name, landed.power.color
		self.stageDetail.Text = landed.power.detail
	else
		self.stageTitle.Text = "Roll a power for your pick"
		self.stageName.Text, self.stageName.TextColor3 = "✦  ?  ✦", pale
		self.stageDetail.Text = "2×2 and 3×3 cuts, blasts, ore magnets and more. You choose what to keep."
	end
	local pity = player:GetAttribute("EnchantPity") or 0
	local due = pity + 1 >= Enchants.pityAt
	for name, chance in Enchants.odds(nil, due) do
		self.oddsLabels[name].Text = name .. "\n" .. string.format("%g%%", math.floor(chance * 10 + 0.5) / 10)
	end
	for name, label in self.oddsLabels do
		label.Visible = not due or Enchants.rank[name] >= Enchants.pityRank
	end

	-- The roll button.
	local enough = essence >= Enchants.rollCost
	self.live = at and enough and not pending and not self.asked
	self.rollLabel.Text = if self.asked then "Rolling…" elseif pending then "Choose first" else "Roll  ·  " .. Enchants.rollCost .. " Essence"
	self.rollPaint.Color = if self.live then green else grey
	self.roll.Interactable = not pending and not self.asked
	self.note.Text = self.reply or (if pending then "Keep it replaces the power in slot " .. pendingSlot .. "."
		elseif not at then "Find the altar behind spawn, before the Miners Court."
		elseif not enough then "Mystery ores and the rebirth layers' ores give Essence."
		elseif due then "Next roll is Legendary or better!"
		else string.format("Legendary or better within %d rolls.", Enchants.pityAt - pity))
end

function Panel:animate(now)
	local moving = self.menu.preferences.values.MenuMotion and not Gui.ReducedMotionEnabled
	local live = self.live == true and not self.spinning
	if live and moving then
		self.rollScale.Scale = 1 + 0.04 * (1 - math.cos(now * 5.2)) / 2
	elseif self.wasLive and not live then
		self.rollScale.Scale = 1
	end
	self.wasLive = live
	-- Standing at the altar changes what the buttons do, with no attribute to say so.
	if now - (self.checked or 0) > 0.5 then
		self.checked = now
		local at = self:atAltar()
		if at ~= self.wasAt then
			self.wasAt = at
			self:refresh()
		end
	end
end

return Panel
