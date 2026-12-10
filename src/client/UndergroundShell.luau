-- Underground the camera is closed in by a black shell, open at the top. The big caves (Shared.Caves)
-- are only built near miners, so past what is built there is nothing, and Roblox would show the sky
-- there, which the mine's dark (client/TunnelVisibility) doesn't cover. Six black slabs stand
-- `Shell.reach` studs out round the camera, following it, the top one only once the dig floor is
-- farther above than that (so the view up a shaft to the hall stays clear). Nothing can touch or aim
-- at them.
local Run = game:GetService("RunService")
local Config = require(game:GetService("ReplicatedStorage").Shared.GameConfig)

local Shell = {}
-- Past the farthest the mine's dark lets anyone see, and within Roblox's 2048-stud part size.
Shell.reach = 600

function Shell.start(origin)
	local folder = Instance.new("Folder")
	folder.Name = "Underground shell"
	local floorY = origin.Y + Config.FloorY
	local slabs = {}
	for _, name in { "Bottom", "Top", "Left", "Right", "Front", "Back" } do
		local slab = Instance.new("Part")
		slab.Name, slab.Anchored, slab.CanCollide, slab.CanQuery, slab.CanTouch = name, true, false, false, false
		slab.CastShadow, slab.Material, slab.Color = false, Enum.Material.SmoothPlastic, Color3.new()
		slab.Parent = folder
		slabs[name] = slab
	end
	local placedAt
	local function place(eye)
		local h = Shell.reach
		local low, high = eye.Y - h, math.min(eye.Y + h, floorY - 30)
		local mid, tall = (low + high) / 2, high - low
		local x, z = eye.X, eye.Z
		slabs.Bottom.Size, slabs.Bottom.Position = Vector3.new(2 * h, 4, 2 * h), Vector3.new(x, low, z)
		slabs.Top.Size, slabs.Top.Position = Vector3.new(2 * h, 4, 2 * h), Vector3.new(x, high, z)
		slabs.Top.Transparency = if eye.Y + h > floorY - 30 then 1 else 0
		slabs.Left.Size, slabs.Left.Position = Vector3.new(4, tall, 2 * h), Vector3.new(x - h, mid, z)
		slabs.Right.Size, slabs.Right.Position = Vector3.new(4, tall, 2 * h), Vector3.new(x + h, mid, z)
		slabs.Front.Size, slabs.Front.Position = Vector3.new(2 * h, tall, 4), Vector3.new(x, mid, z - h)
		slabs.Back.Size, slabs.Back.Position = Vector3.new(2 * h, tall, 4), Vector3.new(x, mid, z + h)
		placedAt = eye
	end
	Run.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then return end
		local eye = camera.CFrame.Position
		local under = eye.Y < floorY - 3
		if under and (not placedAt or (eye - placedAt).Magnitude > 60) then place(eye) end
		if (folder.Parent ~= nil) ~= under then folder.Parent = if under then workspace else nil end
	end)
	return folder
end

return Shell
