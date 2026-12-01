-- Theme decor that grows from cave ceilings (MineThemes `decor`): stalactites, icicles, hanging moss,
-- ember cracks, crystal clusters or star specks. Each piece is a few small, non-colliding parts parented
-- to its rock block, so it goes when the block is mined. `h` is the block's hash, for variety.
local Decor = {}
local cell = require(game:GetService("ReplicatedStorage").Shared.GameConfig).Cell

local function piece(parent, name, size, cframe, color, material, transparency)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = name, true, false, false, false, false
	p.Size, p.CFrame, p.Color = size, cframe, color
	p.Material, p.Transparency = material or Enum.Material.SmoothPlastic, transparency or 0
	p.Parent = parent
	return p
end

function Decor.ceiling(block, theme, h)
	local under = block.Position - Vector3.yAxis * (cell / 2)
	-- Two spots on the face, off-centre, so a row of blocks doesn't repeat a pattern.
	local spots = {
		Vector3.new(((h % 7) / 7 - 0.5) * cell * 0.6, 0, (((h // 7) % 7) / 7 - 0.5) * cell * 0.6),
		Vector3.new((((h // 49) % 7) / 7 - 0.5) * cell * 0.6, 0, (((h // 343) % 7) / 7 - 0.5) * cell * 0.6),
	}
	local count = 1 + h % 2
	local rock = theme.rock[1 + h % #theme.rock]
	local kind = theme.decor
	for i = 1, count do
		local at = under + spots[i]
		local spin = CFrame.Angles(0, math.rad((h // (i * 11)) % 360), 0)
		local long = 1 + ((h // (i * 13)) % 5) * 0.35 -- 1 to 2.4 studs
		if kind == "stalactite" then
			-- A blocky stalactite: three stepped blocks, each narrower.
			for step = 0, 2 do
				local w = 1.1 - step * 0.33
				piece(block, "Stalactite", Vector3.new(w, long / 3, w), CFrame.new(at - Vector3.yAxis * (long / 6 + step * long / 3)) * spin,
					rock:Lerp(Color3.new(0, 0, 0), step * 0.08))
			end
		elseif kind == "icicle" then
			piece(block, "Icicle", Vector3.new(0.5, long * 1.3, 0.5), CFrame.new(at - Vector3.yAxis * long * 0.65) * spin,
				Color3.fromRGB(200, 236, 255), Enum.Material.Glass, 0.25)
			piece(block, "Icicle tip", Vector3.new(0.28, long * 0.5, 0.28), CFrame.new(at - Vector3.yAxis * long * 1.5) * spin,
				Color3.fromRGB(235, 250, 255), Enum.Material.Glass, 0.2)
		elseif kind == "moss" then
			piece(block, "Moss", Vector3.new(2.2, 0.18, 1.8), CFrame.new(at - Vector3.yAxis * 0.09) * spin, Color3.fromRGB(96, 168, 84))
			for strand = 1, 3 do
				local off = Vector3.new((strand - 2) * 0.6, 0, ((h // strand) % 3 - 1) * 0.4)
				piece(block, "Hanging moss", Vector3.new(0.16, long * (0.6 + strand * 0.15), 0.16),
					CFrame.new(at + off - Vector3.yAxis * long * (0.3 + strand * 0.08)), Color3.fromRGB(120, 196, 96))
			end
		elseif kind == "ember" then
			piece(block, "Ember crack", Vector3.new(2.6, 0.08, 0.22), CFrame.new(at - Vector3.yAxis * 0.03) * spin,
				Color3.fromRGB(255, 120, 50), Enum.Material.Neon)
			piece(block, "Ember crack", Vector3.new(1.2, 0.08, 0.18), CFrame.new(at - Vector3.yAxis * 0.03) * spin * CFrame.Angles(0, math.rad(55), 0) * CFrame.new(0.7, 0, 0),
				Color3.fromRGB(255, 160, 70), Enum.Material.Neon)
		elseif kind == "crystal" then
			for shard = 1, 3 do
				local tilt = CFrame.Angles(math.rad((shard - 2) * 22), 0, math.rad(((h // shard) % 3 - 1) * 18))
				piece(block, "Crystal", Vector3.new(0.45, long * (0.6 + shard * 0.2), 0.45),
					CFrame.new(at) * spin * tilt * CFrame.new(0, -long * (0.3 + shard * 0.1), 0),
					Color3.fromRGB(196, 150, 255), Enum.Material.Neon, 0.15)
			end
		elseif kind == "stars" then
			for speck = 1, 3 do
				local off = Vector3.new(((h // (speck * 3)) % 5 - 2) * 0.5, 0, ((h // (speck * 5)) % 5 - 2) * 0.5)
				piece(block, "Star speck", Vector3.new(0.22, 0.06, 0.22), CFrame.new(at + off - Vector3.yAxis * 0.03) * CFrame.Angles(0, math.rad(45), 0),
					Color3.fromRGB(255, 245, 210), Enum.Material.Neon)
			end
		end
	end
end

-- A rock rising to a point from a big cave's floor (Shared.Caves): three stepped blocks, each narrower,
-- in the theme's rock, sometimes with a smaller one beside it.
function Decor.spire(block, theme, h)
	local top = block.Position + Vector3.yAxis * (cell / 2)
	local rock = theme.rock[1 + h % #theme.rock]
	local count = 1 + (h // 7) % 2
	for i = 1, count do
		local at = top + Vector3.new(((h // (i * 5)) % 7 / 7 - 0.43) * cell * 0.6, 0, ((h // (i * 11)) % 7 / 7 - 0.43) * cell * 0.6)
		local spin = CFrame.Angles(0, math.rad((h // (i * 13)) % 360), 0)
		local tall = (1.6 + ((h // (i * 17)) % 5) * 0.6) / i
		local wide = (1.5 + ((h // (i * 19)) % 3) * 0.3) / i
		for step = 0, 2 do
			local w = wide * (1 - step * 0.3)
			piece(block, "Spire", Vector3.new(w, tall / 3, w), CFrame.new(at + Vector3.yAxis * (tall / 6 + step * tall / 3)) * spin,
				rock:Lerp(Color3.new(1, 1, 1), step * 0.05))
		end
	end
end

-- A cluster of glowing crystals growing out of a big cave's wall (Shared.Caves), on the face looking
-- out along `normal`, in `color`. Some carry a light. Down the chasm they make a trail of lights
-- that fades into its darkness, which is how its depth reads from the top.
function Decor.glow(block, normal, color, h)
	local up = if math.abs(normal.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
	local side = normal:Cross(up).Unit
	local face = block.Position + normal * (cell / 2)
	local at = face + side * (((h % 5) / 5 - 0.4) * cell * 0.5) + up * ((((h // 5) % 5) / 5 - 0.4) * cell * 0.5)
	-- Turned so the shards' long side points out of the wall.
	local out = CFrame.lookAt(at, at + normal) * CFrame.Angles(-math.pi / 2, 0, 0)
	for shard = 1, 3 do
		local long = 1.2 + ((h // (shard * 7)) % 4) * 0.45
		local tilt = CFrame.Angles(math.rad((shard - 2) * 24), math.rad((h // shard) % 360), math.rad(((h // (shard * 3)) % 3 - 1) * 16))
		piece(block, "Glow crystal", Vector3.new(0.5, long, 0.5), out * tilt * CFrame.new(0, long / 2 - 0.15, 0),
			color, Enum.Material.Neon, 0.05)
	end
	if h % 6 == 0 then
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness, light.Shadows = color, 16, 1.4, false
		local holder = Instance.new("Attachment")
		holder.Name, holder.Parent = "Crystal light", block
		holder.WorldPosition = at + normal * 1.2
		light.Parent = holder
	end
end

return Decor
