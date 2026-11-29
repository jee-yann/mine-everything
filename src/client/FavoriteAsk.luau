-- Once, after about ten minutes of play in a visit, a small card asks the miner to favorite the game
-- and give it a thumbs up. Roblox has a prompt for favoriting (the Favorite button opens it) but none
-- for liking, so the like is only asked for in words. It waits for a calm moment: not over the
-- opening, a menu, a banner or a guide, and not while they mine. Shown once ever: it is marked as
-- viewed on the save ("Guide", "Favorite") whatever they choose. Nothing is given for it.
local Avatar = game:GetService("AvatarEditorService")
local Gui = game:GetService("GuiService")
local W = require(script.Parent.Widgets)
local Ask = { after = 600, calm = 3 }
local rgb = Color3.fromRGB

-- Whether to show it now. `played` is seconds of play this visit, `still` seconds since the last swing.
function Ask.due(state)
	return state.ready and state.onboarded and not state.seen and not state.busy
		and state.played >= Ask.after and state.still >= Ask.calm
end

local function card(hud, done)
	local width, height = 380, 188
	local panel = W.frame(hud.root, "Favorite ask", 0, 0, width, height, W.white, 20)
	W.anchor(panel, 0.5, 0.5, UDim2.fromScale(0.5, 0.58))
	W.enamelPanel(panel, rgb(94, 88, 160), rgb(62, 57, 112), 20)
	panel.Active, panel.ZIndex = true, 30
	local heading = W.title(panel, "Enjoying Endless Mining?", 18, 12, width - 36, 40, 28, W.white)
	W.navyText(heading, 3)
	local body = W.text(panel, "★ Favorite it to find it again fast, and a 👍 on the game page helps other miners find it too.",
		24, 52, width - 48, 60, 17, W.white)
	body.TextWrapped = true
	local favorite = W.button(panel, "Favorite", 24, height - 64, 200, 46, W.gold, "★  Favorite", "Select")
	favorite.TextSize = 22
	local later = W.button(panel, "Not now", 236, height - 64, width - 260, 46, rgb(120, 116, 168), "Not now", "Close")
	favorite.Activated:Connect(function()
		panel:Destroy()
		done()
		-- An experience isn't an avatar item, but its place favorites the game this way. An unpublished
		-- Studio place has no id, so there's nothing to favorite.
		if game.PlaceId ~= 0 then
			pcall(Avatar.PromptSetFavorite, Avatar, game.PlaceId, Enum.AvatarItemType.Asset, true)
		end
	end)
	later.Activated:Connect(function()
		panel:Destroy()
		done()
	end)
end

-- `swinging` says whether the pick is swinging now; `busy` is true while they travel or watch a scene.
function Ask.start(player, hud, swinging, busy)
	if game:GetService("ReplicatedStorage"):GetAttribute("MiningTestMode") then return end
	local played, lastSwing, asked = 0, os.clock(), false
	task.spawn(function()
		while hud.root.Parent and not asked do
			task.wait(1)
			if not hud.inOpening then played += 1 end
			if swinging() then lastSwing = os.clock() end
			local step = player:GetAttribute("ExpeditionStep")
			if Ask.due({
				ready = player:GetAttribute("ProfileReady") == true,
				onboarded = step == "Done" or step == "Skipped",
				seen = player:GetAttribute("SeenGuideFavorite") == true,
				played = played, still = os.clock() - lastSwing,
				busy = busy() or hud.overlay.Visible or Gui.MenuIsOpen or hud.unlocks.playing or hud.ribbon.Visible
					or hud.guidingSkills or hud.guidingRebirth or os.clock() < (hud.untilTime or 0),
			}) then
				asked = true
				card(hud, function()
					hud.menu.net.Action:FireServer("Viewed", "Guide", "Favorite")
				end)
			end
		end
	end)
end

return Ask
