-- Using the field supplies a miner carries (Shared.Materials: the ones with `max`). The Supplies
-- counter crafts them (Profile.buySupply); this module is what each does when used from the Inventory.
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config, Ores, Materials = require(Shared.GameConfig), require(Shared.Ores), require(Shared.Materials)
local Collection = require(script.Parent.Collection)
local Profile = require(script.Parent.Profile)
local Supplies = {}
local rgb = Color3.fromRGB

local function prop(folder, name, size, at, color, material)
	local part = Instance.new("Part")
	part.Name, part.Size, part.CFrame, part.Color, part.Material = name, size, at, color, material or Enum.Material.SmoothPlastic
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
	part.Parent = folder
	return part
end

-- Breaks the plain rock in `offsets` (whole cells from `cell`) that a pick of Power `power` could cut,
-- for a miner with `rebirths` rebirths. Ore is left standing, and so is the rock under any other
-- miner's feet. Returns how many blocks went.
function Supplies.blast(world, cell, offsets, power, rebirths, placer)
	local grid = world.grid
	local feet = {}
	for _, other in Players:GetPlayers() do
		local root = other ~= placer and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		if root then table.insert(feet, root.Position) end
	end
	local taken = {}
	for _, offset in offsets do
		local target = cell + offset
		local ore = grid:oreAt(target)
		if ore and ore.host and not grid:practice(target)
			and Config.strength(Config.FloorY + (target.Y + 0.5) * Config.Cell) <= power
			and Config.rebirthsAt(-target.Y - 1) <= rebirths
		then
			local at, under = grid:center(target), false
			for _, foot in feet do
				local delta = foot - at
				if delta.Y > 0 and delta.Y < Config.Cell * 1.7 and math.max(math.abs(delta.X), math.abs(delta.Z)) < Config.Cell * 0.74 then
					under = true
					break
				end
			end
			if not under then table.insert(taken, target) end
		end
	end
	if #taken > 0 then
		world.removed += grid:hollowMany(taken)
	end
	return #taken
end

-- The nearest rare ore (Epic or rarer, never Starfall) within `reach` cells of `cell` that a pick of
-- Power `power` could cut, buried or not. Returns its cell and the ore, or nil.
function Supplies.nearestRare(world, cell, reach, power, rebirths)
	local grid = world.grid
	local best, found, least = nil, nil, math.huge
	for x = -reach, reach do
		for y = -reach, reach do
			for z = -reach, reach do
				local far = x * x + y * y + z * z
				if far < least and far > 0 then
					local target = cell + Vector3.new(x, y, z)
					local ore = grid:oreAt(target)
					if ore and not ore.host and ore.name ~= "Starfall" and Ores.rarityRank[ore.rarity] >= Ores.rarityRank.Epic
						and math.max(ore.hardness, Config.strength(Config.FloorY + (target.Y + 0.5) * Config.Cell)) <= power
						and Config.rebirthsAt(-target.Y - 1) <= rebirths
					then
						best, found, least = target, ore, far
					end
				end
			end
		end
	end
	return best, found
end

local uses = {}

-- A charge: set where the miner stands, it goes off after the fuse.
function uses.blast(ctx, player, s, item, root, inMine)
	if not inMine then return false, "Light a charge inside the mine" end
	if s.fuse then return false, "One fuse at a time" end
	local world = ctx.world
	local cell = world.grid:cellAt(root.Position)
	local look = root.CFrame.LookVector
	local forward = if math.abs(look.X) > math.abs(look.Z) then Vector3.new(math.sign(look.X), 0, 0) else Vector3.new(0, 0, math.sign(look.Z))
	local power, rebirths, generation = Profile.stat(s.profile, "Power"), s.profile.rebirths or 0, world.generation
	local at = world.grid:center(cell)
	local charge = prop(world.flares, "Lit charge", Vector3.new(1.3, 1.3, 1.3), CFrame.new(at - Vector3.yAxis * (Config.Cell / 2 - 0.9)), rgb(60, 44, 40))
	charge.Shape = Enum.PartType.Ball
	local spark = Instance.new("Sparkles")
	spark.SparkleColor, spark.Parent = rgb(255, 190, 90), charge
	local glow = Instance.new("PointLight")
	glow.Color, glow.Range, glow.Brightness, glow.Parent = rgb(255, 170, 80), 14, 2, charge
	s.fuse = true
	local offsets = Materials.blastCells(item, forward)
	local reach = (item.radius or 2) * Config.Cell
	task.delay(Materials.fuseSeconds, function()
		s.fuse = nil
		charge:Destroy()
		if world.generation ~= generation or not world.ready then return end
		local broke = Supplies.blast(world, cell, offsets, power, rebirths, player)
		ctx.net.Feedback:FireAllClients("blast", at, reach, broke)
	end)
	return true, "Fuse lit! Stand back"
end

function uses.rope(ctx, player, s, _item, _root, inMine)
	if not inMine then return false, "You're already out of the mine" end
	if s.travel then return false, "You're already on the way up" end
	local character = player.Character
	s.climb = nil
	ctx.mineFit(character, false)
	ctx.moveCharacter(character, CFrame.lookAt(ctx.entrance, ctx.entrance - Vector3.zAxis))
	return true, "Hauled up to the doorway"
end

-- The anchor is spent when it is set. Going back down to it is free, once.
function uses.anchor(ctx, player, s, _item, root, inMine)
	local world = ctx.world
	if s.anchor and s.anchor.generation == world.generation then
		return false, "Your anchor is already set. Use it from the surface to go back to it."
	end
	if inMine then
		local cell = world.grid:cellAt(root.Position)
		s.anchor = { cell = cell, generation = world.generation, facing = root.CFrame.Rotation }
		player:SetAttribute("AnchorSet", true)
		return true, string.format("Anchor set %d blocks down. Use it from the surface to come back.", -cell.Y - 1)
	end
	return false, "Set an anchor inside the mine first"
end
function Supplies.returnToAnchor(ctx, player, s)
	local world, anchor = ctx.world, s.anchor
	local character = player.Character
	s.anchor = nil
	player:SetAttribute("AnchorSet", nil)
	if not anchor or anchor.generation ~= world.generation or not world.ready then
		return false, "The mine has renewed: your anchor is gone"
	end
	world.grid:hollow(anchor.cell)
	ctx.mineFit(character, true)
	ctx.moveCharacter(character, CFrame.new(world.grid:center(anchor.cell)) * anchor.facing)
	return true, string.format("Back at your anchor · %d blocks down", -anchor.cell.Y - 1)
end

function uses.ping(ctx, player, s, item, root, inMine)
	if not inMine then return false, "Ping inside the mine" end
	local world = ctx.world
	local cell, ore = Supplies.nearestRare(world, world.grid:cellAt(root.Position), item.reach, Profile.stat(s.profile, "Power"), s.profile.rebirths or 0)
	if not cell then return true, string.format("Nothing rare within %d blocks", item.reach) end
	-- A mystery ore not found yet keeps its name.
	local known = not ore.secret or s.profile.discoveries[ore.name]
	ctx.net.Feedback:FireClient(player, "ping", world.grid:center(cell), if known then ore.name else nil)
	return true, (if known then ore.name else "Something rare") .. " nearby. Follow the marker."
end

function uses.brew(_ctx, _player, s, item)
	Collection.boost(s.profile.col, item.boost, Materials.brewMinutes, os.time())
	return true, item.name .. ": " .. item.detail
end

function uses.firework(ctx, player, _s, _item, root)
	ctx.net.Feedback:FireAllClients("firework", root.Position, math.random(1, 1e6), player.DisplayName)
	return true
end

function uses.flag(ctx, player, s, _item, root, inMine)
	if not inMine then return false, "Plant your flag inside the mine" end
	local world = ctx.world
	if s.flag then s.flag:Destroy() end
	local foot = world.grid:center(world.grid:cellAt(root.Position)) - Vector3.yAxis * (Config.Cell / 2)
	local model = Instance.new("Model")
	model.Name = "Claim flag"
	prop(model, "Pole", Vector3.new(0.25, 5, 0.25), CFrame.new(foot + Vector3.yAxis * 2.5), rgb(196, 160, 110))
	local cloth = prop(model, "Cloth", Vector3.new(0.12, 1.3, 2), CFrame.new(foot + Vector3.new(0, 4.2, 1.1)), rgb(214, 60, 70), Enum.Material.Fabric)
	local sign = Instance.new("BillboardGui")
	sign.Size, sign.StudsOffset, sign.MaxDistance, sign.LightInfluence = UDim2.fromOffset(170, 26), Vector3.new(0, 1.6, 0), 70, 0
	local label = Instance.new("TextLabel")
	label.Size, label.BackgroundTransparency, label.Font, label.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.FredokaOne, true
	label.Text, label.TextColor3, label.TextStrokeTransparency = player.DisplayName .. "'s claim", rgb(255, 244, 220), 0.3
	label.Parent, sign.Parent = sign, cloth
	model.Parent = world.flares
	s.flag = model
	return true, "Flag planted"
end

function uses.lantern(ctx, _player, s, _item, root, inMine)
	if not inMine then return false, "Place a lantern inside the mine" end
	local world = ctx.world
	local at = world.grid:center(world.grid:cellAt(root.Position)) - Vector3.yAxis * (Config.Cell / 2 - 0.7)
	local lamp = prop(world.flares, "Opal lantern", Vector3.new(1, 1.4, 1), CFrame.new(at), rgb(170, 240, 235), Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows, light.Parent = rgb(190, 250, 245), 46, 1.6, false, lamp
	-- Three at a time: the oldest goes out.
	s.lanterns = s.lanterns or {}
	table.insert(s.lanterns, lamp)
	if #s.lanterns > 3 then table.remove(s.lanterns, 1):Destroy() end
	return true, "Lantern placed"
end
Supplies.uses = uses

-- Uses one of supply `key`. `ctx` is what the server lends: world, net, mineFit, moveCharacter and
-- entrance. Returns whether something happened (the caller then syncs) and what to tell the miner.
function Supplies.use(ctx, player, s, key)
	local item = Materials.supplies[key]
	local p = s.profile
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local human = character and character:FindFirstChildOfClass("Humanoid")
	if not item or not item.use or not root or not human or human.Health <= 0 or not ctx.world.ready then return false end
	local inMine = Config.inMine(root.Position - ctx.world.origin)
	-- An anchor already set is used from the surface, whether or not another is packed.
	if item.use == "anchor" and not inMine and s.anchor then
		return Supplies.returnToAnchor(ctx, player, s)
	end
	if (p.supplies[key] or 0) < 1 then return false, "You have none packed. Craft it at Field Supplies." end
	local ok, message = uses[item.use](ctx, player, s, item, root, inMine)
	if ok then
		local left = p.supplies[key] - 1
		p.supplies[key] = if left > 0 then left else nil
	end
	return ok, message
end

return Supplies
