local Rebirth = require(game:GetService("ReplicatedStorage").Shared.Rebirth)
local E = require(game.ReplicatedStorage.Shared.Expeditions)
local Collectibles = require(game.ReplicatedStorage.Shared.Collectibles)
local BagLooks = require(game.ReplicatedStorage.Shared.BagLooks)
local Upgrades = require(game.ReplicatedStorage.Shared.Upgrades)
local function equip(player, char)
	local human = char:WaitForChild("Humanoid", 8)
	if not human then
		return
	end
	local torso = char:WaitForChild(if human.RigType == Enum.HumanoidRigType.R15 then "UpperTorso" else "Torso", 8)
	if not torso or player.Character ~= char then
		return
	end
	local head = char:WaitForChild("Head", 8)
	if not head then
		return
	end
	if not head:FindFirstChild("Head clearance") then
		local guard = Instance.new("Part")
		guard.Name, guard.Shape, guard.Transparency = "Head clearance", Enum.PartType.Ball, 1
		guard.CollisionGroup = "MinerHead"
		guard.CanTouch, guard.CanQuery, guard.Massless = false, false, true
		local function fitGuard()
			guard.Size = Vector3.one * math.clamp(head.Size.Y + 0.14, 0.85, 2.4)
		end
		fitGuard()
		guard.CFrame = head.CFrame
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1, weld.Parent = head, guard, guard
		guard.Parent = head
		head:GetPropertyChangedSignal("Size"):Connect(fitGuard)
	end
	if torso:FindFirstChild("Prospector kit") then
		return
	end
	local kit = Instance.new("Model")
	kit.Name = "Prospector kit"
	kit.Parent = torso
	local fabric = Color3.fromRGB(63, 97, 111)
	local leather = Color3.fromRGB(125, 78, 48)
	local gold = Color3.fromRGB(242, 189, 95)
	local function piece(name, tint)
		local p = Instance.new("Part")
		p.Name, p.Color, p.Massless = name, tint, true
		p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
		p.Material = Enum.Material.SmoothPlastic
		local joint = Instance.new("Weld")
		joint.Part0, joint.Part1, joint.Parent = torso, p, p
		p.Parent = kit
		return p, joint
	end
	local bag, binding = piece("Field pack", fabric)
	local flap, seam = piece("Leather flap", leather)
	local buckle, clasp = piece("Brass clasp", gold)
	local nameplate = Instance.new("BillboardGui")
	nameplate.Name, nameplate.Adornee, nameplate.Size = "Miner title", torso, UDim2.new(2.4, 48, 0.55, 14)
	nameplate.MaxDistance, nameplate.LightInfluence, nameplate.Parent = 95, 0, kit
	nameplate.AlwaysOnTop = true
	human.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	local title = Instance.new("TextLabel")
	title.Size, title.BackgroundTransparency, title.Font = UDim2.fromScale(1, 1), 1, Enum.Font.FredokaOne
	title.TextScaled, title.TextColor3, title.TextStrokeColor3, title.TextStrokeTransparency =
		true, gold, Color3.fromRGB(32, 27, 45), 0.12
	title.TextWrapped, title.RichText = true, true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize, limit.MaxTextSize, limit.Parent = 5, 14, title
	title.Parent = nameplate
	-- A worn bag skin (BagLooks) takes the field pack's place, at the same spot and scale.
	local skin, skinId, skinScale
	local function dressSkin(scale, z)
		local id = player:GetAttribute("Bag") or ""
		if id ~= skinId or (skin and math.abs(scale - skinScale) > 0.01) then
			if skin then skin:Destroy() end
			skin, skinId, skinScale = nil, id, scale
			local model = Collectibles.bagById[id] and BagLooks.build(id, scale)
			if model then
				local root = model.PrimaryPart
				for _, p in model:GetDescendants() do
					if p:IsA("BasePart") then
						p.Anchored = false
						if p ~= root then
							local weld = Instance.new("WeldConstraint")
							weld.Part0, weld.Part1, weld.Parent = root, p, p
						end
					end
				end
				local joint = Instance.new("Weld")
				joint.Part0, joint.Part1, joint.Parent = torso, root, root
				model.Parent = kit
				skin = model
			end
		end
		if skin then
			skin.PrimaryPart:FindFirstChildOfClass("Weld").C0 = CFrame.new(0, -0.14, z)
		end
		local hide = if skin then 1 else 0
		bag.Transparency, flap.Transparency, buckle.Transparency = hide, hide, hide
	end
	local function fit()
		local level = player:GetAttribute("Capacity") or 1
		-- Never bigger than a default Roblox torso, however large the pack's capacity.
		local scale = Upgrades.packScale(level)
		local z = torso.Size.Z / 2 + 0.36 * scale
		bag.Size = Vector3.new(1.58, 1.62, 0.75) * scale
		flap.Size = Vector3.new(1.62, 0.54, 0.80) * scale
		buckle.Size = Vector3.new(0.35, 0.31, 0.11) * scale
		binding.C0 = CFrame.new(0, -0.14, z)
		seam.C0 = binding.C0 * CFrame.new(0, 0.59 * scale, 0.02 * scale)
		clasp.C0 = binding.C0 * CFrame.new(0, 0.36 * scale, 0.442 * scale)
		dressSkin(scale, z)
		-- A halo aura sits just over the head, where the nameplate would cover it: lift the plate above it.
		local aura = Collectibles.auraById[player:GetAttribute("Aura") or ""]
		local lift = if aura and aura.look == "halo" then 1.1 else 0
		nameplate.StudsOffsetWorldSpace = Vector3.new(0, torso.Size.Y / 2 + 1.85 + lift, 0)
		local tier, rank = E.rank(E.level(player:GetAttribute("MiningXP") or 0))
		-- The game's owner gets an OWNER tag, which takes the place of the gold VIP tag VIP owners get.
		-- The second line is the title the miner has equipped (Celestial Miner in its own colours).
		local passes = "," .. (player:GetAttribute("Passes") or "") .. ","
		local vip = if player:GetAttribute("Owner") then '<font color="#FF5F6D">OWNER</font> '
			elseif passes:find(",VIP,", 1, true) then '<font color="#FFD25A">VIP</font> ' else ""
		local worn = player:GetAttribute("EquippedTitle")
		local rankName = if worn and E.ranks[worn] then E.titleText(worn) else rank.name
		title.Text = vip .. player.DisplayName .. Rebirth.richBadge(player:GetAttribute("Rebirths") or 0) .. "\n" .. rankName
		bag.Color = ({
			fabric,
			Color3.fromRGB(64, 126, 119),
			Color3.fromRGB(68, 104, 156),
			Color3.fromRGB(109, 72, 147),
			Color3.fromRGB(51, 147, 134),
			Color3.fromRGB(152, 108, 189),
			Color3.fromRGB(70, 150, 200),
			Color3.fromRGB(200, 150, 60),
			Color3.fromRGB(190, 70, 70),
			Color3.fromRGB(230, 190, 90),
		})[tier] or fabric
	end
	fit()
	local signals = { torso:GetPropertyChangedSignal("Size"):Connect(fit) }
	for _, key in { "Capacity", "MiningXP", "EquippedTitle", "Rebirths", "Passes", "Aura", "Bag", "Owner" } do
		table.insert(signals, player:GetAttributeChangedSignal(key):Connect(fit))
	end
	kit.Destroying:Once(function()
		for _, signal in signals do
			signal:Disconnect()
		end
	end)
end
return equip
