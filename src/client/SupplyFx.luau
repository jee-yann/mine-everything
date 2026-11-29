-- What a miner sees when field supplies are used (server/FieldSupplies): a seismic ping's marker
-- and a firework. Blasts use Effects.pulse.
local Debris = game:GetService("Debris")
local Run = game:GetService("RunService")
local Tween = game:GetService("TweenService")
local Players = game:GetService("Players")
local Ores = require(game:GetService("ReplicatedStorage").Shared.Ores)
local Fx = {}
local rgb = Color3.fromRGB
Fx.pingSeconds = 30

local function ghost(name, at)
	local part = Instance.new("Part")
	part.Name, part.Size, part.Position, part.Transparency = name, Vector3.one * 0.4, at, 1
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
	part.Parent = workspace
	return part
end

-- A marker over the ore the ping found, seen through rock, with how far it is. `oreName` is nil for a
-- mystery ore the miner hasn't found yet. One marker at a time.
local marker
function Fx.ping(at, oreName)
	if marker then marker:Destroy() end
	local ore = oreName and Ores.byName[oreName]
	local color = if ore then ore.color:Lerp(Color3.new(1, 1, 1), 0.25) else rgb(232, 214, 255)
	local part = ghost("Seismic ping", at)
	marker = part
	local sign = Instance.new("BillboardGui")
	sign.Name, sign.AlwaysOnTop, sign.Size, sign.LightInfluence = "Marker", true, UDim2.fromOffset(190, 46), 0
	local label = Instance.new("TextLabel")
	label.Size, label.BackgroundTransparency, label.Font, label.TextSize = UDim2.fromScale(1, 1), 1, Enum.Font.FredokaOne, 20
	label.TextColor3, label.TextStrokeTransparency, label.TextStrokeColor3 = color, 0, rgb(41, 38, 74)
	label.Parent, sign.Parent = sign, part
	local shown = if ore then ore.name else "???"
	local step = Run.Heartbeat:Connect(function()
		local character = Players.LocalPlayer and Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		label.Text = if root then string.format("◆ %s\n%d studs", shown, (root.Position - at).Magnitude) else "◆ " .. shown
	end)
	part.Destroying:Once(function()
		step:Disconnect()
		if marker == part then marker = nil end
	end)
	Debris:AddItem(part, Fx.pingSeconds)
	return part
end

-- A rocket from `from` that bursts overhead, the same for everyone (`seed` picks its colours).
local palettes = {
	{ rgb(255, 96, 130), rgb(255, 226, 120) }, { rgb(120, 255, 240), rgb(140, 206, 255) }, { rgb(200, 130, 255), rgb(255, 128, 232) },
	{ rgb(166, 245, 110), rgb(255, 244, 170) }, { rgb(255, 170, 80), rgb(255, 96, 40) },
}
function Fx.firework(from, seed)
	local random = Random.new(seed)
	local colors = palettes[random:NextInteger(1, #palettes)]
	local top = from + Vector3.new(random:NextNumber(-6, 6), 58 + random:NextNumber(0, 14), random:NextNumber(-6, 6))
	local rocket = ghost("Firework", from)
	rocket.Transparency, rocket.Material, rocket.Color, rocket.Size = 0, Enum.Material.Neon, colors[2], Vector3.new(0.5, 1.4, 0.5)
	local trail = Instance.new("ParticleEmitter")
	trail.Texture, trail.Color = "rbxasset://textures/particles/sparkles_main.dds", ColorSequence.new(colors[2])
	trail.Lifetime, trail.Rate, trail.Speed, trail.LightEmission = NumberRange.new(0.3, 0.6), 60, NumberRange.new(1, 3), 1
	trail.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	trail.Parent = rocket
	local climb = Tween:Create(rocket, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = top })
	climb.Completed:Once(function()
		rocket.Transparency, trail.Enabled = 1, false
		for i, color in colors do
			local burst = Instance.new("ParticleEmitter")
			burst.Texture, burst.Color = "rbxasset://textures/particles/sparkles_main.dds", ColorSequence.new(color, Color3.new(1, 1, 1))
			burst.Lifetime, burst.Rate, burst.Speed = NumberRange.new(1.1, 1.9), 0, NumberRange.new(16 + i * 8, 30 + i * 8)
			burst.SpreadAngle, burst.Drag, burst.Acceleration = Vector2.new(180, 180), 2.2, Vector3.new(0, -9, 0)
			burst.LightEmission = 1
			burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0) })
			burst.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.1), NumberSequenceKeypoint.new(1, 1) })
			burst.Parent = rocket
			burst:Emit(70)
		end
		local flash = Instance.new("PointLight")
		flash.Color, flash.Range, flash.Brightness, flash.Parent = colors[1], 60, 4, rocket
		Tween:Create(flash, TweenInfo.new(0.9), { Brightness = 0 }):Play()
		Debris:AddItem(rocket, 2.4)
	end)
	climb:Play()
	return rocket
end

return Fx
