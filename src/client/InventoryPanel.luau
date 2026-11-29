-- The inventory: items (crates, tonics and field supplies), mining trails, player effects (trails
-- that follow you and auras) and titles.
local Shared = game:GetService("ReplicatedStorage").Shared
local C, Bonuses = require(Shared.Collectibles), require(Shared.Bonuses)
local E, Skills = require(Shared.Expeditions), require(Shared.Skills)
local Materials = require(Shared.Materials)
local W, Icons, Card = require(script.Parent.Widgets), require(script.Parent.Icons), require(script.Parent.WideCard)
local Grid = require(script.Parent.CollectionGrid)
local Panel = {}
Panel.__index = Panel
local rgb = Color3.fromRGB
local orange = { rgb(255, 208, 138), rgb(240, 138, 58) }
local tabs = {
	{ "Items", "Items", "Inventory" },
	{ "MiningTrails", "Mining FX", "Power" },
	{ "PlayerFX", "Player FX", "Trail" },
	{ "Bags", "Bags", "Inventory" },
	{ "Titles", "Titles", "Achievements" },
}
local headings = { Items = "Inventory", MiningTrails = "Mining FX", PlayerFX = "Player FX", Bags = "Bag skins", Titles = "Titles" }
local green = ColorSequence.new(rgb(166, 245, 110), rgb(62, 178, 52))
local grey = ColorSequence.new(rgb(150, 154, 176), rgb(98, 102, 128))
local words, press, set = Grid.words, Grid.press, Grid.set

local function box(parent, name, x, y, w, h, tint)
	local frame = W.frame(parent, name, x, y, w, h, W.white, 16)
	return frame, W.enamelPanel(frame, tint[1], tint[2], 16)
end

function Panel.new(menu)
	local self = setmetatable({ menu = menu, player = menu.player, net = menu.net, hud = menu.hud, updates = {}, pages = {}, grids = {} }, Panel)
	local card = Card.new(menu, "Inventory", "Inventory", "Inventory", orange)
	self.card = card
	self.paints = card:tabRow(tabs, function(key) menu:open(key) end)
	for _, tab in tabs do
		local page = W.frame(card.body, tab[1], 7, 7, 764, 358, W.panel)
		page.BackgroundTransparency, page.Visible = 1, false
		self.pages[tab[1]] = page
	end
	self:buildItems()
	self.grids.MiningTrails = Grid.new(self, self.pages.MiningTrails, "trail")
	self.grids.PlayerFX = Grid.new(self, self.pages.PlayerFX, { "ribbon", "aura" })
	self.grids.Bags = Grid.new(self, self.pages.Bags, "bag")
	self:buildTitles()
	return self
end

function Panel:col()
	return Bonuses.decode(self.player:GetAttribute("Collection")) or {}
end

-- One row: icon, name, detail, a count and an action button.
function Panel:row(list, name, tint, icon)
	local row = box(list, name, 0, 0, 750, 72, tint)
	local well = W.frame(row, "Icon well", 10, 8, 56, 56, W.white, 12)
	well.BackgroundTransparency = 0.72
	Icons.draw(well, icon, 4, 4, 48)
	words(row, name, 76, 6, 360, 30, 22, nil, true)
	local detail = words(row, "", 78, 36, 470, 26, 16, rgb(255, 250, 215), true)
	W.largest(detail, 16, 11)
	local count = words(row, "", 450, 6, 110, 60, 28)
	local use = { press(row, "Use", 572, 14, 166, 44, 20) }
	return { row = row, detail = detail, count = count, use = use }
end

function Panel:buildItems()
	local page = self.pages.Items
	local list = Card.scroller(page, "Items", 0, 0, 764, 358)
	local rows = {}
	-- Crates first, then tonics.
	local order = {}
	for _, item in C.items do
		if item.kind == "geode" then table.insert(order, item) end
	end
	for _, item in C.items do
		if item.kind ~= "geode" then table.insert(order, item) end
	end
	for _, item in order do
		local entry = self:row(list, item.name, Grid.tint(item.rarity, true), if item.kind == "geode" then "Geode" else "Boosts")
		entry.detail.Text = W.rich(item.detail)
		entry.use[1].Activated:Connect(function()
			if item.kind == "geode" then
				self.net.Action:FireServer("OpenGeode", item.geode, false)
			else
				self.net.Action:FireServer("UseItem", item.id)
			end
		end)
		entry.item = item
		table.insert(rows, entry)
	end
	-- Field supplies, from the Supplies counter.
	local supplies = {
		{ "Survey flares", "Flares", "Crystal", "Flare", function(n) return n .. " packed · lights a tunnel" end },
		{ "Cave pulses", "CavePulses", "Rebirth", "Pulse", function(n) return n .. " packed · clears nearby stone" end },
		{ "Pickaxe temper", "TemperCharges", "Power", nil, function(n) return n .. " charges · faster on hard rock" end },
		{ "Quick-cut wax", "HasteCuts", "Speed", nil, function(n) return n .. " cuts left at double speed" end },
		{ "Diamond teeth", "StoneChips", "Power", nil, function(n) return n .. " stone cuts left, almost instant" end },
	}
	-- The catalogue's carried supplies (used with UseSupply) and the treatments on the pick.
	local tabIcons = {}
	for _, tab in Materials.tabs do tabIcons[tab.id] = tab.icon end
	for _, key in Materials.supplyOrder do
		local item = Materials.supplies[key]
		if item.max then
			table.insert(supplies, { item.name, "Supply" .. key, tabIcons[item.tab], { "UseSupply", key },
				function(n) return n .. " packed · " .. item.detail end, Materials.useCaptions[item.use], key })
		elseif item.charges then
			table.insert(supplies, { item.name, "Charge" .. key, tabIcons[item.tab], nil, function(n) return n .. " ores left · " .. item.detail end })
		end
	end
	local supplyRows = {}
	for _, supply in supplies do
		local entry = self:row(list, supply[1], { rgb(134, 214, 255), rgb(47, 130, 230) }, supply[3])
		local action = supply[4]
		if type(action) == "table" then
			entry.use[1].Activated:Connect(function() self.net.Action:FireServer(action[1], action[2]) end)
		elseif action then
			entry.use[1].Activated:Connect(function() self.net.Action:FireServer(action) end)
		end
		entry.supply = supply
		table.insert(supplyRows, entry)
	end
	local empty = words(page, "", 0, 140, 764, 60, 20)
	empty.TextWrapped = true
	table.insert(self.updates, function()
		local col = self:col()
		local items, y = col.items or {}, 0
		for _, entry in rows do
			local n = items[entry.item.id] or 0
			entry.row.Visible = n > 0
			if n > 0 then
				entry.row.Position = UDim2.fromOffset(0, y)
				y += 80
				entry.count.Text = "×" .. n
				local caption = if entry.item.kind == "geode" then "Open" else "Drink"
				set(entry.use[1], entry.use[2], entry.use[3], caption, green, true)
			end
		end
		for _, entry in supplyRows do
			local n = self.player:GetAttribute(entry.supply[2]) or 0
			-- A shaft anchor that is set stays listed, to go back down to, even with none left to set.
			local anchored = entry.supply[7] == "Anchor" and self.player:GetAttribute("AnchorSet") == true
			entry.row.Visible = n > 0 or anchored
			if n > 0 or anchored then
				entry.row.Position = UDim2.fromOffset(0, y)
				y += 80
				entry.count.Text = if anchored and n == 0 then "set" else "×" .. n
				entry.detail.Text = entry.supply[5](n)
				local usable = entry.supply[4] ~= nil
				local caption = if anchored then "Go to anchor" else entry.supply[6] or "Use in mine"
				set(entry.use[1], entry.use[2], entry.use[3], if usable then caption else "Active", if usable then green else grey, usable)
			end
		end
		list.CanvasSize = UDim2.fromOffset(0, y)
		empty.Text = if y == 0 then "Nothing here yet. Crates, tonics and field supplies show up here." else ""
	end)
	local _ = Skills
end

function Panel:buildTitles()
	local list = Card.scroller(self.pages.Titles, "Titles", 0, 0, 764, 358)
	-- The pass titles lead the list in their own colours; the level ranks follow.
	local order = {}
	for i, title in E.ranks do
		if title.pass then table.insert(order, i) end
	end
	for i, title in E.ranks do
		if not title.pass then table.insert(order, i) end
	end
	for place, i in order do
		local title = E.ranks[i]
		local entry = self:row(list, if title.pass then "✦ " .. title.name .. " ✦" else title.name,
			if title.pass then { rgb(150, 255, 240), rgb(52, 150, 214) } else { rgb(255, 230, 128), rgb(243, 165, 26) }, "Achievements")
		entry.row.Position = UDim2.fromOffset(0, (place - 1) * 80)
		entry.detail.Text = if title.pass then "Exclusive · comes with the All Passes Bundle" else "Unlocks at level " .. title.level
		entry.use[1].Activated:Connect(function() self.net.Action:FireServer("Title", i) end)
		table.insert(self.updates, function()
			local owned = E.titleOwned(i, self.player:GetAttribute("Level") or 1, E.passSet(self.player:GetAttribute("Passes")))
			local equipped = (self.player:GetAttribute("EquippedTitle") or 1) == i
			entry.count.Text = ""
			set(entry.use[1], entry.use[2], entry.use[3],
				if equipped then "Equipped ✓" elseif owned then "Equip" elseif title.pass then "Bundle only" else "Locked",
				if equipped then grey elseif owned then green else grey, owned and not equipped)
		end)
	end
	list.CanvasSize = UDim2.fromOffset(0, #E.ranks * 80)
end

function Panel:open(key)
	local tab = if self.pages[key] then key else "Items"
	self.page, self.tab = key, tab
	for name, page in self.pages do page.Visible = name == tab end
	Card.paintTabs(self.paints, tab)
	local card = self.card
	card:setIcon(({ Items = "Inventory", MiningTrails = "Power", PlayerFX = "Trail", Bags = "Inventory", Titles = "Achievements" })[tab])
	card.headerPaint.Color = ColorSequence.new(orange[1], orange[2])
	card.heading.Text = headings[tab]
	self:refresh()
end

function Panel:refresh()
	local col = self:col()
	local worn = {}
	for _, kind in { "trail", "ribbon", "aura" } do
		local entry = C.find(kind, col[kind] or "")
		if entry then table.insert(worn, entry.name) end
	end
	self.card.sub.Text = if #worn > 0 then "Wearing: " .. table.concat(worn, ", ") else "Nothing worn yet"
	for _, update in self.updates do update() end
	for _, grid in self.grids do grid:refresh() end
end

return Panel
