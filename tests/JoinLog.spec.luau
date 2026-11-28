-- Studio CLI RunScript test. Run in the local build. All changes are in memory.
local Server = game:GetService("ServerScriptService").Server
local Log = require(Server.JoinLog)
local stores = Log.memoryStores()
Log.use(stores)
Log.importPause = 0

-- A first join makes the record and counts the player; later joins update it.
local ada = { UserId = 101, Name = "ada_lovelace", DisplayName = "Ada" }
assert(Log.record(ada, 1000) == true, "the first join is a first join")
assert(Log.record(ada, 5000) == false, "the second is not")
local record = stores.records.data["101"]
assert(record.name == "ada_lovelace" and record.display == "Ada" and record.first == 1000 and record.last == 5000 and record.visits == 2)
assert(stores.records.data[Log.totalKey] == 1 and stores.recent.data["101"] == 5000)
-- A new username on a later join replaces the old one.
Log.record({ UserId = 101, Name = "countess_ada", DisplayName = "Ada" }, 6000)
assert(stores.records.data["101"].name == "countess_ada" and stores.records.data["101"].first == 1000)
print("PASS joins are recorded with username, first and last join and visits")

-- Pages come newest first, a page at a time, and never repeat or skip anyone.
for i = 1, 45 do
	Log.record({ UserId = 1000 + i, Name = "miner" .. i, DisplayName = "Miner " .. i }, 10000 + i * 10)
end
local page = Log.page(nil)
assert(#page.rows == Log.pageSize and page.total == 46 and page.newest and page.older ~= nil)
assert(page.rows[1].name == "miner45" and page.rows[1].last == 10450 and page.rows[1].visits == 1)
local seen, pages, cursor = {}, 0, nil
repeat
	local part = Log.page(cursor)
	pages += 1
	for _, row in part.rows do
		assert(not seen[row.id], "a player appears once")
		seen[row.id] = true
	end
	cursor = part.older
until not cursor or pages > 10
local count = 0
for _ in seen do count += 1 end
assert(count == 46 and pages == 3 and seen[101], "every player is on exactly one page")
print("PASS the log pages newest first without repeats")

-- Import: players with a save but no record are added with the save's dates; the rest are left alone.
local saves = stores.saves
saves.data["miner_101"] = {}
saves.data["miner_7001"] = {}
saves.data["miner_7002"] = {}
saves.data["not_a_save"] = {}
local times = { miner_7001 = { 200, 900 }, miner_7002 = { 300, 400 } }
function saves:GetAsync(key)
	local t = times[key]
	return self.data[key], if t then { CreatedTime = t[1], UpdatedTime = t[2] } else nil
end
function saves:ListKeysAsync(prefix)
	local keys = {}
	for key in self.data do
		if string.sub(key, 1, #prefix) == prefix then table.insert(keys, { KeyName = key }) end
	end
	table.sort(keys, function(a, b) return a.KeyName < b.KeyName end)
	-- Two pages, to cover moving to the next one.
	local first, second = { keys[1] }, table.move(keys, 2, #keys, 1, {})
	local pagesObject = { IsFinished = false }
	local current = first
	function pagesObject:GetCurrentPage() return current end
	function pagesObject:AdvanceToNextPageAsync() current, self.IsFinished = second, true end
	return pagesObject
end
local names = { [7001] = "old_timer" }
local added, looked, finished = Log.import(nil, function(id) return names[id] or error("no such user") end)
assert(added == 2 and looked == 3 and finished == true, "two earlier players of three saves")
local old = stores.records.data["7001"]
assert(old.name == "old_timer" and old.first == 200 and old.last == 900 and old.imported and old.visits == 0)
assert(stores.records.data["7002"].name == "?" and stores.recent.data["7002"] == 400, "an unknown name still imports")
assert(stores.records.data["101"].visits == 3 and stores.records.data[Log.totalKey] == 48, "known players are untouched; the total grows")
local again = Log.import(nil, function() return "x" end)
assert(again == 0, "a second import adds nobody")
-- The oldest page ends with the imported players, oldest last.
local last
cursor = nil
repeat
	last = Log.page(cursor)
	cursor = last.older
until not cursor
assert(last.rows[#last.rows].id == 7002 and last.rows[#last.rows].imported and last.older == nil)
print("PASS earlier players are imported from the saves once")

-- The panel's text.
local Panel = require(game.StarterPlayer.StarterPlayerScripts.Client.JoinLogPanel)
assert(Panel.who({ name = "ada_lovelace", display = "Ada" }) == "@ada_lovelace  (Ada)")
assert(Panel.who({ name = "ada", display = "ada" }) == "@ada" and Panel.who({ name = "?" }) == "@?")
assert(Panel.when(0) == "unknown" and Panel.when(nil) == "unknown" and #Panel.when(1700000000000) > 10)
Log.use(nil)
print("JOIN_LOG_TESTS_PASSED")
