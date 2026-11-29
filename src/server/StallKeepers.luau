-- Stall keepers: a figure behind each counter, wearing the avatar of a chosen Roblox user. The
-- avatars come from Roblox when the server starts, so a keeper appears a moment after the island
-- does, and a stall whose avatar can't be fetched is simply left without one. A keeper is scenery:
-- it stands still, can't be bumped into and never gets in the way of a prompt.
local Players = game:GetService("Players")
local Keepers = {}

-- By station (MineSite's keys): whose avatar, and how far along the counter from its middle they
-- stand, so the goods on it don't hide them.
-- `owner` means the game's owner, whose id the server passes in.
Keepers.stalls = {
	Sell = { user = 2883466488, along = 3.7 }, -- beside the stack of ingots
	Shop = { owner = true, along = -0.9 }, -- between the forge and the anvil
	Jobs = { user = 1516848827, along = 0 },
	Store = { user = 1520793448, along = 0 },
	Supplies = { user = 8819836, along = 0 },
	Book = { user = 2975677651, along = 0 },
}
-- The stall floor is this far under the middle of the countertop, and the keeper stands this far
-- behind it (map/places.py: the counter is 3 studs in front of the stall's middle).
Keepers.floorUnderCounter, Keepers.behindCounter = 2.78, 2.5
-- A keeper's head is at least this far over the countertop: a shorter one stands on a step.
Keepers.headOverCounter = 1.2
local idle = { [Enum.HumanoidRigType.R15] = "rbxassetid://507766388", [Enum.HumanoidRigType.R6] = "rbxassetid://180435571" }

-- Where a keeper's feet go in `stall` (a stall's model), facing the customer.
function Keepers.spot(stall, along)
	local top = stall:FindFirstChild("Countertop")
	if not top then return nil end
	return top.CFrame * CFrame.new(along or 0, -Keepers.floorUnderCounter, -Keepers.behindCounter) * CFrame.Angles(0, math.pi, 0)
end

-- Stands `rig` (a character model) in `stall`: feet on the floor behind the counter, frozen, out of
-- the way of everything. Returns the rig, or nil if the stall or the rig isn't whole.
function Keepers.stand(rig, stall, along)
	local spot = Keepers.spot(stall, along)
	local root = rig:FindFirstChild("HumanoidRootPart")
	local human = rig:FindFirstChildOfClass("Humanoid")
	if not spot or not root or not human then return nil end
	rig.Name = "Stall keeper"
	rig.PrimaryPart = root
	for _, part in rig:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		end
	end
	root.Anchored = true
	human.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	human.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	-- Into the world first: a figure's limbs only settle on its joints once it is there.
	rig.Parent = stall
	rig:PivotTo(spot)
	-- Whatever the avatar's build, its lowest limb goes on the floor (hats and the like don't count).
	local lowest = math.huge
	for _, part in rig:GetChildren() do
		if part:IsA("BasePart") then lowest = math.min(lowest, part.Position.Y - part.Size.Y / 2) end
	end
	local lift = spot.Position.Y - lowest
	-- A short keeper gets a step to stand on, so the counter doesn't hide their face.
	local head, top = rig:FindFirstChild("Head"), stall:FindFirstChild("Countertop")
	local step
	if head and top then
		local over = head.Position.Y + lift - (top.Position.Y + top.Size.Y / 2)
		if over < Keepers.headOverCounter then
			local rise = Keepers.headOverCounter - over
			step = Instance.new("Part")
			step.Name, step.Size, step.Color, step.Material = "Keeper's step", Vector3.new(2.6, rise, 2.6), Color3.fromRGB(160, 104, 60), Enum.Material.Wood
			step.CFrame = spot * CFrame.new(0, rise / 2, 0)
			step.Anchored, step.CanCollide, step.CanTouch, step.CanQuery = true, false, false, false
			lift += rise
		end
	end
	rig:PivotTo(rig:GetPivot() + Vector3.yAxis * lift)
	-- The step joins the figure once it has been lifted onto it.
	if step then step.Parent = rig end
	local animation = Instance.new("Animation")
	animation.AnimationId = idle[human.RigType] or idle[Enum.HumanoidRigType.R15]
	local animator = human:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = human
	local ok, track = pcall(animator.LoadAnimation, animator, animation)
	if ok and track then
		track.Looped = true
		track:Play()
	end
	return rig
end

-- `stations` maps a station key to its ProximityPrompt (the stall is the prompt's pad's parent).
-- Fetches each avatar in the background, trying a few times, and stands it in its stall.
function Keepers.start(stations, ownerId)
	for key, entry in Keepers.stalls do
		local prompt = stations[key]
		local stall = prompt and prompt.Parent and prompt.Parent.Parent
		local user = if entry.owner then ownerId else entry.user
		if stall and user then
			task.spawn(function()
				for attempt = 1, 4 do
					local ok, rig = pcall(Players.CreateHumanoidModelFromUserId, Players, user)
					if ok and rig then
						Keepers.stand(rig, stall, entry.along)
						return
					end
					task.wait(10 * attempt)
				end
				warn("No avatar for the " .. key .. " stall keeper (user " .. user .. ")")
			end)
		end
	end
end

return Keepers
