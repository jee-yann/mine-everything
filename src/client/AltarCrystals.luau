-- The Enchanting Altar's crystals (the island's own; server/EnchantAltar tags them EnchantCrystal) turn and bob. It
-- is done here, on each client, so it is smooth and costs the server nothing.
local Tags = game:GetService("CollectionService")
local Run = game:GetService("RunService")
local Gui = game:GetService("GuiService")

return function(player)
	Run.RenderStepped:Connect(function()
		local still = player:GetAttribute("MenuMotion") == false or Gui.ReducedMotionEnabled
		local now = os.clock()
		for i, crystal in Tags:GetTagged("EnchantCrystal") do
			local rest = crystal:GetAttribute("Rest")
			if rest then
				crystal.CFrame = if still then rest
					else CFrame.new(0, 0.28 * math.sin(now * 1.4 + i), 0) * CFrame.new(rest.Position)
						* CFrame.Angles(0, now * 0.9 + i, 0) * rest.Rotation
			end
		end
	end)
end
