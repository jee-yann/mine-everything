-- Feedback: the post in the Arrival court, beside spawn, where any miner can write to the developer.
--
-- The post (Feedback.build) stands just off the walk from spawn to the mine: seen on arrival, never
-- in the way. Its prompt opens Roblox's own feedback dialog on the miner's screen
-- (client/FeedbackForm), and what they send is read in Creator Hub: the game's dashboard,
-- Audience > Feedback (Roblox allows one a day per player per game).
--
-- When that dialog can't open, the game's own form stands in: what it's about (a bug, an idea or
-- something else) and up to Feedback.maxLength characters, one every Feedback.every seconds and
-- Feedback.perVisit in a visit. Those are kept here, under "<time>-<user ID>" in the "_Feedback"
-- store with the miner's level, rebirths and depth, listed newest first by "_FeedbackRecent" (the
-- record store keeps the total under "#total"). Only the owner reads them (JoinLog.canView): /feedback
-- in chat (client/FeedbackPanel), passed through Roblox's text filter first. Creator Hub's Data
-- stores manager shows them too.
--
-- An unpublished Studio test has no data stores, so there they live in memory for the session.
local DSS = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local Config = require(game:GetService("ReplicatedStorage").Shared.GameConfig)
local JoinLog = require(script.Parent.JoinLog)

local Feedback = {}
Feedback.maxLength = 500
Feedback.minLength = 3
Feedback.every = 60
Feedback.perVisit = 5
Feedback.pageSize = 15
Feedback.totalKey = "#total"
Feedback.kinds = { "Bug", "Idea", "Other" }
local kindSet = { Bug = true, Idea = true, Other = true }

local stores
local function open()
	if stores then return stores end
	if RunService:IsStudio() and game.GameId == 0 then
		local memory = JoinLog.memoryStores()
		stores = { entries = memory.records, recent = memory.recent }
	else
		local scope = if RunService:IsStudio() then "studio" else "live"
		stores = {
			entries = DSS:GetDataStore(Config.StoreName .. "_Feedback", scope),
			recent = DSS:GetOrderedDataStore(Config.StoreName .. "_FeedbackRecent", scope),
		}
	end
	return stores
end
function Feedback.use(replacement)
	stores = replacement
end

-- The words as kept: trimmed, at most two blank lines in a row, cut to maxLength characters (never
-- through the middle of one). nil when there's too little left to be a message.
function Feedback.clean(text)
	if type(text) ~= "string" or not utf8.len(text) then return nil end
	text = string.gsub(text, "\r", "")
	text = string.gsub(text, "[ \t]+\n", "\n")
	text = string.gsub(text, "\n\n\n+", "\n\n")
	text = string.match(text, "^%s*(.-)%s*$")
	local length = utf8.len(text)
	if length > Feedback.maxLength then
		text = string.sub(text, 1, utf8.offset(text, Feedback.maxLength + 1) - 1)
	end
	if utf8.len(text) < Feedback.minLength then return nil end
	return text
end

local sent = {} -- user ID -> { last = time, count = n } for this server
-- Keeps one message from `player` (UserId, Name, DisplayName). `context` is { level, rebirths,
-- depth }; `at` the time in milliseconds. Returns true, or false and why not.
function Feedback.submit(player, kind, text, context, at)
	if not kindSet[kind] then return false, "Choose what it's about" end
	text = Feedback.clean(text)
	if not text then return false, "Write a little more first" end
	at = at or DateTime.now().UnixTimestampMillis
	local mine = sent[player.UserId] or { last = -math.huge, count = 0 }
	if mine.count >= Feedback.perVisit then return false, "Thanks! That's plenty for one visit" end
	local wait = math.ceil(Feedback.every - (at - mine.last) / 1000)
	if wait > 0 then return false, string.format("You can send more in %d s", wait) end
	local s = open()
	local key = string.format("%d-%d", at, player.UserId)
	context = context or {}
	s.entries:SetAsync(key, {
		id = player.UserId, name = player.Name, display = player.DisplayName, kind = kind, text = text, at = at,
		level = context.level, rebirths = context.rebirths, depth = context.depth, version = game.PlaceVersion,
	})
	s.recent:SetAsync(key, at)
	s.entries:UpdateAsync(Feedback.totalKey, function(count) return (count or 0) + 1 end)
	mine.last, mine.count = at, mine.count + 1
	sent[player.UserId] = mine
	return true
end
function Feedback.forget(userId)
	sent[userId] = nil
end

-- The words as `viewer` may see them: Roblox's filter, from the author to the reader. Studio's
-- own tests have no filter, and show the words as written.
local function filtered(text, fromId, viewerId)
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, fromId, Enum.TextFilterContext.PublicChat):GetNonChatStringForUserAsync(viewerId)
	end)
	if ok then return result end
	if RunService:IsStudio() then return text end
	return "(this message couldn't be checked by Roblox's filter just now)"
end
Feedback.filter = filtered

-- One page for `viewerId`, newest first: { rows, total, older, newest }. `before` is the `older` of
-- the page above (nil for the newest).
function Feedback.page(before, viewerId)
	local s = open()
	local most = if type(before) == "number" then before - 1 else nil
	local rows = {}
	for _, item in s.recent:GetSortedAsync(false, Feedback.pageSize, nil, most):GetCurrentPage() do
		local entry = s.entries:GetAsync(item.key)
		if type(entry) == "table" then
			table.insert(rows, {
				id = entry.id, name = entry.name or "?", display = entry.display, kind = entry.kind or "Other",
				text = Feedback.filter(entry.text or "", entry.id, viewerId), at = item.value,
				level = entry.level, rebirths = entry.rebirths, depth = entry.depth,
			})
		end
	end
	return {
		rows = rows,
		total = s.entries:GetAsync(Feedback.totalKey) or 0,
		older = if #rows == Feedback.pageSize then rows[#rows].at else nil,
		newest = before == nil,
	}
end

-- The post: a navy board lettered FEEDBACK between two timber legs (beside it, never across the
-- words), a timber cap over both, and a blocky gold speech bubble on top. Built like the island: plain
-- plastic with studs on top, in the plaza's sign colours. It stands at `at` (on the ground), facing
-- `toward`.
function Feedback.build(parent, at, toward)
	local model = Instance.new("Model")
	model.Name = "Feedback post"
	local facing = CFrame.lookAt(at, Vector3.new(toward.X, at.Y, toward.Z))
	local function part(name, size, offset, color)
		local p = Instance.new("Part")
		p.Name, p.Anchored, p.Size, p.Color = name, true, size, color
		p.Material = Enum.Material.Plastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Studs, Enum.SurfaceType.Smooth
		p.CFrame = facing * offset
		p.Parent = model
		return p
	end
	local wood, frame, board, gold = Color3.fromRGB(124, 77, 44), Color3.fromRGB(160, 104, 60), Color3.fromRGB(46, 59, 107), Color3.fromRGB(255, 192, 46)
	-- The board is 6 wide: the legs stand just outside it.
	part("Leg", Vector3.new(1, 6.2, 1), CFrame.new(-3.8, 3.1, 0), wood)
	part("Leg", Vector3.new(1, 6.2, 1), CFrame.new(3.8, 3.1, 0), wood)
	part("Board frame", Vector3.new(6.6, 3.6, 0.6), CFrame.new(0, 4.4, 0), frame).CanCollide = false
	local face = part("Board", Vector3.new(6, 3, 0.8), CFrame.new(0, 4.4, 0), board)
	face.CanCollide = false
	part("Cap", Vector3.new(9, 0.6, 1.4), CFrame.new(0, 6.5, 0), wood).CanCollide = false
	-- The speech bubble: a gold block with three white dots on each face and a step for its tail.
	part("Bubble", Vector3.new(3, 1.8, 1), CFrame.new(0.4, 8.3, 0), gold).CanCollide = false
	part("Bubble tail", Vector3.new(0.8, 0.6, 1), CFrame.new(-0.7, 7.1, 0), gold).CanCollide = false
	for k = -1, 1 do
		part("Bubble dot", Vector3.new(0.4, 0.4, 1.1), CFrame.new(0.4 + k * 0.8, 8.3, 0), Color3.new(1, 1, 1)).CanCollide = false
	end
	for _, side in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name, gui.Face, gui.LightInfluence = "Lettering", side, 0
		gui.SizingMode, gui.PixelsPerStud = Enum.SurfaceGuiSizingMode.PixelsPerStud, 40
		local title = Instance.new("TextLabel")
		title.Name, title.BackgroundTransparency, title.Font = "Title", 1, Enum.Font.FredokaOne
		title.Text, title.TextColor3, title.TextScaled = "FEEDBACK", gold, true
		title.Size, title.Position = UDim2.fromScale(0.9, 0.5), UDim2.fromScale(0.05, 0.08)
		title.Parent = gui
		local line = title:Clone()
		line.Name, line.Text, line.TextColor3 = "Line", "Tell us what you think!", Color3.new(1, 1, 1)
		line.Size, line.Position = UDim2.fromScale(0.9, 0.28), UDim2.fromScale(0.05, 0.62)
		line.Parent = gui
		gui.Parent = face
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name, prompt.ActionText, prompt.ObjectText = "Feedback", "Write feedback", "Feedback post"
	prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 0, 9, false
	prompt.Parent = face
	model.PrimaryPart = face
	model.Parent = parent
	return model, prompt
end

-- What a miner is up to when they write: their level, rebirths and deepest descent.
local function contextOf(player)
	local stats = player:FindFirstChild("leaderstats")
	local depth = stats and stats:FindFirstChild("Depth")
	return { level = player:GetAttribute("Level"), rebirths = player:GetAttribute("Rebirths"), depth = depth and depth.Value }
end

-- `spawn` is the spawn pad (the post stands beside it, in the same model).
function Feedback.start(net, spawn)
	local remote = Instance.new("RemoteEvent")
	remote.Name, remote.Parent = "FeedbackPost", net
	-- Beside spawn, a little to the left of the walk to the mine, turned toward the spawn dial.
	local spot = spawn.Position + Vector3.new(-17, 0, 4)
	local down = workspace:Raycast(spot + Vector3.yAxis * 20, -Vector3.yAxis * 60)
	if down then spot = down.Position end
	local _, prompt = Feedback.build(spawn.Parent, spot, spawn.Position)
	prompt.Triggered:Connect(function(player)
		remote:FireClient(player, "open")
	end)
	local busy = {}
	local function sendPage(player, before)
		local ok, page = pcall(Feedback.page, before, player.UserId)
		if not ok then warn("Feedback could not be read:", page) end
		remote:FireClient(player, "page", if ok then page else { rows = {}, total = 0, failed = true, newest = before == nil })
	end
	remote.OnServerEvent:Connect(function(player, kind, a, b)
		if busy[player] then return end
		busy[player] = true
		if kind == "send" then
			local ok, result, why = pcall(Feedback.submit, player, a, b, contextOf(player))
			if not ok then warn("Feedback not kept:", result) end
			remote:FireClient(player, "sent", ok and result, if ok then why else "Couldn't send just now. Try again in a moment")
		elseif kind == "page" and JoinLog.canView(player) then
			sendPage(player, if type(a) == "number" and a == a then a else nil)
		end
		task.delay(1, function() busy[player] = nil end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		Feedback.forget(player.UserId)
	end)
	local command = Instance.new("TextChatCommand")
	command.Name, command.PrimaryAlias = "Feedback command", "/feedback"
	command.Triggered:Connect(function(source)
		local player = source and Players:GetPlayerByUserId(source.UserId)
		if player and JoinLog.canView(player) and not busy[player] then
			busy[player] = true
			sendPage(player, nil)
			task.delay(1, function() busy[player] = nil end)
		end
	end)
	command.Parent = game:GetService("TextChatService")
	return remote
end

return Feedback
