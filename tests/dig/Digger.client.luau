-- tests/run_dig.py: stand on the dig floor, look straight down and hold the button. The client mines
-- at its own speed, ahead of the server (client init, predictBreak). Fails if the miner ever drops
-- more than two blocks below the blocks broken on their screen, or is sent back to the surface, or a
-- block broken on screen is put back when the server wasn't told to refuse any; passes after `goal`
-- blocks given by the server, once it has caught up with every block broken on screen. With DigChecks (run_dig.py --checks) the miner has an
-- ore compass, whose first-person marker must show while they dig (pointing at buried ore at least
-- once), and after the dig they drop from the top of the shaft: a short knock-down, a small bounce.
local rep = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local p = Players.LocalPlayer
local Config = require(rep:WaitForChild("Shared").GameConfig)
local net = rep:WaitForChild("EndlessMiningNet")
local report = rep:WaitForChild("MiningDigReport")
local checks = rep:GetAttribute("DigChecks") == true
local goal, limit = if checks then 40 else 24, 75
local function step(what) print("MINING_DIG_STEP " .. what) end
step("client started")
game:GetService("ScriptContext").Error:Connect(function(message, trace, source)
	if source == script then report:FireServer("FAIL: test error " .. message) end
end)

local function waitFor(check, seconds, what)
	local deadline = os.clock() + seconds
	while not check() do
		if os.clock() > deadline then
			report:FireServer("FAIL: " .. what)
			error(what)
		end
		task.wait(0.1)
	end
end
local input = game:GetService("UserInputService"):CreateVirtualInput()
if rep:GetAttribute("DigFirstVisit") then
	-- A first visit: no film now (Settings plays it). The miner loads in and goes straight to the mine.
	waitFor(function() return p:GetAttribute("IntroSeen") end, 60, "a first visit says IntroSeen on loading in")
	local watched = os.clock()
	while os.clock() - watched < 3 do
		if p.PlayerGui:FindFirstChild("Mine origins") then
			report:FireServer("FAIL: the film played on joining")
			return
		end
		task.wait(0.1)
	end
	step("no film on joining")
end
waitFor(function()
	return p:GetAttribute("ProfileReady") and net:GetAttribute("Ready") and p.Character
		and p.Character:GetAttribute("MiningViewReady") and p:GetAttribute("IntroSeen")
end, 60, "miner ready")
step("miner ready")
-- A first visit starts with a bare HUD (Hud:revealStage): no menus, haul, gold or region yet.
if rep:GetAttribute("DigFirstVisit") then
	task.wait(1)
	local hudRoot = p.PlayerGui.MiningHUD.SafeArea.HUD
	for _, name in { "Menu buttons", "Haul", "Wallet", "Location" } do
		if hudRoot[name].Visible then
			report:FireServer("FAIL: a new miner sees the " .. name .. " before mining")
			return
		end
	end
	step("bare HUD before the first block")
end
task.wait(1)
local origin = net:GetAttribute("Origin")
local char = p.Character
local root, head = char:WaitForChild("HumanoidRootPart"), char:WaitForChild("Head")

-- DigGamepad (run_dig.py --gamepad): no dig. A controller player (TestGamepad, its buttons pressed through
-- the client's MiningTestPad hook): no keyboard letters on the side buttons, the menu button named beside
-- the Settings cog instead. The left bumper opens the menu grid with a page selected (not the close
-- button); a page opened from it (the Shop, the skill map) takes the selection; the bumper goes back to
-- the grid and B closes it, letting go of the selection. Down on the D-pad folds the miners board and
-- opens it again; B shuts an offer card. Screenshots in tmp-capture-storage.
if rep:GetAttribute("DigGamepad") then
	local GuiService = game:GetService("GuiService")
	local Capture = game:GetService("CaptureService")
	local notes = {}
	local safe = p.PlayerGui.MiningHUD.SafeArea
	local hudRoot = safe.HUD
	local overlay = safe:WaitForChild("ShopOverlay")
	local pad = p.PlayerScripts:WaitForChild("Client"):WaitForChild("MiningTestPad")
	local function fail(what) report:FireServer("FAIL: " .. what) end
	local function shot(name)
		Capture:CaptureScreenshot(function() end)
		step("shot " .. name)
		task.wait(0.5)
	end
	local function press(code)
		pad:Fire(code)
		task.wait(0.7)
	end
	-- What A does to the selected button: a click on it.
	local function click(button)
		local xy = button.AbsolutePosition + button.AbsoluteSize * 0.5 + GuiService:GetGuiInset()
		input:SendMousePosition(xy)
		task.wait(0.07)
		input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)
		task.wait(0.07)
		input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
		task.wait(0.9)
	end
	local function selectedIn(layer)
		local item = GuiService.SelectedObject
		return item, item ~= nil and item:IsDescendantOf(layer) and item.Visible
	end
	task.wait(1)
	local rail = hudRoot["Menu buttons"]
	for _, item in rail:GetDescendants() do
		if item.Name == "Key" and item:IsA("GuiObject") and item.Visible then return fail("a keyboard letter shows on " .. item.Parent.Name) end
	end
	local hint = rail:FindFirstChild("Controller menu")
	if not (hint and hint.Visible and hint.Text:match("^%[.+%] Menu$")) then
		return fail("no controller menu button beside the Settings cog (" .. (if hint then hint.Text else "none") .. ")")
	end
	table.insert(notes, "no letters; the cog says " .. hint.Text)
	shot("controller HUD")
	press(Enum.KeyCode.ButtonL1)
	if not overlay.Visible then return fail("the bumper didn't open the menu") end
	local first, inside = selectedIn(overlay)
	if not inside then return fail("the menu grid opened with nothing selected in it (" .. tostring(first) .. ")") end
	if first.Name == "Close" then return fail("the menu grid opened on its close button") end
	table.insert(notes, "the bumper opens the grid on " .. first.Name)
	shot("controller menu grid")
	local shopButton = first.Parent:FindFirstChild("Shop")
	if not shopButton then return fail("no Shop in the menu grid") end
	click(shopButton)
	local inShop, shopInside = selectedIn(overlay)
	if not shopInside then return fail("the Shop opened with the selection left behind (" .. tostring(inShop) .. ")") end
	table.insert(notes, "the Shop takes the selection on " .. inShop:GetFullName():gsub("^.*ShopOverlay%.", ""))
	shot("controller shop")
	press(Enum.KeyCode.ButtonL1)
	local back, backInside = selectedIn(overlay)
	if not backInside or not back.Parent:FindFirstChild("Skills") then return fail("the bumper didn't go back to the grid (" .. tostring(back) .. ")") end
	click(back.Parent.Skills)
	local onMap, mapInside = selectedIn(overlay)
	if not mapInside then return fail("the skill map opened with nothing selected (" .. tostring(onMap) .. ")") end
	table.insert(notes, "the skill map takes the selection on " .. onMap.Name)
	shot("controller skill map")
	press(Enum.KeyCode.ButtonB)
	if overlay.Visible then return fail("B didn't close the skill map") end
	if GuiService.SelectedObject then return fail("the selection stayed on " .. GuiService.SelectedObject:GetFullName() .. " after B") end
	table.insert(notes, "B closes the menu and lets go")
	local board = hudRoot:FindFirstChild("Server leaderboard")
	if board then
		local tall = board.AbsoluteSize.Y
		press(Enum.KeyCode.DPadDown)
		local folded = board.AbsoluteSize.Y
		press(Enum.KeyCode.DPadDown)
		if not (folded < tall and board.AbsoluteSize.Y == tall) then
			return fail(string.format("down on the D-pad didn't fold and open the miners board (%d, %d, %d)", tall, folded, board.AbsoluteSize.Y))
		end
		table.insert(notes, "down folds the miners board and opens it")
	end
	local offers = hudRoot:FindFirstChild("Featured offers", true)
	local tile
	for _, item in if offers then offers:GetDescendants() else {} do
		if item:IsA("GuiButton") and item.Visible and item.AbsoluteSize.X > 10 then tile = item break end
	end
	if tile then
		click(tile)
		local card = p.PlayerGui:FindFirstChild("Featured offer")
		if card and card.Enabled then
			local onCard, cardInside = selectedIn(card)
			if not cardInside or onCard.Name == "Shade" then return fail("an offer card opened without its own button selected (" .. tostring(onCard) .. ")") end
			shot("controller offer card")
			press(Enum.KeyCode.ButtonB)
			if card.Enabled then return fail("B didn't shut the offer card") end
			table.insert(notes, "an offer card takes the selection on " .. onCard.Name .. " and B shuts it")
		else
			table.insert(notes, "no offer card opened from " .. tile:GetFullName())
		end
	else
		table.insert(notes, "no featured offer on show")
	end
	report:FireServer("PASS controller: " .. table.concat(notes, "; "))
	return
end

-- DigPhoneCamera (run_dig.py --phone-camera): no dig. A touch screen (TestPhone) is in first person on the
-- surface and down the mine; Settings offers Third person camera, which lets the camera out (a little
-- way, at once) and back in when it's switched off. Screenshots in first and third person.
if rep:GetAttribute("DigPhoneCamera") then
	local camera = workspace.CurrentCamera
	local move = rep:WaitForChild("MiningDigMove")
	local Capture = game:GetService("CaptureService")
	local notes = {}
	local function fail(what) report:FireServer("FAIL: " .. what) end
	local function away() return (camera.CFrame.Position - camera.Focus.Position).Magnitude end
	local function go(where)
		if not move:InvokeServer(where) then error("couldn't move to the " .. where) end
		task.wait(2)
	end
	local function shot(name)
		Capture:CaptureScreenshot(function() end)
		step("shot " .. name)
		task.wait(0.5)
	end
	go("surface")
	if p.CameraMode ~= Enum.CameraMode.LockFirstPerson or away() > 1.5 then
		return fail(string.format("a touch screen isn't in first person on the surface (%s, %.1f)", tostring(p.CameraMode), away()))
	end
	shot("first person on the surface")
	go("mine")
	if away() > 1.5 then return fail(string.format("a touch screen isn't in first person down the mine (%.1f)", away())) end
	shot("first person in the mine")
	table.insert(notes, "first person on the surface and down the mine")
	-- Settings has the switch (P opens Settings).
	input:SendKey(true, Enum.KeyCode.P)
	task.wait(0.08)
	input:SendKey(false, Enum.KeyCode.P)
	local deadline = os.clock() + 4
	local row
	while os.clock() < deadline and not row do
		row = p.PlayerGui.MiningHUD:FindFirstChild("Third person camera", true)
		task.wait(0.1)
	end
	if not row then return fail("Settings has no Third person camera switch") end
	input:SendKey(true, Enum.KeyCode.P)
	task.wait(0.08)
	input:SendKey(false, Enum.KeyCode.P)
	table.insert(notes, "Settings offers Third person camera")
	net.Action:FireServer("Preference", "ThirdPerson", true)
	deadline = os.clock() + 4
	while os.clock() < deadline and p:GetAttribute("ThirdPerson") ~= true do task.wait(0.1) end
	task.wait(1.5)
	if p.CameraMode ~= Enum.CameraMode.Classic or away() < 5 then
		return fail(string.format("third person didn't let the camera out (%s, %.1f)", tostring(p.CameraMode), away()))
	end
	shot("third person in the mine")
	table.insert(notes, string.format("third person: out to %.1f", away()))
	net.Action:FireServer("Preference", "ThirdPerson", false)
	deadline = os.clock() + 4
	while os.clock() < deadline and p:GetAttribute("ThirdPerson") ~= false do task.wait(0.1) end
	task.wait(1)
	if p.CameraMode ~= Enum.CameraMode.LockFirstPerson or away() > 1.5 then
		return fail(string.format("first person didn't come back (%.1f)", away()))
	end
	table.insert(notes, "and back to first person")
	report:FireServer("PASS phone camera: " .. table.concat(notes, "; "))
	return
end

-- DigFirstTrip (run_dig.py --first-trip, with --touch): no dig. A new miner on the dig floor sees a hand
-- holding the Mine button; a tap on a block (Client init: tapInWorld, through the test hook) turns the
-- view onto it and mines it; with the first block broken the hand goes. --phone runs it in first person.
if rep:GetAttribute("DigFirstTrip") then
	local notes = {}
	local function fail(what) report:FireServer("FAIL: " .. what) end
	if p:GetAttribute("ExpeditionStep") ~= "Dig" then return fail("not a new miner (step " .. tostring(p:GetAttribute("ExpeditionStep")) .. ")") end
	if not rep:WaitForChild("MiningDigMove"):InvokeServer("mine") then return fail("couldn't go down the mine") end
	task.wait(2.5)
	local hand = p.PlayerGui:FindFirstChild("Coach hand", true)
	local layer = p.PlayerGui:FindFirstChild("Mine coach")
	if hand and not (layer and hand:IsDescendantOf(layer) and layer.DisplayOrder > p.PlayerGui.MiningHUD.DisplayOrder) then
		return fail("the hand isn't on its own layer over the HUD")
	end
	if hand and not hand.Parent.Visible then hand = nil end
	if not (hand and hand.Visible) then return fail("no hand on the Mine button for the first block") end
	table.insert(notes, "a hand holds the Mine button")
	-- While the hand holds it, the button's edge stays gold (and thicker), as when a thumb holds it.
	local edge = p.PlayerGui.MiningHUD:FindFirstChild("Mine", true):FindFirstChild("Disc"):FindFirstChildOfClass("UIStroke")
	local gold, deadline = false, os.clock() + 4
	while os.clock() < deadline and not gold do
		gold = edge ~= nil and edge.Thickness > 4 and edge.Color.R > 0.9 and edge.Color.B < 0.5
		task.wait(0.03)
	end
	if not gold then return fail("the Mine button's edge never turned gold while the hand held it") end
	task.wait(0.2)
	if not (edge.Thickness > 4 and edge.Color.B < 0.5) then return fail("the gold edge didn't stay while the hand held") end
	table.insert(notes, "its edge stays gold while held")
	game:GetService("CaptureService"):CaptureScreenshot(function() end)
	step("shot the hand on Mine")
	task.wait(0.6)
	-- A block to tap: within reach, its top in view and not hidden behind anything.
	local camera = workspace.CurrentCamera
	local sight = RaycastParams.new()
	sight.FilterDescendantsInstances = { char }
	local best, bestAt, bestDistance
	for _, folder in game:GetService("CollectionService"):GetTagged(Config.MineBlockTag) do
		for _, block in folder:GetChildren() do
			if not block:IsA("BasePart") then continue end
			local top = block.Position + Vector3.yAxis * (block.Size.Y / 2)
			local distance = (top - head.Position).Magnitude
			if distance < 6 or distance > 20 or (bestDistance and distance >= bestDistance) then continue end
			local at, seen = camera:WorldToViewportPoint(top)
			if not seen then continue end
			local ray = camera:ViewportPointToRay(at.X, at.Y)
			local hit = workspace:Raycast(ray.Origin, ray.Direction * 200, sight)
			if hit and hit.Instance == block then best, bestAt, bestDistance = block, Vector2.new(at.X, at.Y), distance end
		end
	end
	if not best then return fail("no block in view to tap") end
	local mined = p:GetAttribute("Mined") or 0
	p.PlayerScripts:WaitForChild("Client"):WaitForChild("MiningTestTap"):Fire(bestAt)
	step(string.format("tap %s at %s, camera %.1f from its focus", best.Name, tostring(best.Position - origin),
		(camera.CFrame.Position - camera.Focus.Position).Magnitude))
	local deadline = os.clock() + 6
	while os.clock() < deadline and not (best.Parent == nil and (p:GetAttribute("Mined") or 0) > mined) do task.wait(0.1) end
	if best.Parent ~= nil or (p:GetAttribute("Mined") or 0) <= mined then return fail("a tap on a " .. best.Name .. " didn't mine it") end
	table.insert(notes, string.format("a tap mined the %s %.0f studs off", best.Name, bestDistance))
	task.wait(1)
	if hand.Parent.Visible then return fail("the hand stayed after the first block") end
	table.insert(notes, "the hand goes after the first block")
	report:FireServer("PASS first trip: " .. table.concat(notes, "; "))
	return
end

-- DigSale (run_dig.py --sale): no dig. A new miner with a full starter pack (the HUD still part way in,
-- no wallet yet) is taken to the Sell counter. The first sale is one tap: the prompt sells at once, with
-- no hold and no menu. The cash-in plays (screenshots through it, in tmp-capture-storage): gems out
-- of the miner, the total counting up, the punch with its FIRST SALE! stamp, then the coins into the
-- wallet, which comes in with them. After it, a tap opens the menu again.
if rep:GetAttribute("DigSale") then
	local Capture = game:GetService("CaptureService")
	local notes = {}
	local safe = p.PlayerGui.MiningHUD.SafeArea
	local hudRoot = safe.HUD
	local function fail(what) report:FireServer("FAIL: " .. what) end
	if p:GetAttribute("ExpeditionStep") ~= "Sell" or (p:GetAttribute("Used") or 0) == 0 then
		return fail("not a first-trip miner with a full pack (step " .. tostring(p:GetAttribute("ExpeditionStep")) .. ")")
	end
	if hudRoot.Wallet.Visible then return fail("the wallet shows before the first sale") end
	-- The first trip's wall in the mine doorway (Client.FirstTripGate): with ore to sell, a miner out in
	-- front can't walk back in, and is told why; one inside walks straight out.
	local origin, entrance = net:GetAttribute("Origin"), net:GetAttribute("Entrance")
	local humanoid = char:WaitForChild("Humanoid")
	local front, hall = entrance + Vector3.zAxis * 6, Vector3.new(origin.X, entrance.Y, origin.Z - 14)
	local function said(text)
		for _, item in safe:GetDescendants() do
			if item:IsA("TextLabel") and item.Visible and item.Text == text then return true end
		end
		return false
	end
	-- What the doorway said while walking (its words last a couple of seconds).
	local heard = {}
	local function walk(from, to, seconds)
		char:PivotTo(CFrame.lookAt(from, Vector3.new(to.X, from.Y, to.Z)))
		task.wait(0.5)
		humanoid:MoveTo(to)
		local deadline = os.clock() + seconds
		local ticks = 0
		while os.clock() < deadline and ((root.Position - to) * Vector3.new(1, 0, 1)).Magnitude > 3 do
			if said("Sell your rocks first") then heard.sell = true end
			-- A scripted walk can be cancelled under a humanoid (a player's own keys never are): ask again.
			ticks += 1
			if ticks % 5 == 0 then humanoid:MoveTo(to) end
			task.wait(0.1)
		end
		return (root.Position - origin).Z
	end
	do
		char:PivotTo(CFrame.new(front))
		task.wait(0.5)
		local gate = workspace:FindFirstChild("First trip gate")
		step(string.format("gate: entrance %s from the origin, front z %.1f, wall %s shut %s", tostring(entrance - origin),
			(front - origin).Z, if gate then tostring(gate.Position - origin) else "none", tostring(gate and gate.CanCollide)))
	end
	local stopped = walk(front, hall, 4)
	if stopped < -1.4 then return fail(string.format("a miner with ore to sell walked back into the mine (z %.1f)", stopped)) end
	if not heard.sell then return fail("bumping the doorway didn't say to sell first") end
	-- The camera turns to the Sell counter (FirstTripGate's onBlocked, the guide's turn).
	task.wait(1.4)
	do
		local sell = net:GetAttribute("SellPosition")
		local look = workspace.CurrentCamera.CFrame.LookVector * Vector3.new(1, 0, 1)
		local want = typeof(sell) == "Vector3" and (sell - root.Position) * Vector3.new(1, 0, 1)
		local angle = if want and look.Magnitude > 0.01 then math.deg(math.acos(math.clamp(look.Unit:Dot(want.Unit), -1, 1))) else 180
		if angle > 45 then return fail(string.format("the doorway didn't turn the camera to Sell (%.0f degrees off)", angle)) end
		table.insert(notes, string.format("the camera turned to Sell (%.0f degrees off)", angle))
	end
	table.insert(notes, string.format("the doorway stops a miner with ore to sell (z %.1f) and says to sell first", stopped))
	local out = walk(hall, front, 6)
	if out < 2 then return fail(string.format("a miner in the mine couldn't walk out (z %.1f)", out)) end
	table.insert(notes, "a miner inside walks out")
	-- Surfacing lands a miner on the entrance, just in front of the doorway: the wall is already up
	-- behind them, and walking straight back in is stopped.
	char:PivotTo(CFrame.new(hall))
	task.wait(0.6)
	local back = walk(entrance, hall, 4)
	if back < -1.4 then return fail(string.format("straight back in from where Surface lands (z %.1f)", back)) end
	table.insert(notes, "shut behind a miner just come up")
	if not rep:WaitForChild("MiningDigToSell"):InvokeServer() then return fail("couldn't reach the Sell counter") end
	task.wait(2)
	local prompt
	for _, item in game:GetService("CollectionService"):GetTagged("OreSellPrompt") do prompt = item end
	if not prompt then return fail("no Sell prompt") end
	if prompt.HoldDuration ~= 0 or prompt.ActionText ~= "Sell pack" then
		return fail(string.format("the first sale isn't one tap (hold %s, %q)", tostring(prompt.HoldDuration), prompt.ActionText))
	end
	table.insert(notes, "one-tap prompt reads " .. prompt.ObjectText)
	local value = p:GetAttribute("BagValue")
	local started = os.clock()
	prompt:InputHoldBegin()
	task.wait(0.05)
	prompt:InputHoldEnd()
	local seen = {}
	local function look()
		if safe:FindFirstChild("Sale gem") then seen.gems = true end
		local receipt = safe:FindFirstChild("Sale receipt")
		if receipt then
			seen.receipt = true
			local ribbon = receipt:FindFirstChild("Stamp")
			if ribbon then seen.stamp = ribbon:FindFirstChildOfClass("TextLabel").Text end
		end
		if hudRoot.Wallet.Visible then seen.wallet = seen.wallet or os.clock() - started end
		if safe.ShopOverlay.Visible then seen.menu = true end
	end
	for _, moment in { { "gems flying", 0.45 }, { "counting up", 0.85 }, { "the punch", 1.3 }, { "coins to the wallet", 2 }, { "after", 3.4 } } do
		while os.clock() - started < moment[2] do
			look()
			task.wait()
		end
		Capture:CaptureScreenshot(function() end)
		step("shot " .. moment[1])
		table.insert(notes, "shot " .. moment[1])
	end
	look()
	if (p:GetAttribute("Used") or 0) ~= 0 or (p:GetAttribute("Gold") or 0) < value then
		return fail(string.format("one tap didn't sell the pack (used %s, gold %s of %s)", tostring(p:GetAttribute("Used")), tostring(p:GetAttribute("Gold")), tostring(value)))
	end
	if p:GetAttribute("ExpeditionStep") ~= "Upgrade" then return fail("the sale didn't move the trip on") end
	if seen.menu then return fail("the first sale opened the menu") end
	if not (seen.receipt and seen.gems) then return fail("no cash-in (receipt " .. tostring(seen.receipt) .. ", gems " .. tostring(seen.gems) .. ")") end
	if seen.stamp ~= "FIRST SALE!" then return fail("no FIRST SALE! stamp (" .. tostring(seen.stamp) .. ")") end
	if not seen.wallet then return fail("the wallet never came in") end
	table.insert(notes, string.format("sold %d G in one tap; gems, the FIRST SALE! stamp; the wallet in at %.1fs", p:GetAttribute("Gold"), seen.wallet))
	if prompt.HoldDuration == 0 or prompt.ActionText ~= "Tap to choose ores" then
		return fail(string.format("after the first sale the prompt stayed one tap (hold %s, %q)", tostring(prompt.HoldDuration), prompt.ActionText))
	end
	table.insert(notes, "then the prompt holds to sell and taps for the menu")
	local gate = workspace:FindFirstChild("First trip gate")
	if not (gate and gate.CanCollide) then return fail("the doorway opened before the first upgrade was bought") end
	table.insert(notes, "the doorway stays shut until the upgrade is bought")
	report:FireServer("PASS sale: " .. table.concat(notes, "; "))
	return
end

-- DigCaves (run_dig.py --caves): no dig. The big caves (Shared.Caves) are in this mine; the server
-- checks their rock (Driver). Here: a new miner starts at the mine door with only the guide's words on
-- screen; a screenshot of the hall; then down to a cave far below, broken into as a miner would, with
-- screenshots; a lost miner's chest opened there, its reel caught spinning and landed; and the fold tabs.
if rep:GetAttribute("DigCaves") then
	local Capture = game:GetService("CaptureService")
	local camera = workspace.CurrentCamera
	local notes = {}
	local function shot(name, wait)
		task.wait(wait or 2)
		Capture:CaptureScreenshot(function() end)
		table.insert(notes, name)
		step("shot " .. name)
		task.wait(0.4)
	end
	local hudRoot = p.PlayerGui.MiningHUD.SafeArea.HUD
	-- The miner starts at the mine door (a new miner on their first trip), the HUD all but bare.
	local entrance = net:GetAttribute("Entrance")
	local fromDoor = (root.Position - entrance) * Vector3.new(1, 0, 1)
	if fromDoor.Magnitude > 16 then
		return report:FireServer(string.format("FAIL: a new miner (step %s) spawned %s from the door",
			tostring(p:GetAttribute("ExpeditionStep")), tostring(root.Position - entrance)))
	end
	task.wait(0.5)
	for _, name in { "Menu buttons", "Reward buttons", "Haul", "Wallet", "Location" } do
		local item = hudRoot:FindFirstChild(name)
		if item and item.Visible then return report:FireServer("FAIL: a new miner sees the " .. name .. " before mining") end
	end
	table.insert(notes, "spawned at the door with a bare HUD")
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(origin + Vector3.new(0, 8, -3), origin + Vector3.new(0, -6, -50))
	shot("hall", 4)
	camera.CameraType = Enum.CameraType.Custom
	-- Skipping the guide brings the whole HUD.
	net.Action:FireServer("SkipExpedition")
	local whole = os.clock() + 5
	while os.clock() < whole and not (hudRoot["Menu buttons"].Visible and hudRoot.Haul.Visible) do task.wait(0.1) end
	if not (hudRoot["Menu buttons"].Visible and hudRoot.Haul.Visible and hudRoot["Reward buttons"].Visible) then
		return report:FireServer("FAIL: the HUD didn't come back once the guide was skipped")
	end
	table.insert(notes, "the whole HUD once the guide is done")
	-- Into a cavern far below, broken into as a miner would: the cave round about opens, and the
	-- miner must stay there (not be sent up as if they were outside the mine).
	local spot = rep:GetAttribute("DigCaveSpot")
	if typeof(spot) ~= "Vector3" then return report:FireServer("FAIL: no cave to visit") end
	-- A teleport this far would land before the rock there has streamed in: stream it first, then the
	-- server moves the miner (a move made here might not reach it before its own checks).
	pcall(p.RequestStreamAroundAsync, p, spot, 8)
	if not rep:WaitForChild("MiningDigVisit"):InvokeServer() then return report:FireServer("FAIL: couldn't visit the cave") end
	task.wait(3)
	if (root.Position - spot).Magnitude > 30 then
		return report:FireServer("FAIL: a miner in a cave was moved to " .. tostring(root.Position - origin))
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(root.Position + Vector3.new(0, 3, 0), root.Position + Vector3.new(40, -4, 10))
	shot("in a cave")
	camera.CFrame = CFrame.lookAt(root.Position + Vector3.new(0, 3, 0), root.Position + Vector3.new(-30, 8, -30))
	shot("in a cave, the other way")
	-- A lost miner's chest at the miner's feet, opened: the reel spins and lands on the reward.
	local opened = rep:WaitForChild("MiningDigCache"):InvokeServer()
	if not opened then return report:FireServer("FAIL: the cache didn't open") end
	local reel = p.PlayerGui:WaitForChild("Cache reel", 5)
	local began = os.clock()
	while os.clock() - began < 3 and not (reel and reel.Enabled) do task.wait(0.05) end
	if not (reel and reel.Enabled) then return report:FireServer("FAIL: no reel for the cache") end
	shot("cache reel spinning", 1.2)
	shot("cache reel landed", 2.4)
	local landed = ""
	for _, item in reel.Panel:GetChildren() do
		if item:IsA("TextLabel") and item.Text ~= "LOST MINER'S CHEST" and item.Text ~= "" then landed = item.Text end
	end
	if landed == "" then return report:FireServer("FAIL: the cache reel landed on nothing") end
	table.insert(notes, "cache gave " .. landed)
	camera.CameraType = Enum.CameraType.Custom
	-- The fold tabs: each folds its side away and brings it back.
	local function click(button)
		local xy = button.AbsolutePosition + button.AbsoluteSize * 0.5 + game:GetService("GuiService"):GetGuiInset()
		input:SendMousePosition(xy)
		task.wait(0.07)
		input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)
		task.wait(0.07)
		input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
		task.wait(0.4)
	end
	local leftTab, rightTab = hudRoot:FindFirstChild("Fold left"), hudRoot:FindFirstChild("Fold right")
	if not (leftTab and rightTab and leftTab.Visible and rightTab.Visible) then return report:FireServer("FAIL: no fold tabs") end
	-- On touch screens the right tab sits under the right-hand column, clear of its buttons.
	local stats = hudRoot["Equipment and level"]
	for _, item in { hudRoot["Reward buttons"], hudRoot.Haul, stats } do
		local a0, a1 = rightTab.AbsolutePosition, rightTab.AbsolutePosition + rightTab.AbsoluteSize
		local b0, b1 = item.AbsolutePosition, item.AbsolutePosition + item.AbsoluteSize
		if item.Visible and a0.X < b1.X and a1.X > b0.X and a0.Y < b1.Y and a1.Y > b0.Y then
			return report:FireServer("FAIL: the right fold tab sits on the " .. item.Name)
		end
	end
	shot("sides out", 0.5)
	click(leftTab)
	click(rightTab)
	if hudRoot["Menu buttons"].Visible or hudRoot["Reward buttons"].Visible or hudRoot.Haul.Visible or stats.Visible then
		return report:FireServer("FAIL: the fold tabs left a side showing")
	end
	shot("sides folded", 0.5)
	click(leftTab)
	click(rightTab)
	if not (hudRoot["Menu buttons"].Visible and hudRoot["Reward buttons"].Visible and hudRoot.Haul.Visible and stats.Visible) then
		return report:FireServer("FAIL: the fold tabs didn't bring a side back")
	end
	table.insert(notes, "sides fold and come back")
	report:FireServer("PASS caves: " .. table.concat(notes, "; ") .. "; " .. tostring(rep:GetAttribute("DigCaveRock")))
	return
end

-- DigDepthShots (run_dig.py --depth-shots): no dig. Plays the first-visit depths scene and takes
-- screenshots through it (Studio keeps them in tmp-capture-storage).
if rep:GetAttribute("DigDepthShots") then
	local Depths = require(p.PlayerScripts.Client.DepthsCutscene)
	local Capture = game:GetService("CaptureService")
	local notes = {}
	game:GetService("LogService").MessageOut:Connect(function(message, kind)
		if kind ~= Enum.MessageType.MessageOutput and string.find(string.lower(message), "depths") then table.insert(notes, message) end
	end)
	-- As a new miner sees it: just inside the doorway, facing in.
	char:PivotTo(CFrame.lookAt(origin + Vector3.new(0, 3.5, -10), origin + Vector3.new(0, 3.5, -30)))
	-- Holes other miners left (taken away on this screen only), and the dirt that covers them.
	for _, folder in game:GetService("CollectionService"):GetTagged(Config.MineBlockTag) do
		for _, part in folder:GetChildren() do
			local at = part:IsA("BasePart") and (part.Position - origin)
			if at and at.Y < Config.FloorY and at.Y > Config.FloorY - Config.Cell and (math.floor(at.X / Config.Cell) + math.floor(at.Z / Config.Cell)) % 3 == 0 then
				part:Destroy()
			end
		end
	end
	task.wait(0.3)
	Capture:CaptureScreenshot(function() end)
	Depths.cover(true)
	local cover = workspace:FindFirstChild("Floor cover")
	table.insert(notes, "cover " .. (if cover then #cover:GetChildren() else 0))
	task.wait(1.7)
	Capture:CaptureScreenshot(function() end)
	task.wait(0.3)
	assert(Depths.play(function() Depths.cover(false) end), "the depths scene didn't start")
	local started = os.clock()
	for _, at in { 0.9, 1.75, 2.6, 4.4, 6.3, 8.3, 10.0, 11.2, 12.4, 13.7 } do
		while os.clock() - started < at do RunService.RenderStepped:Wait() end
		Capture:CaptureScreenshot(function() end)
		local set = workspace:FindFirstChild("Depths set")
		if at == 10.0 and set then
			table.insert(notes, string.format("set %d", #set:GetChildren()))
		end
	end
	task.wait(1.5)
	report:FireServer("PASS depth shots taken; " .. table.concat(notes, "; "))
	return
end

-- DigShots (run_dig.py --shots LEVEL): no dig. Plays the forge scene for that Power level and takes
-- screenshots through it, printed for run_dig.py to save as pictures.
if (tonumber(rep:GetAttribute("DigShots")) or 0) > 0 then
	local Forge = require(p.PlayerScripts.Client.ForgeCutscene)
	local Capture = game:GetService("CaptureService")
	local Assets = game:GetService("AssetService")
	local Encoding = game:GetService("EncodingService")
	assert(Forge.play(rep:GetAttribute("DigShots")), "the forge scene didn't start")
	local started, ids = os.clock(), {}
	for n, at in { 0.6, 1.85, 3.45, 4.32, 5.3, 7.0 } do
		while os.clock() - started < at do RunService.RenderStepped:Wait() end
		Capture:CaptureScreenshot(function(id) ids[n] = id end)
	end
	task.wait(2)
	Forge.skip()
	for n = 1, 6 do
		local id = ids[n]
		if not id then
			print("MINING_DIG_STEP shot " .. n .. " never came")
			continue
		end
		local ok, image = pcall(function() return Assets:CreateEditableImageAsync(Content.fromUri(id)) end)
		if not ok then
			print("MINING_DIG_STEP shot " .. n .. " couldn't be read: " .. tostring(image))
			continue
		end
		local size = image.Size
		local w, h = size.X // 2, size.Y // 2
		local full = image:ReadPixelsBuffer(Vector2.zero, size)
		local half = buffer.create(w * h * 4)
		for y = 0, h - 1 do
			for x = 0, w - 1 do
				buffer.writeu32(half, (y * w + x) * 4, buffer.readu32(full, ((y * 2) * size.X + x * 2) * 4))
			end
			if y % 40 == 0 then task.wait() end
		end
		local packed = buffer.tostring(Encoding:Base64Encode(Encoding:CompressBuffer(half, Enum.CompressionAlgorithm.Zstd, 9)))
		local chunk = 3000
		local parts = math.ceil(#packed / chunk)
		for i = 1, parts do
			print(string.format("MINING_DIG_SHOT %d %d %d %d/%d %s", n, w, h, i, parts, string.sub(packed, (i - 1) * chunk + 1, i * chunk)))
			if i % 20 == 0 then task.wait() end
		end
	end
	report:FireServer("PASS shots taken")
	return
end

-- DigSurface (run_dig.py --surface N): no dig. A shaft 3 blocks across is mined out 20 deep, and N times the
-- miner stands at the bottom and presses R. Each time the screen must go black and clear with them
-- outside at the entrance, and they must still be there two seconds later.
if rep:GetAttribute("DigSurface") and rep:GetAttribute("DigSurface") > 0 then
	local function finish(result)
		print("MINING_DIG_SURFACE " .. result)
		report:FireServer(result)
	end
	local trips = rep:GetAttribute("DigSurface")
	local cells = {}
	-- Three blocks across, so a miner still at full size when they land isn't pushed into the rock.
	for y = -1, -20, -1 do
		for x = -1, 1 do
			for z = -7, -5 do table.insert(cells, Vector3.new(x, y, z)) end
		end
	end
	step("hollowed " .. tostring(rep:WaitForChild("MiningDigHollow"):InvokeServer(cells)))
	local entrance = net:GetAttribute("Entrance")
	local floorY = origin.Y + Config.FloorY
	-- Over the shaft on the hall floor: from there they drop to the bottom as a miner would. (Put straight
	-- at the bottom, the server can catch them on the way there inside solid rock, and sends them up.)
	local above = Vector3.new(origin.X + 0.5 * Config.Cell, floorY + 3.5, origin.Z - 5.5 * Config.Cell)
	local shade = p.PlayerGui:WaitForChild("SurfaceReturn")
	local stuck = {}
	for trip = 1, trips do
		char = p.Character
		root = char:WaitForChild("HumanoidRootPart")
		char:PivotTo(CFrame.new(above))
		waitFor(function() return root.Position.Y < floorY - 19 * Config.Cell end, 8, "dropped down the shaft on trip " .. trip)
		-- Long enough for the server to see them down there (and fit them to the mine) through the lag.
		task.wait(1 + 2 * (rep:GetAttribute("DigLag") or 0))
		local button = p.PlayerGui:FindFirstChild("Surface", true)
		print(string.format("MINING_DIG_SURFACE trip %d pressing R at %s (%.1f studs under the floor), Surface button %s",
			trip, tostring(root.Position - origin), floorY - root.Position.Y,
			if button then tostring(button.Visible and button.Parent.Visible) .. " " .. button:GetFullName() else "missing"))
		local pressed = os.clock()
		input:SendKey(true, Enum.KeyCode.R)
		task.wait(0.05)
		input:SendKey(false, Enum.KeyCode.R)
		-- R reaches the server and its answer comes back: two trips through the lag.
		waitFor(function() return shade.Enabled end, 4 + 3 * (rep:GetAttribute("DigLag") or 0), "R didn't start trip " .. trip)
		local black = os.clock()
		waitFor(function() return not shade.Enabled end, 25, "the screen stayed black on trip " .. trip)
		local cleared = os.clock()
		local atFade = (root.Position - entrance).Magnitude
		task.wait(2)
		local after = (root.Position - entrance).Magnitude
		print(string.format("MINING_DIG_SURFACE trip %d: black after %.1fs for %.1fs; %.1f studs from the entrance as it cleared, %.1f two seconds on",
			trip, black - pressed, cleared - black, atFade, after))
		if atFade > 10 or after > 10 then table.insert(stuck, trip) end
	end
	if #stuck > 0 then
		return finish(string.format("FAIL: still in the mine after %d of %d trips (trips %s)", #stuck, trips, table.concat(stuck, ", ")))
	end
	return finish(string.format("PASS %d trips up with R, every one ending outside", trips))
end

-- DigGuards (run_dig.py --guards): no dig. The front three rows of the hall are mined out 30 blocks
-- deep; the miner walks in at the doorway and round the hole on the ledge to the rock beyond it,
-- and must never drop. There they aim over the boards at the rock under the ledge, which must be
-- picked out and mined. Then, as if their pick were the starter one, they step off into the hole and
-- must land on the pick floor at the top of Hard Stone (row 27), not the bottom of the hole (row 30).
if rep:GetAttribute("DigGuards") then
	local function finish(result)
		print("MINING_DIG_GUARDS " .. result)
		report:FireServer(result)
	end
	local human = char:FindFirstChildOfClass("Humanoid")
	local floorY = origin.Y + Config.FloorY
	local cells = {}
	for z = -4, -2 do
		for x = -5, 4 do
			for y = -1, -30, -1 do table.insert(cells, Vector3.new(x, y, z)) end
		end
	end
	local removed = rep:WaitForChild("MiningDigHollow"):InvokeServer(cells)
	step("hollowed " .. tostring(removed))
	local guards = workspace:WaitForChild("Mine guards", 10)
	if not guards or #guards:GetChildren() < 5 then return finish("FAIL: no ledge or pick floor") end
	-- In the doorway, facing in, with the hole just ahead.
	char:PivotTo(CFrame.lookAt(origin + Vector3.new(0, 3.5, -2), origin + Vector3.new(0, 3.5, -20)))
	task.wait(2)
	local lowest = root.Position.Y
	local function walk(x, z, what)
		local goal = origin + Vector3.new(x, 0, z)
		human:MoveTo(Vector3.new(goal.X, root.Position.Y, goal.Z))
		local deadline, began, frames = os.clock() + 12, os.clock(), 0
		while os.clock() < deadline do
			RunService.Heartbeat:Wait()
			frames += 1
			-- A scripted walk can be cancelled under a humanoid (a player's own keys never are): ask again.
			if frames % 30 == 0 then human:MoveTo(Vector3.new(goal.X, root.Position.Y, goal.Z)) end
			if frames % 40 == 0 and os.clock() - began > 3 then
				local ray = RaycastParams.new()
				ray.FilterDescendantsInstances = { char }
				local ahead = workspace:Raycast(root.Position, (goal - root.Position) * Vector3.new(1, 0, 1), ray)
				local touching = {}
				for _, part in char:GetChildren() do
					if part:IsA("BasePart") then
						for _, other in workspace:GetPartsInPart(part) do
							if not other:IsDescendantOf(char) then touching[other.Name] = true end
						end
					end
				end
				local names = {}
				for name in touching do table.insert(names, name) end
				print(string.format("MINING_DIG_WALK %s at %s state %s walkTo %s ahead %s scale %.2f anchored %s speed %s floor %s vel %s touching %s",
					what, tostring(root.Position - origin), human:GetState().Name, tostring(human.WalkToPoint - origin),
					if ahead then ahead.Instance:GetFullName() .. " " .. string.format("%.1f", ahead.Distance) else "clear",
					char:GetScale(), tostring(root.Anchored), tostring(human.WalkSpeed), human.FloorMaterial.Name,
					tostring(root.AssemblyLinearVelocity), table.concat(names, ",")))
			end
			lowest = math.min(lowest, root.Position.Y)
			if root.Position.Y < floorY - 2 then return string.format("FAIL: fell off the ledge %s (%.1f studs down)", what, floorY - root.Position.Y) end
			if Vector2.new(root.Position.X - goal.X, root.Position.Z - goal.Z).Magnitude < 1 then return nil end
		end
		return string.format("FAIL: didn't reach %s at %s (%.0f frames a second)", what, tostring(root.Position - origin),
			frames / (os.clock() - began))
	end
	local edge = Config.HallHalfWidth - 1.5
	local front = Config.HallFront - 1.5
	for _, leg in { { 0, front, "the front ledge" }, { -edge, front, "the corner" }, { -edge, -33, "the end of the hole" }, { -20, -33, "the rock beyond" } } do
		local failed = walk(leg[1], leg[2], leg[3])
		if failed then return finish(failed) end
		step("reached " .. leg[3])
	end
	-- The rock along a wall is half under the ledge, and is mined through it: aimed at over the
	-- boards, the block under them is the one picked out, and holding the button mines it.
	local Ores = require(rep.Shared.Ores)
	local head = char:WaitForChild("Head")
	local blocks = OverlapParams.new()
	blocks.FilterType = Enum.RaycastFilterType.Include
	blocks.FilterDescendantsInstances = { workspace.CitrineCove.MineBlocks }
	local under, block
	for z = -6, -10, -1 do
		local at = origin + Vector3.new(-4.5 * Config.Cell, Config.FloorY - Config.Cell / 2, (z + 0.5) * Config.Cell)
		local found = workspace:GetPartBoundsInRadius(at, 0.5, blocks)[1]
		local ore = found and Ores.byName[found.Name]
		if ore and ore.hardness <= 1 then under, block = at, found break end
	end
	if not block then return finish("FAIL: no soft block along the wall under the ledge") end
	-- A point on the boards a stud out from the wall, over that block.
	local lift = require(p.PlayerScripts.Client.MineGuards).ledgeLift
	local spot = Vector3.new(origin.X - Config.HallHalfWidth + 1, floorY + lift, under.Z)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep("Ledge camera", Enum.RenderPriority.Camera.Value + 1, function()
		camera.CFrame = CFrame.lookAt(head.Position, spot)
	end)
	local function letGo(failure)
		RunService:UnbindFromRenderStep("Ledge camera")
		camera.CameraType = Enum.CameraType.Custom
		return if failure then finish(failure) else nil
	end
	task.wait(0.3)
	-- A plain ray from the eye stops on the boards: the aim has to pass them.
	local plain = RaycastParams.new()
	plain.FilterDescendantsInstances = { char }
	local first = workspace:Raycast(head.Position, (spot - head.Position) * 1.2, plain)
	if not (first and string.find(first.Instance.Name, "^Ledge")) then
		return letGo("FAIL: the aim doesn't cross the ledge's boards: " .. tostring(first and first.Instance:GetFullName()))
	end
	local xy = camera.ViewportSize * 0.5
	input:SendMousePosition(xy)
	local function picked()
		local marker = workspace.MiningSelection:FindFirstChild("Selected block")
		return marker ~= nil and (marker.Position - under).Magnitude < 0.05
	end
	local deadline = os.clock() + 4
	while not picked() and os.clock() < deadline do task.wait(0.1) end
	if not picked() then
		local marker = workspace.MiningSelection:FindFirstChild("Selected block")
		return letGo("FAIL: through the ledge, the block under it isn't picked out; marker at "
			.. tostring(marker and marker.Position - origin))
	end
	local used = p:GetAttribute("Used") or 0
	input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)
	deadline = os.clock() + 12
	while (p:GetAttribute("Used") or 0) <= used and os.clock() < deadline do task.wait(0.1) end
	input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
	if (p:GetAttribute("Used") or 0) <= used then
		return letGo("FAIL: holding the button over the ledge didn't mine the " .. block.Name .. " under it")
	end
	letGo()
	step("mined the " .. block.Name .. " under the ledge through its boards")
	-- The starter pick: the floor moves up to the top of Hard Stone.
	p:SetAttribute("Power", 1)
	task.wait(0.2)
	char:PivotTo(CFrame.new(origin + Vector3.new(0, 3.5, -18)))
	task.wait(4)
	local feet = root.Position.Y - human.HipHeight - root.Size.Y / 2
	local onFloor = floorY - 27 * Config.Cell
	print(string.format("MINING_DIG_GUARDS landed %.1f studs down; pick floor %.1f, hole bottom %.1f",
		floorY - feet, floorY - onFloor, 30 * Config.Cell))
	if math.abs(feet - onFloor) > 1.5 then
		return finish(string.format("FAIL: landed %.1f studs down, not on the pick floor %.1f down", floorY - feet, floorY - onFloor))
	end
	-- A see-through barrier with its requirement written on it, under the miner.
	local barrier, sign = guards:FindFirstChild("Pick floor"), guards:FindFirstChild("Pick floor sign")
	local label
	for _, item in (if sign then sign:GetDescendants() else {}) do
		if item:IsA("TextLabel") and item.Text == "POWER 2" then label = item break end
	end
	if not (barrier and barrier.Material == Enum.Material.ForceField and barrier.Transparency < 1) then
		return finish("FAIL: the pick floor isn't a visible force field")
	elseif not (label and label.TextFits) then
		return finish("FAIL: the pick floor doesn't say what it needs: " .. tostring(label and label.Text))
	elseif math.abs(sign.Position.Y - onFloor) > 0.5 or Vector2.new(sign.Position.X - root.Position.X, sign.Position.Z - root.Position.Z).Magnitude > 13 then
		return finish("FAIL: the requirement isn't under the miner: " .. tostring(sign.Position - root.Position))
	end
	print("MINING_DIG_GUARDS barrier says " .. label.Text)
	return finish(string.format("PASS ledge round the hole (lowest %.1f over the floor), rock under it mined through it, pick floor caught a starter pick at row 27", lowest - floorY))
end
-- DigCaveFall (run_dig.py --cave-fall): down a column from the dig floor into a big cave whose blocks
-- reach this client late (the Driver holds them back). The miner must land in the cave and stay there:
-- not fall through its floor, nor be sent back up to the surface.
if rep:GetAttribute("DigCaveFall") then
	local spot = rep:GetAttribute("DigCaveFallSpot")
	local deadline = os.clock() + 30
	while spot == nil and os.clock() < deadline do
		task.wait(0.1)
		spot = rep:GetAttribute("DigCaveFallSpot")
	end
	local x, z, caveRow, tall = string.match(tostring(spot), "^(-?%d+),(-?%d+),(%d+),(%d+)$")
	if not x then return report:FireServer("FAIL: no cave under the dig floor (" .. tostring(spot) .. ")") end
	x, z, caveRow, tall = tonumber(x), tonumber(z), tonumber(caveRow), tonumber(tall)
	local guard = { asked = 0, stood = 0, timedOut = 0 }
	game:GetService("LogService").MessageOut:Connect(function(message)
		if string.match(message, "^MINING_TRACE [%d%.]+ ground asked") then
			guard.asked += 1
		elseif string.match(message, "^MINING_TRACE [%d%.]+ ground stand%-in") then
			guard.stood += 1
		elseif string.match(message, "^MINING_TRACE [%d%.]+ ground hold timed out") then
			guard.timedOut += 1
		end
	end)
	char:PivotTo(CFrame.new(origin + Vector3.new((x + 0.5) * Config.Cell, 3.5, (z + 0.5) * Config.Cell)))
	task.wait(1.5)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep("Dig camera", Enum.RenderPriority.Camera.Value + 1, function()
		local eye = head.Position + Vector3.yAxis * 0.5
		camera.CFrame = CFrame.lookAt(eye, eye - Vector3.yAxis, Vector3.zAxis)
	end)
	local xy = camera.ViewportSize * 0.5
	input:SendMousePosition(xy)
	task.wait(0.2)
	input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)
	local floorY = origin.Y + Config.FloorY
	local function feetRow() return math.floor((floorY - (root.Position.Y - 3)) / Config.Cell) end
	local started, wasDeep, problem = os.clock(), false, nil
	-- Down to the cave's roof, then through it.
	while feetRow() < caveRow and not problem do
		RunService.Heartbeat:Wait()
		if feetRow() >= 2 then wasDeep = true end
		if wasDeep and root.Position.Y - 3 > floorY - 1 then problem = "sent back to the surface while digging" end
		if os.clock() - started > 45 then problem = string.format("only got to row %d of %d in 45s", feetRow(), caveRow) end
	end
	input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
	if problem then return report:FireServer("FAIL: " .. problem) end
	local brokeIn = os.clock() - started
	-- In the cave: where they end up over the next few seconds.
	local human = char:FindFirstChildOfClass("Humanoid")
	local lowest, watchUntil = feetRow(), os.clock() + 6
	while os.clock() < watchUntil do
		RunService.Heartbeat:Wait()
		lowest = math.max(lowest, feetRow())
		if root.Position.Y - 3 > floorY - 1 then
			return report:FireServer(string.format("FAIL: fell into the cave and was sent back to the surface (lowest row %d, cave rows %d-%d; ground asked %d, stood in %d)",
				lowest, caveRow, caveRow + tall - 1, guard.asked, guard.stood))
		end
	end
	local row = feetRow()
	local floorRow = caveRow + tall
	if lowest > floorRow + 1 then
		return report:FireServer(string.format("FAIL: fell through the cave floor to row %d (cave rows %d-%d)", lowest, caveRow, floorRow - 1))
	end
	if row < caveRow or human.FloorMaterial == Enum.Material.Air then
		return report:FireServer(string.format("FAIL: not standing in the cave after 6s (row %d, cave rows %d-%d, on %s)", row, caveRow, floorRow - 1, human.FloorMaterial.Name))
	end
	return report:FireServer(string.format("PASS broke into a cave %d blocks tall at row %d in %.1fs and stood on its floor (row %d); ground asked %d, %d stand-ins, %d holds timed out",
		tall, caveRow, brokeIn, row, guard.asked, guard.stood, guard.timedOut))
end
-- A dig-floor cell (DigCell "x,z"; the middle of the floor, where /test depth digs, by default).
local cx, cz = string.match(tostring(rep:GetAttribute("DigCell") or "0,-6"), "(-?%d+),(-?%d+)")
char:PivotTo(CFrame.new(origin + Vector3.new((tonumber(cx) + 0.5) * Config.Cell, 3.5, (tonumber(cz) + 0.5) * Config.Cell)))
task.wait(1.5)
local camera = workspace.CurrentCamera
camera.CameraType = Enum.CameraType.Scriptable
RunService:BindToRenderStep("Dig camera", Enum.RenderPriority.Camera.Value + 1, function()
	local eye = head.Position + Vector3.yAxis * 0.5
	camera.CFrame = CFrame.lookAt(eye, eye - Vector3.yAxis, Vector3.zAxis)
end)
local xy = camera.ViewportSize * 0.5
input:SendMousePosition(xy)
task.wait(0.2)
input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, true)

local compass = { seen = 0, shown = nil, buried = false }
local blockParams = OverlapParams.new()
blockParams.FilterType = Enum.RaycastFilterType.Include
blockParams.FilterDescendantsInstances = { workspace:WaitForChild("CitrineCove"):WaitForChild("MineBlocks") }
local function checkCompass()
	local at = p:GetAttribute("OreCompassAt")
	if typeof(at) ~= "Vector3" then return end
	compass.seen += 1
	local screen = p.PlayerGui:FindFirstChild("Ore compass (first person)")
	local text = screen and screen.Enabled and screen:FindFirstChildWhichIsA("TextLabel", true)
	if text and text.Text ~= "" then
		compass.shown = text.Text
		-- Over the pick cursor, never on it (the "Mine …" line goes under the cursor).
		local cursor = p.PlayerGui:FindFirstChild("MiningAim") and p.PlayerGui.MiningAim:FindFirstChild("Mining cursor")
		local line = text.Parent
		if cursor and cursor.Visible and line.AbsolutePosition.Y + line.AbsoluteSize.Y > cursor.AbsolutePosition.Y + 1 then
			compass.overlap = string.format("line bottom %.0f, cursor top %.0f", line.AbsolutePosition.Y + line.AbsoluteSize.Y, cursor.AbsolutePosition.Y)
		end
	end
	if not compass.buried and #workspace:GetPartBoundsInRadius(at, 1, blockParams) == 0 then
		compass.buried = true
		print("MINING_DIG_COMPASS buried " .. tostring(p:GetAttribute("OreCompassOre")) .. " at " .. tostring(at))
	end
end
-- Blocks broken on this screen, put back, and found already gone on the server (air there: a power
-- broke it first, as DigBore's does), from the client's own trace (MiningTrace is on here).
local broken, undone, gone = 0, 0, 0
game:GetService("LogService").MessageOut:Connect(function(message)
	if string.match(message, "^MINING_TRACE [%d%.]+ break ") then
		broken += 1
	elseif string.match(message, "^MINING_TRACE [%d%.]+ undone ") then
		undone += 1
	elseif string.match(message, "^MINING_TRACE [%d%.]+ gone ") then
		gone += 1
	end
end)
local refusing = (tonumber(rep:GetAttribute("TestRefuseEvery")) or 0) > 0
local started, startUsed = os.clock(), p:GetAttribute("Used") or 0
local wasDeep, result, took = false, nil, nil
local nextNote, lastGot, lastGain = 0, 0, os.clock()
while not result do
	RunService.Heartbeat:Wait()
	-- The view can change size after the test starts (Studio's saved window size): the pointer stays in
	-- its middle, off the HUD.
	if (camera.ViewportSize * 0.5 - xy).Magnitude > 1 then
		xy = camera.ViewportSize * 0.5
		input:SendMousePosition(xy)
	end
	local got = (p:GetAttribute("Used") or 0) - startUsed
	if checks then checkCompass() end
	local feet = root.Position.Y - 3
	local row = math.floor((origin.Y + Config.FloorY - feet) / Config.Cell)
	if row >= 2 then wasDeep = true end
	if os.clock() >= nextNote then
		nextNote = os.clock() + 1
		print(string.format("MINING_DIG_PROGRESS t=%.1f got=%d broken=%d row=%d", os.clock() - started, got, broken, row))
	end
	-- (With DigBore every cut drops the miner four rows, not one.)
	if row > broken * (if rep:GetAttribute("DigBore") then 4 else 1) + 2 then
		result = string.format("FAIL: fell to row %d with %d blocks broken (%.1fs)", row, broken, os.clock() - started)
	elseif undone > 0 and not refusing then
		result = string.format("FAIL: %d blocks broken on screen were put back (%d broken, %d given)", undone, broken, got)
	elseif wasDeep and feet > origin.Y + Config.FloorY - 1 then
		result = string.format("FAIL: sent back to the surface with %d blocks given (%.1fs)", got, os.clock() - started)
	elseif got > lastGot then
		lastGot, lastGain = got, os.clock()
	elseif os.clock() - lastGain > 8 then
		result = string.format("STOP: no new block for 8s after %d blocks at row %d (an ore the pick can't cut?)", got, row)
	end
	if result then
		-- decided above
	elseif got >= goal then
		result, took = "settle", os.clock() - started
	elseif os.clock() - started > limit then
		result = string.format("FAIL: only %d blocks in %ds (row %d)", got, limit, row)
	end
end
input:SendMouseButton(xy, Enum.UserInputType.MouseButton1, false)
if result == "settle" then
	-- The server catches up: it makes every cut shown on screen.
	local settleBy = os.clock() + 6
	while (p:GetAttribute("Used") or 0) - startUsed < broken - undone - gone and os.clock() < settleBy do
		RunService.Heartbeat:Wait()
	end
	local given = (p:GetAttribute("Used") or 0) - startUsed
	if given < broken - undone - gone then
		result = string.format("FAIL: %d blocks broken on screen, only %d given by the server", broken - undone - gone, given)
	else
		result = string.format("PASS %d blocks in %.1fs (%.2fs a block) at %s s lag; %d broken on screen, %d given, %d put back, %d already gone",
			goal, took, took / goal, tostring(rep:GetAttribute("DigLag")), broken, given, undone, gone)
	end
end
-- Having mined, a new miner sees their haul and the region (with Surface), but not the menus yet.
if rep:GetAttribute("DigFirstVisit") and string.sub(result, 1, 4) == "PASS" then
	task.wait(0.5)
	local hudRoot = p.PlayerGui.MiningHUD.SafeArea.HUD
	if not (hudRoot.Haul.Visible and hudRoot.Location.Visible) or hudRoot["Menu buttons"].Visible then
		result = "FAIL: after mining, haul " .. tostring(hudRoot.Haul.Visible) .. ", region " .. tostring(hudRoot.Location.Visible)
			.. ", menus " .. tostring(hudRoot["Menu buttons"].Visible)
	else
		result ..= "; the HUD came in with the first block"
	end
end
if checks and string.sub(result, 1, 4) == "PASS" then
	print(string.format("MINING_DIG_COMPASS seen %d, last shown %q", compass.seen, tostring(compass.shown)))
	if compass.overlap then
		result = "FAIL: the first-person compass overlaps the pick cursor: " .. compass.overlap
	elseif compass.seen == 0 or not compass.shown or not compass.buried then
		result = "FAIL: ore compass (pointed " .. compass.seen .. " times, shown " .. tostring(compass.shown)
			.. ", buried " .. tostring(compass.buried) .. ")"
	else
		-- Back to the top of the shaft, and down it.
		local human = char:FindFirstChildOfClass("Humanoid")
		local state = Enum.HumanoidStateType
		local shaft = root.Position
		task.wait(1)
		char:PivotTo(CFrame.new(Vector3.new(shaft.X, origin.Y + 3.5, shaft.Z)))
		local top = root.Position.Y
		local deadline = os.clock() + 12
		while human:GetState() ~= state.Physics and os.clock() < deadline do RunService.Heartbeat:Wait() end
		if human:GetState() ~= state.Physics then
			result = string.format("FAIL: not knocked down by a %.0f stud fall (state %s)", top - root.Position.Y, human:GetState().Name)
		else
			local knocked, landY, peak = os.clock(), root.Position.Y, root.Position.Y
			while human:GetState() == state.Physics and os.clock() - knocked < 8 do
				peak = math.max(peak, root.Position.Y)
				RunService.Heartbeat:Wait()
			end
			local down, bounce = os.clock() - knocked, peak - landY
			print(string.format("MINING_DIG_FALL %.0f studs, down %.2fs, bounce %.1f studs", top - landY, down, bounce))
			if down < 1.3 or down > 2.5 or bounce > 8 then
				result = string.format("FAIL: fall knock-down %.2fs with a %.1f stud bounce", down, bounce)
			else
				result ..= string.format("; compass shown %q; fall down %.2fs, bounce %.1f", compass.shown, down, bounce)
			end
		end
	end
end
report:FireServer(result)
