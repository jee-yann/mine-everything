local Players = game:GetService("Players")
local Rep = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local player = Players.LocalPlayer
local net = Rep:WaitForChild("EndlessMiningNet")
local shared = Rep:WaitForChild("Shared")
for _, name in { "Mine", "Action", "Feedback", "Dust", "Swing" } do
	net:WaitForChild(name)
end
for _, name in
	{
		"BlockPattern",
		"GameConfig",
		"Materials",
		"Ores",
		"Upgrades",
		"Expeditions",
		"OrePurity",
		"FieldRewards",
		"StoreConfig",
		"Collectibles",
		"Geodes",
		"Bonuses",
		"Skills",
		"FieldGuide",
	}
do
	shared:WaitForChild(name)
end
local Config, Ores, Upgrades = require(shared.GameConfig), require(shared.Ores), require(shared.Upgrades)
local Skills = require(shared.Skills)
local Enchants = require(shared.Enchants)
local SupplyFx = require(script.SupplyFx)
local Rebirth = require(game:GetService("ReplicatedStorage").Shared.Rebirth)
local owned = Skills.read(player)
player.AttributeChanged:Connect(function(key)
	local id = key:match("^Skill(.+)$")
	if id and Skills.byId[id] then
		owned[id] = player:GetAttribute(key) == true
	end
end)
local Pattern = require(shared.BlockPattern)
local Hud, Effects, W = require(script.Hud), require(script.Effects), require(script.Widgets)
local mobile = UIS.PreferredInput == Enum.PreferredInput.Touch
local hud = Hud.new(player, net, mobile)
local minerFocus = require(script.MinerFocus).new()
local Audio = require(script.HarborAudio)
local fx = Effects.new()
local Celebrate = require(script.Celebrate)
local Forge = require(script.ForgeCutscene)
local Depths = require(script.DepthsCutscene)
require(script.PadAura).start(player, hud)
local Swing = require(script.PickSwing)
local held, rig
-- A block tapped on a touch screen, mined as if Mine were held until it breaks (see TouchTapInWorld).
local tapMine
-- When the pick last worked a block (for the coaching hand on the Mine button).
local lastWorking = 0
local lastMineTap
local doubleTapWindow = 0.38
local target, targetSide, strokeStart
local finishedCell, retryAt
local aimPoint, aimSide, aimOre, aimPart, aimFacePoint
local swinging = false
-- Blocks this client has already broken, waiting for the server's cut (see predictBreak).
local predicted = {}
-- A step-by-step log of predicted breaks for tests/run_dig.py, only where the place asks for it.
local function trace(...)
	if game:GetService("ReplicatedStorage"):GetAttribute("MiningTrace") then
		print("MINING_TRACE", string.format("%.2f", os.clock()), ...)
	end
end
local predictBreak, breakSound
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
local origin = net:GetAttribute("Origin")
-- The ledge and pick floor this client stands on. The aim passes through them (see gotCharacter):
-- the rock under the ledge is mined through its boards.
local guards = require(script.MineGuards).start(origin)
-- The middle of the mine doorway (Server.MineBoards.doorway), where the boards go up for a renewal.
local doorway = CFrame.new(origin + Vector3.new(0, 5.45, -1.4))
-- The deepest region (an index into Config.Layers) reached this visit. A deeper one is announced once.
local deepestRegion = 1
local landing = net:GetAttribute("Landing")
local entrance = net:GetAttribute("Entrance")
local passage = require(script.Passage).new(player, net)
local expedition = require(script.FirstExpedition).new(player, net, hud)
local joinOpeningPending = true
local previousStep = player:GetAttribute("ExpeditionStep")
player:GetAttributeChangedSignal("ExpeditionStep"):Connect(function()
	local step = player:GetAttribute("ExpeditionStep")
	if previousStep and previousStep ~= "Skipped" and step == "Done" then
		local nextGoal = if (player:GetAttribute("Power") or 1) == 1 then "Next goal: a Copper Pick to mine copper"
			else "Find your next ore in the Ore Index"
		hud:notice("First expedition complete!", nextGoal, W.gold)
	end
	previousStep = step
end)
local receipt = require(script.SaleReceipt).new(hud)
-- No waiting on the server at the counters (it still checks and does each thing itself): a counter's
-- page opens the moment its prompt is pressed; a sale held at the Sell counter starts its payday at
-- once (SaleReceipt's `early`), the server's real total landing before the punch; and a new pick
-- starts forging the moment Buy is pressed (hud.onBuy), stopped if the server says no.
local counterPages = { "Shop", "Store", "Supplies", "Enchant" }
-- When this screen opened each counter's page itself, so the server's word to open it is not obeyed twice.
local openedHere = {}
-- A sale started here, waiting for the server's word; a pick forging here before the server's word.
local earlySale, earlyForge
game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt, who)
	local pad = prompt.Parent
	if who ~= player or not (pad and pad:IsA("BasePart")) then return end
	if prompt:HasTag("OreSellPrompt") then
		local used = player:GetAttribute("Used") or 0
		if used <= 0 or hud.overlay.Visible then return end
		-- What the prompt says the pack is worth.
		local value = math.max(1, math.floor((player:GetAttribute("BagValue") or 0) * Rebirth.saleMultiplier(player) + 0.5))
		fx:chime(1.45)
		Celebrate.sale(pad.Position, value)
		receipt:show(value, used, nil, nil, true)
		hud.soldAt = os.clock()
		local sale = {}
		earlySale = sale
		-- No word at all (the server didn't think they were at the counter): it wasn't a sale.
		task.delay(3.5, function()
			if earlySale == sale then
				earlySale = nil
				receipt:settle(nil)
			end
		end)
		return
	end
	for _, name in counterPages do
		local at = net:GetAttribute(name .. "Position")
		if typeof(at) == "Vector3" and (pad.Position - at).Magnitude < 0.5 then
			openedHere[name] = os.clock()
			if name == "Shop" then hud:setShop(true) else hud:openPage(name) end
			return
		end
	end
end)
-- Whether this screen already opened `name`'s page itself, just now (and forgets it).
local function openedAlready(name)
	local at = openedHere[name]
	openedHere[name] = nil
	return at ~= nil and os.clock() - at < 3
end
local cacheReel = require(script.CacheReel).new(player)
task.spawn(require(script.Tramway).run, origin)
local restoreSurfaceLight = require(script.MineView).start(player, origin, hud)
require(script.UndergroundShell).start(origin)
require(script.MineCamera).start(player)
require(script.FirstTripGate).start(player, origin, hud, function()
	expedition:faceGoal()
end)
local StandIns = require(script.StandIns)
-- A real block taking a stand-in's place: a cut under way on the stand-in carries on into it.
StandIns.start(origin, function(rock, block, relook)
	if relook then
		trace("relooked", rock.Position, rock.Name, "as", block.Name)
	else trace("arrived", rock.Position, block.Name,
		if rock.Name == block.Name and rock.Color:ToHex() == block.Color:ToHex() then "as shown" else "differs from " .. rock.Name .. " " .. rock.Color:ToHex() .. " vs " .. block.Color:ToHex()) end
	if aimPart == rock then
		aimPart, aimOre = block, Ores.byName[block.Name] or aimOre
	end
	if tapMine and tapMine.part == rock then tapMine.part = block end
end, net)
task.spawn(require(script.GroundGuard).start, player, origin, net)
require(script.MineDressing).start(origin)
task.spawn(require(script.OreFaces))
local function cancelStroke()
	if rig then
		rig:stop()
	end
	if swinging then
		net.Swing:FireServer(false)
		swinging = false
	end
	target, targetSide, strokeStart = nil, nil, nil
	hud.meter.Visible = false
	fx:setMiningLight(nil)
	fx:clearDamage()
end
local function stopMining()
	if (held or hud.touchActions.enabled) and not swinging then
		net.Swing:FireServer(false)
	end
	held, tapMine = nil, nil
	if hud.touchActions.enabled then
		hud.touchActions:setAuto(false)
	end
	cancelStroke()
end
local function clearMineTap()
	lastMineTap = nil
end
local function release()
	clearMineTap()
	stopMining()
end
net:GetAttributeChangedSignal("Ready"):Connect(function()
	if not net:GetAttribute("Ready") then
		aimPoint = nil
		release()
		fx:aim(nil)
		fx:clearOreLights()
	end
end)
-- A miner who has yet to break their first block starts at the mine door, facing in, not at the
-- plaza. The server moves them there (server/init), but a move made just as a character spawns can
-- be lost, so this client, which moves its own character, makes sure while it is still at the plaza.
local door = entrance + Vector3.zAxis * 10
local function toDoorIfNew(character)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and player:GetAttribute("ExpeditionStep") == "Dig" and (root.Position - landing).Magnitude < 12 then
		character:PivotTo(CFrame.lookAt(door, door - Vector3.zAxis))
	end
end
-- On joining, the save (and with it the step) usually arrives after the character: check then too,
-- once. (A progress reset sends a miner to the plaza on purpose.)
local stepKnown = player:GetAttribute("ExpeditionStep") ~= nil
player:GetAttributeChangedSignal("ExpeditionStep"):Connect(function()
	if stepKnown then return end
	stepKnown = true
	toDoorIfNew(player.Character)
end)
local function gotCharacter(character)
	release()
	if rig then
		rig:destroy()
	end
	rig, aimPoint = nil, nil
	params.FilterDescendantsInstances = { character, guards }
	-- Face the mine approach when spawning in an empty place file.
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if root then
		for _ = 1, 100 do
			if (root.Position - landing).Magnitude < 18 or (root.Position - door).Magnitude < 18 then
				break
			end
			task.wait(0.05)
		end
		toDoorIfNew(character)
		while player.Character == character and not workspace.CurrentCamera do
			RunService.PreRender:Wait()
		end
		if player.Character == character then
			workspace.CurrentCamera.CFrame =
				CFrame.lookAt(root.Position + Vector3.new(0, 7, 16), root.Position + Vector3.new(0, 4, -22))
			character:SetAttribute("MiningViewReady", true)
		end
	end
end
player.CharacterAdded:Connect(gotCharacter)
player.CharacterRemoving:Connect(release)
if player.Character then
	task.spawn(gotCharacter, player.Character)
end

-- The controller's menu buttons (Client.PadFocus keeps the selection inside an open menu): the left
-- bumper opens the menu of every page, or goes back to it from a page; B closes the menu; down on the
-- D-pad shows or hides the miners board. Mining (RT) and Surface (Y, up) are below.
local function padButton(code)
	if hud.inOpening or passage.active or GuiService.MenuIsOpen or UIS:GetFocusedTextBox() then
		return
	end
	if hud:popupOpen() then
		-- A card over everything (an offer, the join log): B shuts it if it can simply be shut.
		if code == Enum.KeyCode.ButtonB then hud:closePopup() end
		return
	end
	if code == Enum.KeyCode.ButtonB then
		if hud.overlay.Visible then
			Audio.menu(false)
			hud.menu:close()
		end
	elseif code == Enum.KeyCode.ButtonL1 then
		hud:toggleHotbarPage("Menu")
	elseif code == Enum.KeyCode.DPadDown and not hud.overlay.Visible and not GuiService.SelectedObject then
		hud.roster:toggle()
	end
end
UIS.InputBegan:Connect(function(input, processed)
	if not input.UserInputType.Name:match("^Gamepad") then return end
	-- Roblox's own menu selection takes B (to let go of a button) and may take the bumper: they still
	-- close the menu and open the menu grid.
	if processed and input.KeyCode ~= Enum.KeyCode.ButtonB and input.KeyCode ~= Enum.KeyCode.ButtonL1 then return end
	padButton(input.KeyCode)
end)
-- A script can't press a controller button: the automated tests (run_dig.py --gamepad) press them here.
if game.ReplicatedStorage:GetAttribute("MiningTestMode") then
	local hook = Instance.new("BindableEvent")
	hook.Name, hook.Parent = "MiningTestPad", script
	hook.Event:Connect(padButton)
end
UIS.InputBegan:Connect(function(input, processed)
	if processed or hud.inOpening or passage.active or GuiService.MenuIsOpen or UIS:GetFocusedTextBox()
		or (hud.chatInput and hud.chatInput.IsFocused)
	then
		return
	end
	local page = hud.hotbarPages[input.KeyCode]
	if page and input.UserInputType == Enum.UserInputType.Keyboard then
		if input:IsModifierKeyDown(Enum.ModifierKey.Ctrl)
			or input:IsModifierKeyDown(Enum.ModifierKey.Alt)
			or input:IsModifierKeyDown(Enum.ModifierKey.Meta)
		then
			return
		end
		hud:toggleHotbarPage(page)
		return
	end
	if input.KeyCode == Enum.KeyCode.Tab then
		if not hud.overlay.Visible then
			hud.roster:toggle()
		end
		return
	end
	if hud.overlay.Visible then
		return
	end
	if input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonY or input.KeyCode == Enum.KeyCode.DPadUp then
		local navigating = input.KeyCode ~= Enum.KeyCode.R and GuiService.SelectedObject
		local modified = input.KeyCode == Enum.KeyCode.R and (input:IsModifierKeyDown(Enum.ModifierKey.Ctrl)
			or input:IsModifierKeyDown(Enum.ModifierKey.Alt) or input:IsModifierKeyDown(Enum.ModifierKey.Meta))
		if hud.surface.Visible and hud.surface.Parent.Visible and not navigating and not modified then
			net.Action:FireServer("Surface")
		end
		return
	end
	if (not mobile and input.UserInputType == Enum.UserInputType.MouseButton1) or input.KeyCode == Enum.KeyCode.ButtonR2 then
		held = input
	end
end)
-- The Mine disc works like a shooter's fire button: a touch that starts on it mines, and the same
-- finger turns the camera as it slides (the disc isn't a button, so Roblox's own camera still gets
-- the touch, in every direction). A quick tap counts toward the double-tap for auto-mine.
local mineTouch
local function mineTap()
	if not mobile or not hud.mine.Visible or passage.active or not player:GetAttribute("ProfileReady") then
		clearMineTap()
		return
	end
	local now = os.clock()
	if not lastMineTap or now - lastMineTap > doubleTapWindow then
		lastMineTap = now
		return
	end
	clearMineTap()
	if hud.touchActions.enabled then
		stopMining()
	elseif
		(player:GetAttribute("Used") or 0) < (player:GetAttribute("PackSlots") or Upgrades.items.Capacity.values[1])
	then
		hud.touchActions:setAuto(true)
	else
		return
	end
	Audio.preview()
end
UIS.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.Touch or held or passage.active or not hud.touchActions:hit(input.Position) then
		return
	end
	held = input
	mineTouch = { input = input, at = os.clock(), from = input.Position }
	hud.touchActions:setPressed(true)
end)
UIS.InputChanged:Connect(function(input)
	-- A drag on the disc is a look around, not a tap.
	if mineTouch and input == mineTouch.input and (input.Position - mineTouch.from).Magnitude > 14 then
		mineTouch.dragged = true
		clearMineTap()
	end
end)
UIS.InputEnded:Connect(function(input)
	if not mineTouch or input ~= mineTouch.input then return end
	local touch = mineTouch
	mineTouch = nil
	hud.touchActions:setPressed(false)
	if not touch.dragged and os.clock() - touch.at < 0.3 then
		mineTap()
	else
		clearMineTap()
	end
end)
UIS.InputEnded:Connect(function(input)
	if
		held == input
		or (
			held
			and input.UserInputType == held.UserInputType
			and (held.UserInputType == Enum.UserInputType.MouseButton1
				or (held.KeyCode == Enum.KeyCode.ButtonR2 and input.KeyCode == held.KeyCode))
		)
	then
		if hud.touchActions.enabled then
			held = nil
		else
			stopMining()
		end
	end
end)
UIS.WindowFocusReleased:Connect(release)
UIS.TextBoxFocused:Connect(release)
GuiService.MenuOpened:Connect(release)
hud.overlay:GetPropertyChangedSignal("Visible"):Connect(release)
hud.mine:GetPropertyChangedSignal("Visible"):Connect(function()
	if not hud.mine.Visible and not (held and held.KeyCode == Enum.KeyCode.ButtonR2) then
		release()
	end
end)
-- The automated tests can ask for the touch screen layout (TestTouchLayout) on a desktop.
if game.ReplicatedStorage:GetAttribute("MiningTestMode") and game.ReplicatedStorage:GetAttribute("TestTouchLayout") then
	mobile = true
	hud:placePanels(true)
end
UIS:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	-- The first trigger press can itself switch a hybrid device to gamepad.
	local trigger = if UIS.PreferredInput == Enum.PreferredInput.Gamepad and held and held.KeyCode == Enum.KeyCode.ButtonR2 then held else nil
	mobile = UIS.PreferredInput == Enum.PreferredInput.Touch
	hud:placePanels(mobile)
	release()
	held = trigger
end)

local reveal = require(script.GeodeReveal).new(hud, net)
hud.checkout = require(script.Checkout).new(hud, net, reveal)
require(script.ShopSign)(hud)
require(script.AltarCrystals)(player)
hud.reveal = reveal
local Collectibles = require(shared.Collectibles)
local function chime(pitch) fx:chime(pitch) end
net.Feedback.OnClientEvent:Connect(function(kind, a, point, spread, finds, normal, earned, opened)
	-- A refusal right after asking to buy ends the checkout's waiting screen.
	if kind == "hint" then hud.checkout:refused() end
	-- A pick forging here before the server's word: stopped if it says no.
	if earlyForge and ((kind == "hint" and point == "Power") or kind == "away") then
		earlyForge = nil
		Forge.skip()
	end
	if kind == "achievement" or kind == "titleUnlocked" or kind == "levelUp" then
		hud.unlocks:show(kind, a)
		if kind == "levelUp" then Celebrate.levelUp() end
	elseif kind == "skillLearned" then
		fx:chime(1.32)
		if hud.menu.map then
			hud.menu.map:showPurchase(a)
		end
		local skill = Skills.byId[a]
		if skill then hud.unlocks:show("skill", skill.name, skill.detail, skill.icon) end
	elseif kind == "pulse" then
		if player:GetAttribute("MenuMotion") ~= false then fx:pulse(a, point) end
		fx:chime(0.78)
	elseif kind == "loot" then
		expedition.lastCut = point
		local best = Ores.byName.Dirt
		for name in a do
			local ore = Ores.byName[name]
			hud:pickup(ore, a[name], point)
			if ore.value > best.value then
				best = ore
			end
		end
		-- This client broke the block already (predictBreak), with its dust and sound: they play again
		-- only for something better inside, a lucky find.
		local early
		for entry in predicted do
			if (entry.point - point).Magnitude < 0.5 then early = entry end
		end
		if early then
			early.confirmed, predicted[early] = true, nil
			early.landed(if type(opened) == "table" then opened else {})
		end
		local heard = early ~= nil and a[early.ore.name] ~= nil and best.value <= early.ore.value
		trace("loot", point, if early then "matched" else "unmatched", type(opened) == "table" and #opened or "no opened")
		if not heard then breakSound(a, best) end
		-- The XP attribute can land just after the loot. The server says what this block earned.
		task.delay(0.06, function()
			hud:showXP(point, earned)
		end)
		if owned.LightTrail and not best.host then
			fx:oreLight(point, owned.Constellation)
		end
		if not heard then fx:burst(point, spread, best) end
		fx:labels(finds, a, normal)
		if a.Starfall then Celebrate.starfall(finds.Starfall or point) end
	elseif kind == "vein" then
		-- Blocks a Reborn talent (Vein Miner, Wide Swing) took along with the cut: `a` lists
		-- { centre, ore name }, `point` is the face normal.
		for _, cut in a do
			local extra = Ores.byName[cut[2]]
			if extra then fx:veinCut(cut[1], extra, point) end
		end
	elseif kind == "assay" then
		-- a = ore name, point = purity, spread = units, finds = new personal best. The purer the
		-- piece, the more the cut gleams (Effects:gleam).
		fx:assay(a, point, spread, finds)
		fx:gleam(point, expedition.lastCut)
	elseif kind == "caveReel" then
		-- A lost miner's chest: a = the reward (Shared.CaveCaches), point = how much, spread = its depth.
		cacheReel:play(a, point, spread, chime)
	elseif kind == "caveCache" then
		fx:chime(1.65)
		hud:notice(
			if point then "Drake egg cracked: a Starfall Crate!" else "Lost miner's chest opened",
			"+" .. a .. " G" .. (if point then "   ·   open the crate from your Inventory" else ""),
			W.gold
		)
	elseif kind == "milestone" then
		if a == "ORE DISCOVERED" then hud.unlocks:show("discovery", point) else hud:milestone(a, point, spread) end
	elseif kind == "starfall" then
		-- a = finder's name, point = their lifetime Starfall count, spread = this player found it
		-- The finder hears the Starfall cascade; everyone else the usual chime.
		if spread then fx:cue("starfall") else fx:chime(1.9) end
		hud:notice(
			if spread then "★ You unearthed Starfall!" else "★ " .. a .. " unearthed Starfall!",
			if point > 1 then "Your Starfall number " .. point .. ". Every one counts toward a rebirth." else "The rarest ore in the mine. Every one counts toward a rebirth.",
			Ores.byName.Starfall.color
		)
		-- Chat hears of a miner's first Starfall only (the server sends later ones to the finder alone).
		if point == 1 then hud:announceStarfall(a) end
	elseif kind == "rareFind" then
		-- a = finder's name, point = an ore rarer than Starfall.
		hud:announceRare(a, point)
	elseif kind == "depart" then
		release()
		passage:depart(a, point, spread)
	elseif kind == "arrive" then
		passage:arrive(a)
	elseif kind == "sale" then
		-- A sale this screen started at the counter takes the server's total (or goes, if none).
		local early = earlySale ~= nil
		earlySale = nil
		if early and receipt:settle(a, point) then
			-- settled
		elseif a > 0 then
			fx:chime(1.45)
			-- Gold sparks off the counter, for a miner standing at it.
			local counter, seller = net:GetAttribute("SellPosition"), player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if typeof(counter) == "Vector3" and seller and (seller.Position - counter).Magnitude < 40 then Celebrate.sale(counter, a) end
			receipt:show(a, point, spread, finds)
		end
		if a > 0 then
			hud.soldAt = os.clock()
			if hud.overlay.Visible and hud.menu.page == "Sell" then
				hud.menu.status.Text = string.format("Sold %s %s   ·   +%s G", W.goldAmount(point), finds or (if point == 1 then "block" else "blocks"), W.goldAmount(a))
			end
		elseif finds and hud.overlay.Visible and hud.menu.page == "Sell" then
			hud.menu.status.Text = "That quantity of " .. finds .. " is no longer in your pack."
		else
			hud:notice("Your pack is empty", "Mine a block to start a haul", W.gold)
		end
	elseif kind == "away" then
		hud:setShop(false)
		hud:notice(
			"Visit the counter",
			if a == "Sell"
				then "Sell under the amber sign"
				elseif a == "Shop" then "Upgrades under the cyan sign"
				elseif a == "Supplies" then "Visit Field Supplies beside the market"
				elseif a == "Jobs" then "Deliver materials at the Jobs board"
				elseif a == "Enchant" then "The Enchanting Altar stands between Jobs and Field Supplies"
				else "Outfitters at the pink stall",
			W.gold
		)
	elseif kind == "shop" then
		if not openedAlready("Shop") then hud:setShop(true) end
	elseif kind == "page" then
		if not openedAlready(a) then hud:openPage(a) end
	elseif kind == "close" then
		hud:setShop(false)
	elseif kind == "reward" then
		fx:chime(1.8)
		if hud.overlay.Visible and hud.menu.rewards then
			hud.menu.rewards:claimed(a, point)
		end
		if not hud.overlay.Visible then hud:notice(spread, finds, W.gold) end
		-- A crate: offer to open it now, as after buying one (after the claim's own burst).
		if type(spread) == "string" and (spread:find("Crate") or spread:find("Haul")) then
			task.delay(0.15, function()
				local checkout = hud.checkout
				if checkout then checkout:crateWon(spread, finds or spread) end
			end)
		end
	elseif kind == "job" then
		fx:chime(1.65)
		hud.unlocks:show("job", a, "+" .. W.number(point) .. " gold", nil, point)
	elseif kind == "resetSoon" then
		-- a = seconds until the mine renews: a banner while there is time, then a count of the last five.
		if a > 5 then
			fx:chime(1.2)
			hud:milestone("MINE RENEWAL", "New ore in " .. a .. " seconds", W.aqua)
			hud:notice("Mine renews in " .. a .. " seconds", "Everyone comes up · deep miners go back to their spot after", W.aqua, 4)
			if a >= 60 then
				hud:chatLine("⛏ The mine renews in " .. a .. " seconds.", "Everyone is brought up while the new rock goes in.", W.aqua)
			end
		else
			hud:notice("Mine renews in " .. a, "Everyone comes up to the surface", W.aqua, 1.3)
		end
	elseif kind == "mineRenewal" then
		-- a = how many seconds the doorway stays boarded
		release()
		fx:chime(1.9)
		Celebrate.boardsUp(doorway)
		hud:milestone("MINE RENEWAL", "Fresh ore! The mine opens in " .. a .. " seconds", W.aqua)
		hud:notice("The mine is renewing", "Boarded up for " .. a .. " seconds while the new rock goes in", W.aqua, 5)
		hud:chatLine("⛏ The mine has renewed!", "New ore everywhere. It opens again in " .. a .. " seconds.", W.aqua)
	elseif kind == "mineOpen" then
		fx:chime(1.65)
		Celebrate.mineOpen(doorway)
		hud:notice("The mine is open", "All new rock and ore. Head back in!", W.aqua, 3)
	elseif kind == "progressReset" then
		hud.menu.preferences.resetPending = false
		if a then
			release()
			fx:clearOreLights()
		end
		if hud.overlay.Visible and hud.menu.page == "Settings" then
			hud.menu.status.Text = point
			hud.menu:refresh()
		else
			hud:notice(point, "", if a then W.green else W.gold)
		end
	elseif kind == "rebirth" then
		hud.menu.rebirthPending = nil
		if a then
			release()
			fx:clearOreLights()
			fx:chime(1.8)
			hud:setShop(false)
			task.spawn(function()
				-- The scene shows the new bonuses. Without it (motion off), the plaque does.
				if not require(script.RebirthCutscene).play(player, hud, point) then
					hud.unlocks:show("rebirth", "Rebirth " .. point, Rebirth.perks[1].text(point) .. "  ·  " .. Rebirth.perks[2].text(point))
				end
				hud:notice("A new run begins!", "Your bonuses are permanent", W.rebirth)
			end)
		elseif hud.overlay.Visible and hud.menu.page == "Rebirth" then
			hud.menu.rebirth:message(point)
		else
			hud:notice(point, "", W.gold)
		end
	elseif kind == "friend" then
		if hud.overlay.Visible and hud.menu.page == "Friends" then
			hud.menu.profile:say(a)
		else
			hud:notice(a, "", W.gold)
		end
	elseif kind == "rebirthAnnounce" then
		-- a = who, point = their rebirth count, spread = it was this player
		if not spread then hud:milestone("REBIRTH " .. point, a .. " was reborn!", W.rebirth) end
		hud:chatLine("★ " .. a .. " was reborn!", "Rebirth " .. point .. ".", W.rebirth)
	elseif kind == "enchant" then
		-- A power went off: a = the power, point = the cut block, spread = blocks it broke.
		local power = Enchants.byId[a]
		if power then
			local reach = if power.family == "nova" or power.family == "lodestone" then power.radius + 0.5
				elseif power.family == "quake" then 1.8
				elseif power.family == "cleave" or power.family == "bore" then 1.2
				else 0.7
			if player:GetAttribute("MenuMotion") ~= false then fx:pulse(point, reach * Config.Cell, power.color) end
			fx:chime(if power.family == "nova" then 0.7 else 1.1 + 0.08 * Enchants.rank[power.rarity])
			if power.family == "nova" then
				hud:notice(power.name .. "!", spread .. (if spread == 1 then " block" else " blocks") .. " broken", power.color, 1.2)
			end
		end
	elseif kind == "blast" then
		-- A charge went off: a = where, point = its reach in studs, spread = blocks of rock it broke.
		if player:GetAttribute("MenuMotion") ~= false then fx:pulse(a, point + Config.Cell, Color3.fromRGB(255, 170, 80)) end
		fx:chime(0.55)
	elseif kind == "ping" then
		-- A seismic ping found something: a = where, point = the ore (nil for an unfound mystery ore).
		fx:chime(1.7)
		SupplyFx.ping(a, point)
	elseif kind == "firework" then
		-- a = where it was lit, point = its seed, spread = who lit it
		SupplyFx.firework(a, point)
	elseif kind == "enchantRoll" then
		-- a = the power rolled, point = its slot, spread = it went straight into an empty slot
		if hud.menu.enchant then hud.menu.enchant:rolled(a, point, spread) end
	elseif kind == "enchantRefused" then
		local panel = hud.menu.enchant
		if panel and panel.card.modal.Visible then panel:message(a) else hud:notice(a, "", W.violet) end
	elseif kind == "infused" then
		-- a = Essence gained, point = ores offered
		fx:chime(1.5)
		if hud.menu.enchant then hud.menu.enchant:infused(a, point) end
	elseif kind == "enchantAnnounce" then
		-- a = who, point = the power, spread = it was this player
		local power = Enchants.byId[point]
		if power then
			hud:chatLine("✦ " .. a .. " rolled " .. power.name .. "!", "A " .. power.rarity .. " power for their pick.", power.color)
			if not spread then hud:notice("✦ " .. a .. " rolled " .. power.name .. "!", power.rarity .. " enchantment", power.color) end
		end
	elseif kind == "geode" then
		-- a = geode, point = reward kind, spread = reward id, finds = count, normal = what happened
		reveal:play(a, point, spread, finds, normal, chime)
		hud.menu:refresh()
	elseif kind == "goldPack" then
		-- a = gold, point = the pack's name. A pack bought from the Shop shows its gold in the thank-you.
		fx:chime(1.8)
		if hud.checkout:expecting() then
			hud.checkout:gold(a)
		else
			hud.unlocks:show("upgrade", point, "+" .. W.goldAmount(a) .. " gold")
		end
	elseif kind == "itemUsed" then
		fx:chime(1.4)
		local item = Collectibles.itemById[a]
		if item then hud:notice(item.name .. " used", item.detail, W.green) end
	elseif kind == "purchase" then
		-- a = name, point = "pass" or "product", spread = its key
		fx:chime(1.8)
		hud.checkout:purchased(a, point, spread)
	elseif kind == "cutRefused" then
		-- a = the cell of a cut the server didn't make; point = whether that cell is open air there
		-- already (a power or talent broke it), when the block goes for good instead of coming back.
		for entry in predicted do
			if typeof(a) == "Vector3" and (entry.point - a).Magnitude < 0.5 then entry.undo(point == true) end
		end
		if point == true and typeof(a) == "Vector3" then StandIns.opened({ a }) end
	elseif kind == "air" then
		-- a = every cell a cut turned to air, the blocks a talent or power broke with it included.
		if type(a) == "table" then
			local went = StandIns.opened(a)
			if went > 0 then trace("air", #a, "cells,", went, "stand-ins gone") end
		end
	elseif kind == "lucky" then
		-- a = what the block looked like, point = the rare ore inside, spread = luck
		fx:chime(1.85)
		local ore = Ores.byName[point]
		hud:notice("Lucky find! " .. point .. " inside the " .. a, string.format("%g× luck", math.floor(spread * 100 + 0.5) / 100), ore and ore.color or W.green)
	elseif kind == "flung" then
		-- a = who bought the fling, point = the way to fly.
		require(script.TrollFling).throw(point)
		hud:notice(a .. " flung you!", "Walk up to a miner and press T (or tap) to return the favour", W.pink)
	elseif kind == "freeGeode" then
		local item = Collectibles.itemById[a]
		fx:chime(1.75)
		hud:notice("Free " .. (if item then item.name else "crate") .. "!", "Open it from your Inventory", W.violet)
	elseif kind == "skillsRefunded" then
		local count = #a
		hud:notice("Skill tree updated", string.format("%d skill%s came back as points to spend again: %s.", count,
			if count == 1 then "" else "s", table.concat(a, ", ", 1, math.min(count, 4)) .. (if count > 4 then " and more" else "")), W.aqua)
	elseif kind == "serverLuck" then
		fx:chime(1.9)
		hud:milestone("SERVER LUCK", a .. " gave everyone 2× luck!", W.green)
		hud:chatLine("🍀 " .. a .. " redeemed 2× Luck for the server!", "Everyone here has 2× luck for " .. point .. " minutes.", W.green)
	elseif kind == "geodeAnnounce" then
		local rarity = Collectibles.rarities[spread]
		hud:chatLine("◆ " .. a .. " opened a " .. spread .. " " .. point .. "!", "", rarity and rarity.color or W.gold)
	elseif kind == "upgrade" and earlyForge and point == "Power" and spread == earlyForge.level then
		-- This screen started forging it the moment Buy was pressed.
		earlyForge = nil
		if hud.overlay.Visible then hud.menu.status.Text = a end
	elseif kind == "upgrade" then
		fx:chime(1.55)
		local item = Upgrades.items[point]
		Celebrate.upgrade(item and item.color)
		-- A new pick is forged (client/ForgeCutscene); the Workshop comes back after it. Where the scene
		-- can't play (motion off, the automated tests), the upgrade plaque says it instead.
		local workshopOpen = hud.overlay.Visible and hud.menu.page == "Gear"
		local forging = point == "Power" and not game.ReplicatedStorage:GetAttribute("MiningTestMode")
			and Forge.play(spread, function()
				if workshopOpen and not hud.overlay.Visible then hud:setShop(true) end
			end)
		if forging then
			hud.menu:upgraded(point)
			hud:setShop(false)
		else
			hud:workshop(point, spread)
		end
		if hud.overlay.Visible then hud.menu.status.Text = a end
	else
		hud:notice(a, "", W.gold)
	end
end)
net.Dust.OnClientEvent:Connect(function(point, spread, ore, finds, normal, loot)
	if hud.inOpening then return end
	fx:labels(finds, loot, normal, true)
	fx:burst(point, spread, Ores.byName[ore], true)
end)

require(script.Podiums).start(player, hud)
require(script.CourtBoards).start(player, hud)
require(script.ChatTags).start()
hud.friendMarkers = require(script.FriendMarkers)(player, hud)

Players.PlayerAdded:Connect(Swing.observe)
for _, other in Players:GetPlayers() do
	if other ~= player then
		Swing.observe(other)
	end
end

require(script.Footsteps)(player)
-- Studio only: the ore range's sound and effects test panel.
if RunService:IsStudio() then require(script.RangeTools)({ doorway = doorway }) end
-- The trailer place only (trailer/trailer.project.json adds the module): camera shots for recording.
if script:FindFirstChild("TrailerStage") then require(script.TrailerStage).start({ hud = hud, net = net, origin = origin }) end
require(script.OreCompass)(hud, origin)
require(script.StarfallCompass)(hud)
require(script.TrollFling).start(hud, net)
require(script.FallGuard).start(player)
Forge.start(player, hud)
-- Buy pressed on the next pick: when this screen can see the server will sell it (gold, rebirths, at
-- the Shop counter), the forge starts now. The server's "upgrade" then finds it playing; a refusal
-- stops it (see the Feedback handler).
function hud.onBuy(key)
	if key ~= "Power" or game.ReplicatedStorage:GetAttribute("MiningTestMode") or Forge.playing() then return end
	local level = player:GetAttribute("Power") or 1
	local price = Upgrades.price("Power", level)
	local gold = player:GetAttribute("Gold") or 0
	if not price or gold < price or (player:GetAttribute("Rebirths") or 0) < Upgrades.rebirthsFor("Power", level + 1) then return end
	local at, range = net:GetAttribute("ShopPosition"), net:GetAttribute("ShopRange")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not (root and typeof(at) == "Vector3" and range and (root.Position - at).Magnitude <= range) then return end
	local workshopOpen = hud.overlay.Visible and hud.menu.page == "Gear"
	local forging = Forge.play(level + 1, function()
		if workshopOpen and not hud.overlay.Visible then hud:setShop(true) end
	end, gold - price)
	if not forging then return end
	local forge = { level = level + 1 }
	earlyForge = forge
	fx:chime(1.55)
	Celebrate.upgrade(Upgrades.items.Power.color)
	hud.menu:upgraded("Power")
	hud:setShop(false)
	-- No word at all: the forge plays on (the server's "upgrade" or refusal is all it waits for).
	task.delay(8, function()
		if earlyForge == forge then earlyForge = nil end
	end)
end
Depths.start(player, hud, origin)
-- A new miner's first step into the mine plays the depths scene (client/DepthsCutscene), once ever.
-- Until then, dirt on their screen covers any holes other miners have left in the dig floor.
task.spawn(function()
	if game.ReplicatedStorage:GetAttribute("MiningTestMode") then return end
	local lastCover = 0
	while not player:GetAttribute("SeenGuideDepths") do
		task.wait(0.25)
		local onFirstDig = player:GetAttribute("ExpeditionStep") == "Dig"
		if not hud.inOpening and os.clock() - lastCover > 0.5 then
			lastCover = os.clock()
			Depths.cover(onFirstDig)
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and not joinOpeningPending and not hud.inOpening and player:GetAttribute("IntroSeen")
			and onFirstDig and Config.inMine(root.Position - origin)
			and Depths.play(function() Depths.cover(false) end) then
			net.Action:FireServer("Viewed", "Guide", "Depths")
			return -- the cover goes when the scene is over
		end
	end
	Depths.cover(false)
end)
require(script.JoinLogPanel).start(hud, net)
require(script.FeedbackForm).start(hud, net)
require(script.FirstPersonPick)(player)
require(script.BoostChips)(hud)
local lastDepth, lastRegion
local function targetName(ore, center)
	if ore.secret and not player:GetAttribute("Found" .. ore.name) then
		return "???"
	end
	if ore.name == "Stone" then
		return Config.StoneGrades[Config.strength(center.Y - origin.Y)].name
	end
	return ore.name
end
local function sampleAim()
	aimPoint, aimPart = nil, nil
	if hud.inOpening then
		expedition:hide()
		hud:aimAt(nil)
		minerFocus:update(false)
		return
	end
	local camera = workspace.CurrentCamera
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if not head or not root or not camera or not humanoid or humanoid.Health <= 0 then
		minerFocus:update(false)
		expedition:hide()
		hud:aimAt(nil)
		release()
		fx:aim(nil)
		return
	end
	local localPos = root.Position - origin
	local inMine = Config.inMine(localPos)
	local depth = math.max(0, -Config.blockCoordinates(localPos).Y)
	local region = if inMine then Config.layer(Config.FloorY - localPos.Y).name else Config.SurfaceName
	if lastRegion ~= region or lastDepth ~= depth then
		lastRegion, lastDepth = region, depth
		-- A region deeper than any reached this visit gets a banner and a pulse underfoot, in the
		-- colour of the most valuable ore that is common there.
		local layer = inMine and Config.layer(Config.FloorY - localPos.Y)
		local index = layer and table.find(Config.Layers, layer)
		if index and index > deepestRegion then
			deepestRegion = index
			local signature
			for name, chance in layer.oreChances do
				local ore = Ores.byName[name]
				if ore and chance >= 2 and (not signature or ore.value > signature.value) then signature = ore end
			end
			local tint = if signature then signature.color:Lerp(Color3.new(1, 1, 1), 0.3) else W.aqua
			Celebrate.region(tint)
			hud:milestone("NEW REGION", layer.name, tint)
		end
		hud.depth.Text = if not inMine
			then "Surface"
			elseif depth == 0 then "Mine entrance"
			elseif depth == 1 then "1 block deep"
			else depth .. " blocks deep"
		hud.layer.Text = string.upper(region)
	end
	hud.surface.Visible = not passage.active and Config.inMine(localPos) and (root.Position - entrance).Magnitude > 7
	if hud.overlay.Visible or passage.active then
		minerFocus:update(inMine, nil, camera.CFrame.Position, params)
		expedition:hide()
		hud:aimAt(nil)
		local station = if hud.menu.page == "Gear"
			then "Shop"
			elseif hud.menu.page == "Sell" or hud.menu.page == "Store" or hud.menu.page == "Supplies" then hud.menu.page
			else nil
		if station then
			local pos = net:GetAttribute(station .. "Position")
			if not pos or (root.Position - pos).Magnitude > net:GetAttribute(station .. "Range") then
				hud:setShop(false)
			end
		end
		fx:aim(nil)
		return
	end
	local ready = net:GetAttribute("Ready") and player:GetAttribute("ProfileReady")
	local centerAim = mobile or UIS.PreferredInput == Enum.PreferredInput.Gamepad
	local screen, ray
	if centerAim then
		-- Aim exactly through the aim dot: the middle of its full-screen layer, in that layer's own
		-- coordinates (where the dot, the mining cursor and its label are drawn) and on screen for the
		-- ray. Using the camera's viewport centre instead could sit off the dot on screens with insets.
		local layer = hud.reticle.Parent
		screen = layer.AbsoluteSize * 0.5
		local at = layer.AbsolutePosition + screen
		-- A tapped block is aimed at itself until it breaks, wherever the dot is (see tapInWorld).
		if tapMine and tapMine.part.Parent then
			local point, seen = camera:WorldToScreenPoint(tapMine.face)
			if seen then
				at = Vector2.new(point.X, point.Y)
				screen = at - layer.AbsolutePosition
			end
		end
		ray = camera:ScreenPointToRay(at.X, at.Y)
	else
		screen = UIS:GetMouseLocation()
		ray = camera:ViewportPointToRay(screen.X, screen.Y)
	end
	local reach = char:GetAttribute("PickReach") or Config.Reach
	local hit = workspace:Raycast(ray.Origin, ray.Direction * (if inMine then math.max(reach + 48, minerFocus.range) else reach + 48), params)
	local onControl = GuiService.MenuIsOpen or UIS:GetFocusedTextBox() or (hud.chatInput and hud.chatInput.IsFocused)
		or (not centerAim and hit ~= nil and hud:pointerOnControl(screen))
	if onControl then hit = nil end
	minerFocus:update(inMine, hit, ray.Origin, params)
	local cap = (player:GetAttribute("PackSlots") or Upgrades.items.Capacity.values[1])
	local space = cap - (player:GetAttribute("Used") or 0)
	if hud.touchActions.enabled and (space <= 0 or not ready) then
		if held and space <= 0 and ready then
			hud:cantMine(true)
		end
		release()
	end
	local power = Upgrades.items.Power.values[player:GetAttribute("Power") or 1]
	local center, normal, cells, locked, required, sealed
	if ready and hit and hit.Instance.Parent and hit.Instance.Parent:HasTag(Config.MineBlockTag) then
		normal = hit.Normal
		center = Config.blockCenter(origin, hit.Position, normal)
		local anchorPart = Pattern.reachablePart(head.Position, center, normal, params, reach)
		if anchorPart and anchorPart.Parent:HasTag(Config.MineBlockTag) then
			local ore = Ores.byName[anchorPart.Name]
			cells, locked, required = Pattern.select(origin, center, ore, power, space, anchorPart:GetAttribute("Practice") == true)
			-- A rebirth layer stays sealed until the miner has rebirthed enough (GameConfig.Layers).
			local need = Config.rebirthsAt(Config.depthInBlocks(Config.FloorY - (center.Y - origin.Y)))
			if need > (player:GetAttribute("Rebirths") or 0) then
				cells, locked, required, sealed = nil, ore, nil, need
			end
		end
	end
	fx:aim(cells)
	local valid = cells ~= nil and #cells == 1
	hud:aimAt(screen, valid, locked ~= nil or (cells ~= nil and space <= 0))
	local packed = cells ~= nil and space <= 0
	local tooHard = not valid and not packed and locked ~= nil
	if held and (packed or tooHard) then
		hud:cantMine(packed)
	end
	hud.reticle.Visible = centerAim and not hud.cursor.Visible
	-- On a touch screen a hand shows the Mine button being held: for a new miner's first block, and
	-- later in the first trip when the guide's marked block is in their sights but they've stopped mining.
	local wantsHand = player:GetAttribute("ExpeditionStep") == "Dig" or (expedition.wantsMine and os.clock() - lastWorking > 3)
	hud.touchActions:coach(mobile and inMine and ready and wantsHand
		and hud.mine.Visible and not held and not hud.touchActions.enabled and tapMine == nil)
	if centerAim then
		hud.reticle.BackgroundColor3 = if valid then W.aqua else W.white
	end
	local objective, instruction
	if ready and not joinOpeningPending and player:GetAttribute("IntroSeen") then
		objective, instruction = expedition:update(head, inMine, depth, mobile, space <= 0, if valid then hit.Instance else nil)
	else
		expedition:hide()
	end
	if not ready then
		local status = player:GetAttribute("SaveStatus")
		hud:guide("Opening the mine…", if type(status) == "string" and status:find("^Waiting") then status .. " (up to 3 minutes)"
			else "Preparing your pack and the mine", true)
	elseif packed then
		hud:guide("Backpack full!", if mobile then "Tap ↑ Surface, then sell your haul" else "Press R to surface, then sell your haul", true, true)
	elseif sealed then
		hud:guide("Needs Rebirth " .. sealed .. "!", "The " .. Config.layer(Config.FloorY - (center.Y - origin.Y)).name .. " is sealed. Rebirth to mine here", true, true)
	elseif tooHard then
		hud:guide("Needs Power " .. required .. "!", targetName(locked, center) .. " is too hard. Upgrade at the workshop", true, true)
	elseif objective then
		hud:guide(objective, instruction, not expedition.spotlight.layer.Visible)
	elseif space <= 0 then
		hud:guide("Backpack full!", if inMine then "Use ↑ Surface, then visit Sell" else "Visit the amber Sell counter", true)
	elseif valid then
		local ore = Ores.byName[hit.Instance.Name]
		local worth = if ore.secret and not player:GetAttribute("Found" .. ore.name)
			then "???"
			else W.colored(W.possiblePrice(ore, player), W.gold)
		hud:guide("Mine " .. string.lower(targetName(ore, center)), instruction or (if mobile then worth else "Hold to mine  ·  " .. worth), true)
	else
		hud:guide("", "", false)
	end
	if valid then
		aimPoint, aimSide, aimOre = center, normal, Ores.byName[hit.Instance.Name]
		aimPart = hit.Instance
		aimFacePoint = hit.Position + normal * 0.45
	end
end

-- A tap on a block within reach mines it, as if Mine were held until it breaks: the pick works the
-- tapped face, wherever the aim dot is. New miners tapped the guide's pickaxe pin on the marked block
-- and nothing happened.
local function tapInWorld(screen, processed)
	if processed or not mobile or hud.inOpening or hud.overlay.Visible or passage.active or held or hud.touchActions.enabled then return end
	if hud.touchActions:hit(screen) or not player:GetAttribute("ProfileReady") or not net:GetAttribute("Ready") then return end
	local camera, char = workspace.CurrentCamera, player.Character
	local head = char and char:FindFirstChild("Head")
	if not camera or not head then return end
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 200, params)
	local block = hit and hit.Instance
	if not (block and block.Parent and block.Parent:HasTag(Config.MineBlockTag)) then return end
	local reach = char:GetAttribute("PickReach") or Config.Reach
	if (block.Position - head.Position).Magnitude > reach + Config.Cell then return end
	-- Aimed at the middle of the tapped face, just inside it.
	tapMine = { part = block, at = os.clock(), face = block.Position + hit.Normal * (Config.Cell / 2 - 0.3) }
end
UIS.TouchTapInWorld:Connect(tapInWorld)
-- The automated tests tap the world through this (a script can't make a real touch).
if game.ReplicatedStorage:GetAttribute("MiningTestMode") then
	local hook = Instance.new("BindableEvent")
	hook.Name, hook.Parent = "MiningTestTap", script
	hook.Event:Connect(function(screen) tapInWorld(screen, false) end)
end
UIS.TouchTapInWorld:Connect(function(screen, processed)
	if processed or not mobile or hud.inOpening or hud.overlay.Visible or passage.active or not minerFocus.underground then return end
	-- A tap on the Mine disc is for mining, not for picking out a block behind it.
	if hud.touchActions:hit(screen) then return end
	local camera = workspace.CurrentCamera
	if not camera then return end
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * minerFocus.range, params)
	if hit then minerFocus:tap(hit.Instance) end
end)

require(script.AutoRewards).start(player, hud, function(kind)
	if joinOpeningPending or hud.inOpening then return true end
	return kind ~= "opening" and (passage.active or held ~= nil or hud.touchActions.enabled)
end, function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and Config.inMine(root.Position - origin)
end)

local function busy()
	return joinOpeningPending or hud.inOpening or passage.active or held ~= nil or hud.touchActions.enabled
end
require(script.SkillGuide).start(player, hud, busy)
require(script.RebirthGuide).start(player, hud, busy)
require(script.InviteHint).start(player, hud, function()
	return swinging
end)
require(script.FavoriteAsk).start(player, hud, function()
	return swinging
end, busy)
game:GetService("TeleportService").TeleportInitFailed:Connect(function(who)
	if who ~= player then return end
	if hud.overlay.Visible and hud.menu.page == "Friends" then
		hud.menu.profile:say("Your friend's server could not be joined.")
	else
		hud:notice("Your friend's server could not be joined", "It may be full", W.gold)
	end
end)

-- The sound of a break: each ore in it, and a small extra under the hardest ore this pick can cut
-- (Audio.peak). Not with the first pick, where every block would have it, and not Starfall, which has
-- its own moment.
function breakSound(loot, best)
	Audio.ore(loot)
	local power = Upgrades.items.Power.values[player:GetAttribute("Power") or 1]
	local atLimit = power >= 2 and best.hardness >= power and not best.host and best.name ~= "Starfall"
	if atLimit or Audio.limit.every then Audio.peak() end
end

-- The break shows the moment the last crack lands, never a round trip later: a miner mines at their
-- own speed whatever their connection. The block leaves this client's copy of the mine (as when the
-- server takes it, so its ore drawings and any dressing on it go too) with its dust and sound, and
-- each closed side of the hole gets a stand-in (Client.StandIns) that can be cut straight away, so
-- the miner digs on without waiting for the server to build the rock behind. The server makes the
-- cuts in order as they reach it (server/MiningService). Its "loot" then adds the pickup, labels and
-- XP, and the burst and sound only if the block held something else (a lucky find, or an ore in
-- rock that was only a stand-in here). A cut the server refuses (or no word of it within 5 s) puts
-- the block back. Not with a full pack: the server refuses those, and the pack-full hint says so.
--
-- A stand-in goes when its real block arrives, or when the server's loot says its cell is open air (a
-- cave the cut opened), and never on a guess: with streaming, a new block can arrive well after the
-- loot, and a miner standing on a stand-in taken away too soon fell through the unbuilt rock below
-- and out of the mine. Any still waiting after 10 s go, unless the miner is standing by them
-- (Client.GroundGuard catches a fall through ground that hasn't arrived).
local function opposite(face)
	local back = -Vector3.FromNormalId(face)
	for _, other in Enum.NormalId:GetEnumItems() do
		if Vector3.FromNormalId(other):FuzzyEq(back) then return other end
	end
	return face
end
local function placeStandIns(part, folder)
	local open = part:GetAttribute("OpenFaces") or 0
	-- The wall's rock: the block's own if it is plain rock, else the nearest plain rock showing.
	local own = Ores.byName[part.Name]
	local look = if own and own.host then part else StandIns.look(folder, part.Position)
	local made = {}
	-- Blocks already showing round the hole, and the face of each that now looks into it: open here at
	-- once (so its drawing shows now, not when the server's word comes), shut again if the cut is undone.
	local faced = {}
	for _, face in Enum.NormalId:GetEnumItems() do
		if bit32.btest(open, bit32.lshift(1, face.Value)) then continue end
		local center = part.Position + Vector3.FromNormalId(face) * Config.Cell
		local inward = bit32.lshift(1, opposite(face).Value)
		local rock = StandIns.place(folder, center, look, inward)
		if rock then
			made[rock] = center
			trace("stand-in", center)
		else
			local block = StandIns.blockAt(folder, center)
			local faces = block and block:GetAttribute("OpenFaces") or 0
			if block and not bit32.btest(faces, inward) then
				block:SetAttribute("OpenFaces", bit32.bor(faces, inward))
				faced[block] = inward
			end
		end
	end
	local function clear()
		for block, inward in faced do
			local faces = block.Parent and block:GetAttribute("OpenFaces") or 0
			if bit32.btest(faces, inward) then block:SetAttribute("OpenFaces", bit32.band(faces, bit32.bnot(inward))) end
		end
		table.clear(faced)
		for rock, center in made do
			if StandIns.remove(rock) then trace("cleared", center) end
		end
		table.clear(made)
	end
	-- `opened`: the cells beside the cut the server says are open air.
	local function settle(opened)
		table.clear(faced)
		local went = StandIns.opened(opened)
		if went > 0 then trace("opened", went) end
		for rock in made do
			StandIns.expire(rock, 10, player)
		end
	end
	return clear, settle
end
function predictBreak(part, point, ore)
	local used, slots = player:GetAttribute("Used") or 0, player:GetAttribute("PackSlots") or 0
	-- Breaks shown here that the server hasn't counted into the pack yet.
	for _ in predicted do used += 1 end
	if not part or not part.Parent or not ore or used >= slots then return end
	local folder = part.Parent
	fx:clearDamage()
	trace("break", point, part.Name, part.Position, if part:GetAttribute("StandIn") then "stand-in" else "real")
	local cell = StandIns.cell(point)
	local hole = StandIns.dig(cell, part)
	local clear, settle = placeStandIns(part, folder)
	part.Parent = nil
	fx:burst(point, Config.Cell, ore)
	breakSound({ [ore.name] = 1 }, ore)
	local entry = { point = point, ore = ore, part = part }
	function entry.landed(opened)
		StandIns.settle(cell, hole)
		settle(opened)
	end
	-- The cut wasn't made after all: the block comes back (the real one, if it reached this client
	-- meanwhile), the stand-ins go, and a miner who had dropped into the hole is stood on the block
	-- again, not left inside it over unbuilt rock.
	function entry.undo(open)
		if entry.confirmed or entry.undone then return end
		entry.undone, predicted[entry] = true, nil
		if open then
			-- The server has air there already: the hole is real, and nothing comes back.
			trace("gone", point)
			StandIns.settle(cell, hole)
			settle({ point })
			return
		end
		trace("undone", point)
		-- Not straight back at it: the server must first see the miner stood on the block again.
		finishedCell, retryAt = point, os.clock() + 0.5
		clear()
		local back = StandIns.fill(cell, hole) or part
		if back.Parent or not folder.Parent then return end
		if back:GetAttribute("StandIn") then
			-- A stand-in stands again until its real block comes.
			if not StandIns.restore(back, folder) then return end
			StandIns.expire(back, 10, player)
		elseif not pcall(function() back.Parent = folder end) then
			return -- the server destroyed it meanwhile
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local top = back.Position.Y + back.Size.Y / 2
		local off = root and root.Position - back.Position
		if off and math.abs(off.X) < back.Size.X / 2 + 1 and math.abs(off.Z) < back.Size.Z / 2 + 1 and root.Position.Y < top + 2.5 then
			player.Character:PivotTo(root.CFrame.Rotation + Vector3.new(root.Position.X, top + 3.2, root.Position.Z))
		end
	end
	predicted[entry] = true
	task.delay(5, entry.undo)
end

local elapsed = 1
RunService.RenderStepped:Connect(function(dt)
	elapsed += dt
	local sampled = elapsed >= 1 / 30
	if sampled then
		elapsed %= 1 / 30
		sampleAim()
	end
	expedition:draw(dt)
	-- A tapped block: mined once the view is on it, until it breaks (or the view leaves it, or a while).
	local tapping = false
	if tapMine then
		local age = os.clock() - tapMine.at
		if not tapMine.part.Parent or held or hud.touchActions.enabled or hud.overlay.Visible or passage.active
			or age > 8 or (age > 0.25 and aimPart ~= tapMine.part)
		then
			tapMine = nil
			if not held and not hud.touchActions.enabled then stopMining() end
		else
			tapping = aimPart == tapMine.part
		end
	end
	if
		(not held and not hud.touchActions.enabled and not tapping)
		or not aimPoint
		or not aimPart.Parent
		or hud.overlay.Visible
		or passage.active
	then
		if strokeStart or (rig and rig.playing) then
			cancelStroke()
		end
		return
	end
	lastWorking = os.clock()
	local now = os.clock()
	if finishedCell == aimPoint and now < retryAt then
		if swinging then
			cancelStroke()
		end
		return
	end
	local starting = not swinging or aimPoint ~= target
	if starting then
		if strokeStart and target ~= aimPoint then
			fx:clearDamage()
		end
		target, targetSide, strokeStart = aimPoint, aimSide, now
		-- Where the head is on this screen: the server sees it a moment late (MiningService.target).
		local head = player.Character and player.Character:FindFirstChild("Head")
		net.Swing:FireServer(true, target, targetSide, head and head.Position)
		trace("swing", target, aimPart.Name, aimPart:GetAttribute("StandIn") == true)
		swinging = true
	end
	if starting or sampled then
		if owned.Focus then
			local tint = if owned.Longbeam and not aimOre.host and player:GetAttribute("Found" .. aimOre.name)
				then aimOre.color:Lerp(Color3.new(1, 1, 1), 0.35)
				else Color3.fromRGB(255, 225, 169)
			fx:setMiningLight(aimFacePoint, Skills.bonus(owned, "focus"), tint)
		else
			fx:setMiningLight(nil)
		end
	end
	local duration = Skills.cutTime(
		Upgrades.items.Speed.values[player:GetAttribute("Speed") or 1]
			* Rebirth.cutMultiplier(player:GetAttribute("Rebirths") or 0),
		aimOre,
		Config.strength(target.Y - origin.Y),
		player:GetAttribute("TemperCharges"),
		owned,
		player:GetAttribute("HasteCuts"),
		player:GetAttribute("StoneChips"),
		Upgrades.items.Power.values[player:GetAttribute("Power") or 1],
		{
			row = Config.depthInBlocks(Config.FloorY - (target.Y - origin.Y)),
			crowd = player:GetAttribute("NearMiner") == true,
			streak = player:GetAttribute("OreStreak") or 0,
		}
	)
	-- Fast Pick and Haste Tonic: the same speed the server uses.
	duration = require(shared.Bonuses).cut(require(shared.Bonuses).state(player), duration)
	-- The Swift power, as the server counts it.
	duration *= Enchants.cutFactor(player:GetAttribute("Enchant1"), player:GetAttribute("Enchant2"))
	if rig and not rig.shoulder:IsDescendantOf(workspace) then
		rig:destroy()
		rig = nil
	end
	rig = rig or Swing.new(player.Character)
	if rig then
		rig.target, rig.ore = aimPoint, aimOre.name
	end
	if rig and (not rig.playing or rig.duration ~= duration) then
		rig:play(duration)
	end
	local progress = math.clamp((now - strokeStart) / duration, 0, 1)
	hud.speech.Visible, hud.meter.Visible = true, true
	hud.swingFill.Size = UDim2.fromScale(progress, 1)
	hud.cursorPick.Rotation = -14 + 23 * math.sin(progress * math.pi * 6)
	hud.cursorEdge.Color = W.gold
	fx:damage(aimPart, progress)
	-- The block breaks the moment the cut finishes, a stand-in as much as a real block, with no wait
	-- for the server (see predictBreak).
	if progress == 1 then
		if rig then
			rig:stop()
		end
		net.Mine:FireServer(target, aimSide, 1, 1)
		trace("mine", target, aimPart.Name, "predicted")
		predictBreak(aimPart, target, aimOre)
		finishedCell, retryAt = target, now + 0.5
		fx:setMiningLight(nil)
		hud.meter.Visible = false
		swinging = false
		strokeStart = nil
	end
end)

-- A published game with any playtest switch on says so on screen, small, so it can't go out to
-- players by mistake (GameConfig: AllFxForTesting, FreeUnconfiguredItems, AllowProgressReset).
do
	local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
	local on = {}
	if GameConfig.AllFxForTesting then table.insert(on, "every effect unlocked") end
	if GameConfig.FreeUnconfiguredItems then table.insert(on, "Shop items free") end
	if GameConfig.AllowProgressReset then table.insert(on, "progress reset on") end
	if #on > 0 and not RunService:IsStudio() then
		local note = W.text(hud.root, "PLAYTEST BUILD · " .. table.concat(on, " · "), 0, 0, 520, 16, 12, Color3.fromRGB(255, 220, 120))
		note.Name, note.AnchorPoint, note.Position = "Playtest build", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -2)
		note.TextTransparency, note.ZIndex = 0.25, 2
		W.outlineText(note, 1.2)
	end
end
-- Only your own mining lamp casts shadows. The server sends every lamp without them, so a busy
-- server doesn't ask a low-end device for a shadow-casting light per miner.
local function ownLamp(character)
	local root = character:WaitForChild("HumanoidRootPart", 30)
	local mount = root and root:WaitForChild("Lamp mount", 30)
	local lamp = mount and mount:WaitForChild("Mining lamp", 30)
	if lamp then lamp.Shadows = true end
end
player.CharacterAdded:Connect(function(character) task.spawn(ownLamp, character) end)
if player.Character then task.spawn(ownLamp, player.Character) end
hud.root.Parent:SetAttribute("ControllerReady", true)
local Opening = require(script.Starfall)
local function playOpening()
	if hud.inOpening or passage.active then return end
	release()
	fx:aim(nil)
	hud:aimAt(nil)
	hud:setShop(false)
	restoreSurfaceLight()
	Opening.play(player, net, hud)
	return true
end
hud.menu.replayOpening = function()
	if playOpening() then Audio.startHarborMusic() end
end
task.spawn(function()
	repeat task.wait(.1) until player:GetAttribute("ProfileReady") and net:GetAttribute("Ready")
		and player.Character and player.Character:GetAttribute("MiningViewReady")
	-- Nobody gets the film on joining, not even on a first visit: a new miner starts at the mine door
	-- and goes straight in. Settings plays it any time. A first visit still says "IntroSeen", which is
	-- the onboarding funnel's second step (the miner has loaded in).
	if not player:GetAttribute("IntroSeen") then net.Action:FireServer("IntroSeen") end
	joinOpeningPending = false
	Audio.startHarborMusic()
end)
