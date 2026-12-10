-- Playing with a controller (Xbox, PlayStation, a pad on a computer): an open menu or card holds the
-- controller's selection. Its first button is picked as it opens, the D-pad and the left stick move
-- between its buttons and never onto the HUD behind it, and A presses one. The buttons that open and
-- close the menus are in Client init (padButton).
local GuiService = game:GetService("GuiService")
local Input = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PadFocus = {}
PadFocus.__index = PadFocus

-- The controller is what the player is using. The automated tests ask for it with TestGamepad.
function PadFocus.active()
	if Input.PreferredInput == Enum.PreferredInput.Gamepad then return true end
	return ReplicatedStorage:GetAttribute("MiningTestMode") ~= nil and ReplicatedStorage:GetAttribute("TestGamepad") == true
end

-- A button's name as this controller prints it: LB on an Xbox pad, L1 on a PlayStation one.
function PadFocus.label(code, fallback)
	local name = Input:GetStringForKeyCode(code):gsub("^Button", "")
	return if name == "" then fallback else name
end

-- Shown and on screen inside `layer`: every frame up to it is visible, and the middle of the
-- button is inside each frame that clips it (a list scrolled past, the other pages of a pager).
local function reachable(button, layer)
	local middle = button.AbsolutePosition + button.AbsoluteSize / 2
	local at = button
	while at and at ~= layer do
		if at:IsA("LayerCollector") then return at.Enabled end
		if at:IsA("GuiObject") then
			if not at.Visible then return false end
			if at ~= button and (at.ClipsDescendants or at:IsA("ScrollingFrame")) then
				local from, size = at.AbsolutePosition, at.AbsoluteSize
				if middle.X < from.X or middle.Y < from.Y or middle.X > from.X + size.X or middle.Y > from.Y + size.Y then
					return false
				end
			end
		end
		at = at.Parent
	end
	if not at then return false end
	if layer:IsA("LayerCollector") then return layer.Enabled end
	return layer.Visible
end

local function pressable(button, layer)
	return button:IsA("GuiButton") and button.Selectable and button.Interactable
		and button.AbsoluteSize.X > 4 and button.AbsoluteSize.Y > 4 and reachable(button, layer)
end

-- A shade over the whole screen that closes its card when clicked: never a place for the selection.
local function backdrop(button)
	return button:IsA("GuiButton") and button.Size.X.Scale >= 0.9 and button.Size.Y.Scale >= 0.9
end

-- The button to start on: the first in reading order, top to bottom and then left to right. The
-- close button only when there's nothing else, so A doesn't shut a menu that just opened.
function PadFocus.first(layer)
	local best, bestKey, close
	for _, item in layer:GetDescendants() do
		if pressable(item, layer) and not backdrop(item) then
			if item.Name == "Close" then
				close = close or item
			else
				local at = item.AbsolutePosition
				local key = math.floor(at.Y / 12) * 100000 + at.X
				if not bestKey or key < bestKey then best, bestKey = item, key end
			end
		end
	end
	return best or close
end

-- Navigation stays inside `frame`: at its edge the selection stops instead of leaving for the HUD.
local function trap(frame)
	if backdrop(frame) then
		frame.Selectable = false
		return
	end
	frame.SelectionGroup = true
	frame.SelectionBehaviorUp, frame.SelectionBehaviorDown = Enum.SelectionBehavior.Stop, Enum.SelectionBehavior.Stop
	frame.SelectionBehaviorLeft, frame.SelectionBehaviorRight = Enum.SelectionBehavior.Stop, Enum.SelectionBehavior.Stop
end

function PadFocus.new(hud)
	local self = setmetatable({ hud = hud, layers = {} }, PadFocus)
	trap(hud.overlay)
	self:watch(hud.overlay)
	for _, card in hud.popups or {} do
		self:watch(card)
	end
	-- A new page in the open menu (the menu grid to a page, one card to another) hides the button
	-- that was selected without taking the selection away.
	hud.menu.opened = function()
		self:soon()
	end
	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
		-- The selected button went away (a page rebuilt its rows, a tab changed): pick again.
		if not GuiService.SelectedObject then self:soon() end
	end)
	Input:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		self:soon()
	end)
	return self
end

-- A menu (a Frame, shown with Visible) or a card of its own (a ScreenGui, shown with Enabled).
function PadFocus:watch(layer)
	table.insert(self.layers, layer)
	if layer:IsA("LayerCollector") then
		for _, child in layer:GetChildren() do
			if child:IsA("GuiObject") then trap(child) end
		end
		layer.ChildAdded:Connect(function(child)
			if child:IsA("GuiObject") then trap(child) end
		end)
	end
	layer:GetPropertyChangedSignal(if layer:IsA("LayerCollector") then "Enabled" else "Visible"):Connect(function()
		self:soon()
	end)
end

-- The layer on top: a card (the highest one showing) before the menu under it.
function PadFocus:top()
	local best
	for _, layer in self.layers do
		if layer:IsA("LayerCollector") and layer.Enabled and layer.Parent
			and (not best or layer.DisplayOrder >= best.DisplayOrder)
		then
			best = layer
		end
	end
	if best then return best end
	return if self.hud.overlay.Visible then self.hud.overlay else nil
end

function PadFocus:focus()
	local selected = GuiService.SelectedObject
	local layer = self:top()
	if not layer or not PadFocus.active() then
		-- Closed, or the mouse or a touch took over: let go. Roblox moves the selection from a button
		-- that hides to one beside it (a HUD button), and while anything is selected the stick moves
		-- the selection, not the miner.
		local inMenu = false
		for _, other in self.layers do
			if selected and selected:IsDescendantOf(other) then inMenu = true end
		end
		if selected and (inMenu or self.held) then GuiService.SelectedObject = nil end
		self.held = false
		return true
	end
	if selected and selected:IsDescendantOf(layer) and pressable(selected, layer) then
		self.held = true
		return true
	end
	local first = PadFocus.first(layer)
	if first then
		GuiService.SelectedObject = first
		self.held = true
	end
	return first ~= nil
end

-- After the page has been built and laid out; a few tries while a page fills in.
function PadFocus:soon()
	self.asked = (self.asked or 0) + 1
	local asked = self.asked
	task.spawn(function()
		for _ = 1, 6 do
			task.wait(0.06)
			if self.asked ~= asked then return end
			if self:focus() then return end
		end
	end)
end

return PadFocus
