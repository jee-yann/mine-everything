-- On the first trip, the mine waits while there's something to do up top. A new miner outside with ore
-- in the pack that hasn't been sold yet, or with the gold for the first upgrade they haven't bought,
-- meets an unseen wall in the mine doorway, and bumping into it says why ("Sell your rocks first") while
-- the guide's arrow points to the counter. New miners were coming up with a full pack and walking
-- straight back in, then leaving without ever selling.
-- Bumping into it also turns the camera to the counter it means (Sell, or Upgrades), the way the
-- guide does when they come up from the mine: new miners kept trying the doorway again and again.
-- The wall is only there while the miner is out in front of the doorway: it never shuts anyone in, and
-- someone walking out of the mine is past it before it appears behind them. Nothing else changes: a
-- miner who skipped the guide, or has done it, never meets it.
local Run = game:GetService("RunService")
local Config = require(game:GetService("ReplicatedStorage").Shared.GameConfig)
local rep = game:GetService("ReplicatedStorage")
local Upgrades = require(rep.Shared.Upgrades)
local W = require(script.Parent.Widgets)
local Audio = require(script.Parent.HarborAudio)
local Gate = {}
-- The doorway, from the mine's origin, as the renewal boards' wall has it (Server.MineBoards): between
-- the pit props, up to the cap beam.
Gate.size, Gate.at = Vector3.new(18.4, 11.3, 1.4), Vector3.new(0, 5.45, -1.4)
-- How far in front of the doorway's wall the miner must be (studs) for it to stand: less than the
-- mine entrance, where Surface lands them, so it's shut behind them the moment they come up.
Gate.clear = 1

-- Why the mine is shut to this miner now, or nil if it isn't.
function Gate.reason(player)
	local step = player:GetAttribute("ExpeditionStep")
	if step == "Sell" and (player:GetAttribute("Used") or 0) > 0 then
		return "Sell your rocks first", "Follow the arrow to the Sell counter"
	end
	if step == "Upgrade" then
		local _, price = Upgrades.onboardingPick(player:GetAttribute("Gold") or 0)
		if (player:GetAttribute("Gold") or 0) >= price then
			return "Buy your upgrade first", "Follow the arrow to Upgrades"
		end
	end
	return nil
end

-- `onBlocked()`: the miner was just stopped at the doorway (the camera turns to their goal then).
function Gate.start(player, origin, hud, onBlocked)
	local wall = Instance.new("Part")
	wall.Name, wall.Size, wall.CFrame = "First trip gate", Gate.size, CFrame.new(origin + Gate.at)
	wall.Anchored, wall.CanCollide, wall.CanQuery, wall.CanTouch = true, false, false, true
	wall.Transparency, wall.CastShadow = 1, false
	wall.Parent = workspace
	local saidAt = 0
	wall.Touched:Connect(function(part)
		local char = player.Character
		if not wall.CanCollide or not char or not part:IsDescendantOf(char) or os.clock() - saidAt < 3 then return end
		local title, detail = Gate.reason(player)
		if not title then return end
		saidAt = os.clock()
		Audio.denied()
		hud:notice(title, detail, W.gold)
		if onBlocked then onBlocked() end
	end)
	-- Which side of the doorway the miner is on: "out" once clearly in front of it, "in" once past it;
	-- crossing it (or pressed against the wall) keeps the side they came from.
	local side, last
	local next = 0
	Run.Heartbeat:Connect(function()
		local now = os.clock()
		if now < next then return end
		next = now + 0.15
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root then return end
		local at = root.Position - origin
		local z = at.Z
		-- Brought up out of the mine (Surface, R, a renewal): outside at once, wherever they land.
		local jumped = last ~= nil and (root.Position - last).Magnitude > 15
		last = root.Position
		if z > Gate.at.Z + Gate.size.Z / 2 + Gate.clear or (jumped and not Config.inMine(at) and z > Gate.at.Z + Gate.size.Z / 2) then
			side = "out"
		elseif z < Gate.at.Z - Gate.size.Z / 2 then
			side = "in"
		end
		local shut = side == "out" and Gate.reason(player) ~= nil
		if wall.CanCollide ~= shut then wall.CanCollide = shut end
	end)
	return wall
end

return Gate
