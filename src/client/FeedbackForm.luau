-- Feedback from the post beside spawn (server/Feedback). Its prompt opens Roblox's own feedback
-- dialog (SocialService:PromptFeedbackSubmissionAsync), whose messages the developer reads in
-- Creator Hub under Audience > Feedback. This form is the stand-in for when that dialog can't open
-- (an unpublished Studio test, or Roblox turning the call down): what it's about (Bug, Idea or
-- Other) and the message, kept by the server and read with /feedback (client/FeedbackPanel).
local Players = game:GetService("Players")
local W = require(script.Parent.Widgets)
local Form = {}
Form.__index = Form
local rgb = Color3.fromRGB
local width, height = 560, 392
local maxLength = 500
local kinds = { { "Bug", "🐞 Bug", rgb(232, 92, 92) }, { "Idea", "💡 Idea", rgb(240, 170, 40) }, { "Other", "💬 Other", rgb(48, 118, 222) } }

function Form.new(hud, remote)
	local self = setmetatable({ hud = hud, remote = remote, chips = {} }, Form)
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.IgnoreGuiInset = "Feedback form", false, 44, true
	gui.ZIndexBehavior, gui.Enabled = Enum.ZIndexBehavior.Sibling, false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	self.gui = gui
	local shade = Instance.new("TextButton")
	shade.Name, shade.Text, shade.AutoButtonColor, shade.Modal = "Shade", "", false, true
	shade.Size, shade.BackgroundColor3, shade.BackgroundTransparency = UDim2.fromScale(1, 1), W.ink, 0.35
	shade.Parent = gui
	hud:addPopup(gui, function() self:close() end)
	local card = W.frame(gui, "Card", 0, 0, width, height, W.white, 20)
	card.Active = true
	W.anchor(card, 0.5, 0.5, UDim2.fromScale(0.5, 0.5))
	W.enamelPanel(card, rgb(58, 54, 104), rgb(34, 32, 66), 20)
	self.scale = W.scale(card)
	W.navyText(W.title(card, "Feedback", 22, 12, 300, 36, 30, W.gold, true), 3)
	W.text(card, "Found a bug? Got an idea? The developer reads every message.", 22, 48, width - 90, 22, 16, rgb(220, 220, 240), true)
	local close = W.closeButton(card, width - 62, 10, 48)
	close.Activated:Connect(function() self:close() end)
	for i, kind in kinds do
		local chip = W.button(card, kind[1], 22 + (i - 1) * 172, 82, 162, 40, kind[3], kind[2], "Select")
		chip.Activated:Connect(function() self:pick(kind[1]) end)
		self.chips[kind[1]] = { button = chip, tint = kind[3] }
	end
	local well = W.frame(card, "Message well", 22, 136, width - 44, 160, rgb(28, 26, 54), 12)
	W.stroke(well, rgb(98, 92, 160), 2)
	local box = Instance.new("TextBox")
	box.Name, box.BackgroundTransparency, box.ClearTextOnFocus = "Message", 1, false
	box.MultiLine, box.TextWrapped, box.Text = true, true, ""
	box.PlaceholderText, box.PlaceholderColor3 = "Write here… what happened, or what you'd like to see.", rgb(150, 146, 190)
	box.Font, box.TextSize, box.TextColor3 = Enum.Font.BuilderSansBold, 18, W.white
	box.TextXAlignment, box.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
	box.Position, box.Size = UDim2.fromOffset(12, 10), UDim2.new(1, -24, 1, -34)
	box.ClipsDescendants = true
	box.Parent = well
	self.box = box
	self.count = W.text(well, "0 / " .. maxLength, width - 44 - 130, 136, 120, 18, 14, rgb(170, 166, 210))
	self.count.Name, self.count.TextXAlignment = "Count", Enum.TextXAlignment.Right
	box:GetPropertyChangedSignal("Text"):Connect(function()
		local text = box.Text
		local length = utf8.len(text) or #text
		if length > maxLength then
			box.Text = string.sub(text, 1, (utf8.offset(text, maxLength + 1) or #text + 1) - 1)
			return
		end
		self.count.Text = length .. " / " .. maxLength
		self:refresh()
	end)
	self.status = W.text(card, "", 22, 312, width - 230, 60, 16, rgb(220, 220, 240), true)
	self.status.Name, self.status.TextWrapped = "Status", true
	self.send = W.button(card, "Send", width - 196, 318, 174, 50, rgb(52, 178, 74), "Send", "Select")
	self.send.TextSize = 22
	self.send.Activated:Connect(function() self:submit() end)
	return self
end

function Form:pick(kind)
	self.kind = kind
	for key, chip in self.chips do
		local on = key == kind
		chip.button.BackgroundColor3 = if on then chip.tint else rgb(84, 80, 128)
		chip.button.TextColor3 = if on then W.white else rgb(200, 198, 230)
	end
	self:refresh()
end

function Form:refresh()
	local length = utf8.len(self.box.Text) or 0
	local ready = self.kind ~= nil and length >= 3 and not self.sending
	self.send.Interactable = ready
	self.send.BackgroundColor3 = if ready then rgb(52, 178, 74) else rgb(110, 108, 140)
end

function Form:open()
	local area = workspace.CurrentCamera.ViewportSize
	self.scale.Scale = math.clamp(math.min(area.X / (width + 40), area.Y / (height + 40)), 0.45, 1.25)
	if self.done then
		-- A fresh form after a message has gone.
		self.done, self.box.Text, self.status.Text = false, "", ""
		self:pick(nil)
	end
	self:pick(self.kind)
	self.gui.Enabled = true
end

function Form:close()
	self.gui.Enabled = false
	self.box:ReleaseFocus()
end

function Form:submit()
	if self.sending or not self.kind then return end
	self.sending = true
	self.status.Text = "Sending…"
	self:refresh()
	self.remote:FireServer("send", self.kind, self.box.Text)
end

function Form:sent(ok, why)
	self.sending = false
	if ok then
		self.done = true
		self.status.Text, self.status.TextColor3 = "Thank you! Your message is on its way to the developer.", W.green
		task.delay(1.8, function()
			if self.done then self:close() end
		end)
	else
		self.status.Text, self.status.TextColor3 = why or "Couldn't send just now.", rgb(255, 170, 160)
	end
	self:refresh()
end

-- Roblox's own feedback dialog. False when it couldn't open, and always in the automated play tests,
-- which can't fill it in.
local function robloxDialog()
	if game:GetService("ReplicatedStorage"):GetAttribute("MiningTestMode") then return false end
	local ok, problem = pcall(function()
		game:GetService("SocialService"):PromptFeedbackSubmissionAsync()
	end)
	if not ok then warn("Roblox's feedback dialog didn't open, so the game's own form did:", problem) end
	return ok
end

-- The remote: "open" from the post, "sent" after a message, and the owner's reader pages.
function Form.start(hud, net)
	task.spawn(function()
		local remote = net:WaitForChild("FeedbackPost", 30)
		if not remote then return end
		local form, reader, opening
		remote.OnClientEvent:Connect(function(kind, a, b)
			if kind == "open" then
				if opening then return end
				opening = true
				task.spawn(function()
					local shown = robloxDialog()
					opening = false
					if not shown then
						form = form or Form.new(hud, remote)
						form:open()
					end
				end)
			elseif kind == "sent" then
				form = form or Form.new(hud, remote)
				form:sent(a, b)
			elseif kind == "page" then
				reader = reader or require(script.Parent.FeedbackPanel).new(hud, remote)
				reader:show(a)
			end
		end)
	end)
end

return Form
