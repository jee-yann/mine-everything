-- Long falls down a shaft. A miner never falls faster than FallGuard.terminal studs a second, so they
-- can't pass through the floor at the bottom and end up outside the dug mine (the server then puts
-- anyone there back on the surface). A drop of FallGuard.knockStuds or more knocks them over where
-- they land: a small bounce and a tumble, and they can't stand for FallGuard.downSeconds (short, so
-- the joke doesn't get old by the fourth shaft).
local RunService = game:GetService("RunService")
local Fling = require(script.Parent.TrollFling)

local FallGuard = {}
FallGuard.terminal = 110
FallGuard.knockStuds = 200
FallGuard.downSeconds = 1.5
-- A move this far in one frame is a teleport (a trip up or down), not a fall.
local teleportStuds = 40

function FallGuard.start(player)
	local state = Enum.HumanoidStateType
	local function watch(char)
		local human = char:WaitForChild("Humanoid", 20)
		local root = char:WaitForChild("HumanoidRootPart", 20)
		if not human or not root then return end
		local peak, lastY
		local step = RunService.Heartbeat:Connect(function()
			if not root.Parent then return end
			local v = root.AssemblyLinearVelocity
			if v.Y < -FallGuard.terminal then
				root.AssemblyLinearVelocity = Vector3.new(v.X, -FallGuard.terminal, v.Z)
			end
			local y = root.Position.Y
			if lastY and math.abs(y - lastY) > teleportStuds then
				peak = nil -- moved by a script: whatever fall was under way doesn't count
			end
			lastY = y
			if peak then peak = math.max(peak, y) end
		end)
		local changed = human.StateChanged:Connect(function(_, new)
			if new == state.Freefall then
				peak = peak or root.Position.Y
			elseif new == state.Landed or new == state.Running or new == state.Swimming then
				local drop = if peak then peak - root.Position.Y else 0
				peak = nil
				if drop >= FallGuard.knockStuds and human.Health > 0 then
					local side = math.random() * math.pi * 2
					Fling.knockDown(Vector3.new(math.cos(side) * 5, 10, math.sin(side) * 5), 8, FallGuard.downSeconds)
				end
			end
		end)
		char.AncestryChanged:Connect(function()
			if char.Parent then return end
			step:Disconnect()
			changed:Disconnect()
		end)
	end
	if player.Character then task.spawn(watch, player.Character) end
	player.CharacterAdded:Connect(watch)
end

return FallGuard
