-- One miner in a trailer scene: a bot wearing a friend's avatar, or the player on autopilot.
--
-- Either way the mining is the game's own. A bot's cut goes through MiningService's reach,
-- line-of-sight and pick-power checks, takes the time its Workshop levels give it, removes a real
-- block from the mine and shows its break with the same Dust event any other miner's break is shown
-- with. The player's cut is sent by their own client over the game's Swing and Mine events, so the
-- server treats it exactly as if they had held the button: pack, XP, HUD and all.
local Players = game:GetService("Players")
local UserService = game:GetService("UserService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config, Upgrades = require(Shared.GameConfig), require(Shared.Upgrades)
local Skills, Rebirth, E = require(Shared.Skills), require(Shared.Rebirth), require(Shared.Expeditions)
local Server = script.Parent.Parent
local Mining, Profile = require(Server.MiningService), require(Server.Profile)
local Pickaxe, equipKit = require(Server.Pickaxe), require(Server.ProspectorKit)

local Miner = {}
Miner.__index = Miner

local up = Vector3.yAxis
local sides = { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis }
-- Roblox's stock animations, for an avatar that brings none of its own.
local stock = {
	[Enum.HumanoidRigType.R15] = { idle = "rbxassetid://507766388", run = "rbxassetid://507767714", fall = "rbxassetid://507767968" },
	[Enum.HumanoidRigType.R6] = { idle = "rbxassetid://180435571", run = "rbxassetid://180426354", fall = "rbxassetid://180436148" },
}
-- Miners stay inside the mine site (GameConfig.SiteMin and SiteMax), a little in from its edge.
local function inBounds(cell)
	return math.abs(cell.X) <= 14 and cell.Z <= -2 and cell.Z >= -26
end
local function quarterTurn(d)
	return Vector3.new(-d.Z, 0, d.X)
end
-- Whether a cell still holds rock. Row 0 and up is the open gallery. A cell the grid has never
-- looked at counts as rock.
local function solid(grid, cell)
	if cell.Y >= 0 then return false end
	local chunk, i = grid:slot(cell, false)
	return not (chunk and chunk[i] == false)
end

local function fetchAvatar(user, tries)
	for attempt = 1, tries do
		local ok, rig = pcall(Players.CreateHumanoidModelFromUserId, Players, user)
		if ok and rig then return rig, false end
		if attempt < tries then task.wait(2 * attempt) end
	end
	-- No avatar (offline, or Roblox said no): a plain figure, so the scene still plays.
	local ok, rig = pcall(Players.CreateHumanoidModelFromDescription, Players, Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	return if ok then rig else nil, true
end
local function fetchNames(user)
	local ok, infos = pcall(UserService.GetUserInfosByUserIdsAsync, UserService, { user })
	local info = ok and infos and infos[1]
	if info then return info.Username, info.DisplayName end
	local named, name = pcall(Players.GetNameFromUserIdAsync, Players, user)
	if named and name then return name, name end
	return "Miner " .. user, "Miner"
end

-- A bot. `entry` is a Cast member. Yields while Roblox sends the avatar. The bot waits off stage
-- (no parent) until a scene places it. Returns nil if no figure could be made at all.
function Miner.newBot(ctx, entry, folder, tries)
	local rig, plain = fetchAvatar(entry.user, tries or 3)
	local human = rig and rig:FindFirstChildOfClass("Humanoid")
	local root = rig and rig:FindFirstChild("HumanoidRootPart")
	if not human or not root then
		if rig then rig:Destroy() end
		return nil
	end
	local username, display = fetchNames(entry.user)
	display = entry.name or display
	rig.Name, rig.PrimaryPart, human.DisplayName = username, root, display
	-- What the game reads off a Player to dress a miner (the pick's socket, the pack's size, the
	-- title over the head), kept on the figure itself.
	local record = Instance.new("Configuration")
	record.Name = "Miner record"
	record:SetAttribute("Power", entry.power or 1)
	record:SetAttribute("Speed", entry.speed or 1)
	record:SetAttribute("Capacity", entry.pack or 1)
	record:SetAttribute("MiningXP", E.levelXP(entry.level or 1))
	record:SetAttribute("Rebirths", entry.rebirths or 0)
	record.Parent = rig
	local as = { Character = rig, Name = username, DisplayName = display, UserId = entry.user }
	function as:GetAttribute(key) return record:GetAttribute(key) end
	function as:GetAttributeChangedSignal(key) return record:GetAttributeChangedSignal(key) end
	local self = setmetatable({
		ctx = ctx, entry = entry, folder = folder, rig = rig, human = human, record = record, as = as,
		name = display, plain = plain, mined = 0, phase = 0, heading = -Vector3.zAxis, tracks = {},
		random = Random.new(), nudges = 0,
	}, Miner)
	-- An unhurried walk, a little different for each friend.
	human.WalkSpeed = entry.walk or self.random:NextNumber(9.5, 12.5)
	-- The lamp every miner carries (the server's onCharacter gives a player the same one).
	local mount, lamp = Instance.new("Attachment"), Instance.new("PointLight")
	local head = rig:FindFirstChild("Head")
	mount.Name = "Lamp mount"
	mount.Position = if head then root.CFrame:PointToObjectSpace(head.Position) else Vector3.new(0, 1.5, 0)
	lamp.Name, lamp.Color, lamp.Range, lamp.Brightness, lamp.Shadows = "Mining lamp", Color3.fromRGB(255, 236, 213), 25, 0.8, false
	lamp.Parent, mount.Parent = mount, root
	human.Running:Connect(function(speed)
		self.moving = speed > 0.75
		if human:GetState() ~= Enum.HumanoidStateType.Freefall then self:pose(if self.moving then "run" else "idle") end
	end)
	human.StateChanged:Connect(function(_, state)
		if state == Enum.HumanoidStateType.Freefall then
			self:pose("fall")
		elseif state == Enum.HumanoidStateType.Landed or state == Enum.HumanoidStateType.Running then
			self:pose(if self.moving then "run" else "idle")
		end
	end)
	return self
end

-- The player, mined for by their own client. `remote` is the stage's RemoteEvent.
function Miner.newPlayer(ctx, player, remote)
	return setmetatable({
		ctx = ctx, player = player, remote = remote, name = player.DisplayName, mined = 0, phase = 0,
		heading = -Vector3.zAxis, random = Random.new(), nudges = 0,
	}, Miner)
end

function Miner:character()
	return if self.player then self.player.Character else self.rig
end
function Miner:root()
	local character = self:character()
	return character and character.Parent and character:FindFirstChild("HumanoidRootPart")
end
-- The pick's Power, as the mining rules count it.
function Miner:power()
	if self.player then
		local session = self.ctx.sessions[self.player]
		return if session then Profile.stat(session.profile, "Power") else 0
	end
	return Upgrades.items.Power.values[self.record:GetAttribute("Power")]
end

function Miner:pose(name)
	if self.posed == name then return end
	self.posed = name
	for key, track in self.tracks do
		if key == name then track:Play(0.15) else track:Stop(0.15) end
	end
end

-- A bot's first time on stage: its tools and animations need it to be in the world.
function Miner:dress()
	if self.dressed then return end
	self.dressed = true
	local rig, human = self.rig, self.human
	local animator = human:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = human
	-- The avatar's own animation pack if it has one (its Animate script lists it), else Roblox's.
	local animate = rig:FindFirstChild("Animate")
	local fallback = stock[human.RigType] or stock[Enum.HumanoidRigType.R15]
	for key, assetId in fallback do
		local holder = animate and animate:FindFirstChild(key)
		local own = holder and holder:FindFirstChildOfClass("Animation")
		local animation = Instance.new("Animation")
		animation.AnimationId = if own and own.AnimationId ~= "" then own.AnimationId else assetId
		local ok, track = pcall(animator.LoadAnimation, animator, animation)
		if ok and track then
			track.Looped = true
			track.Priority = if key == "idle" then Enum.AnimationPriority.Idle else Enum.AnimationPriority.Movement
			self.tracks[key] = track
		end
	end
	task.spawn(equipKit, self.as, rig)
	task.spawn(Pickaxe.equip, self.as, rig)
end

-- Stands the miner with their feet at `feet`, facing along `facing`. `inMine` fits a tall avatar to
-- the mine's six-stud cells, as the game does for anyone who goes in.
function Miner:place(feet, facing, inMine)
	facing = Vector3.new(facing.X, 0, facing.Z)
	if facing.Magnitude < 0.1 then facing = -Vector3.zAxis end
	self.heading = facing.Unit
	if self.player then
		local character = self.player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root then return end
		local stand = CFrame.lookAt(feet + up * 3.2, feet + up * 3.2 + facing)
		-- A long move lands the player where their device hasn't loaded the rock yet. With nothing
		-- under them they would fall out of the mine, and the server puts anyone out there back at
		-- spawn. So they are held in place until their own device says it has the ground under
		-- that spot (the game's own trips wait for the place to load in the same way). Yields.
		root.Anchored = true
		self.ctx.mineFit(character, inMine)
		self.ctx.moveCharacter(character, stand)
		self.landed = nil
		self.remote:FireClient(self.player, "arrive", feet)
		local asked = os.clock()
		repeat task.wait(0.1) until self.landed or os.clock() - asked > 8 or not root.Parent
		if root.Parent then root.Anchored = false end
		return
	end
	local rig, root = self.rig, self.rig.PrimaryPart
	local rise = if self.human.RigType == Enum.HumanoidRigType.R15 then self.human.HipHeight + root.Size.Y / 2 else 3
	if rig:GetAttribute("SurfaceScale") then self.ctx.mineFit(rig, false) end
	rig.Parent = self.folder
	root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
	rig:PivotTo(CFrame.lookAt(feet + up * (rise + 0.2), feet + up * (rise + 0.2) + facing))
	-- The server moves a bot. Left alone, Roblox would hand its physics to the nearest player.
	pcall(function() root:SetNetworkOwner(nil) end)
	self:dress()
	if inMine then self.ctx.mineFit(rig, true) end
	self.posed = nil
	self:pose("idle")
end

-- Takes a bot off stage, or lets go of the player.
function Miner:leave()
	self:stop()
	if self.rig then
		self.rig:SetAttribute("MiningSwing", nil)
		self.rig.Parent = nil
	end
end

function Miner:stop()
	self.run = nil
	if self.player then
		self.remote:FireClient(self.player, "stop")
	elseif self.rig then
		self.rig:SetAttribute("MiningSwing", nil)
	end
end

-- The cell the miner is standing in (row 0 for anywhere on the gallery floor), and their root.
function Miner:cell()
	local root = self:root()
	if not root then return nil end
	local cell = self.ctx.world.grid:cellAt(root.Position)
	return Vector3.new(cell.X, math.min(cell.Y, 0), cell.Z), root
end

function Miner:face(point)
	local root = self:root()
	if not root then return end
	local flat = Vector3.new(point.X, root.Position.Y, point.Z)
	if (flat - root.Position).Magnitude < 0.6 then return end
	if self.player then
		self.remote:FireClient(self.player, "face", flat)
	else
		-- A step toward it. A Roblox character turns to face the way it walks, so this squares
		-- the miner up to the rock the way a person would, over a moment and not in one frame.
		local toward = (flat - root.Position).Unit
		local started = os.clock()
		self.human:Move(toward)
		repeat task.wait(0.03) until os.clock() - started > 0.4 or root.CFrame.LookVector:Dot(toward) > 0.9
		self.human:Move(Vector3.zero)
	end
end

function Miner:hop()
	if self.player then self.remote:FireClient(self.player, "hop") else self.human.Jump = true end
end

-- Whether this miner's pick can cut the block in `cell`: the test the client makes before it asks,
-- the pick against the ore and the stone's grade.
function Miner:able(cell)
	local world = self.ctx.world
	local ore = world.grid:oreAt(cell)
	if not ore then return false end
	if world.grid:practice(cell) then return true end
	return math.max(ore.hardness, Config.strength(world.grid:center(cell).Y - world.origin.Y)) <= self:power()
end

-- Cuts the block in `cell` through the face `normal` points out of. Yields for the swing. Returns
-- true once the block is gone.
function Miner:cut(cell, normal)
	local world = self.ctx.world
	local grid, run = world.grid, self.run
	local ore = grid:oreAt(cell)
	local center = grid:center(cell)
	local power = self:power()
	if not self:able(cell) then
		self.why = "the pick can't cut " .. (if ore then ore.name else "what is there")
		return false
	end
	if normal.Y == 0 then self:face(center) end
	local row = Config.depthInBlocks(Config.FloorY + world.origin.Y - center.Y)
	if self.player then
		local session = self.ctx.sessions[self.player]
		local p = session and session.profile
		if not p or Profile.used(p) >= Profile.stat(p, "Capacity") then
			self.full, self.why = true, "the pack is full"
			return false
		end
		self.refused = nil
		local character = self.player.Character
		self.remote:FireClient(self.player, "cut", center, normal)
		-- The server marks a swing it accepts on the character (MiningService: MiningTarget and
		-- MiningSwing, the cut's length) and clears the mark when the client asks for the block. A
		-- swing it never marks was refused. A mark that clears with the rock still there was a cut
		-- that didn't land (the miner moved, or someone stepped in the way).
		local asked, due, cleared = os.clock(), nil, nil
		local late = false
		repeat
			task.wait(0.05)
			local now, swing = os.clock(), character:GetAttribute("MiningSwing")
			if not due then
				if swing and character:GetAttribute("MiningTarget") == center then due = now + swing end
				late = now > asked + 2.5
			else
				if not swing then cleared = cleared or now end
				late = now > due + 2 or (cleared ~= nil and now > cleared + 0.7)
			end
		until self.run ~= run or self.refused or late or not solid(grid, cell)
		if solid(grid, cell) then
			self.why = if due then "the cut didn't land" else "the server refused the swing (out of reach or sight)"
			return false
		end
		self.mined += 1
		self.why = nil
		return true
	end
	local rig = self.rig
	if #Mining.selection(world, rig, center, normal, power, 1) ~= 1 then
		self.why = "out of reach or sight"
		return false
	end
	local duration = Skills.cutTime(
		Upgrades.items.Speed.values[self.record:GetAttribute("Speed")] * Rebirth.cutMultiplier(self.record:GetAttribute("Rebirths")),
		ore, Config.strength(center.Y - world.origin.Y), 0, {}, 0, 0, power, { row = row, crowd = false, streak = 0 })
	rig:SetAttribute("MiningTarget", center)
	rig:SetAttribute("MiningOre", ore.name)
	rig:SetAttribute("MiningSwing", duration)
	local generation = world.generation
	task.wait(duration)
	rig:SetAttribute("MiningSwing", nil)
	if self.run ~= run or not world.ready or world.generation ~= generation then return false end
	-- Someone else may have taken it, or walked between the miner and the rock, during the swing.
	local selected = Mining.selection(world, rig, center, normal, power, 1)
	if #selected ~= 1 then return false end
	local loot, finds = world:excavate(selected)
	if not next(loot) then return false end
	self.ctx.net.Dust:FireAllClients(center, Config.Cell, ore.name, finds, normal, loot)
	self.mined += 1
	rig:SetAttribute("Mined", self.mined)
	return true
end

-- Moves into `cell`, which is open: a walk for a cell alongside, a drop for the one below. The
-- miner stops somewhere near its middle, not on the same spot every time. If they are caught on
-- something they try again, then hop, and only after several tries are they set down there.
function Miner:enter(cell, step)
	local grid, run = self.ctx.world.grid, self.run
	local goal = grid:center(cell)
	local root = self:root()
	if not root then return end
	local spot = Vector3.new(goal.X + self.random:NextNumber(-1.5, 1.5), goal.Y, goal.Z + self.random:NextNumber(-1.5, 1.5))
	local function arrived()
		local at = root.Position
		local inCell = math.abs(at.X - goal.X) < Config.Cell / 2 and math.abs(at.Z - goal.Z) < Config.Cell / 2
		if step.Y < 0 then return inCell and at.Y < goal.Y + Config.Cell / 2 end
		return Vector2.new(at.X - spot.X, at.Z - spot.Z).Magnitude < 1.1
	end
	for try = 1, 4 do
		if self.run ~= run or arrived() then return end
		local to = Vector3.new(spot.X, root.Position.Y, spot.Z)
		if (to - root.Position).Magnitude > 0.6 then
			if self.player then self.remote:FireClient(self.player, "walk", to) else self.human:MoveTo(to) end
		end
		if try == 2 or try == 3 then self:hop() end
		local deadline = os.clock() + 2.2
		while self.run == run and not arrived() and os.clock() < deadline do
			task.wait(0.05)
			root = self:root()
			if not root then return end
		end
	end
	if self.run == run and not arrived() then
		self.nudges += 1
		local floor = grid:center(grid:cellAt(root.Position)).Y - Config.Cell / 2
		local at = CFrame.new(spot.X, goal.Y - Config.Cell / 2 + (root.Position.Y - floor), spot.Z) * root.CFrame.Rotation
		if self.player then self.ctx.moveCharacter(self.player.Character, at) else self.rig:PivotTo(at) end
	end
end

-- The step the plan asks for next. Standing on the gallery floor, every plan starts by going down.
function Miner:planned(cell)
	if cell.Y >= 0 or self.plan == "shaft" then return -up end
	if self.plan == "stairs" then return if self.phase % 2 == 0 then self.heading else -up end
	if self.plan == "tunnel" then return if self.phase % 4 == 3 then -up else self.heading end
	return nil
end

-- The "quarry" plan: clear the miner's patch (their starting cell and the eight round it) a level
-- at a time, so a group opens one wide pit together and everyone stays in view from above. Which
-- block comes next is not fixed: ore showing alongside first, otherwise any of the nearest.
function Miner:quarry(cell)
	local grid = self.ctx.world.grid
	local home = self.home
	local nearest, distance = {}, math.huge
	if cell.Y < 0 then
		for dx = -1, 1 do
			for dz = -1, 1 do
				local rock = Vector3.new(home.X + dx, cell.Y, home.Z + dz)
				if solid(grid, rock) and not self.skip[rock] then
					local d = math.abs(rock.X - cell.X) + math.abs(rock.Z - cell.Z)
					local ore = grid:oreAt(rock)
					-- Ore beside the miner goes to the front of the queue.
					if d == 1 and ore and not ore.host then d = 0.5 end
					if d < distance then nearest, distance = { rock }, d elseif d == distance then table.insert(nearest, rock) end
				end
			end
		end
	end
	local best = nearest[self.random:NextInteger(1, math.max(#nearest, 1))]
	if not best then
		-- This level is clear (or they are still on the gallery floor): break through underfoot.
		local below = cell - up
		if solid(grid, below) and not self:cut(below, up) then return false end
		self:enter(below, -up)
		return true
	end
	if distance <= 1 then
		if self:cut(best, cell - best) then return true end
		-- Too hard for this pick, or three tries in a row came to nothing: leave it standing.
		-- Anything else (a friend got there first, or stood in the way) is tried again.
		self.tries[best] = (self.tries[best] or 0) + 1
		if solid(grid, best) and (not self:able(best) or self.tries[best] >= 3) then self.skip[best] = true end
		return false
	end
	-- Walk a cell nearer through what is already open.
	local ways = {}
	for _, side in sides do
		local onward = cell + side
		local nearer = math.abs(best.X - onward.X) + math.abs(best.Z - onward.Z) < distance
		if nearer and not solid(grid, onward) and math.abs(onward.X - home.X) <= 1 and math.abs(onward.Z - home.Z) <= 1 then
			table.insert(ways, side)
		end
	end
	if #ways > 0 then
		local side = ways[self.random:NextInteger(1, #ways)]
		self:enter(cell + side, side)
		return true
	end
	self.skip[best] = true
	return false
end

-- Between blocks a miner doesn't always go straight to the next one: a breath, a hop, or a few
-- steps to another part of the pit they have opened.
function Miner:breathe()
	if not self.run then return end
	local roll = self.random:NextNumber()
	if roll < 0.24 then
		task.wait(self.random:NextNumber(0.25, 0.85))
	elseif roll < 0.31 then
		self:hop()
		task.wait(0.5)
	elseif roll < 0.45 and self.plan == "quarry" then
		local cell = self:cell()
		if not cell or cell.Y >= 0 then return end
		local grid, home = self.ctx.world.grid, self.home
		local open = {}
		for _, side in sides do
			local there = cell + side
			-- Somewhere open, in their own patch, with rock to stand on.
			if not solid(grid, there) and solid(grid, there - up) and math.abs(there.X - home.X) <= 1 and math.abs(there.Z - home.Z) <= 1 then
				table.insert(open, side)
			end
		end
		if #open > 0 then
			local side = open[self.random:NextInteger(1, #open)]
			self:enter(cell + side, side)
		end
	end
end

-- One thing a miner does: take ore showing beside them, or the next block of their plan and the
-- step into its place. Returns false when nothing could be done this time.
function Miner:step()
	local world = self.ctx.world
	local grid = world.grid
	if not world.ready then return false end
	local cell = self:cell()
	if not cell then return false end
	if self.player and cell.Y >= 0 and not Config.inHall(self:root().Position - world.origin) then
		-- Carried out by something in the game (a lava rescue, the trip to the surface).
		self.why = "you are outside the mine • start the scene again"
		return false
	end
	if self.plan == "quarry" then return self:quarry(cell) end
	if cell.Y < 0 then
		-- Ore in a wall alongside comes first, as it would for anyone.
		for _, side in sides do
			local ore = grid:oreAt(cell + side)
			if ore and not ore.host and solid(grid, cell + side) and self:cut(cell + side, -side) then return true end
		end
	end
	local step = self:planned(cell)
	if not step then return false end
	if step.Y == 0 and not inBounds(cell + step) then
		self.heading = quarterTurn(self.heading)
		return false
	end
	local target = cell + step
	if solid(grid, target) and not self:cut(target, -step) then
		-- Too hard for this pick, or not in reach. Move the plan on, and turn if it was a wall.
		self.phase += 1
		if step.Y == 0 then self.heading = quarterTurn(self.heading) end
		return false
	end
	self.phase += 1
	self:enter(target, step)
	return true
end

-- Starts the miner on a plan: "quarry" (clear a three-by-three patch a level at a time), "shaft"
-- (straight down), "stairs" (a step along `heading`, a step down), "tunnel" (along `heading`,
-- dropping a level every fourth block) or "idle". `delay` staggers a group so they don't all swing
-- on the same beat.
function Miner:start(plan, heading, delay)
	self:stop()
	local run = {}
	self.run, self.plan, self.phase, self.full = run, plan, 0, nil
	if heading then self.heading = heading end
	local cell = self:cell()
	self.home, self.skip, self.tries = if cell then Vector3.new(cell.X, 0, cell.Z) else Vector3.zero, {}, {}
	if plan == "idle" or not plan then return end
	task.spawn(function()
		task.wait((delay or 0) + self.random:NextNumber(0, 0.6))
		while self.run == run do
			if self.full then
				self.ctx.net.Feedback:FireClient(self.player, "hint", "Autopilot stopped • pack full")
				self.run = nil
				break
			end
			local did = self:step()
			if self.player and self.player:GetAttribute("TrailerNote") ~= (if did then nil else self.why) then
				self.player:SetAttribute("TrailerNote", if did then nil else self.why)
			end
			if did then self:breathe() else task.wait(0.6) end
		end
	end)
end

return Miner
