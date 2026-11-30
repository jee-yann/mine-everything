-- Studio CLI RunScript test of server/Feedback. Run in the local build. All changes are in memory.
local Server = game:GetService("ServerScriptService").Server
local Feedback = require(Server.Feedback)
local JoinLog = require(Server.JoinLog)
local memory = JoinLog.memoryStores()
local stores = { entries = memory.records, recent = memory.recent }
Feedback.use(stores)
Feedback.filter = function(text) return text end

-- Words are trimmed, long gaps closed up, and cut at the limit without breaking a character.
assert(Feedback.clean("  hi there  \n\n\n\n\nok  ") == "hi there\n\nok")
assert(Feedback.clean("  ") == nil and Feedback.clean("ab") == nil and Feedback.clean(nil) == nil and Feedback.clean(42) == nil)
local long = Feedback.clean(string.rep("é", Feedback.maxLength + 50))
assert(utf8.len(long) == Feedback.maxLength, "cut at the limit")
print("PASS feedback is trimmed and kept to the length limit")

-- A message is kept with who sent it, what it's about and where they were.
local ada = { UserId = 101, Name = "ada_lovelace", DisplayName = "Ada" }
assert(not Feedback.submit(ada, "Rant", "the mine is great", nil, 1000), "only the three kinds")
assert(not Feedback.submit(ada, "Idea", " a ", nil, 1000), "too short")
assert(Feedback.submit(ada, "Idea", "More lamps in the deep layers please", { level = 12, rebirths = 2, depth = 340 }, 1000))
local key = "1000-101"
local entry = memory.records.data[key]
assert(entry and entry.kind == "Idea" and entry.text == "More lamps in the deep layers please" and entry.name == "ada_lovelace")
assert(entry.level == 12 and entry.rebirths == 2 and entry.depth == 340 and memory.recent.data[key] == 1000)
assert(memory.records.data[Feedback.totalKey] == 1)
-- One a minute, and a few in a visit.
local ok, why = Feedback.submit(ada, "Bug", "another one straight away", nil, 20000)
assert(not ok and string.find(why, "41 s"), why)
for i = 1, Feedback.perVisit - 1 do
	assert(Feedback.submit(ada, "Bug", "message number " .. i, nil, 1000 + i * Feedback.every * 1000))
end
ok, why = Feedback.submit(ada, "Bug", "one too many", nil, 1000 + 99 * Feedback.every * 1000)
assert(not ok and string.find(why, "plenty"), why)
Feedback.forget(101)
assert(Feedback.submit(ada, "Other", "back again on a new visit", nil, 1000 + 100 * Feedback.every * 1000))
assert(memory.records.data[Feedback.totalKey] == Feedback.perVisit + 1)
print("PASS feedback is kept with its sender and context, one a minute and five a visit")

-- The reader: newest first, a page at a time, every message once.
for i = 1, 30 do
	Feedback.submit({ UserId = 2000 + i, Name = "miner" .. i, DisplayName = "Miner " .. i }, "Bug", "bug report " .. i, nil, 10 ^ 7 + i)
end
local page = Feedback.page(nil, 1)
assert(#page.rows == Feedback.pageSize and page.newest and page.older and page.rows[1].text == "bug report 30")
local seen, cursor, pages = 0, nil, 0
repeat
	local part = Feedback.page(cursor, 1)
	pages += 1
	seen += #part.rows
	cursor = part.older
until not cursor
assert(seen == 30 + Feedback.perVisit + 1 and pages == 3, seen .. " in " .. pages)
-- The words go through the filter for whoever reads them.
Feedback.filter = function(text, from, viewer) return string.format("%s|%d|%d", text, from, viewer) end
assert(Feedback.page(nil, 7).rows[1].text == "bug report 30|2030|7")
print("PASS the reader pages feedback newest first, filtered for the reader")

-- The post: a prompt on a lettered board, standing where it's put.
local post, prompt = Feedback.build(workspace, Vector3.new(10, 0, 0), Vector3.new(0, 0, 0))
assert(prompt:IsA("ProximityPrompt") and prompt.ActionText == "Write feedback" and prompt.HoldDuration == 0)
assert(post.Board:FindFirstChild("Lettering").Title.Text == "FEEDBACK")
assert((post.Board.Position - Vector3.new(10, 4.4, 0)).Magnitude < 0.5, tostring(post.Board.Position))
post:Destroy()
print("PASS the feedback post is built with its prompt")
print("FEEDBACK_TESTS_PASSED")
