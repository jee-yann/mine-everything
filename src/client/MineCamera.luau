-- On a touch screen (a phone or a tablet) the game is played through the miner's eyes, always: the
-- camera is locked in first person (Client.FirstPersonPick holds the pick in view). On a small touch
-- screen a block is easiest to aim at when the aim dot is exactly what the pick will hit, and in a
-- narrow shaft a camera behind the miner bumps into the walls. New phone players stopped before their
-- first block about two and a half times as often as tablet players (Dec 2).
-- Settings → Third person camera (the ThirdPerson preference, off to begin with) unlocks the zoom, for
-- players who know the game and want to see their miner; it starts them a little way out. Computers
-- and consoles keep the camera wherever the player puts it.
local Input = game:GetService("UserInputService")
local rep = game:GetService("ReplicatedStorage")
local MineCamera = {}
-- How far out the camera goes when third person is switched on.
MineCamera.thirdPersonZoom = 12

-- Whether this is a touch screen without a mouse (Studio's phone and tablet emulators count). In the
-- automated tests only TestPhone makes it one, so their own camera stays put (their clicks need a free
-- mouse, which first person takes).
function MineCamera.isTouch()
	if rep:GetAttribute("MiningTestMode") then return rep:GetAttribute("TestPhone") == true end
	return Input.TouchEnabled and not Input.MouseEnabled
end

-- Whether the camera is locked in first person for `player` now.
function MineCamera.locked(player)
	return MineCamera.isTouch() and player:GetAttribute("ThirdPerson") ~= true
end

-- Roblox's camera has no call to set its zoom, but it keeps the zoom inside the player's limits: so the
-- limit moves to `to` for a moment and then goes back, and the zoom stays where it was put.
local function zoomTo(player, to)
	local least, most = player.CameraMinZoomDistance, player.CameraMaxZoomDistance
	player.CameraMinZoomDistance = math.min(to, most)
	task.delay(0.5, function()
		player.CameraMinZoomDistance = least
	end)
end

function MineCamera.start(player)
	local function apply(fromSettings)
		local locked = MineCamera.locked(player)
		local mode = if locked then Enum.CameraMode.LockFirstPerson else Enum.CameraMode.Classic
		if player.CameraMode == mode then return end
		player.CameraMode = mode
		-- Third person just switched on: out a little way, so it shows.
		if not locked and fromSettings then zoomTo(player, MineCamera.thirdPersonZoom) end
	end
	player:GetAttributeChangedSignal("ThirdPerson"):Connect(function() apply(true) end)
	Input:GetPropertyChangedSignal("MouseEnabled"):Connect(function() apply(false) end)
	Input:GetPropertyChangedSignal("TouchEnabled"):Connect(function() apply(false) end)
	apply(false)
end

return MineCamera
