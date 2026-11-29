-- Studio only: the ore range. Every block in the game lies in labelled rows on the dig floor, just
-- inside the doorway, so each one can be mined with the real pick without digging for it: its taps,
-- cracks, break, find chime and purity gleam are exactly what a miner gets in the mine. Any pick
-- cuts them, each grows back a few seconds after it is mined, and everyone is handed the top pick,
-- speed and pack so the cuts are quick. The mine below is untouched.
--
-- It is on when ReplicatedStorage has the OreRange attribute (the place built from
-- lab/ore-range.project.json sets it) or after "/test range" in chat. The server starts this only in
-- Studio, so a published game never has it.
local Players = game:GetService("Players")
local Rep = game:GetService("ReplicatedStorage")
local Config, Ores = require(Rep.Shared.GameConfig), require(Rep.Shared.Ores)
local Test = require(script.Parent.StudioTest)
local Pickaxe = require(script.Parent.Pickaxe)
local Range = {}

-- Ten to a row on every other row of the floor, the commonest nearest the doorway. The rows between
-- stay dirt and carry the labels.
local rows = { -4, -6, -8, -10 }
local regrow = 2.5 -- seconds a mined block stays gone
local cells
function Range.cells()
	if not cells then
		cells = {}
		for i, ore in Ores.list do
			local row = rows[(i - 1) // 10 + 1]
			if not row then break end
			table.insert(cells, { cell = Vector3.new(-5 + (i - 1) % 10, -1, row), ore = ore })
		end
	end
	return cells
end

-- Puts every range block in the grid: over a block that is showing, or back into a mined-out cell.
function Range.plant(grid)
	for _, entry in Range.cells() do
		if not grid:refill(entry.cell, entry.ore, true) then grid:plant(entry.cell, entry.ore, true) end
	end
end

-- A name plate on the floor in front of each block, readable from the doorway.
local function labels(world)
	local folder = Instance.new("Folder")
	folder.Name = "Ore range labels"
	for _, entry in Range.cells() do
		local ore = entry.ore
		local plate = Instance.new("Part")
		plate.Name, plate.Anchored, plate.CanCollide, plate.CanQuery, plate.CanTouch = ore.name, true, false, false, false
		plate.Size, plate.Color, plate.Material = Vector3.new(1.7, 0.08, 5.4), Color3.fromRGB(26, 22, 36), Enum.Material.SmoothPlastic
		-- Turned a quarter so the writing on its top face runs left to right for a miner coming in.
		plate.CFrame = CFrame.new(world.grid:center(entry.cell) + Vector3.new(0, Config.Cell / 2 + 0.05, Config.Cell / 2 + 0.95))
			* CFrame.Angles(0, -math.pi / 2, 0)
		local gui = Instance.new("SurfaceGui")
		gui.Face, gui.SizingMode, gui.PixelsPerStud, gui.LightInfluence = Enum.NormalId.Top, Enum.SurfaceGuiSizingMode.PixelsPerStud, 50, 0
		gui.Parent = plate
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency, name.Size, name.Position = 1, UDim2.fromScale(0.94, 0.58), UDim2.fromScale(0.03, 0.02)
		name.Text, name.TextScaled, name.Font = ore.name, true, Enum.Font.FredokaOne
		name.TextColor3 = ore.color:Lerp(Color3.new(1, 1, 1), 0.5)
		name.Parent = gui
		local rarity = Instance.new("TextLabel")
		rarity.BackgroundTransparency, rarity.Size, rarity.Position = 1, UDim2.fromScale(0.94, 0.36), UDim2.fromScale(0.03, 0.6)
		rarity.Text, rarity.TextScaled, rarity.Font = ore.rarity, true, Enum.Font.GothamMedium
		rarity.TextColor3 = Color3.fromRGB(214, 206, 232)
		rarity.Parent = gui
		plate.Parent = folder
	end
	folder.Parent = workspace
	return folder
end

-- Whether a miner is standing in the hole a block left, where it must not grow back around them.
local function occupied(world, cell)
	local centre = world.grid:center(cell)
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local d = root.Position - centre
			if math.abs(d.X) < 3.4 and math.abs(d.Z) < 3.4 and d.Y < 5.4 then return true end
		end
	end
	return false
end

-- `ctx`: sessions (player -> session), sync(player, profile), world and net, as Server.StudioTest takes.
function Range.start(ctx)
	local world = ctx.world
	local running = false
	local function equip(player)
		for _ = 1, 120 do
			local session = ctx.sessions[player]
			if session and session.profile and player:GetAttribute("ProfileReady") then
				Test.run(ctx, player, session.profile, { "pick" })
				ctx.sync(player, session.profile)
				if player.Character then task.spawn(Pickaxe.equip, player, player.Character) end
				ctx.net.Feedback:FireClient(player, "hint", "Ore range: every block is on the floor ahead. They grow back.")
				return
			end
			task.wait(0.5)
			if player.Parent ~= Players or not running then return end
		end
	end
	local function begin()
		if running then return end
		running = true
		world.range = Range
		if world.ready then Range.plant(world.grid) end
		local folder = labels(world)
		for _, player in Players:GetPlayers() do task.spawn(equip, player) end
		local joined = Players.PlayerAdded:Connect(function(player) task.spawn(equip, player) end)
		task.spawn(function()
			local gone = {}
			while running do
				task.wait(0.5)
				if not world.ready then
					table.clear(gone)
					continue
				end
				local now = os.clock()
				for i, entry in Range.cells() do
					if world.grid:oreAt(entry.cell) then
						gone[i] = nil
					else
						gone[i] = gone[i] or now
						if now - gone[i] >= regrow and not occupied(world, entry.cell) then
							world.grid:refill(entry.cell, entry.ore, true)
							gone[i] = nil
						end
					end
				end
			end
			joined:Disconnect()
			folder:Destroy()
			world.range = nil
		end)
	end
	Rep:GetAttributeChangedSignal("OreRange"):Connect(function()
		if Rep:GetAttribute("OreRange") == true then begin() else running = false end
	end)
	if Rep:GetAttribute("OreRange") == true then begin() end
end

return Range
