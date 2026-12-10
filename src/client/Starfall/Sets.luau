-- The film's sets: the cove as it was (CoveChronicle), today's cove for the replay and the broadcast
-- (CoveReplay), the cast (CoveCast), the moonlit shelves, the fault rocks and the pressure bloom.
-- Together they are about 17,000 parts, more than twice the whole island, and the film plays only
-- from Settings. So they wait in ServerStorage.FilmSets (src/film) and the server sends a copy to a
-- miner only when that miner plays the film ("FilmSets" action), into a "Film sets" holder in their
-- PlayerGui, which replicates to them alone. When the film ends the client asks the server to take
-- it away again ("FilmSetsDone"), so the parts don't stay in a phone's memory for the rest of the visit.
-- Studio edit-mode runs (tests/Origins.spec.luau, the film's Studio preview) read ServerStorage directly.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local Sets = {}
Sets.holderName = "Film sets"

local whole: Instance? = nil
local function holder(): Instance?
	local stored = ServerStorage:FindFirstChild("FilmSets")
	if stored then return stored end
	if whole and whole.Parent then return whole end
	local player = Players.LocalPlayer
	local gui = player and player:FindFirstChildOfClass("PlayerGui")
	local box = gui and gui:FindFirstChild(Sets.holderName)
	-- The server stamps how many instances it sent: the holder is whole once they have all arrived.
	if box and #box:GetDescendants() >= (box:GetAttribute("Count") or math.huge) then
		whole = box
		return box
	end
	return nil
end

function Sets.ready(): boolean
	return holder() ~= nil
end

-- One set by name. Only call it once Sets.load has returned true (or in an edit-mode run).
function Sets.get(name: string): any
	local box = holder()
	assert(box, "the film's sets have not arrived")
	return box:FindFirstChild(name) or error("no film set " .. name)
end

-- Asks the server for the sets and waits for them, up to `seconds` or until `cancelled()` says
-- stop. True once they are all here.
function Sets.load(net: Instance, seconds: number?, cancelled: (() -> boolean)?): boolean
	if holder() then return true end
	-- Asked again every few seconds: the server sends a copy at most once every 20 seconds.
	local deadline, askedAt = os.clock() + (seconds or 30), -math.huge
	while os.clock() < deadline and not (cancelled and cancelled()) do
		if holder() then return true end
		if os.clock() - askedAt > 5 then
			askedAt = os.clock();
			(net :: any).Action:FireServer("FilmSets")
		end
		task.wait(0.1)
	end
	return false
end

-- The film is over: the server drops this miner's copy (nothing to do in an edit-mode run).
function Sets.release(net: Instance)
	if ServerStorage:FindFirstChild("FilmSets") then return end
	(net :: any).Action:FireServer("FilmSetsDone")
end

return Sets
