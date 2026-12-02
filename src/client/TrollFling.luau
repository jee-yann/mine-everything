-- The Fling troll product (StoreConfig "Fling", 3 Robux): a prompt over every other miner within a
-- few studs. Press T, or tap it on a phone, to buy a fling for that miner; when the purchase goes
-- through, the server tells them, and their own client throws them (Fling.throw), as only it can
-- move its character.
-- Never at the counters: nobody within Config.FlingFreeRadius of a counter is offered a fling, nor offered
-- as one, so a miner selling or buying never meets a Robux prompt (the server skips them too).
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local S = require(game.ReplicatedStorage.Shared.StoreConfig)
local Config = require(game.ReplicatedStorage.Shared.GameConfig)

local Fling = {}

-- How long a flung miner stays down before they can get up again.
Fling.downSeconds = 5
local down

-- Sends this player's own character flying `away` (a flat direction), spinning, and leaves them lying
-- where they land for Fling.downSeconds.
function Fling.throw(away)
	Fling.knockDown(away * 70 + Vector3.yAxis * 85, 12)
end

-- Knocks this player's own character over with velocity `push` and a tumble of up to `spin`, and
-- leaves them unable to stand for `seconds` (Fling.downSeconds by default). The Physics state is a humanoid that neither
-- balances nor steers, and nothing but a script takes it out of that state (jumping doesn't).
function Fling.knockDown(push, spin, seconds)
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local human = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not human or human.Health <= 0 then return end
	-- Knocked down again while down: the wait starts over.
	if down then down.watch:Disconnect() end
	local state = Enum.HumanoidStateType
	local this = { human = human }
	down = this
	human:SetStateEnabled(state.GettingUp, false)
	human:ChangeState(state.Physics)
	this.watch = human.StateChanged:Connect(function(_, new)
		if new ~= state.Physics and new ~= state.Dead then human:ChangeState(state.Physics) end
	end)
	root.AssemblyLinearVelocity = push
	root.AssemblyAngularVelocity = Vector3.new(math.random(-spin, spin), math.random(-spin, spin), math.random(-spin, spin))
	task.delay(seconds or Fling.downSeconds, function()
		if down ~= this then return end
		down = nil
		this.watch:Disconnect()
		if not human.Parent then return end
		human:SetStateEnabled(state.GettingUp, true)
		if human.Health > 0 then human:ChangeState(state.GettingUp) end
	end)
end

function Fling.start(hud, net)
	local me = Players.LocalPlayer
	local item = S.productByKey.Fling
	-- The counters (Sell, Upgrades, Supplies...) prompt on E. A fling prompt takes T, and steps aside
	-- while any other prompt is showing, so a miner standing at a counter next to someone only sees
	-- the counter's.
	local Prompts = game:GetService("ProximityPromptService")
	local mine, others = setmetatable({}, { __mode = "k" }), {}
	local free = true
	-- A fling prompt shows when no other prompt is showing and neither miner is at the counters.
	local function allowed(prompt)
		local target = prompt.Parent
		local root = me.Character and me.Character:FindFirstChild("HumanoidRootPart")
		return free and target ~= nil and target:IsA("BasePart") and not Config.atCounters(target.Position)
			and not (root and Config.atCounters(root.Position))
	end
	local function refresh()
		for prompt in others do
			if not prompt.Parent or not prompt.Enabled then others[prompt] = nil end
		end
		free = next(others) == nil
		for prompt in mine do
			local show = allowed(prompt)
			if prompt.Enabled ~= show then prompt.Enabled = show end
		end
	end
	-- Miners move: look again a few times a second.
	local nextLook = 0
	Run.Heartbeat:Connect(function()
		local now = os.clock()
		if now < nextLook then return end
		nextLook = now + 0.25
		refresh()
	end)
	Prompts.PromptShown:Connect(function(prompt)
		if mine[prompt] then return end
		others[prompt] = true
		refresh()
	end)
	Prompts.PromptHidden:Connect(function(prompt)
		if not others[prompt] then return end
		others[prompt] = nil
		refresh()
	end)
	local function watch(other)
		if other == me then return end
		local function dress(char)
			local root = char:WaitForChild("HumanoidRootPart", 20)
			if not root or root:FindFirstChild("Fling prompt") then return end
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name, prompt.ActionText, prompt.ObjectText = "Fling prompt", "Fling", other.DisplayName .. " · R$" .. item.price
			prompt.KeyboardKeyCode, prompt.GamepadKeyCode = Enum.KeyCode.T, Enum.KeyCode.DPadRight
			prompt.HoldDuration, prompt.MaxActivationDistance = 0, 10
			prompt.RequiresLineOfSight, prompt.Exclusivity = false, Enum.ProximityPromptExclusivity.OneGlobally
			prompt.Enabled = false
			mine[prompt] = true
			prompt.Parent = root
			prompt.Enabled = allowed(prompt)
			prompt.Triggered:Connect(function()
				if hud.inOpening or not hud.checkout then return end
				net.Action:FireServer("FlingTarget", other.UserId)
				hud.checkout:buy("product", item)
			end)
		end
		if other.Character then task.spawn(dress, other.Character) end
		other.CharacterAdded:Connect(dress)
	end
	for _, other in Players:GetPlayers() do watch(other) end
	Players.PlayerAdded:Connect(watch)
end

return Fling
