--!strict
-- Mine themes: every time the mine renews it reopens in a new theme. A theme changes how the mine
-- looks (rock tint, the entrance hall's dressing, cave decor, light and drifting particles) and gives
-- one perk: better odds for a few ores, or for Starfall. The server picks it from the new seed
-- (MineThemes.pick), stores its id in the ReplicatedStorage attribute "MineTheme" (and the seed in
-- "MineThemeSeed"), Geology rolls ores with its boosted odds, and the client dresses the hall from it.
local rgb = Color3.fromRGB

export type Theme = {
	id: string,
	name: string,
	perk: string, -- one line, shown when the mine reopens
	accent: Color3, -- banner and UI colour
	hue: Color3, -- the rock is tinted toward this
	mix: number, -- how far (0 to 1)
	noise: number, -- per-block brightness variation (0 to 1)
	rock: { Color3 }, -- outcrop and rubble colours for the hall dressing
	light: Color3, -- lantern and cave-light colour
	grade: Color3, -- underground colour-grade tint
	particle: { texture: string, color: Color3, rate: number, speed: number, size: number, rise: number },
	decor: string, -- what grows from cave ceilings and the hall: "stalactite" | "icicle" | "moss" | "ember" | "crystal" | "stars"
	boost: { [string]: number }, -- ore chance multipliers
	starfall: number?, -- Starfall chance multiplier
	weight: number, -- how often it comes up
}

local M = {}

M.list = {
	{
		id = "Amber", name = "Amber Quarry", perk = "Rich metal seams: +35% Copper, Iron, Silver and Gold",
		accent = rgb(255, 190, 90), hue = rgb(214, 160, 96), mix = 0.18, noise = 0.10,
		rock = { rgb(176, 128, 84), rgb(150, 104, 66), rgb(201, 158, 104) },
		light = rgb(255, 196, 120), grade = rgb(255, 232, 196),
		particle = { texture = "rbxassetid://4509687978", color = rgb(255, 214, 150), rate = 6, speed = 0.4, size = 0.25, rise = 0.3 },
		decor = "stalactite",
		boost = { Copper = 1.35, Iron = 1.35, Silver = 1.35, Gold = 1.35 },
		weight = 3,
	},
	{
		id = "Frost", name = "Frostglass Caverns", perk = "Icy gems: +40% Quartz, Selenite, Diamond, Sapphire and Aquamarine",
		accent = rgb(150, 220, 255), hue = rgb(150, 190, 225), mix = 0.30, noise = 0.08,
		rock = { rgb(120, 150, 178), rgb(96, 122, 150), rgb(170, 200, 224) },
		light = rgb(170, 225, 255), grade = rgb(214, 236, 255),
		particle = { texture = "rbxassetid://4963436775", color = rgb(220, 244, 255), rate = 10, speed = 0.6, size = 0.18, rise = -0.8 },
		decor = "icicle",
		boost = { Quartz = 1.4, Selenite = 1.4, Diamond = 1.4, Sapphire = 1.4, Aquamarine = 1.4 },
		weight = 3,
	},
	{
		id = "Verdant", name = "Verdant Grotto", perk = "Green finds: +40% Jade, Emerald, Opal and Lumenite",
		accent = rgb(130, 235, 140), hue = rgb(110, 160, 110), mix = 0.24, noise = 0.10,
		rock = { rgb(112, 118, 104), rgb(90, 98, 86), rgb(134, 140, 120) },
		light = rgb(160, 255, 190), grade = rgb(220, 255, 226),
		particle = { texture = "rbxassetid://4509687978", color = rgb(190, 255, 140), rate = 7, speed = 0.8, size = 0.22, rise = 0.5 },
		decor = "moss",
		boost = { Jade = 1.4, Emerald = 1.4, Opal = 1.4, Lumenite = 1.4 },
		weight = 3,
	},
	{
		id = "Ember", name = "Ember Depths", perk = "Fire stones: +40% Garnet, Sunstone, Ruby, Brimstone and Emberglass",
		accent = rgb(255, 120, 70), hue = rgb(150, 82, 70), mix = 0.28, noise = 0.12,
		rock = { rgb(92, 62, 58), rgb(70, 48, 46), rgb(124, 82, 70) },
		light = rgb(255, 140, 80), grade = rgb(255, 222, 204),
		particle = { texture = "rbxassetid://11187840108", color = rgb(255, 150, 70), rate = 8, speed = 1.2, size = 0.2, rise = 1.4 },
		decor = "ember",
		boost = { Garnet = 1.4, Sunstone = 1.4, Ruby = 1.4, Brimstone = 1.4, Emberglass = 1.4 },
		weight = 3,
	},
	{
		id = "Bloom", name = "Amethyst Bloom", perk = "Deep crystals: +40% Amethyst, Mithril, Moonstone, Resonite and Voidshard",
		accent = rgb(200, 150, 255), hue = rgb(150, 120, 200), mix = 0.30, noise = 0.09,
		rock = { rgb(110, 92, 140), rgb(86, 70, 116), rgb(146, 122, 178) },
		light = rgb(214, 170, 255), grade = rgb(236, 222, 255),
		particle = { texture = "rbxassetid://4963436775", color = rgb(225, 190, 255), rate = 8, speed = 0.5, size = 0.2, rise = 0.2 },
		decor = "crystal",
		boost = { Amethyst = 1.4, Mithril = 1.4, Moonstone = 1.4, Resonite = 1.4, Voidshard = 1.4 },
		weight = 2,
	},
	{
		-- Rare: about one renewal in fourteen.
		id = "Starlit", name = "Starlit Hollow", perk = "A star shower: +25% Starfall and +40% Meteorite",
		accent = rgb(181, 133, 255), hue = rgb(80, 70, 140), mix = 0.34, noise = 0.08,
		rock = { rgb(60, 54, 98), rgb(44, 40, 78), rgb(90, 80, 140) },
		light = rgb(190, 170, 255), grade = rgb(228, 220, 255),
		particle = { texture = "rbxassetid://4963436775", color = rgb(255, 245, 210), rate = 12, speed = 0.3, size = 0.16, rise = 0 },
		decor = "stars",
		boost = { Meteorite = 1.4 },
		starfall = 1.25,
		weight = 1,
	},
} :: { Theme }

M.byId = {} :: { [string]: Theme }
for _, theme in M.list do
	M.byId[theme.id] = theme
end

-- The theme for a renewal with `seed`, never the same as `previous`, rarer themes less often.
function M.pick(seed: number, previous: string?): Theme
	local pool, total = {}, 0
	for _, theme in M.list do
		if theme.id ~= previous then
			table.insert(pool, theme)
			total += theme.weight
		end
	end
	local roll = (seed % 9973) / 9973 * total
	for _, theme in pool do
		roll -= theme.weight
		if roll < 0 then return theme end
	end
	return pool[#pool]
end

return M
