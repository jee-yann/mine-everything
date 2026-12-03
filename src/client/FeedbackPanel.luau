-- The owner's feedback reader: what miners wrote at the post beside spawn, newest first, with who,
-- when, what it's about, and their level, rebirths and depth at the time (server/Feedback keeps it,
-- filters the words and decides who may read it). Opened by /feedback in chat.
local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local W = require(script.Parent.Widgets)
local Card = require(script.Parent.WideCard)
local JoinLogPanel = require(script.Parent.JoinLogPanel)
local Panel = {}
Panel.__index = Panel
local rgb = Color3.fromRGB
local width, height = 760, 540
local kindColors = { Bug = rgb(255, 130, 130), Idea = rgb(255, 205, 90), Other = rgb(140, 200, 255) }

function Panel.new(hud, remote)
	local self = setmetatable({ hud = hud, remote = remote, rows = {} }, Panel)
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.IgnoreGuiInset = "Feedback reader", false, 45, true
	gui.ZIndexBehavior, gui.Enabled = Enum.ZIndexBehavior.Sibling, false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	self.gui = gui
	local shade = Instance.new("TextButton")
	shade.Name, shade.Text, shade.AutoButtonColor, shade.Modal = "Shade", "", false, true
	shade.Size, shade.BackgroundColor3, shade.BackgroundTransparency = UDim2.fromScale(1, 1), W.ink, 0.35
	shade.Parent = gui
	hud:addPopup(gui, function() gui.Enabled = false end)
	local card = W.frame(gui, "Card", 0, 0, width, height, W.white, 20)
	card.Active = true
	W.anchor(card, 0.5, 0.5, UDim2.fromScale(0.5, 0.5))
	W.enamelPanel(card, rgb(58, 54, 104), rgb(34, 32, 66), 20)
	self.scale = W.scale(card)
	W.navyText(W.title(card, "Feedback", 20, 10, 300, 36, 30, W.white, true), 3)
	self.total = W.text(card, "", 20, 44, 560, 22, 16, rgb(220, 220, 240), true)
	self.total.Name = "Total"
	local close = W.closeButton(card, width - 62, 10, 48)
	close.Activated:Connect(function() self.gui.Enabled = false end)
	self.list = Card.scroller(card, "Messages", 14, 76, width - 28, height - 76 - 60)
	self.newest = W.button(card, "Newest", 20, height - 48, 110, 36, rgb(48, 118, 222), "Newest", "Select")
	self.older = W.button(card, "Older", 140, height - 48, 110, 36, rgb(48, 118, 222), "Older", "Select")
	self.newest.Activated:Connect(function() remote:FireServer("page", nil) end)
	self.older.Activated:Connect(function()
		if self.page and self.page.older then remote:FireServer("page", self.page.older) end
	end)
	return self
end

-- "Lv 12 · Rebirth 2 · 340 blocks deep", from what was known when it was sent.
function Panel.context(row)
	local parts = {}
	if row.level then table.insert(parts, "Lv " .. row.level) end
	if row.rebirths and row.rebirths > 0 then table.insert(parts, "Rebirth " .. row.rebirths) end
	if row.depth then table.insert(parts, row.depth .. " blocks deep") end
	return table.concat(parts, " · ")
end

function Panel:show(page)
	self.page = page
	local area = workspace.CurrentCamera.ViewportSize
	self.scale.Scale = math.clamp(math.min(area.X / (width + 40), area.Y / (height + 40)), 0.4, 1.3)
	for _, row in self.rows do row:Destroy() end
	table.clear(self.rows)
	local y, inner = 0, width - 60
	for i, entry in page.rows do
		local words = TextService:GetTextSize(entry.text, 16, Enum.Font.BuilderSansBold, Vector2.new(inner - 24, 10000))
		local tall = 44 + math.max(20, words.Y) + 10
		local row = W.frame(self.list, "Message " .. i, 0, y, inner + 8, tall, rgb(72, 68, 124), 10)
		row.BackgroundTransparency = if i % 2 == 0 then 0.55 else 0.25
		local kind = W.title(row, string.upper(entry.kind), 12, 6, 70, 20, 15, kindColors[entry.kind] or W.white, true)
		kind.Name = "Kind"
		local who = W.text(row, JoinLogPanel.who(entry) .. "   " .. JoinLogPanel.when(entry.at), 84, 6, inner - 96, 20, 15, W.white, true)
		who.Name, who.TextTruncate = "Who", Enum.TextTruncate.AtEnd
		local about = W.text(row, Panel.context(entry), 12, 24, inner - 24, 18, 13, rgb(190, 186, 230), true)
		about.Name = "Context"
		local text = W.text(row, entry.text, 12, 44, inner - 24, words.Y + 4, 16, W.white, true)
		text.Name, text.TextWrapped, text.TextYAlignment = "Text", true, Enum.TextYAlignment.Top
		self.rows[i] = row
		y += tall + 6
	end
	self.list.CanvasSize = UDim2.fromOffset(0, y)
	self.list.CanvasPosition = Vector2.zero
	self.total.Text = if page.failed then "The feedback could not be read. Try again in a moment."
		elseif page.total == 0 then "No feedback yet."
		else string.format("%d %s, newest first", page.total, if page.total == 1 then "message" else "messages")
	self.older.Visible = page.older ~= nil
	self.newest.Visible = not page.newest
	self.gui.Enabled = true
end

return Panel
