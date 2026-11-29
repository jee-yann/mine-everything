-- Field Supplies: everything the counter crafts from ore, a tab for each kind (Shared.Materials).
-- A row says what the supply does, what it takes and how much of it the miner has; the server
-- crafts it (Profile.buySupply). Carried supplies are used from the Inventory.
local Shared = game:GetService("ReplicatedStorage").Shared
local Materials, Ores, Skills = require(Shared.Materials), require(Shared.Ores), require(Shared.Skills)
local W, Icons, Card = require(script.Parent.Widgets), require(script.Parent.Icons), require(script.Parent.WideCard)
local Panel = {}
Panel.__index = Panel
local rgb = Color3.fromRGB
local aqua, slate = { rgb(134, 214, 255), rgb(47, 130, 230) }, { rgb(92, 84, 150), rgb(52, 46, 98) }
local unmet, pale = rgb(255, 141, 137), rgb(226, 236, 255)
local rowHeight = 84

local function words(parent, value, x, y, w, h, size, color, left)
	local label = W.title(parent, value, x, y, w, h, size, color or W.white, left)
	label.ZIndex = 3
	W.navyText(label, math.max(1.6, size / 9))
	return label
end

-- "✓ Coal 6/6   × Pyrite 1/2", in the ore list's order.
local function ingredients(player, recipe)
	local parts = {}
	for _, ore in Ores.list do
		local need = recipe[ore.name]
		if need then
			local have = player:GetAttribute("Held" .. ore.name) or 0
			table.insert(parts, W.colored(string.format("%s %s %d/%d", if have >= need then "✓" else "×", ore.name, math.min(have, need), need),
				if have >= need then W.green else unmet))
		end
	end
	return table.concat(parts, "   ")
end

-- What the miner has of a supply, and why it can't be crafted just now (nil when it can).
function Panel.stock(player, key)
	local item = Materials.supplies[key]
	if item.max then
		local n = player:GetAttribute("Supply" .. key) or 0
		return n .. " / " .. item.max .. " packed", if n >= item.max then "Full" else nil
	elseif item.charges then
		local n = player:GetAttribute("Charge" .. key) or 0
		return if n > 0 then n .. " ores left" else "", if n > 0 then "In use" else nil
	elseif key == "Temper" then
		local n = player:GetAttribute("TemperCharges") or 0
		return if n > 0 then n .. " cuts left" else "", if n > 0 then "Tempered" else nil
	elseif key == "Compass" then
		local owned = player:GetAttribute("OreCompass") == true
		return if owned then "Yours to keep" else "", if owned then "Owned" else nil
	elseif item.stock then
		local n = player:GetAttribute(item.stock) or 0
		return if n > 0 then n .. " cuts left" else "", if n > 0 then "In use" else nil
	end
	local n = player:GetAttribute(if key == "Flare" then "Flares" else "CavePulses") or 0
	return n .. " packed", nil
end

-- What a supply does. The first two depend on the miner's skills.
function Panel.effect(player, key)
	local item = Materials.supplies[key]
	if key == "Flare" then
		return string.format("%ds of light, and the way to the nearest cave", 30 + Skills.bonus(Skills.read(player), "burn"))
	elseif key == "Temper" then
		return string.format("%d hard cuts · %d%% less time", Materials.temperCharges + Skills.bonus(Skills.read(player), "charges"),
			if player:GetAttribute("SkillHotSteel") then 30 else 20)
	end
	return item.detail
end

function Panel.new(menu)
	local self = setmetatable({ menu = menu, lists = {}, rows = {} }, Panel)
	local card = Card.new(menu, "Field Supplies", "Pack", "Field Supplies", aqua, 574)
	self.card = card
	local tabs = {}
	for _, tab in Materials.tabs do
		table.insert(tabs, { tab.id, tab.name, tab.icon })
	end
	self.tabPaints = card:tabRow(tabs, function(key)
		self.tab = key
		self:refresh()
	end)
	self.tab = Materials.tabs[1].id
	for _, tab in Materials.tabs do
		local page = W.frame(card.body, tab.id, 7, 7, 764, 410, W.panel)
		page.BackgroundTransparency, page.Visible = 1, false
		W.largest(words(page, tab.about, 6, 0, 752, 24, 16, pale, true), 16, 11)
		local list = Card.scroller(page, "Supplies", 0, 28, 764, 382)
		local y = 0
		for _, key in Materials.supplyOrder do
			local item = Materials.supplies[key]
			if item.tab == tab.id then
				local row = W.frame(list, item.name, 0, y, 748, rowHeight - 8, W.white, 14)
				W.enamelPanel(row, slate[1], slate[2], 14)
				local well = W.frame(row, "Icon well", 10, 10, 56, 56, W.white, 12)
				well.BackgroundTransparency = 0.78
				Icons.draw(well, tab.icon, 4, 4, 48)
				words(row, item.name, 78, 3, 330, 26, 21, nil, true)
				local effect = words(row, "", 80, 28, 480, 20, 15, rgb(255, 250, 215), true)
				W.largest(effect, 15, 10)
				local needs = words(row, "", 80, 49, 480, 22, 15, nil, true)
				needs.RichText = true
				W.largest(needs, 15, 10)
				local stock = words(row, "", 566, 5, 172, 20, 14, pale)
				local button = W.button(row, "Craft", 588, 28, 150, 40, rgb(86, 196, 84), "Craft", "Buy")
				button.TextSize = 18
				button.Activated:Connect(function()
					menu.net.Action:FireServer("Supply", key)
				end)
				self.rows[key] = { effect = effect, needs = needs, stock = stock, button = button }
				y += rowHeight
			end
		end
		list.CanvasSize = UDim2.fromOffset(0, y)
		self.lists[tab.id] = page
	end
	return self
end

function Panel:open()
	self:refresh()
end

function Panel:refresh()
	local player = self.menu.player
	Card.paintTabs(self.tabPaints, self.tab)
	for id, page in self.lists do
		page.Visible = id == self.tab
	end
	self.card.sub.Text = "Craft from the ore in your pack. A rebirth empties your supplies."
	for key, row in self.rows do
		local item = Materials.supplies[key]
		if item.tab == self.tab then
			local bag = {}
			for name in item.recipe do bag[name] = player:GetAttribute("Held" .. name) or 0 end
			local missing, count = Materials.missing(item.recipe, bag)
			local stock, blocked = Panel.stock(player, key)
			row.effect.Text = Panel.effect(player, key)
			row.needs.Text = ingredients(player, item.recipe)
			row.stock.Text = stock
			local ready = not blocked and not missing
			row.button.Text = blocked or (if missing then string.format("Need %d %s", count, missing) else "Craft")
			row.button.TextSize = if missing and not blocked then 14 else 18
			row.button.BackgroundColor3 = if ready then rgb(86, 196, 84) else rgb(150, 154, 176)
			row.button.Interactable, row.button.AutoButtonColor = ready, ready
		end
	end
end

return Panel
