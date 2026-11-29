-- The join log: everyone who has ever joined, for the owner to read.
--
-- Every join writes the miner's record (their @username and display name as of that join, when they
-- first and last joined, and how many times) under their user ID in the "_JoinLog" store, and their
-- last join time in the ordered "_JoinLogRecent" store, which is what lists them newest first. The
-- record store also keeps the total under "#total".
--
-- Only the owner can read it (Log.canView): type /joins in chat (or Ctrl+Shift+J) for the Join log
-- panel (client/JoinLogPanel). Miners who joined before the log existed are not in it until they
-- come back; "Import earlier players" on the panel adds them from the saves (every save is under
-- "miner_<user ID>"), with the dates Roblox recorded for the save.
--
-- An unpublished Studio test has no data stores, so there the log lives in memory for the session.
local DSS = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Config = require(game:GetService("ReplicatedStorage").Shared.GameConfig)

local Log = {}
Log.pageSize = 20
Log.totalKey = "#total"
-- Seconds between imported players, so an import never starves the saves of their data store budget.
Log.importPause = 0.5

-- The stores, real or stand-ins with the same few methods (the tests pass their own to Log.use).
local stores
local function memoryStores()
	local function plain()
		local data = {}
		return {
			data = data,
			GetAsync = function(_, key) return data[key] end,
			SetAsync = function(_, key, value) data[key] = value end,
			UpdateAsync = function(_, key, change)
				local value = change(data[key])
				if value ~= nil then data[key] = value end
				return value
			end,
		}
	end
	local recent = plain()
	function recent:GetSortedAsync(ascending, size, least, most)
		local entries = {}
		for key, value in self.data do
			if (not least or value >= least) and (not most or value <= most) then
				table.insert(entries, { key = key, value = value })
			end
		end
		table.sort(entries, function(a, b)
			if a.value ~= b.value then return (a.value < b.value) == ascending end
			return a.key < b.key
		end)
		local page = table.move(entries, 1, math.min(size, #entries), 1, {})
		return { GetCurrentPage = function() return page end }
	end
	local saves = plain()
	function saves:ListKeysAsync()
		return { IsFinished = true, GetCurrentPage = function() return {} end }
	end
	return { records = plain(), recent = recent, saves = saves }
end
local function open()
	if stores then return stores end
	if RunService:IsStudio() and game.GameId == 0 then
		stores = memoryStores()
	else
		local scope = if RunService:IsStudio() then "studio" else "live"
		stores = {
			records = DSS:GetDataStore(Config.StoreName .. "_JoinLog", scope),
			recent = DSS:GetOrderedDataStore(Config.StoreName .. "_JoinLogRecent", scope),
			saves = DSS:GetDataStore(Config.StoreName, scope),
		}
	end
	return stores
end
function Log.use(replacement)
	stores = replacement
end
Log.memoryStores = memoryStores

local function now()
	return DateTime.now().UnixTimestampMillis
end

-- Writes this join. `player` needs UserId, Name and DisplayName; `at` is the time in milliseconds.
function Log.record(player, at)
	local s = open()
	at = at or now()
	local key = tostring(player.UserId)
	local first = false
	s.records:UpdateAsync(key, function(old)
		first = old == nil
		local record = old or { first = at, visits = 0 }
		record.name, record.display = player.Name, player.DisplayName
		record.last, record.visits = at, (record.visits or 0) + 1
		return record
	end)
	s.recent:SetAsync(key, at)
	if first then
		s.records:UpdateAsync(Log.totalKey, function(count) return (count or 0) + 1 end)
	end
	return first
end

-- One page, newest first: { rows, total, older }. `before` is the `older` of the page above (nil
-- for the newest page); `older` is nil on the last page.
function Log.page(before)
	local s = open()
	local most = if type(before) == "number" then before - 1 else nil
	local rows = {}
	for _, entry in s.recent:GetSortedAsync(false, Log.pageSize, nil, most):GetCurrentPage() do
		local record = s.records:GetAsync(entry.key) or {}
		table.insert(rows, {
			id = tonumber(entry.key),
			name = record.name or "?",
			display = record.display,
			first = record.first or 0,
			last = entry.value,
			visits = record.visits or 0,
			imported = record.imported == true,
		})
	end
	return {
		rows = rows,
		total = s.records:GetAsync(Log.totalKey) or 0,
		older = if #rows == Log.pageSize then rows[#rows].last else nil,
		newest = before == nil,
	}
end

-- Adds every miner with a save who is not in the log yet (they joined before it existed), with the
-- save's created and last-written times. One at a time per server; `report(seen, added)` is called
-- as it goes. Returns how many were added and how many saves it looked at.
local importing = false
function Log.import(report, nameOf)
	if importing then return nil end
	importing = true
	local s = open()
	local added, seen = 0, 0
	nameOf = nameOf or function(id) return Players:GetNameFromUserIdAsync(id) end
	local ok, problem = pcall(function()
		local pages = s.saves:ListKeysAsync("miner_", 50)
		while true do
			for _, item in pages:GetCurrentPage() do
				local id = tonumber(string.match(item.KeyName, "^miner_(%d+)$"))
				if id then
					seen += 1
					local key = tostring(id)
					if s.records:GetAsync(key) == nil then
						local _, info = s.saves:GetAsync(item.KeyName)
						local first = info and info.CreatedTime or 0
						local last = info and info.UpdatedTime or first
						local named, name = pcall(nameOf, id)
						s.records:SetAsync(key, { name = if named and name then name else "?", first = first, last = last, visits = 0, imported = true })
						s.recent:SetAsync(key, last)
						added += 1
						if Log.importPause > 0 then task.wait(Log.importPause) end
					end
					if report and seen % 10 == 0 then report(seen, added) end
				end
			end
			if pages.IsFinished then break end
			pages:AdvanceToNextPageAsync()
		end
	end)
	-- Whatever was added counts, even if the import stopped part-way (it can be run again).
	if added > 0 then
		pcall(function()
			s.records:UpdateAsync(Log.totalKey, function(count) return (count or 0) + added end)
		end)
	end
	importing = false
	if not ok then warn("Join log import stopped:", problem) end
	return added, seen, ok
end

-- The owner: whoever made the game (when a person owns it) and the IDs given to Log.start. In
-- Studio anyone testing can open it.
local viewers = {}
function Log.canView(player)
	if RunService:IsStudio() then return true end
	if viewers[player.UserId] then return true end
	return game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId
end

function Log.start(net, viewerIds)
	for _, id in viewerIds or {} do viewers[id] = true end
	local remote = Instance.new("RemoteEvent")
	remote.Name, remote.Parent = "JoinLog", net
	local function send(player, before)
		local ok, page = pcall(Log.page, before)
		if not ok then warn("Join log could not be read:", page) end
		remote:FireClient(player, "page", if ok then page else { rows = {}, total = 0, failed = true, newest = before == nil })
	end
	local busy = {}
	remote.OnServerEvent:Connect(function(player, kind, option)
		if not Log.canView(player) or busy[player] then return end
		busy[player] = true
		if kind == "page" then
			send(player, if type(option) == "number" and option == option then option else nil)
		elseif kind == "import" then
			local added, seen, finished = Log.import(function(looked, new)
				if player.Parent == Players then remote:FireClient(player, "importing", looked, new) end
			end)
			if player.Parent == Players then
				remote:FireClient(player, "imported", added, seen, finished)
				if added then send(player, nil) end
			end
		end
		task.delay(1, function() busy[player] = nil end)
	end)
	Players.PlayerRemoving:Connect(function(player) busy[player] = nil end)
	local function joined(player)
		if Log.canView(player) then player:SetAttribute("JoinLogViewer", true) end
		local ok, problem = pcall(Log.record, player)
		if not ok then warn("Join not logged for", player.UserId, problem) end
	end
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do task.spawn(joined, player) end
	-- /joins in chat. Anyone else typing it gets nothing.
	local command = Instance.new("TextChatCommand")
	command.Name, command.PrimaryAlias, command.SecondaryAlias = "Join log command", "/joins", "/joinlog"
	command.Triggered:Connect(function(source)
		local player = source and Players:GetPlayerByUserId(source.UserId)
		if player and Log.canView(player) and not busy[player] then
			busy[player] = true
			send(player, nil)
			task.delay(1, function() busy[player] = nil end)
		end
	end)
	command.Parent = game:GetService("TextChatService")
end

return Log
