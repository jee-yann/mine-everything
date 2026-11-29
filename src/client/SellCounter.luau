local Shared = game:GetService("ReplicatedStorage").Shared
local Ores = require(Shared.Ores)
local Rebirth = require(game:GetService("ReplicatedStorage").Shared.Rebirth)
local Purity = require(Shared.OrePurity)
local Enchants = require(Shared.Enchants)
local W, Slider = require(script.Parent.Widgets), require(script.Parent.Slider)
local Burst = require(script.Parent.Burst)
local SellCounter = {}
local stride = 124
-- The strip over the rows that says whether selling everything keeps the Enchanting Altar's ores.
local stripHeight = 46

local function makeRow(menu, ore, slot)
	local title, detail, sell = menu:row(1, ore.name, "Crystal", ore.color)
	local row = title.Parent
	row.Position, row.Size = UDim2.fromOffset(1, 1 + slot * stride), UDim2.fromOffset(447, 117)
	title.Name, title.RichText = "Stock", true
	title.Size = UDim2.fromOffset(206, 27)
	W.largest(title, 22, 13)
	detail.Name, detail.RichText = "Unit price", true
	detail.Position, detail.Size = UDim2.fromOffset(67, 27), UDim2.fromOffset(205, 35)
	sell.Name, sell.Position, sell.Size = "Sell quantity", UDim2.fromOffset(277, 8), UDim2.fromOffset(158, 51)
	W.largest(sell, 21, 13)
	local stack = W.button(row, "Select stack", 277, 66, 158, 44, W.muted, "", "Select")
	local less = W.button(row, "Fewer", 9, 66, 44, 44, W.muted, "−", "Select")
	local more = W.button(row, "More", 222, 66, 44, 44, W.muted, "+", "Select")
	local tint = ore.color:Lerp(W.white, 0.5)
	local stock, quantity, multiplier = 0, 1, 1
	local grades = {}
	local paint
	local function draw()
		local available = stock > 0
		quantity = if available then math.clamp(quantity, 1, stock) else 0
		sell.Text = if available then string.format("Sell %s %s\n+%s gold", W.goldAmount(quantity), ore.name, W.goldAmount(Purity.quote(ore, stock, grades, quantity, menu.player:GetAttribute("SkillBroker")) * multiplier)) else "Sold out"
		sell.Interactable, sell.BackgroundColor3 = available, if available then W.gold else W.muted
		stack.Text = "Select all (" .. W.goldAmount(stock) .. ")"
		stack.Interactable = quantity < stock
		less.Interactable, more.Interactable = quantity > 1, quantity < stock
		less.TextTransparency = if less.Interactable then 0 else 0.55
		more.TextTransparency = if more.Interactable then 0 else 0.55
		local low, high = Purity.range(grades)
		local gradeText = if low then (if low == high then Purity.text(low) .. " pure · " .. Purity.multiplierText(low) .. " value" else Purity.text(low) .. "–" .. Purity.text(high) .. " pure · low sells first")
			else W.unitPrice(Purity.quote(ore, stock, grades, math.min(stock, 1), menu.player:GetAttribute("SkillBroker")) * multiplier)
		detail.Text = gradeText .. "\n" .. W.goldAmount(stock - quantity) .. " left after sale"
		paint(if stock > 1 then (quantity - 1) / (stock - 1) else 0, stock > 1)
	end
	local function step(delta)
		quantity += delta
		draw()
	end
	paint = Slider.new(menu, row, UDim2.fromOffset(54, 66), UDim2.fromOffset(166, 44), tint,
		function(fraction)
			quantity = 1 + math.round(fraction * (stock - 1))
			draw()
		end, step)
	less.Activated:Connect(function() step(-1) end)
	more.Activated:Connect(function() step(1) end)
	sell.Activated:Connect(function()
		if quantity > 0 then menu.net.Action:FireServer("Sell", ore.name, quantity) end
	end)
	stack.Activated:Connect(function()
		quantity = stock
		draw()
	end)
	return row, function(count, saleMultiplier)
		if count < stock then quantity = 1 end
		stock, multiplier = count, saleMultiplier
		grades = Purity.decode(menu.player:GetAttribute("Grades" .. ore.name))
		title.Text = ore.name .. "  " .. W.colored("×" .. W.goldAmount(count), tint) .. " in pack"
		draw()
	end
end

function SellCounter.build(menu)
	local rows, order = {}, {}
	local empty = W.text(menu.list, "Your pack is empty", 0, 8, 447, 45, 18, W.muted)
	-- Ores that give Essence at the Enchanting Altar: selling the whole pack keeps them, or not. The
	-- same switch is on the Enchanting card. A stack sold by its own button always sells.
	local strip = W.frame(menu.list, "Altar ores", 1, 1, 447, stripHeight - 6, W.card, 10)
	W.rowPanel(strip, W.violet)
	strip.Visible = false
	local note = W.text(strip, "", 12, 0, 296, stripHeight - 6, 15, W.white, true)
	note.Name, note.RichText = "Note", true
	W.largest(note, 15, 11)
	W.outlineText(note, 1)
	local keep = W.button(strip, "Keep", 316, 5, 121, 30, W.green, "", "Select")
	keep.TextSize = 15
	keep.Activated:Connect(function()
		local keeping = menu.player:GetAttribute("KeepAltarOres") ~= false
		menu.net.Action:FireServer("Preference", "KeepAltarOres", not keeping)
	end)
	table.insert(menu.updates, function()
		local player = menu.player
		local multiplier = Rebirth.saleMultiplier(player)
		local value, blocks = (player:GetAttribute("BagValue") or 0) * multiplier, 0
		local moving = Burst.allowed(player)
		-- What the altar would take, and what it is worth here.
		local keeping = player:GetAttribute("KeepAltarOres") ~= false
		local altarOres, altarValue = 0, 0
		for name in Enchants.essence do
			local count = player:GetAttribute("Held" .. name) or 0
			if count > 0 then
				altarOres += count
				altarValue += Purity.quote(Ores.byName[name], count, Purity.decode(player:GetAttribute("Grades" .. name)), count,
					player:GetAttribute("SkillBroker")) * multiplier
			end
		end
		local top = if altarOres > 0 then stripHeight else 0
		strip.Visible = altarOres > 0
		note.Text = string.format("Sell all %s your %d altar ore%s", if keeping then W.colored("keeps", W.green) else W.colored("sells", W.gold),
			altarOres, if altarOres == 1 then "" else "s")
		keep.Text = if keeping then "Keeping" else "Selling"
		keep.BackgroundColor3 = if keeping then W.green else W.gold
		if keeping then value = math.max(0, value - altarValue) end
		for _, ore in Ores.list do
			local count = player:GetAttribute("Held" .. ore.name) or 0
			local entry = rows[ore.name]
			if count > 0 and not entry then
				-- New stacks go at the end, so the others stay where they are.
				local row, update = makeRow(menu, ore, #order)
				row.Position = UDim2.fromOffset(1, 1 + top + #order * stride)
				entry = { row = row, update = update }
				rows[ore.name] = entry
				table.insert(order, entry)
			end
			if entry then
				entry.update(count, multiplier)
				if count == 0 then
					-- Sold out: it slides away and the stacks below move up.
					rows[ore.name] = nil
					table.remove(order, table.find(order, entry))
					local row = entry.row
					row.Interactable = false
					if moving then
						W.tween(row, 0.28, { Position = row.Position + UDim2.fromOffset(-470, 0) }).Completed:Once(function() row:Destroy() end)
					else
						row:Destroy()
					end
				end
			end
			blocks += count
		end
		for i, entry in order do
			local goal = UDim2.fromOffset(1, 1 + top + (i - 1) * stride)
			if entry.row.Position ~= goal then
				if moving then W.tween(entry.row, 0.3, { Position = goal }) else entry.row.Position = goal end
			end
		end
		local slots = #order
		-- Just what it pays, in gold, on a green button (so the gold reads).
		menu.sellAll.RichText = true
		menu.sellAll.Text = if value > 0 then "Sell all  " .. W.colored("+" .. W.goldAmount(value) .. " G", W.gold) else "Sell all"
		menu.sellAll.Interactable, menu.sellAll.BackgroundColor3 = value > 0, if value > 0 then W.green else W.muted
		empty.Visible, empty.Position = slots == 0, UDim2.fromOffset(0, top + slots * stride + 8)
		menu.list.CanvasSize = UDim2.fromOffset(0, top + slots * stride + (if empty.Visible then 61 else 0))
	end)
	return 0
end

return SellCounter
