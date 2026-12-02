local Preferences = {}
-- KeepAltarOres: selling the whole pack leaves the ores that give Essence at the Enchanting Altar.
-- ThirdPerson: on a touch screen, the camera may zoom out of first person (Client.MineCamera).
Preferences.defaults = { MusicVolume = 50, SfxVolume = 50, MusicMuted = false, SfxMuted = false, MenuMotion = true, TrailEnabled = true, ReduceEffects = false,
	KeepAltarOres = true, ThirdPerson = false }

function Preferences.valid(key, value)
	if key == "MenuMotion" or key == "TrailEnabled" or key == "ReduceEffects" or key == "MusicMuted" or key == "SfxMuted" or key == "KeepAltarOres"
		or key == "ThirdPerson"
	then
		return type(value) == "boolean"
	end
	return (key == "MusicVolume" or key == "SfxVolume")
		and type(value) == "number"
		and value >= 0
		and value <= 100
		and value % 1 == 0
end
return Preferences
