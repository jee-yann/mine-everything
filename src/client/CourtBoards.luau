-- The leaderboards behind spawn as lists that scroll, up to the top 100. The server leaves the rankings
-- on each board; everyone scrolls their own copy with the wheel, a drag or a swipe. There are no
-- buttons: the server decides what the global board ranks (its Kind attribute, levels and rebirths in
-- turn), and the podiums follow the same attribute, so they always hold the top three of the list shown.
local Http = game:GetService("HttpService")
local Input = game:GetService("UserInputService")
local W = require(script.Parent.Widgets)
local Boards = {}
local rgb = Color3.fromRGB
local width, height, rowHeight = 980, 468, 46
local medals = { W.gold, rgb(214, 224, 240), rgb(232, 158, 96) }

local function scoreText(kind, score)
	return if kind == "Rebirths" then "★" .. score else "Lv " .. score
end

local categories = { Level = "Highest level", Rebirths = "Most rebirths" }
Boards.categories = categories

-- The wheel scrolls the list under the pointer. The camera would zoom with it, so its zoom is held
-- where it is while the pointer is over a board.
local held
function Boards.holdZoom(player, on)
	if on and not held then
		local camera = workspace.CurrentCamera
		local least, most = player.CameraMinZoomDistance, player.CameraMaxZoomDistance
		local distance = math.clamp((camera.CFrame.Position - camera.Focus.Position).Magnitude, least, most)
		held = { least, most }
		player.CameraMinZoomDistance, player.CameraMaxZoomDistance = distance, distance
	elseif not on and held then
		player.CameraMaxZoomDistance, player.CameraMinZoomDistance = held[2], held[1]
		held = nil
	end
end
function Boards.zoomHeld()
	return held ~= nil
end

function Boards.build(player, key)
	local self = { rows = {}, kind = if key == "Global" then "Rebirths" else "Level" }
	local gui = Instance.new("SurfaceGui")
	gui.Name, gui.ResetOnSpawn, gui.Face = key .. " standings", false, Enum.NormalId.Front
	gui.SizingMode, gui.CanvasSize = Enum.SurfaceGuiSizingMode.FixedSize, Vector2.new(width, height)
	gui.LightInfluence, gui.MaxDistance, gui.ClipsDescendants, gui.Enabled = 0, 110, true, false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player.PlayerGui
	local back = W.frame(gui, "Board", 0, 0, width, height, W.white)
	W.enamelPanel(back, rgb(70, 66, 122), rgb(38, 36, 74), 22)
	local bar = W.frame(back, "Header", 0, 0, width, 78, W.white, 22)
	W.enamelPanel(bar, rgb(255, 230, 128), rgb(243, 165, 26), 22)
	local title = W.title(bar, if key == "Global" then "Global Miners" else "Server Miners", 28, 0, 520, 76, 50, W.white, true)
	W.navyText(title, 4)
	-- What the list ranks, where the category buttons used to be.
	local category = W.title(bar, categories[self.kind], 560, 0, width - 588, 76, 36, W.white)
	category.Name, category.TextXAlignment = "Category", Enum.TextXAlignment.Right
	W.navyText(category, 3)
	local list = Instance.new("ScrollingFrame")
	list.Name, list.Position, list.Size = "Rows", UDim2.fromOffset(18, 88), UDim2.fromOffset(width - 36, height - 100)
	list.BackgroundTransparency, list.BorderSizePixel, list.ScrollBarThickness = 1, 0, 14
	list.ScrollBarImageColor3, list.ScrollingDirection, list.Parent = W.white, Enum.ScrollingDirection.Y, back
	list.Active = true
	self.list = list
	local rowWidth = width - 36 - 22
	back.MouseEnter:Connect(function()
		if Input.MouseEnabled then Boards.holdZoom(player, true) end
	end)
	back.MouseLeave:Connect(function() Boards.holdZoom(player, false) end)
	local empty = W.title(list, "", 0, 0, rowWidth, 80, 34, W.muted)
	local shown
	local function row(i)
		local entry = self.rows[i]
		if not entry then
			local frame = W.frame(list, "Row " .. i, 0, (i - 1) * rowHeight, rowWidth, rowHeight - 5, W.navy, 10)
			entry = {
				frame = frame,
				rank = W.title(frame, "", 8, 0, 76, rowHeight - 5, 29, W.white),
				name = W.title(frame, "", 92, 0, rowWidth - 340, rowHeight - 5, 28, W.white, true),
				score = W.title(frame, "", rowWidth - 240, 0, 224, rowHeight - 5, 28, W.gold),
			}
			entry.score.TextXAlignment = Enum.TextXAlignment.Right
			entry.name.TextTruncate = Enum.TextTruncate.AtEnd
			self.rows[i] = entry
		end
		return entry
	end
	function self.refresh(force)
		local board = self.board
		-- The server's category for this board; the podiums stand for the same one.
		local kind = board and board:GetAttribute("Kind")
		if categories[kind] and kind ~= self.kind then
			self.kind, force = kind, true
			list.CanvasPosition = Vector2.zero
		end
		category.Text = categories[self.kind]
		local source = board and board:GetAttribute("Ranks" .. self.kind)
		if source == shown and not force then return end
		shown = source
		local ok, ranks = pcall(Http.JSONDecode, Http, source or "[]")
		if not ok then ranks = {} end
		for i, rank in ranks do
			local entry = row(i)
			local mine = rank.id == player.UserId
			entry.frame.Visible = true
			entry.frame.BackgroundColor3 = if mine then rgb(62, 178, 52) elseif i % 2 == 0 then rgb(52, 49, 96) else W.navy
			entry.rank.Text, entry.rank.TextColor3 = "#" .. i, medals[i] or W.white
			entry.name.Text, entry.name.TextColor3 = rank.name, medals[i] or W.white
			entry.score.Text = scoreText(self.kind, rank.score)
		end
		for i = #ranks + 1, #self.rows do
			self.rows[i].frame.Visible = false
		end
		empty.Text = if #ranks == 0 then board and board:GetAttribute("Notice") or "No records yet" else ""
		list.CanvasSize = UDim2.fromOffset(0, #ranks * rowHeight)
	end
	self.gui = gui
	return self
end

function Boards.start(player, hud)
	local boards = { Server = Boards.build(player, "Server"), Global = Boards.build(player, "Global") }
	local mouse = player:GetMouse()
	task.spawn(function()
		while true do
			local island = workspace:FindFirstChild("CitrineCove")
			local court = island and island:FindFirstChild("Miners Court", true)
			-- A pointer that left a board without saying so (the board went out of range, a menu opened)
			-- must not leave the zoom held.
			if held then
				local over = false
				for _, board in boards do
					over = over or (board.gui.Enabled and board.gui.Adornee ~= nil and mouse.Target == board.gui.Adornee)
				end
				if not over then Boards.holdZoom(player, false) end
			end
			for key, board in boards do
				local standings = court and court:FindFirstChild(key) and court[key]:FindFirstChild("Standings")
				board.board = court and court:FindFirstChild(key)
				board.gui.Adornee = standings
				board.gui.Enabled = standings ~= nil and not hud.inOpening
				if standings and standings:FindFirstChild("Lettering") then
					standings.Lettering.Enabled = hud.inOpening == true
				end
				if standings then board.refresh() end
			end
			task.wait(0.5)
		end
	end)
	return boards
end

return Boards
