-- Footsteps on soft ground and on the mine's blocks (HarborAudio.step): a small crunch on dirt, sand
-- and grass, a dry knock on rock and a light glassy tick on ore. One plays each stride while the
-- miner walks, quicker for a faster miner up to a limit. Roblox's own footstep loop is turned down
-- on those surfaces so the two don't fight; everywhere else (boards, paving, the shop floor) it
-- plays as it always has.
local Run = game:GetService("RunService")
local Rep = game:GetService("ReplicatedStorage")
local Config, Ores = require(Rep.Shared.GameConfig), require(Rep.Shared.Ores)
local Audio = require(script.Parent.HarborAudio)

local STRIDE = 5 -- studs between steps
local QUICKEST = 0.24 -- seconds between steps, however fast the miner runs
local UNDER = 0.25 -- how much of Roblox's own footstep loop stays on these surfaces
local soft = {
	[Enum.Material.Sand] = true,
	[Enum.Material.Grass] = true,
	[Enum.Material.LeafyGrass] = true,
	[Enum.Material.Ground] = true,
	[Enum.Material.Mud] = true,
	[Enum.Material.Snow] = true,
}
local kinds = { earth = "earth", rock = "rock" }

return function(player)
	local params = RaycastParams.new()
	params.FilterType, params.RespectCanCollide = Enum.RaycastFilterType.Exclude, true
	local walked, nextLook, lastStep, kind = STRIDE / 2, 0, 0, nil
	-- Roblox's own loop, and the level it had before this script touched it.
	local loop, level

	-- What the miner is standing on: "earth", "rock", "gem" or nil for ground with no step of its own.
	local function underfoot(human, root)
		if human.FloorMaterial == Enum.Material.Air then return nil end
		params.FilterDescendantsInstances = { human.Parent }
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -(human.HipHeight + root.Size.Y / 2 + 1.5), 0), params)
		local part = hit and hit.Instance
		if part and part.Parent and part.Parent:HasTag(Config.MineBlockTag) and Ores.byName[part.Name] then
			return kinds[Audio.familyOf(part.Name)] or "gem"
		end
		return if soft[human.FloorMaterial] then "earth" else nil
	end

	Run.Heartbeat:Connect(function(dt)
		local character = player.Character
		local human = character and character:FindFirstChildOfClass("Humanoid")
		local root = human and human.RootPart
		if not root or human.Health <= 0 then
			kind = nil
			return
		end
		local now = os.clock()
		if now >= nextLook then
			nextLook = now + 0.12
			kind = underfoot(human, root)
			local running = root:FindFirstChild("Running")
			if running ~= loop then
				loop, level = running, if running and running:IsA("Sound") then running.Volume else nil
			end
			if loop and level then loop.Volume = if kind then level * UNDER else level end
		end
		-- Speed over the ground, not the move direction: that is zero for tap-to-move and scripted walks.
		local speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
		if not kind or speed < 3 or human:GetState() ~= Enum.HumanoidStateType.Running then
			-- Standing still: the first step comes soon after setting off again.
			walked = STRIDE / 2
			return
		end
		walked += speed * dt
		if walked >= STRIDE and now - lastStep >= QUICKEST then
			walked, lastStep = 0, now
			Audio.step(kind)
		end
	end)
end
