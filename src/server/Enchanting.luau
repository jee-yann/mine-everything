-- What the pick's enchant powers do when a block is cut by hand (Shared.Enchants has the rules and
-- the balance). Called by MiningService after the cut block is in the pack.
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config, Ores = require(Shared.GameConfig), require(Shared.Ores)
local Enchants = require(Shared.Enchants)
local Pattern = require(Shared.BlockPattern)
local Profile = require(script.Parent.Profile)
local Enchanting = {}
-- Cuts since each miner's last Nova. Not saved: a new visit starts the count again.
local charges = setmetatable({}, { __mode = "k" })

-- Where other miners stand, so a blast never takes the rock from under them.
local function othersNear(player, center, reach)
	local feet = {}
	for _, other in Players:GetPlayers() do
		local root = other ~= player and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		if root and (root.Position - center).Magnitude < reach + Config.Cell * 3 then
			table.insert(feet, root.Position)
		end
	end
	return feet
end

-- `center` is the cut block's centre, `normal` the face that was struck, `name` the ore cut and
-- `grade` its purity. Breaks what the powers break, puts the ore in the pack and returns
--   loot, finds: as MineWorld.excavate gives them, for the extra blocks
--   awards: achievement names earned
--   discovered: ores found for the first time
--   procs: { { id, blocks } } for each power that did something, to show
-- What a strike returns when no power fires.
function Enchanting.idle()
	return { loot = {}, finds = {}, awards = {}, discovered = {}, procs = {} }
end
function Enchanting.strike(world, player, p, center, normal, name, grade, boost, rng)
	local result = Enchanting.idle()
	local e = p.enchants
	if not e or not (e.s1 or e.s2) then return result end
	local grid = world.grid
	local cell = grid:cellAt(center)
	local cut = Ores.byName[name]
	local power, rebirths = Profile.stat(p, "Power"), p.rebirths or 0
	local space = Profile.stat(p, "Capacity") - Profile.used(p)
	local u, v = Pattern.axes(normal)
	local feet
	local seen, taken = { [cell] = true }, {}

	-- Breaks one cell if the pick could: true when it went.
	local function take(target)
		if seen[target] then return false end
		seen[target] = true
		local ore = grid:oreAt(target)
		if not ore or ore.name == "Starfall" or grid:practice(target) then return false end
		local row = -target.Y - 1
		local required = math.max(ore.hardness, Config.strength(Config.FloorY + (target.Y + 0.5) * Config.Cell))
		if required > power or Config.rebirthsAt(row) > rebirths then return false end
		local at = grid:center(target)
		feet = feet or othersNear(player, center, Config.Cell * 4)
		for _, foot in feet do
			local delta = foot - at
			if delta.Y > 0 and delta.Y < Config.Cell * 1.7 and math.max(math.abs(delta.X), math.abs(delta.Z)) < Config.Cell * 0.74 then
				return false
			end
		end
		if not ore.host then
			-- Ore needs room in the pack. With none it stays in the wall for later.
			if space < 1 then return false end
			if not p.discoveries[ore.name] then table.insert(result.discovered, ore.name) end
			local awards, _, units = Profile.recordCut(p, ore.name, row, rng, boost)
			space -= units
			result.loot[ore.name] = (result.loot[ore.name] or 0) + units
			result.finds[ore.name] = at
			for _, award in awards do table.insert(result.awards, award) end
		end
		table.insert(taken, target)
		return true
	end

	for _, id in { e.s1 or false, e.s2 or false } do
		local entry = id and Enchants.byId[id]
		if not entry then continue end
		local family, broke = entry.family, 0
		if family == "cleave" or family == "quake" or family == "bore" then
			if rng:NextNumber() * 100 < entry.chance then
				for _, offset in Enchants.cells(entry, normal, u, v) do
					if take(cell + offset) then broke += 1 end
				end
			end
		elseif family == "nova" then
			local count = (charges[player] or 0) + 1
			if count >= entry.every then
				count = 0
				for _, offset in Enchants.cells(entry, normal, u, v) do
					if take(cell + offset) then broke += 1 end
				end
				-- A Nova always shows, even one that went off in open air.
				broke = math.max(broke, 1)
			end
			charges[player] = count
			if player:GetAttribute("NovaCharge") ~= count then player:SetAttribute("NovaCharge", count) end
		elseif family == "lodestone" then
			if not cut.host and name ~= "Starfall" then
				-- The nearest blocks of the same ore, buried ones too.
				local near = {}
				local reach = entry.radius
				for x = -reach, reach do
					for y = -reach, reach do
						for z = -reach, reach do
							local target = cell + Vector3.new(x, y, z)
							if not seen[target] and grid:oreAt(target) == cut then
								table.insert(near, { cell = target, far = x * x + y * y + z * z })
							end
						end
					end
				end
				table.sort(near, function(a, b) return a.far < b.far end)
				for _, found in near do
					if broke >= entry.count then break end
					if take(found.cell) then broke += 1 end
				end
			end
		elseif family == "bounty" then
			if not cut.host and name ~= "Starfall" and space >= 1 and rng:NextNumber() * 100 < entry.chance then
				Profile.addUnit(p, name, grade)
				space -= 1
				result.loot[name] = (result.loot[name] or 0) + 1
				broke = 1
			end
		elseif family == "attune" then
			if not cut.host and rng:NextNumber() * 100 < entry.chance then
				p.essence += 1
				broke = 1
			end
		end
		if broke > 0 then table.insert(result.procs, { id = entry.id, blocks = broke }) end
	end
	if #taken > 0 then
		world.removed += grid:hollowMany(taken)
	end
	return result
end

-- Nova's count for a miner whose powers changed or who left.
function Enchanting.reset(player)
	charges[player] = nil
	if player:GetAttribute("NovaCharge") then player:SetAttribute("NovaCharge", nil) end
end

return Enchanting
