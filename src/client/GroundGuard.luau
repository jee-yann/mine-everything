-- No falls through ground that hasn't loaded. Breaking into a cave builds hundreds of blocks on the
-- server at once (its walls, floor, crystals and spires), and on a phone they can take seconds to
-- arrive. Miners who dropped into a new cave fell straight through its missing floor, into rock the
-- server hadn't opened, and were sent back up to the surface.
--
-- A miner falling in the mine with nothing at all under them on this client (within the streaming
-- radius) is held where they are for a moment and the server is asked what's below (server/
-- MiningService, Ground). It opens the cave round them at once and answers with the first solid cell
-- under them and round them; any not here yet gets a stand-in (Client.StandIns), and they drop onto
-- it. The real blocks take the stand-ins' places as they arrive.
local Run = game:GetService("RunService")
local Tags = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.GameConfig)
local StandIns = require(script.Parent.StandIns)

local Guard = {}
-- How far down (studs) a falling miner must see nothing to be held: the streaming radius that is
-- always loaded round them (default.project.json StreamingMinRadius), so a long fall down a shaft
-- whose bottom has loaded is never held.
Guard.look = 128
-- How far down (studs) ground that has loaded lets a falling miner fall on while the server answers:
-- the radius the game asks to have streamed in (StreamingTargetRadius).
Guard.far = 384
-- The longest a miner is held waiting for the server's answer (seconds).
Guard.hold = 2.5
-- How long a stand-in put under a miner waits for its real block before it may go (seconds), while
-- nobody stands near it.
Guard.keep = 20

local function trace(...)
	if game:GetService("ReplicatedStorage"):GetAttribute("MiningTrace") then
		print("MINING_TRACE", string.format("%.2f", os.clock()), ...)
	end
end

function Guard.start(player, origin, net)
	local remote = net:WaitForChild("Ground", 30)
	if not remote then return end
	local folder = Tags:GetTagged(Config.MineBlockTag)[1]
	while not folder do
		Tags:GetInstanceAddedSignal(Config.MineBlockTag):Wait()
		folder = Tags:GetTagged(Config.MineBlockTag)[1]
	end
	local params = RaycastParams.new()
	params.FilterType, params.FilterDescendantsInstances = Enum.RaycastFilterType.Include, { folder }
	local asked, askedAt, held, nextId = nil, 0, nil, 0
	-- Where the miner was when this fall was asked about: one answer covers a fall down one column, so
	-- it isn't asked again until they land or drift off sideways.
	local askedFrom
	local function release()
		if held then
			held.Anchored = false
			held = nil
		end
		asked = nil
	end
	remote.OnClientEvent:Connect(function(id, cells)
		if id ~= asked then return end
		local placed = 0
		-- Only ground under their feet: never rock round or inside the miner (a cell the server hasn't
		-- cut yet may be where they stand on this screen).
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local feet = if root then root.Position.Y - 2.5 else -math.huge
		-- Each column's floors come top down: the first one that is rock on this screen too (shown, or
		-- not known to be air or broken here) is its ground.
		local grounded = {}
		if type(cells) == "table" then
			for _, center in cells do
				if typeof(center) ~= "Vector3" or center.Y + Config.Cell / 2 > feet + 0.5 then continue end
				local column = Vector3.new(center.X, 0, center.Z)
				if grounded[column] then continue end
				if StandIns.blockAt(folder, center) then
					grounded[column] = true
					continue
				end
				local rock = StandIns.place(folder, center, StandIns.look(folder, center), 2 ^ Enum.NormalId.Top.Value)
				if rock then
					grounded[column] = true
					placed += 1
					trace("ground stand-in", center)
					StandIns.expire(rock, Guard.keep, player)
				end
			end
		end
		trace("ground answer", type(cells) == "table" and #cells or 0, "cells,", placed, "stood in")
		release()
	end)
	Run.Heartbeat:Connect(function()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if asked and (held ~= nil and held ~= root or os.clock() - askedAt > Guard.hold) then
			trace("ground hold timed out")
			release()
		end
		if asked or not root then return end
		local human = char:FindFirstChildOfClass("Humanoid")
		if not human or human.Health <= 0 or root.Anchored then return end
		if human.FloorMaterial ~= Enum.Material.Air then
			askedFrom = nil
			return
		end
		local at = root.Position - origin
		if at.Y > Config.FloorY - Config.Cell or not Config.inMine(at) then return end
		if root.AssemblyLinearVelocity.Y > -4 then return end
		if askedFrom and ((root.Position - askedFrom) * Vector3.new(1, 0, 1)).Magnitude < Config.Cell * 1.5 then return end
		if workspace:Raycast(root.Position, Vector3.new(0, -Guard.look, 0), params) then return end
		-- Ground further down has loaded (a long shaft): they fall on while the answer comes, in time to
		-- stand rock in any closer floor that hasn't. Nothing at all below: they wait for it.
		local far = workspace:Raycast(root.Position, Vector3.new(0, -Guard.far, 0), params) ~= nil
		nextId += 1
		asked, askedAt, askedFrom = nextId, os.clock(), root.Position
		if not far then
			held = root
			root.Anchored = true
		end
		trace("ground asked", root.Position, if far then "falling on" else "held")
		remote:FireServer(asked, root.Position)
	end)
end

return Guard
