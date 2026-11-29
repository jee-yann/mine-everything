-- The Enchanting Altar stands between the Jobs and Field Supplies stalls, on the west of the plaza. It
-- is part of the island (map/places.py draws it); this module makes it work: the prompt on its pedestal, which
-- a miner reaches from any side, the name over it, the sparks, and the tag that tells each client
-- which crystals to turn (src/client/AltarCrystals.luau).
local Altar = {}
local rgb = Color3.fromRGB
-- How far from the pedestal the prompt reaches: the dais is 6 studs across from its middle.
Altar.reach = 9.5
Altar.crystals = { ["Altar crystal"] = true, ["Altar crystal core"] = true, ["Obelisk shard"] = true }

-- `model` is the altar in the plaza; `tag` a station's name tag to copy. Returns its ProximityPrompt.
function Altar.bind(model, tag)
	local pedestal = model:WaitForChild("Pedestal")
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and Altar.crystals[part.Name] then
			part:SetAttribute("Rest", part.CFrame)
			part:AddTag("EnchantCrystal")
		end
	end
	local heart = model:FindFirstChild("Altar crystal")
	if heart then
		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparks.Color = ColorSequence.new(rgb(255, 240, 255), rgb(190, 150, 255))
		sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
		sparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		sparks.Lifetime, sparks.Rate, sparks.Speed = NumberRange.new(1.2, 2), 9, NumberRange.new(0.6, 1.6)
		sparks.SpreadAngle, sparks.LightEmission, sparks.Acceleration = Vector2.new(180, 180), 0.8, Vector3.new(0, 1.2, 0)
		sparks.Parent = heart
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name, prompt.ActionText, prompt.ObjectText = "Service", "Enchant your pick", "Enchanting Altar"
	prompt.MaxActivationDistance, prompt.RequiresLineOfSight, prompt.HoldDuration = Altar.reach, false, 0
	prompt.Parent = pedestal
	if tag then
		local sign = tag:Clone()
		sign.CFrame, sign.Anchored = CFrame.new(pedestal.Position + Vector3.yAxis * 9.5), true
		local title = sign:FindFirstChild("Title", true)
		if title then title.Text, title.TextColor3 = "Enchanting", rgb(226, 196, 255) end
		sign.Parent = model
	end
	model.PrimaryPart = pedestal
	return prompt
end

return Altar
