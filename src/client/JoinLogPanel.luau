-- The owner's Join log: everyone who has joined, newest first, with their @username, when they first
-- and last joined and how many times (server/JoinLog keeps it and decides who may read it).
-- Opened by /joins in chat or Ctrl+Shift+J; nobody else ever builds this panel.
local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local W = require(script.Parent.Widgets)
local Card = require(script.Parent.WideCard)
local Panel = {}
Panel.__index = Panel
local rgb = Color3.fromRGB
local width, height, rowHeight = 760, 520, 34
-- Player, first joined, last joined, visits: where each column starts and how wide it is.
local columns = { { 14, 290 }, { 310, 160 }, { 476, 160 }, { 642, 70 } }

local function when(ms)
	if not ms or ms <= 0 then return "unknown" end
	return os.date("%d %b %Y, %H:%M", ms // 1000)
end
Panel.when = when

-- "@name" and, when it differs, the display name after it.
function Panel.who(row)
	local text = "@" .. row.name
	if row.display and row.display ~= "" and row.display ~= row.name then
		text ..= "  (" .. row.display .. ")"
	end
	return text
end

function Panel.new(hud, remote)
	local self = setmetatable({ hud = hud, remote = remote, rows = {} }, Panel)
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.IgnoreGuiInset = "Join log", false, 45, true
	gui.ZIndexBehavior, gui.Enabled = Enum.ZIndexBehavior.Sibling, false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	self.gui = gui
	local shade = Instance.new("TextButton")
	shade.Name, shade.Text, shade.AutoButtonColor, shade.Modal = "Shade", "", false, true
	shade.Size, shade.BackgroundColor3, shade.BackgroundTransparency = UDim2.fromScale(1, 1), W.ink, 0.35
	shade.Parent = gui
	hud:addPopup(gui, function() self:close() end)
	local card = W.frame(gui, "Card", 0, 0, width, height, W.white, 20)
	card.Active = true
	W.anchor(card, 0.5, 0.5, UDim2.fromScale(0.5, 0.5))
	W.enamelPanel(card, rgb(58, 54, 104), rgb(34, 32, 66), 20)
	self.scale = W.scale(card)
	local heading = W.title(card, "Join log", 20, 10, 300, 36, 30, W.white, true)
	W.navyText(heading, 3)
	self.total = W.text(card, "", 20, 44, 500, 22, 16, rgb(220, 220, 240), true)
	self.total.Name = "Total"
	local close = W.closeButton(card, width - 62, 10, 48)
	close.Activated:Connect(function() self:close() end)
	for i, title in { "Player", "First joined", "Last joined", "Visits" } do
		local label = W.text(card, title, columns[i][1] + 14, 74, columns[i][2], 20, 15, W.gold, true)
		label.Name = title
	end
	self.list = Card.scroller(card, "Players", 14, 98, width - 28, height - 98 - 74)
	self.status = W.text(card, "", 20, height - 68, width - 40, 20, 15, rgb(220, 220, 240), true)
	self.status.Name = "Status"
	self.newest = W.button(card, "Newest", 20, height - 46, 110, 36, rgb(48, 118, 222), "Newest", "Select")
	self.older = W.button(card, "Older", 140, height - 46, 110, 36, rgb(48, 118, 222), "Older", "Select")
	self.import = W.button(card, "Import", width - 290, height - 46, 270, 36, rgb(110, 70, 200), "Import earlier players", "Select")
	self.newest.Activated:Connect(function() self:ask(nil) end)
	self.older.Activated:Connect(function()
		if self.page and self.page.older then self:ask(self.page.older) end
	end)
	self.import.Activated:Connect(function()
		if self.importing then return end
		self.importing = true
		self.status.Text = "Looking through the saves for players from before the log…"
		self.import.Interactable = false
		remote:FireServer("import")
	end)
	return self
end

function Panel:ask(before)
	self.status.Text = "Loading…"
	self.remote:FireServer("page", before)
end

function Panel:close()
	self.gui.Enabled = false
end

function Panel:show(page)
	self.page = page
	local area = workspace.CurrentCamera.ViewportSize
	self.scale.Scale = math.clamp(math.min(area.X / (width + 40), area.Y / (height + 40)), 0.4, 1.3)
	for _, row in self.rows do row:Destroy() end
	table.clear(self.rows)
	for i, entry in page.rows do
		local row = W.frame(self.list, "Player " .. entry.id, 0, (i - 1) * rowHeight, width - 44, rowHeight - 4, rgb(72, 68, 124), 8)
		row.BackgroundTransparency = if i % 2 == 0 then 0.55 else 0.25
		local cells = {
			Panel.who(entry),
			when(entry.first),
			when(entry.last),
			if entry.imported and entry.visits == 0 then "–" else tostring(entry.visits),
		}
		for column, text in cells do
			local label = W.text(row, text, columns[column][1], 0, columns[column][2], rowHeight - 4, 15, W.white, true)
			label.TextTruncate = Enum.TextTruncate.AtEnd
		end
		self.rows[i] = row
	end
	self.list.CanvasSize = UDim2.fromOffset(0, #page.rows * rowHeight)
	self.list.CanvasPosition = Vector2.zero
	self.total.Text = if page.failed then "The log could not be read. Try again in a moment."
		else string.format("%d %s, newest first", page.total, if page.total == 1 then "player has joined" else "players have joined")
	if not self.importing then self.status.Text = if page.newest then "" else "Older joins" end
	self.older.Visible = page.older ~= nil
	self.newest.Visible = not page.newest
	self.gui.Enabled = true
end

function Panel:receive(kind, a, b, c)
	if kind == "page" then
		self:show(a)
	elseif kind == "importing" then
		self.status.Text = string.format("Checked %d saves, added %d…", a, b)
	elseif kind == "imported" then
		self.importing = false
		self.import.Interactable = true
		self.status.Text = if a == nil then "An import is already running on this server."
			elseif c == false then string.format("Stopped after adding %d of %d saves checked. Press Import again to carry on.", a, b)
			elseif a == 0 then string.format("Nobody new: all %d saves are already in the log.", b)
			else string.format("Added %d earlier player%s (%d saves checked).", a, if a == 1 then "" else "s", b)
	end
end

-- Listens for the log (it only ever arrives for the owner) and builds the panel when it first does.
function Panel.start(hud, net)
	task.spawn(function()
		local remote = net:WaitForChild("JoinLog", 30)
		if not remote then return end
		local panel
		remote.OnClientEvent:Connect(function(kind, ...)
			panel = panel or Panel.new(hud, remote)
			panel:receive(kind, ...)
		end)
		Input.InputBegan:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.J and Players.LocalPlayer:GetAttribute("JoinLogViewer")
				and Input:IsKeyDown(Enum.KeyCode.LeftControl) and Input:IsKeyDown(Enum.KeyCode.LeftShift)
				and not Input:GetFocusedTextBox()
			then
				remote:FireServer("page")
			end
		end)
	end)
end

return Panel
