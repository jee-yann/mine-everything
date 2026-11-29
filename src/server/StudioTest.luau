-- Studio only: chat commands that skip the grind, so the late game can be tried by hand. The server
-- starts this only when RunService:IsStudio() is true, so a published game never has them.
--
--   /test all            the top pick and pack, Rebirth 10, 25,000 Essence (100 rolls) and the altar's ores
--   /test pick           the best pick your rebirths allow, with top speed and pack
--   /test gold 5000000   adds gold (a billion if no number), to try buying the deep picks
--   /test rebirths 5     sets the rebirth count
--   /test essence 500    adds Essence (2,500, ten rolls, if no number)
--   /test ores           five of each mystery ore and two of each rebirth layer ore, in the pack
--   /test supplies       every field supply, as many as can be carried (explosives, brews, the lot)
--   /test depth 700      goes to that many blocks down (650+ are the rebirth layers)
--   /test hole 40 5      mines out a shaft 40 blocks deep and 5 wide just in front of you, to fall into
--   /test power nova4    puts a power in slot 1 (/test power2 for slot 2); /test powers lists them
--   /test starfall 3     counts Starfalls found this run, for the Rebirth card
--   /test range          every block in labelled rows on the dig floor (Server.OreRange); again to clear
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config, Ores, Upgrades = require(Shared.GameConfig), require(Shared.Ores), require(Shared.Upgrades)
local Enchants, Materials = require(Shared.Enchants), require(Shared.Materials)
local Enchanting = require(script.Parent.Enchanting)
local Pickaxe = require(script.Parent.Pickaxe)
local Test = {}

-- The best gear the miner's rebirths allow: the deep picks above the Starcaller need rebirths.
local function topGear(p)
	for _, key in { "Power", "Speed", "Capacity" } do
		local level = #Upgrades.items[key].values
		while Upgrades.rebirthsFor(key, level) > (p.rebirths or 0) do level -= 1 end
		p.levels[key] = level
	end
end
local function altarOres(p)
	for name in Enchants.essence do
		local count = if Ores.byName[name].deep then 2 else 5
		p.bag[name] = (p.bag[name] or 0) + count
		p.discoveries[name] = true
	end
end

-- Runs one command for `player` on profile `p`. `ctx` is what the server lends (see Test.start).
-- Returns what to tell the miner.
function Test.run(ctx, player, p, words)
	local what, value = words[1], words[2]
	local number = tonumber(value)
	if what == "range" then
		local shared = game:GetService("ReplicatedStorage")
		local on = shared:GetAttribute("OreRange") ~= true
		shared:SetAttribute("OreRange", on)
		return if on then "Ore range on: every block is on the dig floor" else "Ore range off: gone at the next renewal"
	elseif what == "pick" then
		topGear(p)
		return "Top pick, speed and pack"
	elseif what == "rebirths" and number and number >= 0 then
		p.rebirths = math.floor(number)
		return "Rebirth " .. p.rebirths
	elseif what == "essence" then
		p.essence += math.max(0, math.floor(number or 2500))
		return p.essence .. " Essence"
	elseif what == "ores" then
		topGear(p)
		altarOres(p)
		return "Altar ores are in your pack (with the top pack to hold them)"
	elseif what == "starfall" then
		p.runStarfalls = math.max(0, math.floor(number or 1))
		return p.runStarfalls .. " Starfalls this run"
	elseif what == "supplies" then
		for key, item in Materials.supplies do
			if item.max then
				p.supplies[key] = item.max
			elseif item.charges then
				p.charges[key] = item.charges
			end
		end
		return "Every field supply packed. Use them from Inventory → Items"
	elseif what == "gold" then
		p.gold += math.max(0, math.floor(number or 1e9))
		return p.gold .. " G"
	elseif what == "all" then
		p.rebirths = math.max(p.rebirths or 0, 10)
		topGear(p)
		altarOres(p)
		p.essence += 25000
		return "Top gear, Rebirth " .. p.rebirths .. ", " .. p.essence .. " Essence and the altar's ores"
	elseif what == "power" or what == "power2" then
		local power = value and Enchants.byId[string.lower(value)]
		if not power then return "No such power. /test powers lists them" end
		local slot = if what == "power2" then "s2" else "s1"
		local other = p.enchants[if slot == "s1" then "s2" else "s1"]
		if other and Enchants.byId[other].family == power.family then return "The other slot already holds that kind of power" end
		p.enchants[slot] = power.id
		Enchanting.reset(player)
		return power.name .. " in slot " .. (if slot == "s1" then 1 else 2) .. ": " .. power.detail
	elseif what == "powers" then
		local ids = {}
		for _, power in Enchants.list do table.insert(ids, power.id) end
		return table.concat(ids, " ")
	elseif what == "depth" and number and number >= 1 then
		local character = player.Character
		if not (character and ctx.world.ready) then return "The mine isn't ready" end
		-- A pocket under the middle of the dig floor, as a miner gets when the mine renews.
		local row = math.floor(number)
		local cell = Vector3.new(0, -row - 1, -6)
		ctx.world.grid:hollow(cell)
		ctx.mineFit(character, true)
		ctx.moveCharacter(character, CFrame.new(ctx.world.grid:center(cell)))
		local layer = Config.layer(row * Config.Cell + Config.Cell / 2)
		return string.format("%d blocks down: %s%s", row, layer.name, if layer.rebirths then " (needs Rebirth " .. layer.rebirths .. ")" else "")
	elseif what == "hole" then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not (root and ctx.world.ready) then return "The mine isn't ready" end
		-- A square shaft from the dig floor down, its near edge a few cells in front of the miner,
		-- mined out without giving its ore. /test hole 40 5 is 40 blocks deep and 5 wide.
		local depth = math.clamp(math.floor(number or 40), 1, 640)
		local width = math.clamp(math.floor(tonumber(words[3]) or 5), 1, 15)
		local look = root.CFrame.LookVector
		local ahead = if math.abs(look.X) > math.abs(look.Z)
			then Vector3.new(math.sign(look.X), 0, 0) else Vector3.new(0, 0, math.sign(look.Z))
		local here = ctx.world.grid:cellAt(root.Position)
		local middle = Vector3.new(here.X, 0, here.Z) + ahead * (2 + math.floor(width / 2))
		local half = math.floor(width / 2)
		local cells = {}
		for y = -1, -depth, -1 do
			for x = -half, width - half - 1 do
				for z = -half, width - half - 1 do
					table.insert(cells, middle + Vector3.new(x, y, z))
				end
			end
		end
		ctx.world.removed += ctx.world.grid:hollowMany(cells)
		return string.format("A %d-wide hole, %d blocks deep, just ahead of you", width, depth)
	end
	return "/test all · pick · supplies · gold N · rebirths N · essence N · ores · depth N · hole N W · power ID · power2 ID · powers · starfall N · range"
end

-- `ctx`: sessions (player -> session), sync(player, profile), world, net, mineFit and moveCharacter.
function Test.start(ctx)
	local command = Instance.new("TextChatCommand")
	command.Name, command.PrimaryAlias = "Studio test command", "/test"
	command.Triggered:Connect(function(source, text)
		local player = source and Players:GetPlayerByUserId(source.UserId)
		local session = player and ctx.sessions[player]
		if not session or session.resetting then return end
		local words = {}
		for word in string.gmatch(text, "%S+") do table.insert(words, word) end
		table.remove(words, 1)
		local reply = Test.run(ctx, player, session.profile, words)
		ctx.sync(player, session.profile)
		if player.Character then task.spawn(Pickaxe.equip, player, player.Character) end
		ctx.net.Feedback:FireClient(player, "hint", reply)
		print("[/test] " .. player.Name .. ": " .. reply)
	end)
	command.Parent = game:GetService("TextChatService")
end

return Test
