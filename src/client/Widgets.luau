local TweenService = game:GetService("TweenService")
local Audio = require(script.Parent.HarborAudio)
local Rebirth = require(game:GetService("ReplicatedStorage").Shared.Rebirth)
local Purity = require(game:GetService("ReplicatedStorage").Shared.OrePurity)
local W = {}
local rgb = Color3.fromRGB
W.ink, W.panel, W.card, W.line = rgb(18, 24, 44), rgb(30, 41, 65), rgb(48, 61, 89), rgb(77, 95, 127)
W.white, W.muted, W.gold, W.aqua, W.green =
	rgb(255, 253, 245), rgb(206, 220, 234), rgb(255, 209, 76), rgb(88, 224, 252), rgb(110, 236, 150)
W.pink, W.violet, W.orange = rgb(255, 128, 191), rgb(186, 149, 255), rgb(255, 165, 90)
W.rebirth = rgb(255, 128, 140)
W.ruby, W.ocean, W.grape = rgb(183, 63, 48), rgb(9, 115, 150), rgb(121, 66, 177)
local off = UDim2.fromOffset
function W.round(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius, c.Parent = UDim.new(0, r), obj
end
function W.stroke(obj, color, width)
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode, s.Color, s.Thickness, s.Parent = Enum.ApplyStrokeMode.Border, color, width, obj
	return s
end
function W.gradient(obj, top, bottom, angle)
	local g = Instance.new("UIGradient")
	g.Color, g.Rotation, g.Parent = ColorSequence.new(top, bottom), angle or 90, obj
	return g
end
function W.frame(parent, name, x, y, w, h, color, r)
	local f = Instance.new("Frame")
	f.Name, f.Position, f.Size, f.BackgroundColor3, f.BorderSizePixel = name, off(x, y), off(w, h), color, 0
	if r then
		W.round(f, r)
	end
	f.Parent = parent
	return f
end
function W.fadeGroup(parent, name, width, height)
	local group = Instance.new("CanvasGroup")
	group.Name, group.Size = name, off(width, height)
	group.BackgroundTransparency, group.BorderSizePixel, group.Parent = 1, 0, parent
	return group
end
function W.text(parent, value, x, y, w, h, size, color, left)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency, l.Text, l.TextSize, l.Font, l.TextColor3 =
		1, value, size, Enum.Font.BuilderSansBold, color
	l.TextXAlignment = if left then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	l.Position, l.Size, l.Parent = off(x, y), off(w, h), parent
	return l
end
-- The largest size from `most` down to `least` at which the text fits its box. Text scaling in a
-- scaled menu comes out far smaller than its limit, so the size is worked out here instead.
function W.largest(label, most, least)
	local Text = game:GetService("TextService")
	label.TextScaled, label.TextWrapped = false, true
	local function fit()
		local box = label.Size
		local bare = string.gsub(label.Text, "<[^>]->", "")
		for size = most, least, -1 do
			label.TextSize = size
			local need = Text:GetTextSize(bare, size, label.Font, Vector2.new(box.X.Offset - 8, 10000))
			if need.Y + 2 <= box.Y.Offset then break end
		end
	end
	label:GetPropertyChangedSignal("Text"):Connect(fit)
	label:GetPropertyChangedSignal("Size"):Connect(fit)
	label:GetPropertyChangedSignal("Font"):Connect(fit)
	fit()
end
-- Shows the first of `options` (after `prefix`) that fits on one line of `label`, else the last.
function W.fitText(label, options, prefix)
	prefix = prefix or ""
	local bounds = Vector2.new(10000, label.Size.Y.Offset)
	for _, option in options do
		local text = prefix .. option
		local size = game:GetService("TextService"):GetTextSize(text, label.TextSize, label.Font, bounds)
		if size.X <= label.Size.X.Offset then
			label.Text = text
			return text
		end
	end
	label.Text = prefix .. options[#options]
	return label.Text
end
-- `text` cut to fit `width` pixels on one line, as many of its first letters as fit then "...".
-- For labels whose own truncation can't be trusted (rich text), and to keep a badge after a name.
function W.clip(text, size, font, width)
	local Text = game:GetService("TextService")
	local function wide(s)
		return Text:GetTextSize(s, size, font, Vector2.new(10000, 1000)).X
	end
	if wide(text) <= width then return text end
	local ok, chars = pcall(function()
		local list = {}
		for _, code in utf8.codes(text) do table.insert(list, utf8.char(code)) end
		return list
	end)
	if not ok then return text end
	for n = #chars - 1, 1, -1 do
		local cut = string.gsub(table.concat(chars, "", 1, n), "%s+$", "") .. "..."
		if wide(cut) <= width then return cut end
	end
	return (chars[1] or "") .. "..."
end
-- Shows that `list` (a ScrollingFrame placed and sized in offsets) scrolls: a dark groove under its
-- scroll bar, and while there is more below, its bottom `fade` pixels fade into `color` with `label`
-- on them. Neither shows when everything fits. Neither takes input, so the list scrolls through them.
-- Returns the update, for a list whose canvas is set before it is shown.
function W.scrollCue(list, color, label, textSize, fade)
	local parent = list.Parent
	local track = W.frame(parent, list.Name .. " track", 0, 0, 0, 0, W.navy, math.max(1, math.ceil(list.ScrollBarThickness / 2)))
	track.BackgroundTransparency = 0.4
	local more = W.frame(parent, list.Name .. " more below", 0, 0, 0, 0, color)
	local paint = Instance.new("UIGradient")
	paint.Rotation, paint.Transparency, paint.Parent = 90, NumberSequence.new(1, 0.04), more
	local hint = W.title(more, label, 0, 0, 0, 0, textSize, W.white)
	hint.Size, hint.TextYAlignment = UDim2.new(1, 0, 1, -2), Enum.TextYAlignment.Bottom
	W.outlineText(hint, 2)
	list.ZIndex, track.ZIndex, more.ZIndex = 2, 1, 3
	for _, piece in { track, more, hint } do piece.Active = false end
	local function update()
		local p, s, bar = list.Position, list.Size, list.ScrollBarThickness
		local window, canvas = s.Y.Offset, list.CanvasSize.Y.Offset
		local tall = math.min(fade, window)
		track.Position, track.Size = UDim2.fromOffset(p.X.Offset + s.X.Offset - bar, p.Y.Offset), UDim2.fromOffset(bar, window)
		more.Position = UDim2.fromOffset(p.X.Offset, p.Y.Offset + window - tall)
		more.Size = UDim2.fromOffset(math.max(0, s.X.Offset - bar - 4), tall)
		track.Visible = list.Visible and canvas > window + 1
		more.Visible = track.Visible and canvas - window - list.CanvasPosition.Y > 4
	end
	for _, key in { "CanvasPosition", "CanvasSize", "Size", "Position", "Visible" } do
		list:GetPropertyChangedSignal(key):Connect(update)
	end
	update()
	return update
end
function W.title(parent, value, x, y, w, h, size, color, left)
	local l = W.text(parent, value, x, y, w, h, size, color, left)
	l.Font = Enum.Font.FredokaOne
	return l
end
function W.enamel(obj, top, bottom)
	obj.BackgroundColor3 = Color3.new(1, 1, 1)
	return W.gradient(obj, top, bottom, 34)
end
W.navy = rgb(41, 38, 74)
-- A tile face: thick navy edge, gradient and a pale inner rim.
function W.enamelPanel(obj, top, bottom, radius)
	obj.BackgroundColor3, obj.BackgroundTransparency = Color3.new(1, 1, 1), 0
	if not obj:FindFirstChildOfClass("UICorner") then W.round(obj, radius) end
	local edge = W.stroke(obj, W.navy, 4)
	local paint = W.gradient(obj, top, bottom, 90)
	local rim = W.frame(obj, "Rim", 3, 3, 0, 0, W.white, math.max(1, radius - 3))
	rim.Size, rim.BackgroundTransparency = UDim2.new(1, -6, 1, -6), 1
	W.stroke(rim, W.white, 2).Transparency = 0.66
	return paint, edge
end
-- A listing in a menu card: the card's slate, lit by the listing's colour.
function W.rowPanel(obj, color)
	obj.BackgroundColor3 = Color3.new(1, 1, 1)
	local h, s = color:ToHSV()
	s = if s < 0.08 then s else math.clamp(s * 1.15, 0.5, 0.8)
	local paint = W.gradient(obj, Color3.fromHSV(h, s, 0.68), Color3.fromHSV(h, s, 0.46), 90)
	local rim = W.frame(obj, "Rim", 2, 2, 0, 0, W.white, 9)
	rim.Size, rim.BackgroundTransparency = UDim2.new(1, -4, 1, -4), 1
	W.stroke(rim, color:Lerp(W.white, 0.4), 2).Transparency = 0.6
	return paint
end
function W.navyText(label, thickness)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode, stroke.Color, stroke.Thickness = Enum.ApplyStrokeMode.Contextual, W.navy, thickness
	stroke.LineJoinMode, stroke.Parent = Enum.LineJoinMode.Round, label
	return stroke
end
function W.outlineText(label, thickness)
	if thickness then
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode, stroke.Color, stroke.Thickness = Enum.ApplyStrokeMode.Contextual, W.ink, thickness
		stroke.Parent = label
	else
		label.TextStrokeColor3, label.TextStrokeTransparency = W.ink, 0.15
	end
end
-- Roblox applies only one UIScale per object, so a button keeps exactly one ("Interaction scale").
-- Hover and press drive `press`; any other scale the code wants on the button (a click pop, a
-- pulse, a heartbeat) comes from W.scale, which files it under "Extra scales" and multiplies it in.
local function animateButton(button)
	local scale = Instance.new("UIScale")
	scale.Name, scale.Parent = "Interaction scale", button
	local press = Instance.new("NumberValue")
	press.Name, press.Value, press.Parent = "Press", 1, scale
	local extras = Instance.new("Folder")
	extras.Name, extras.Parent = "Extra scales", button
	local function apply()
		local total = press.Value
		for _, extra in extras:GetChildren() do
			if extra:IsA("UIScale") then total *= extra.Scale end
		end
		scale.Scale = total
	end
	press.Changed:Connect(apply)
	extras.ChildAdded:Connect(function(extra)
		if extra:IsA("UIScale") then
			extra:GetPropertyChangedSignal("Scale"):Connect(apply)
			apply()
		end
	end)
	extras.ChildRemoved:Connect(apply)
	local isClose = button.Name == "Close"
	local restingColor = button.BackgroundColor3
	local over, pressed, focused, tween = false, false, false, nil
	local function update()
		local enabled = button.Interactable and game.Players.LocalPlayer:GetAttribute("MenuMotion") ~= false
		local highlighted = over or focused
		if isClose then
			button.BackgroundColor3 = if highlighted
					and button.Interactable
					and not pressed
				then restingColor:Lerp(W.white, 0.08)
				else restingColor
		end
		local hover = button:GetAttribute("HoverScale") or 1.045
		local target = if not enabled then 1 elseif pressed then 0.94 elseif highlighted and not isClose then hover else 1
		if tween then
			tween:Cancel()
		end
		tween = W.tween(press, if pressed then 0.07 else 0.13, { Value = target })
	end
	button.MouseEnter:Connect(function()
		over = true
		update()
	end)
	button.MouseLeave:Connect(function()
		over, pressed = false, false
		update()
	end)
	button.SelectionGained:Connect(function()
		focused = true
		update()
	end)
	button.SelectionLost:Connect(function()
		focused, pressed = false, false
		update()
	end)
	button.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.ButtonA
		then
			pressed = true
			update()
		end
	end)
	button.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.ButtonA
		then
			pressed = false
			update()
		end
	end)
	button:GetPropertyChangedSignal("Interactable"):Connect(update)
end

function W.dot(parent, x, y)
	local dot = W.frame(parent, "Notification", 0, 0, 12, 12, Color3.fromRGB(255, 68, 82), 6)
	dot.Position, dot.ZIndex = UDim2.new(1, x, 0, y), 3
	W.stroke(dot, W.ink, 1.6)
	dot.Visible = false
	return dot
end
function W.pointBadge(parent, x, y)
	local count = W.title(parent, "", 0, 0, 26, 19, 14, W.ink)
	count.Name, count.ZIndex, count.Visible = "Skill points", 3, false
	W.anchor(count, 1, 0, UDim2.new(1, x, 0, y))
	count.BackgroundTransparency, count.BackgroundColor3, count.TextScaled = 0, W.gold, true
	W.round(count, 9)
	W.stroke(count, W.ink, 1.8)
	local font = Instance.new("UITextSizeConstraint")
	font.MinTextSize, font.MaxTextSize, font.Parent = 8, 14, count
	return count
end
function W.clearButton(parent, name, x, y, w, h, cue)
	local b = Instance.new("TextButton")
	b.Name, b.Text, b.BackgroundTransparency = name, "", 1
	b.Position, b.Size, b.Parent = off(x, y), off(w, h), parent
	animateButton(b)
	Audio.bind(b, cue)
	return b
end
function W.button(parent, name, x, y, w, h, tint, label, cue)
	local b = Instance.new("TextButton")
	b.Name, b.Position, b.Size, b.BackgroundColor3, b.BorderSizePixel = name, off(x, y), off(w, h), tint, 0
	b.Text, b.TextColor3, b.TextSize, b.Font = label, W.white, 17, Enum.Font.FredokaOne
	W.round(b, 10)
	W.stroke(b, W.navy, 3)
	W.navyText(b, 2.2)
	W.gradient(b, Color3.new(1, 1, 1), rgb(196, 188, 214), 90)
	-- Sized from the button, not fixed at its first width: phones shrink some buttons after they're
	-- built, and a fixed line then ran past both ends.
	local gleam = W.frame(b, "Enamel highlight", 8, 2, 0, 2, W.white, 1)
	gleam.Size, gleam.BackgroundTransparency = UDim2.new(1, -16, 0, 2), 0.48
	b.Parent = parent
	animateButton(b)
	Audio.bind(b, cue)
	return b
end
function W.closeButton(parent, x, y, size)
	local button = W.button(parent, "Close", x, y, size, size, rgb(225, 64, 76), "×", "Close")
	-- Roblox releases first-person mouse capture while a modal button is visible.
	-- The normal camera takes the pointer back when the panel is hidden.
	button.Modal = true
	button.AutoButtonColor = false
	button.TextColor3, button.TextSize = W.white, 40
	local gleam = button["Enamel highlight"]
	gleam.AnchorPoint, gleam.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 4)
	gleam.Size, gleam.BackgroundTransparency = UDim2.new(0.32, 0, 0, 2), 0.68
	return button
end
function W.scale(obj)
	local s = Instance.new("UIScale")
	-- On an animated button this is multiplied into its one interaction scale (see animateButton).
	s.Parent = obj:FindFirstChild("Extra scales") or obj
	return s
end
function W.anchor(obj, x, y, pos)
	obj.AnchorPoint, obj.Position = Vector2.new(x, y), pos
end
function W.tween(obj, d, props)
	local t = TweenService:Create(obj, TweenInfo.new(d, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	t:Play()
	return t
end
function W.goldAmount(n)
	local grouped = string.format("%.0f", n):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return grouped
end
-- A short whole number: 950, 12.4k, 1.2M. Gold never shows decimals.
function W.number(n)
	if n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	end
	if n >= 10000 then
		return string.format("%.1fk", n / 1000)
	end
	return tostring(math.floor(n + 0.5))
end
-- A countdown: 4:05, or 1:02:09 from an hour.
function W.clock(seconds)
	seconds = math.max(0, math.ceil(seconds))
	local h, m, s = seconds // 3600, seconds // 60 % 60, seconds % 60
	return if h > 0 then string.format("%d:%02d:%02d", h, m, s) else string.format("%d:%02d", m, s)
end
function W.colored(text, color)
	return string.format('<font color="#%s">%s</font>', color:ToHex(), text)
end
-- A Robux price: the Robux icon and the amount, centred in `parent`. Returns the holder and its label.
W.robuxImage = "rbxasset://textures/ui/common/robux.png"
function W.robux(parent, amount, size, color)
	local holder = Instance.new("Frame")
	holder.Name, holder.BackgroundTransparency, holder.Size, holder.ZIndex = "Robux price", 1, UDim2.fromScale(1, 1), 4
	local layout = Instance.new("UIListLayout")
	layout.FillDirection, layout.HorizontalAlignment = Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center
	layout.VerticalAlignment, layout.Padding = Enum.VerticalAlignment.Center, UDim.new(0, math.floor(size * 0.25))
	layout.SortOrder, layout.Parent = Enum.SortOrder.LayoutOrder, holder
	-- The icon has the same dark outline as the number beside it: eight dark copies just behind it.
	local mark = Instance.new("Frame")
	mark.Name, mark.BackgroundTransparency, mark.Size, mark.LayoutOrder = "Robux", 1, UDim2.fromOffset(size, size), 1
	mark.Parent = holder
	local edge = math.max(1.5, size / 14)
	for i = 0, 7 do
		local angle = i * math.pi / 4
		local back = Instance.new("ImageLabel")
		back.Name, back.BackgroundTransparency, back.Image, back.ZIndex = "Outline", 1, W.robuxImage, 3
		back.Size, back.ImageColor3 = UDim2.fromOffset(size, size), W.navy
		back.Position = UDim2.fromOffset(math.cos(angle) * edge, math.sin(angle) * edge)
		back.Parent = mark
	end
	local icon = Instance.new("ImageLabel")
	icon.Name, icon.BackgroundTransparency, icon.Image, icon.ZIndex = "Icon", 1, W.robuxImage, 4
	icon.Size, icon.ImageColor3 = UDim2.fromOffset(size, size), color or W.white
	icon.Parent = mark
	local label = Instance.new("TextLabel")
	label.Name, label.BackgroundTransparency, label.Font, label.TextSize = "Amount", 1, Enum.Font.FredokaOne, size
	label.TextColor3, label.AutomaticSize, label.Size, label.ZIndex = color or W.white, Enum.AutomaticSize.X, UDim2.fromOffset(0, size), 4
	label.LayoutOrder, label.Text, label.RichText = 2, tostring(amount), true
	W.navyText(label, math.max(2, size / 10))
	label.Parent = holder
	holder.Parent = parent
	return holder, label
end
-- Numbers worth noticing in guide lines: gold amounts ("30 G", "1,160 G", "3/8 G") in gold, and
-- progress counts ("1/5") in aqua, green once complete. The label needs RichText on.
function W.highlight(text)
	local saved = {}
	local function keep(piece, color)
		table.insert(saved, W.colored(piece, color))
		return "\1" .. #saved .. "\1"
	end
	text = string.gsub(text, "%d[%d,]*/%d[%d,]* G%f[%A]", function(piece) return keep(piece, W.gold) end)
	text = string.gsub(text, "%d[%d,]* G%f[%A]", function(piece) return keep(piece, W.gold) end)
	text = string.gsub(text, "(%d[%d,]*)/(%d[%d,]*)", function(a, b)
		local done = (tonumber((string.gsub(a, ",", ""))) or 0) >= (tonumber((string.gsub(b, ",", ""))) or 1)
		return keep(a .. "/" .. b, if done then W.green else W.aqua)
	end)
	return (string.gsub(text, "\1(%d+)\1", function(i) return saved[tonumber(i)] end))
end

-- What a purchase or perk gives, in its colour wherever it's written: gold (2× Gold, +20% gold, Gold
-- Tonics, amounts of G) in gold, XP in aqua, mining speed, Instamine and Haste Tonics in orange,
-- movement speed and Auto Sell in green, luck in mint. Text already coloured is left alone.
local orange, green, mint = Color3.fromRGB(255, 180, 90), Color3.fromRGB(150, 255, 120), Color3.fromRGB(120, 255, 200)
local perks = {
	{ "%d+× [Gg]old", W.gold }, { "%+%d+%% gold", W.gold }, { "%+[%d,]+ gold", W.gold }, { "Gold Tonics?", W.gold },
	{ "Mining FX", orange }, { "Player FX", green },
	{ "rebirths?", Color3.fromRGB(255, 150, 190) }, { "%f[%a]gold%f[%A]", W.gold },
	{ "[%d,]+ G%f[%A]", W.gold }, { "%+%d+%% XP", W.aqua }, { "%+%d+%% mining speed", orange },
	{ "Haste Tonics?", orange }, { "Instamine", orange }, { "%+%d+%% movement speed", green }, { "Auto Sell", green },
	{ "%d+× Server Luck", mint }, { "%d+× Lucky", mint }, { "rare ore", mint }, { "Lucky Brews?", mint },
	{ "%+%d+%% backpack capacity", W.aqua }, { "[Tt]onics", Color3.fromRGB(150, 230, 255) },
}
function W.perks(text)
	local saved = {}
	local function keep(piece)
		table.insert(saved, piece)
		return "\2" .. #saved .. "\2"
	end
	text = string.gsub(text, "<font[^>]*>.-</font>", keep)
	for _, perk in perks do
		text = string.gsub(text, perk[1], function(piece) return keep(W.colored(piece, perk[2])) end)
	end
	return (string.gsub(text, "\2(%d+)\2", function(i) return saved[tonumber(i)] end))
end

-- Rich text with every rarity name and keywords like Starfall in their own colours, and perks in
-- theirs (W.perks). The label needs RichText on.
local keywords
function W.rich(text)
	keywords = keywords or require(game:GetService("ReplicatedStorage").Shared.Collectibles).keywords
	text = W.perks(text)
	return (string.gsub(text, "%a+", function(word)
		local color = keywords[word]
		return if color then W.colored(word, color) else word
	end))
end
function W.unitPrice(value)
	return W.colored(W.number(value) .. " G each", W.gold)
end
function W.possiblePrice(ore, player)
	local low, high = Purity.priceRange(ore, player:GetAttribute("SkillBroker"))
	local multiplier = Rebirth.saleMultiplier(player)
	local amount = W.number(low * multiplier)
	if low ~= high then amount ..= "–" .. W.number(high * multiplier) end
	return amount .. " G"
end
return W
