local TweenService = game:GetService("TweenService")
local W = require(script.Parent.Widgets)
local Passage = {}
Passage.__index = Passage
-- The longest the screen stays black on a trip up, in seconds, whatever the connection.
Passage.longest = 15

function Passage.new(player, net)
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.DisplayOrder, gui.ResetOnSpawn, gui.ScreenInsets = "SurfaceReturn", 30, false, Enum.ScreenInsets.None
	gui.Enabled, gui.Parent = false, player.PlayerGui
	local shade = Instance.new("CanvasGroup")
	shade.Name, shade.BackgroundColor3, shade.BorderSizePixel = "Blackout", Color3.new(), 0
	shade.Size, shade.Active, shade.Parent = UDim2.fromScale(1, 1), true, gui
	local title = W.title(shade, "Back to daylight", 0, 0, 460, 44, 31, W.white)
	W.anchor(title, 0.5, 1, UDim2.fromScale(0.5, 0.5))
	local detail = W.text(shade, "", 0, 0, 460, 24, 17, W.gold)
	W.anchor(detail, 0.5, 0, UDim2.fromScale(0.5, 0.5))
	return setmetatable({ gui = gui, shade = shade, title = title, detail = detail, net = net, player = player }, Passage)
end

-- A miner comes up facing away from the mine (server/init stands them facing +Z, or, when the mine
-- renews, facing its boarded doorway). The camera looks the same way: from behind them in third person,
-- through their eyes in first person (where a miner turns to face wherever the camera looks, so without
-- this they'd turn straight back to the mine). It keeps the camera's tilt, within reason.
function Passage.lookOut(player, facing)
	local camera = workspace.CurrentCamera
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not camera or not root or camera.CameraType ~= Enum.CameraType.Custom then return end
	local pitch = math.clamp(camera.CFrame.LookVector.Y, -0.5, 0.15)
	local direction = facing * math.sqrt(1 - pitch * pitch) + Vector3.yAxis * pitch
	local focus = camera.Focus.Position
	-- The camera follows the miner a frame behind; until it has, look from where they stand.
	if (focus - root.Position).Magnitude > 6 then focus = root.Position + Vector3.yAxis * 1.5 end
	local zoom = math.max(0.5, (camera.CFrame.Position - camera.Focus.Position).Magnitude)
	camera.CFrame = CFrame.lookAt(focus - direction * zoom, focus)
end

function Passage:fade(transparency, duration)
	local tween = TweenService:Create(
		self.shade,
		TweenInfo.new(duration, Enum.EasingStyle.Sine),
		{ GroupTransparency = transparency }
	)
	tween:Play()
	tween.Completed:Wait()
end

-- `reason` is "renewal" when the mine itself sends everyone up.
function Passage:depart(id, depth, reason)
	if self.active then
		return
	end
	self.active, self.arrived = id, false
	local renewal = reason == "renewal"
	self.title.Text = if renewal then "The mine is renewing" else "Back to daylight"
	self.detail.Text = if renewal then "Everyone up while the new rock goes in"
		elseif depth > 0 then string.format("%d %s to the surface", depth, if depth == 1 then "block" else "blocks")
		else "Mine entrance"
	self.shade.GroupTransparency, self.gui.Enabled = 1, true
	self:fade(0, 0.23)
	-- Black: the server can move them now. The entrance loads meanwhile (on a slow connection that
	-- takes a while, and the server ends the trip on its own if this word is late).
	self.net.Action:FireServer("ReturnReady", id)
	local blackAt = os.clock()
	local streamed = not workspace.StreamingEnabled
	if not streamed then
		task.spawn(function()
			pcall(self.player.RequestStreamAroundAsync, self.player, self.net:GetAttribute("Entrance"), 2)
			streamed = true
		end)
	end
	-- A renewal stays black long enough to read.
	local hold = math.max(if renewal then 1.4 else 0, 0.22 + math.min(depth, 288) * 0.0065)
	-- The screen stays black until they're outside. Once the server says they're up, their new place
	-- can take a moment more to reach this client; past that (or Passage.longest in all), it clears.
	local outside, arrivedAt
	repeat
		task.wait()
		local now = os.clock()
		local root = self.player.Character and self.player.Character:FindFirstChild("HumanoidRootPart")
		outside = root and (root.Position - self.net:GetAttribute("Entrance")).Magnitude < 10
		if self.arrived and not arrivedAt then arrivedAt = now end
	until (self.arrived and outside and streamed and now - blackAt >= hold)
		or (arrivedAt and now - arrivedAt > 3) or now - blackAt > Passage.longest
	if outside then
		Passage.lookOut(self.player, if renewal then -Vector3.zAxis else Vector3.zAxis)
		task.wait()
		Passage.lookOut(self.player, if renewal then -Vector3.zAxis else Vector3.zAxis)
	end
	self:fade(1, 0.28)
	self.gui.Enabled, self.active = false, nil
end

function Passage:arrive(id)
	if self.active == id then
		self.arrived = true
	end
end
return Passage
