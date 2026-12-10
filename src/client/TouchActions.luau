local W = require(script.Parent.Widgets)
local Icons = require(script.Parent.Icons)

local TouchActions = {}
TouchActions.__index = TouchActions

-- The Mine button matches Roblox's classic jump button: a round, see-through dark disc with a white
-- ring and a white symbol (a pickaxe), the same size as the jump button and beside it. Its mode sits
-- in small type under the disc.
local size = 70
function TouchActions.new(root)
	local self = setmetatable({}, TouchActions)
	-- Not a button: like a shooter's fire button, a touch on it doesn't stop the touch from turning
	-- the camera. The game watches for touches that start on the disc (TouchActions:hit).
	self.hold = W.frame(root, "Mine", 0, 0, size + 40, size + 30, W.ink)
	self.hold.BackgroundTransparency, self.hold.Active = 1, false
	local disc = W.frame(self.hold, "Disc", 20, 0, size, size, Color3.new(0, 0, 0), size / 2)
	disc.BackgroundTransparency = 0.5
	local ring = Instance.new("UIStroke")
	ring.ApplyStrokeMode, ring.Color, ring.Thickness, ring.Transparency = Enum.ApplyStrokeMode.Border, Color3.new(1, 1, 1), 3, 0.1
	ring.Parent = disc
	self.disc, self.ring = disc, ring
	-- Sized with the disc in layout (a tablet's jump button, and so the disc, is much bigger).
	self.icon = Icons.draw(disc, "Power", size * 0.22, size * 0.2, size * 0.56, Color3.new(1, 1, 1))
	self.iconScale = self.icon:FindFirstChildOfClass("UIScale")
	self.label = W.title(self.hold, "", 0, size + 2, size + 40, 15, 13, W.white)
	self.hint = W.text(self.hold, "", 0, size + 16, size + 40, 13, 11, W.white)
	self.label.Name, self.hint.Name = "Mining mode", "Gesture hint"
	W.outlineText(self.label, 1.6)
	W.outlineText(self.hint, 1.2)

	self:setAuto(false)
	return self
end

-- Whether a screen point (a touch's Position) is on the Mine disc.
-- Roblox says what is under the touch, in the touch's own coordinates, so insets, notches and the
-- top bar never shift the target (adding the inset by hand put it 58 pixels off on phones). The whole
-- Mine area counts, the disc and the margin round it, as a thumb is wide.
function TouchActions:hit(point)
	if not self.hold.Visible then return false end
	local gui = game:GetService("Players").LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not gui then return false end
	for _, object in gui:GetGuiObjectsAtPosition(point.X, point.Y) do
		if object == self.hold or object:IsDescendantOf(self.hold) then return true end
	end
	return false
end

function TouchActions:setPressed(pressed)
	self.pressed = pressed
	self.disc.BackgroundTransparency = if pressed then 0.3 else 0.5
	self:paintRing()
end

-- The disc's edge: green with auto mine on; gold and thicker while it's held (by a thumb, or by the
-- coaching hand); white otherwise.
function TouchActions:paintRing()
	if not self.ring then return end
	local held = self.pressed or self.coachHeld
	self.ring.Color = if self.enabled then W.green elseif held then W.gold else Color3.new(1, 1, 1)
	self.ring.Thickness = if held then 5 else 3
end

-- Whether `obj` is on screen: it and everything it sits in visible, in a ScreenGui that's on.
local function onScreen(obj)
	while obj do
		if obj:IsA("GuiObject") and not obj.Visible then return false end
		if obj:IsA("LayerCollector") then return obj.Enabled end
		obj = obj.Parent
	end
	return false
end

-- A hand presses the disc and holds it, again and again, under "HOLD"; while it's held the disc's
-- edge stays gold and a gold ring swells out of it. New players tapped the pickaxe pin in the middle
-- of the screen instead. It shows for a new miner's first block, and later in the first trip when they
-- have the marked block in their sights but aren't mining (in place of an arrow at the button); it
-- goes once they press the disc themselves. It's drawn on its own layer over everything else on
-- screen (the HUD, the guide, the pick held in first person), following the disc, and only while the
-- disc itself is showing.
function TouchActions:coach(on)
	on = on == true
	if on == (self.coaching == true) then return end
	self.coaching = on
	if not self.hand then
		local layer = Instance.new("ScreenGui")
		layer.Name, layer.DisplayOrder, layer.ResetOnSpawn, layer.ScreenInsets = "Mine coach", 26, false, Enum.ScreenInsets.None
		layer.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
		-- Sits exactly over the disc; everything in it is placed in the disc's own proportions.
		local over = W.frame(layer, "Over the Mine button", 0, 0, 0, 0, W.navy)
		over.BackgroundTransparency, over.Visible = 1, false
		-- The hand rides on a dark round badge, so it shows against the yellow pick held in first
		-- person as well as the rock.
		local hand = W.frame(over, "Coach hand", 0, 0, 0, 0, W.navy)
		hand.Size, hand.AnchorPoint, hand.ZIndex = UDim2.fromScale(0.78, 0.78), Vector2.new(0.5, 1), 3
		hand.BackgroundTransparency = 0.15
		local round = Instance.new("UICorner")
		round.CornerRadius, round.Parent = UDim.new(0.5, 0), hand
		W.stroke(hand, W.white, 2.5)
		local finger = W.text(hand, "\u{1F447}", 0, 0, 0, 0, 40, W.white)
		finger.Name, finger.TextScaled, finger.ZIndex = "Finger", true, 4
		finger.Size, finger.Position = UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.1, 0.12)
		local tag = W.title(over, "HOLD", 0, 0, 0, 0, 20, W.gold)
		tag.Name, tag.TextScaled, tag.ZIndex = "Coach word", true, 3
		tag.Size, tag.AnchorPoint, tag.Position = UDim2.fromScale(1.3, 0.38), Vector2.new(0.5, 1), UDim2.fromScale(0.5, -0.62)
		W.navyText(tag, 2.4)
		local ring = W.frame(over, "Coach ring", 0, 0, 0, 0, W.gold)
		ring.Size, ring.AnchorPoint, ring.Position = UDim2.fromScale(1, 1), Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
		ring.BackgroundTransparency, ring.ZIndex = 1, 2
		local corner = Instance.new("UICorner")
		corner.CornerRadius, corner.Parent = UDim.new(0.5, 0), ring
		self.coachLayer, self.coachOver = layer, over
		self.hand, self.coachWord, self.coachRing = hand, tag, ring
		self.coachEdge = W.stroke(ring, W.gold, 4)
	end
	if self.coachFollow then
		self.coachFollow:Disconnect()
		self.coachFollow = nil
	end
	if not on then
		self.coachOver.Visible = false
		self.coachHeld = false
		if not self.pressed then self.disc.BackgroundTransparency = 0.5 end
		self:paintRing()
		return
	end
	-- Over the disc wherever it is, and only while it's on screen.
	local function follow()
		local over, layer, disc = self.coachOver, self.coachLayer, self.disc
		local shown = onScreen(disc) and disc.AbsoluteSize.X > 0
		over.Visible = shown
		if shown then
			local at = disc.AbsolutePosition - layer.AbsolutePosition
			over.Position, over.Size = UDim2.fromOffset(at.X, at.Y), UDim2.fromOffset(disc.AbsoluteSize.X, disc.AbsoluteSize.Y)
		end
	end
	follow()
	self.coachFollow = game:GetService("RunService").RenderStepped:Connect(follow)
	self.coachRun = (self.coachRun or 0) + 1
	local run = self.coachRun
	task.spawn(function()
		local up, down = UDim2.fromScale(0.62, -0.02), UDim2.fromScale(0.62, 0.62)
		while self.coaching and self.coachRun == run do
			self.hand.Position = up
			W.tween(self.hand, 0.28, { Position = down })
			task.wait(0.3)
			if not (self.coaching and self.coachRun == run) then break end
			-- Held: the disc darkens, its edge turns gold for as long as the hand holds it, and a ring
			-- swells out of it, as when mining.
			self.coachHeld = true
			self:paintRing()
			if not self.pressed then self.disc.BackgroundTransparency = 0.3 end
			self.coachRing.Size, self.coachEdge.Transparency = UDim2.fromScale(1, 1), 0
			W.tween(self.coachRing, 0.8, { Size = UDim2.fromScale(1.7, 1.7) })
			W.tween(self.coachEdge, 0.8, { Transparency = 1 })
			task.wait(0.85)
			if not (self.coaching and self.coachRun == run) then break end
			self.coachHeld = false
			self:paintRing()
			if not self.pressed then self.disc.BackgroundTransparency = 0.5 end
			W.tween(self.hand, 0.25, { Position = up })
			task.wait(0.55)
		end
	end)
end

function TouchActions:setAuto(enabled)
	self.enabled = enabled
	self.label.Text = if enabled then "Auto mine ON" else "Hold to mine"
	self.label.TextColor3 = if enabled then W.green else W.white
	self:paintRing()
	self.hint.Text = if enabled then "Double-tap to stop" else "Double-tap for auto"
end

-- The jump button keeps Roblox's classic look; the Mine button is drawn to match it. (An older
-- custom skin is removed if it's there.)
function TouchActions.skinJump(jump)
	local old = jump:FindFirstChild("Miner jump")
	if old then
		old:Destroy()
		jump.ImageTransparency = 0
	end
end

-- `jump` is where Roblox's jump button sits ({ pos, size } in `root`'s pixels), or nil without one.
function TouchActions:layout(root, jump, visible, toolsBottom, scale)
	self.hold.Visible = visible
	if not visible then
		return
	end
	scale = scale or 1
	local width, height = root.AbsoluteSize.X, root.AbsoluteSize.Y
	local size = if jump then jump.size else Vector2.new(70, 70) * scale
	local pos = if jump then jump.pos else Vector2.new(width - 88 * scale, height - 90 * scale)
	-- The disc matches the jump button's size and sits to its left, centres level, like Roblox's own
	-- action buttons; the mode text hangs under it, sized with the disc (tablets have bigger buttons).
	local disc = math.max(56 * scale, math.min(size.X, size.Y))
	local text = math.max(1, disc / 70)
	local labelH, hintH = math.round(15 * text), math.round(13 * text)
	self.label.TextSize, self.hint.TextSize = math.round(13 * text), math.round(11 * text)
	self.hold.Size = UDim2.fromOffset(disc + 40, disc + labelH + hintH + 2)
	self.disc.Size, self.disc.Position = UDim2.fromOffset(disc, disc), UDim2.fromOffset(20, 0)
	self.disc:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0.5, 0)
	self.icon.Position = UDim2.fromOffset(disc * 0.22, disc * 0.2)
	if self.iconScale then self.iconScale.Scale = disc * 0.56 / 32 end
	self.label.Position, self.hint.Position = UDim2.fromOffset(0, disc + 2), UDim2.fromOffset(0, disc + 2 + labelH - 1)
	self.label.Size, self.hint.Size = UDim2.fromOffset(disc + 40, labelH), UDim2.fromOffset(disc + 40, hintH)
	local extent = Vector2.new(disc + 40, disc + labelH + hintH + 2)
	-- A little higher than the jump button's centre, so the mode text never meets the screen's edge.
	local x, y = pos.X - disc - 34, pos.Y + (size.Y - disc) / 2 - 14
	if x < 0 then
		x, y = pos.X + (size.X - extent.X) / 2, pos.Y - extent.Y - 8
	end
	if y < toolsBottom then
		y = math.max(toolsBottom, y)
	end
	local corner = Vector2.new(math.clamp(x, 0, math.max(0, width - extent.X)), math.clamp(y, 0, height - extent.Y - 8))
	W.anchor(self.hold, 0.5, 0.5, UDim2.fromOffset(corner.X + extent.X / 2, corner.Y + extent.Y / 2))
	local bounds = { Rect.new(pos, pos + size), Rect.new(corner, corner + extent) }
	table.sort(bounds, function(a, b)
		return a.Min.Y > b.Min.Y
	end)
	return bounds
end

-- `centred`: touch screens keep the status line in the middle, moving it up (never sideways) if a
-- button is in the way.
function TouchActions.feedbackPosition(screen, size, footer, bounds, centred)
	local x, y = screen.X / 2, screen.Y - footer
	if bounds then
		local left = screen.X
		for _, box in bounds do
			if box.Min.Y < y + 6 and box.Max.Y > y - size.Y - 6 then
				left = math.min(left, box.Min.X - 8)
			end
		end
		if not centred and screen.X >= screen.Y and left - size.X >= 100 then
			x = math.min(x, left - size.X / 2)
		else
			for _, box in bounds do
				if
					x + size.X / 2 > box.Min.X - 6
					and x - size.X / 2 < box.Max.X + 6
					and y > box.Min.Y - 6
					and y - size.Y < box.Max.Y + 6
				then
					y = box.Min.Y - 7
				end
			end
		end
	end
	return UDim2.new(0.5, x - screen.X / 2, 1, y - screen.Y)
end

return TouchActions
